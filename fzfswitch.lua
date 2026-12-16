VERSION = "0.1.0"

-- Library
local micro = import("micro")
local config = import("micro/config")
local shell = import("micro/shell")

-- ========
-- COMMANDS
-- ========


--- Switch files using fzf
---@param bp BufPane
local function fzfSwitch(bp)
    -- Run fzf
    local output, err = shell.RunInteractiveShell("fzf", false, true)
    if err ~= nil then
        local msg = tostring(err)
        -- Exit 130 (Esc / Ctrl-C) and Exit 1 (No Match) are Normal Cancellations
        if not msg:find("130") and not msg:find("exit status 1$") then
            micro.InfoBar():Error("fzfswitch: " .. msg)
        end
        return
    end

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
