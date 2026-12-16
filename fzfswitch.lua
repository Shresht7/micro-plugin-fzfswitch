VERSION = "0.1.0"

-- Library
local micro = import("micro")
local config = import("micro/config")
local shell = import("micro/shell")
local os = import("os")
local filepath = import("path/filepath")
local runtime = import("runtime")

local isWindows = (runtime.GOOS == "windows")

-- =============
-- CONFIGURATION
-- =============

-- Command to list files.
config.RegisterGlobalOption("fzfswitch", "cmd", "")

-- How to sort files. "modified" or "accessed"
config.RegisterGlobalOption("fzfswitch", "sort", "modified")

-- Options for fzf.
config.RegisterGlobalOption("fzfswitch", "opts",
    "--layout reverse --tiebreak index --preview 'bat {} --style plain --color always' --preview-window 'right:75%'")

-- Inherit fzf opts from env (`FZF_DEFAULT_OPTS`) if true
config.RegisterGlobalOption("fzfswitch", "inherit_opts", false)

-- How to open the file. Options: current, tab, vsplit, hsplit
config.RegisterGlobalOption("fzfswitch", "open", "current")

-- Jump to existing buffer if possible
config.RegisterGlobalOption("fzfswitch", "reuse", true)

-- Track an in-editor Most Recently Used file list
config.RegisterGlobalOption("fzfswitch", "mru", true)

-- Maximum number of paths persisted in the MRU history file
config.RegisterGlobalOption("fzfswitch", "mru_limit", 200)

-- Which MRU entries to include: "cwd" (current directory only) or "global" (all recorded files)
config.RegisterGlobalOption("fzfswitch", "mru_scope", "cwd")

-- Enable fzf --multi (mark multiple files with Tab / Shift-Tab)
config.RegisterGlobalOption("fzfswitch", "multi", true)

-- How to open multiple files when fzfswitch.open is "current". Options: tab, vsplit, hsplit
config.RegisterGlobalOption("fzfswitch", "multi_open", "tab")

-- Base directory for file listing: "git" (nearest Git root, fallback to cwd) or "cwd"
config.RegisterGlobalOption("fzfswitch", "root", "git")

-- =======
-- HELPERS
-- =======

--- Normalize a filepath for reliable comparison
---@param path string
---@return string
local function normKey(path)
    local clean = filepath.Clean(path)
    if isWindows then clean = clean:lower() end
    return clean
end

--- Focus an already-open tab and pane matching targetPath
---@param targetPath string
---@return boolean
local function focusExistingBuffer(targetPath)
    local abspath, err = filepath.Abs(targetPath)
    if err ~= nil then return false end

    local tabs = micro.Tabs()
    if tabs == nil then return false end

    local targetKey = normKey(abspath)
    for i = 1, #tabs.List do
        local tab = tabs.List[i]
        for j = 1, #tab.Panes do
            local pane = tab.Panes[j] --[[@as BufPane]]
            if pane.Buf ~= nil and pane.Buf.Path ~= "" and normKey(pane.Buf.AbsPath) == targetKey then
                tabs:SetActive(i - 1)
                tab:SetActive(j - 1)
                return true
            end
        end
    end
    return false
end

--- Returns true if relative path escapes the current working directory
---@param relPath string
---@return boolean
local function isOutsideDir(relPath)
    return relPath == ".." or relPath:sub(1, 3) == "../" or relPath:sub(1, 3) == "..\\"
end

--- Run the configured file-list command and return paths sorted by filesystem recency
---@return string[], any
local function fetchFileSystemFiles()
    local customCmd = config.GetGlobalOption("fzfswitch.cmd")

    local out, err
    if customCmd ~= nil and customCmd ~= "" then
        if isWindows then
            out, err = shell.ExecCommand("cmd", "/c", customCmd)
        else
            out, err = shell.ExecCommand("sh", "-c", customCmd)
        end
    else
        local sortMode = config.GetGlobalOption("fzfswitch.sort")
        if sortMode ~= "accessed" then
            sortMode = "modified"
        end
        out, err = shell.ExecCommand("rg", "--files", "--sortr", sortMode)
    end

    local files = {}
    if out ~= nil and out ~= "" then
        for line in out:gmatch("[^\r\n]+") do
            if line ~= "" then
                table.insert(files, line)
            end
        end
    end

    return files, err
end

--- Build a portable command that streams a temp file into fzf
---@param tmpPath string
---@return string
local function buildReaderCommand(tmpPath)
    if isWindows then
        return 'type "' .. tmpPath .. '"'
    end
    local escaped = tmpPath:gsub("'", "'\\''")
    return "cat '" .. escaped .. "'"
