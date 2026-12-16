VERSION = "0.1.0"

-- Library
local micro = import("micro")
local config = import("micro/config")

-- ========
-- COMMANDS
-- ========


--- Switch files using fzf
---@param bp BufPane
local function fzfSwitch(bp)
    micro.InfoBar():Message("Hello from fzfswitch")
end

-- ====
-- INIT
-- ====

--- Plugin Initialization. Called after buffers are ready
function init()
    config.MakeCommand("fzfswitch", fzfSwitch, config.NoComplete)
    config.TryBindKey("Ctrl-p", "command:fzfswitch", false)
end
