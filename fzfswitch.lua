VERSION = "0.1.0"

-- Library
local micro = import("micro")
local config = import("micro/config")

-- ========
-- COMMANDS
-- ========

--- Command to say hello
--- @param bp BufPane The current buffer pane
local function helloCommand(bp)
    micro.InfoBar():Message("Hello from Plugin")
end

-- ====
-- INIT
-- ====

--- Plugin Initialization. Called after buffers are ready
function init()
    config.MakeCommand("hello", helloCommand, config.NoComplete)
    config.TryBindKey("Ctrl-r", "lua:hello.helloCommand", true)
end