end

--- Returns true when path exists on disk and is a regular file (not a directory)
---@param path string
---@return boolean
local function fileExists(path)
    local info, err = os.Stat(path)
    return err == nil and info ~= nil and not info:IsDir()
end

--- Split fzf stdout into a list of non-empty selected file paths
---@param output string
---@return string[]
local function parseSelectedPaths(output)
    local paths = {}
    for line in output:gmatch("[^\r\n]+") do
        if line ~= "" then
            table.insert(paths, line)
        end
    end
    return paths
end

--- Return the Git repository top-level directory, containing startDir, or nil
---@param startDir string
---@return string|nil
local function findGitRoot(startDir)
    if startDir == nil or startDir == "" then return nil end
    local out, err = shell.ExecCommand("git", "-C", startDir, "rev-parse", "--show-toplevel")
    if err ~= nil or out == nil then return nil end
    local root = out:gsub("[\r\n]+$", "")
    if root == "" then return nil end
    return filepath.Clean(root)
end

--- Determien the base directory to search based on fzfswitch.root
---@param currentPath string
---@param origCwd string
---@return string
local function resolveSearchDir(currentPath, origCwd)
    if config.GetGlobalOption("fzfswitch.root") ~= "git" then return origCwd end

    -- Prefer the active buffer's directory (handles opening a file from outside its repo)
    if currentPath ~= "" then
        local gitRoot = findGitRoot(filepath.Dir(currentPath))
        if gitRoot ~= nil then return gitRoot end
    end

    -- Otherwise, fallback to the Git root of Micro's cwd, then cwd itself
    return findGitRoot(origCwd) or origCwd
end

-- Convert a path picked relative to searchDir into a clean path openable from original cwd
---@param path string
---@param searchDir string
---@param origCwd string
---@return string
local function resolvePathForOpen(path, searchDir, origCwd)
    local abs = filepath.IsAbs(path) and path or filepath.Join(searchDir, path)
    if origCwd ~= "" then
        local rel, err = filepath.Rel(origCwd, abs)
        if err == nil and rel ~= "." and not isOutsideDir(rel) then
            return rel
        end
    end
    return abs
end

-- ===========
-- MOST RECENT
-- ===========

--- Path to the persisted MRU history file
---@return string
local function mruFilePath()
    return filepath.Join(config.ConfigDir, "fzfswitch_mru.txt")
end

--- Read persisted MRU paths from disk (newest first)
---@return string[]
local function readMRU()
    local list = {}
    local f = io.open(mruFilePath(), "r")
    if f == nil then return list end

    for line in f:lines() do
        local trimmed = line:gsub("[\r\n]+$", "")
        if trimmed ~= "" then
            table.insert(list, trimmed)
        end
    end
    f:close()
    return list
end

