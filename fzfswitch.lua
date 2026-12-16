VERSION = "0.1.0"

-- Library
local micro = import("micro")
local config = import("micro/config")
local shell = import("micro/shell")
local os = import("os")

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

-- =======
-- HELPERS
-- =======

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

-- ========
-- COMMANDS
-- ========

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
        micro.InfoBar():Error("fzfswitch " .. tostring(output))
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
        bp:OpenCmd({selected})
    end    
end

-- ====
-- INIT
-- ====

--- Plugin Initialization. Called after buffers are ready
function init()
    config.MakeCommand("fzfswitch", fzfSwitch, config.NoComplete)
    config.TryBindKey("Ctrl-p", "command:fzfswitch", false)
end
