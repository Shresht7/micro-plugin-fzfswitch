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
            local pane = tab.Panes[j]
            if pane.Buf ~= nil and pane.Buf.Path ~= "" and normKey(pane.Buf.AbsPath) == targetKey then
                tabs:SetActive(i - 1)
                tab:SetActive(j - 1)
                return true
            end
        end
    end
    return false
end

--- The command to execute to get the list of files
local function buildFileCommand()
    local customCmd = config.GetGlobalOption("fzfswitch.cmd")
    if customCmd ~= nil and customCmd ~= "" then
        return customCmd
    end

    local sortMode = config.GetGlobalOption("fzfswitch.sort")
    if sortMode ~= "accessed" then
        sortMode = "modified"
    end

    -- rg respects .gitignore, works cross-platform, and reverse-sorts newest first
    return "rg --files --sortr " .. sortMode
end

--- Returns true when path exists on disk and is a regular file (not a directory)
---@param path string
---@return boolean
local function fileExists(path)
    local info, err = os.Stat(path)
    return err == nil and info ~= nil and not info:IsDir()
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
    local targetKey = normKey(absPath)
    local updated = { absPath }

    for _, entry in ipairs(existing) do
        if #updated >= limit then break end
        if normKey(entry) ~= targetKey then
            table.insert(updated, entry)
        end
    end

    writeMRU(updated)
end

-- ========
-- COMMANDS
-- ========

--- Open a file, optionally reusing an existing tab/pane
---@param bp BufPane
---@param path string
local function openFile(bp, path)
    if config.GetGlobalOption("fzfswitch.reuse") and focusExistingBuffer(path) then
        recordMRU(path)
        return
    end

    local mode = config.GetGlobalOption("fzfswitch.open")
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

--- Switch files using fzf
---@param bp BufPane
local function fzfSwitch(bp)
    -- Determine the command to run to get the list of files
    local fileCmd = buildFileCommand()

    -- Check existing fzf environment variables
    local prevCmd = os.Getenv("FZF_DEFAULT_COMMAND")
    local prevOpt = os.Getenv("FZF_DEFAULT_OPTS")

    -- Set the fzf cmd for this process
    os.Setenv("FZF_DEFAULT_COMMAND", fileCmd)

    -- Set the fzf options for this process
    local pluginOpts = config.GetGlobalOption("fzfswitch.opts") or ""
    local shouldInheritOpts = config.GetGlobalOption("fzfswitch.inherit_opts")
    local combinedOpts = pluginOpts
    if shouldInheritOpts and prevOpt ~= "" then
        combinedOpts = (pluginOpts ~= "") and (prevOpt .. " " .. pluginOpts) or prevOpt
    end
    os.Setenv("FZF_DEFAULT_OPTS", combinedOpts)

    -- Run fzf
    local ok, output, err = pcall(shell.RunInteractiveShell, "fzf", false, true)

    -- Always restore environment variables so that later subshells stay clean
    os.Setenv("FZF_DEFAULT_COMMAND", prevCmd)
    os.Setenv("FZF_DEFAULT_OPTS", prevOpt)

    -- Check for errors during fzf execution and handle them
    if not ok then
        micro.InfoBar():Error("fzfswitch: " .. tostring(output))
        return
    end
    if err ~= nil then
        local msg = tostring(err)
        -- Exit 130 (Esc / Ctrl-C) and Exit 1 (No Match) are Normal Cancellations
        if not msg:find("130") and not msg:find("exit status 1$") then
            micro.InfoBar():Error("fzfswitch: " .. msg)
        end
        return
    end

    -- Switch to the selected file
    local selected = output:gsub("[\r\n]+$", "")
    if selected ~= "" then
        openFile(bp, selected)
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
end