--- Atomically write the MRU list to disk
---@param list string[]
local function writeMRU(list)
    local target = mruFilePath()
    local tmp = target .. ".tmp" .. tostring(os.Getpid())
    local payload = table.concat(list, "\n") .. (#list > 0 and "\n" or "")

    local f = io.open(tmp, "w")
    if f ~= nil then
        f:write(payload)
        f:close()
        local err = os.Rename(tmp, target)
        if err == nil then return end
        os.Remove(tmp)
    end

    -- Fallback to direct write if atomic rename fails
    local direct = io.open(target, "w")
    if direct ~= nil then
        direct:write(payload)
        direct:close()
    end
end

--- Promote a file path to the top of the persisted MRU history
---@param path string
local function recordMRU(path)
    if not config.GetGlobalOption("fzfswitch.mru") then return end
    if path == nil or path == "" then return end

    local absPath, err = filepath.Abs(path)
    if err ~= nil or not fileExists(absPath) then return end

    local limit = tonumber(config.GetGlobalOption("fzfswitch.mru_limit")) or 200
    if limit < 1 then return end

    -- Reread before writing so concurrent Micro instances don't clobber each other
    local existing = readMRU()
    local seen = { [normKey(absPath)] = true }
    local updated = { absPath }

    for _, entry in ipairs(existing) do
        if #updated >= limit then break end
        local key = normKey(entry)
        if not seen[key] and fileExists(entry) then
            seen[key] = true
            table.insert(updated, entry)
        end
    end

    writeMRU(updated)
end

--- Merge MRU entries ahead of filesystem recency list, deduplicated
--- @param currentAbsPath string|nil
---@return string[], any
local function buildMergedFileList(currentAbsPath)
    local merged = {}           --- Merged file list
    local seen = {}             --- Seen keys for deduplication
    local deferredCurrent = nil -- move the currently open file to the end

    -- Get current working dir and MRU settings
    local cwd, cwdErr = os.Getwd()
    local useMRU = config.GetGlobalOption("fzfswitch.mru")
    local scope = config.GetGlobalOption("fzfswitch.mru_scope")

    -- Match the active buffer against both absolute and cwd-relative paths
    local currentKeys = {}
    if currentAbsPath ~= nil and currentAbsPath ~= "" then
        local abs, err = filepath.Abs(currentAbsPath)
        if err == nil then
            currentKeys[normKey(abs)] = true
            if cwdErr == nil and cwd ~= "" then
                local rel, relErr = filepath.Rel(cwd, abs)
                if relErr == nil and rel ~= "." and not isOutsideDir(rel) then
                    currentKeys[normKey(rel)] = true
                end
            end
        end
    end

    -- Prepend MRU entries first
    if useMRU then
        for _, absPath in ipairs(readMRU()) do
            if fileExists(absPath) then
                local displayPath = nil
                if cwdErr == nil and cwd ~= "" then
                    local rel, relErr = filepath.Rel(cwd, absPath)
                    if relErr == nil and rel ~= "." and not isOutsideDir(rel) then
                        displayPath = rel
                    elseif scope == "global" then
                        displayPath = absPath
                    end
                elseif scope == "global" then
                    displayPath = absPath
                end

                if displayPath ~= nil then
                    local key = normKey(displayPath)
                    if not seen[key] then
                        seen[key] = true
                        if currentKeys[key] then
                            deferredCurrent = deferredCurrent or displayPath
                        else
                            table.insert(merged, displayPath)
                        end
                    end
                end
            end
        end
    end

    -- Append filesystem recency list, skipping duplicates already in MRU
    local fsFiles, fsErr = fetchFileSystemFiles()
    for _, path in ipairs(fsFiles) do
        local key = normKey(path)
        if not seen[key] then
            seen[key] = true
            if currentKeys[key] then
                deferredCurrent = deferredCurrent or path
            else
                table.insert(merged, path)
            end
        end
    end

    -- Place the currently open buffer last so it stays reachable, but presents the most-likely target first
    if deferredCurrent ~= nil then
        table.insert(merged, deferredCurrent)
    end

    return merged, fsErr
end

-- ====
-- OPEN
-- ====

--- Open a single file using a specific layout mode
---@param bp BufPane
---@param path string
---@param mode string
local function openInMode(bp, path, mode)
    if mode == "tab" then
        bp:NewTabCmd({ path })
    elseif mode == "vsplit" then
        bp:VSplitCmd({ path })
    elseif mode == "hsplit" then
        bp:HSplitCmd({ path })
    else
        bp:OpenCmd({ path })
    end
end

--- Open one or more selected files
---@param bp BufPane
---@param paths string[]
local function openFiles(bp, paths)
    if #paths == 0 then return end

    local mode = config.GetGlobalOption("fzfswitch.open") or "current"

    -- Single Selection: Buffer-reuse behaviour
    if #paths == 1 then
        local path = paths[1]
        if config.GetGlobalOption("fzfswitch.reuse") and focusExistingBuffer(path) then
            recordMRU(path)
            return
        end
        openInMode(bp, path, mode)
        return
    end

    -- Multi-Selection
    if mode == "current" then
        mode = config.GetGlobalOption("fzfswitch.multi_open") or "tab"
        if mode == "current" then mode = "tab" end
    end
    for _, path in ipairs(paths) do
        local targetPane = micro.CurPane() or bp
        openInMode(targetPane, path, mode)
    end
end


-- ========
-- COMMANDS
-- ========

local function buildFzfCmd()
    local fzf = "fzf"
    if config.GetGlobalOption("fzfswitch.multi") then
        fzf = fzf .. " --multi"
    end
    return fzf
end

--- Build the file list and run fzf in the active working directory
---@param currentPath string
---@return string|nil, any, string|nil
local function runFzf(currentPath)
    -- Build file lists
    local files, fsErr = buildMergedFileList(currentPath)
    if #files == 0 then
        if fsErr ~= nil then
            return nil, fsErr, nil
        end
        return nil, nil, "fzfswitch: no files found"
    end

    -- Write merged list to a short-lived temporary file for fzf to stream
    local tmpFile = filepath.Join(os.TempDir(), "micro-fzfswitch-" .. tostring(os.Getpid()) .. ".txt")
    local f, openErr = io.open(tmpFile, "w")
    if f == nil then
        return nil, "fzfswitch: failed to create temp list: " .. tostring(openErr)
    end
    f:write(table.concat(files, "\n") .. "\n")
    f:close()

    -- Build the command to read
    local readerCmd = buildReaderCommand(tmpFile)

    -- Check existing fzf environment variables
    local prevCmd = os.Getenv("FZF_DEFAULT_COMMAND")
    local prevOpt = os.Getenv("FZF_DEFAULT_OPTS")

    -- Construct the fzf command
    local fzf = buildFzfCmd()

    -- Construct the fzf options
    local pluginOpts = config.GetGlobalOption("fzfswitch.opts") or ""
    local shouldInheritOpts = config.GetGlobalOption("fzfswitch.inherit_opts")
    local combinedOpts = pluginOpts
    if shouldInheritOpts and prevOpt ~= "" then
        combinedOpts = (pluginOpts ~= "") and (prevOpt .. " " .. pluginOpts) or prevOpt
    end

    -- Set the fzf cmd and options for this process
    os.Setenv("FZF_DEFAULT_COMMAND", readerCmd)
    os.Setenv("FZF_DEFAULT_OPTS", combinedOpts)

    -- Run fzf
    local ok, output, err = pcall(shell.RunInteractiveShell, fzf, false, true)

    -- Always restore environment variables so that later subshells stay clean
    os.Setenv("FZF_DEFAULT_COMMAND", prevCmd)
    os.Setenv("FZF_DEFAULT_OPTS", prevOpt)
    os.Remove(tmpFile)

    if not ok then return nil, output end

    return output, err, nil
end

--- Switch files using fzf
---@param bp BufPane
local function fzfSwitch(bp)
    -- Determine current file path
    local currentPath = ""
    if bp ~= nil and bp.Buf ~= nil and bp.Buf.Path ~= "" then
        currentPath = bp.Buf.AbsPath ~= "" and bp.Buf.AbsPath or bp.Buf.Path
    end

    -- Save original cwd
    local origCwd, cwdErr = os.Getwd()
    if cwdErr ~= nil then origCwd = "" end

    -- Determine search directory
    local searchDir = origCwd
    local changedDir = false
    if origCwd ~= "" then
        local targetDir = resolveSearchDir(currentPath, origCwd)
        if targetDir ~= "" and normKey(targetDir) ~= normKey(origCwd) then
            if os.Chdir(targetDir) == nil then
                searchDir = targetDir
                changedDir = true
            end
        end
    end

    -- Run fzf
    local ok, output, err, infoMsg = pcall(runFzf, currentPath)

    -- Always restore micro's working directory even if a Lua error occurs
    if changedDir then os.Chdir(origCwd) end

    -- Check for errors during fzf execution and handle them
    if not ok then
        micro.InfoBar():Error("fzfswitch: " .. tostring(output))
        return
    end

    -- Show info message if any
    if infoMsg ~= nil then
        micro.InfoBar():Message(infoMsg)
    end

    -- Exit 130 (Esc / Ctrl-C) and Exit 1 (No Match) are Normal Cancellations
    if err ~= nil then
        local msg = tostring(err)
        if not msg:find("130") and not msg:find("exit status 1$") then
            micro.InfoBar():Error("fzfswitch: " .. msg)
        end
        return
    end

    -- Switch to the selected file(s)
    if output == nil or output == "" then return end
    local selected = parseSelectedPaths(output)
    if #selected > 0 then
        local resolved = {}
        for _, path in ipairs(selected) do
            table.insert(resolved, resolvePathForOpen(path, searchDir, origCwd))
        end
        openFiles(bp, resolved)
    end
end

-- =====
-- HOOKS
-- =====

--- Record files when opened into a buffer
---@param buf Buffer
function onBufferOpen(buf)
    if buf ~= nil and buf.Path ~= "" then
        local path = buf.AbsPath ~= "" and buf.AbsPath or buf.Path
        recordMRU(path)
    end
end

--- Record files on save (catches newly created files once they exist on disk)
---@param bp BufPane
---@return boolean
function onSave(bp)
    if bp ~= nil and bp.Buf ~= nil and bp.Buf.Path ~= "" then
        local path = bp.Buf.AbsPath ~= "" and bp.Buf.AbsPath or bp.Buf.Path
        recordMRU(path)
    end
    return true
end

-- ====
-- INIT
-- ====

--- Plugin Initialization. Called after buffers are ready
function init()
    config.MakeCommand("fzfswitch", fzfSwitch, config.NoComplete)
    config.TryBindKey("Ctrl-p", "command:fzfswitch", false)
    config.AddRuntimeFile("fzfswitch", config.RTHelp, "help/fzfswitch.md")
end
