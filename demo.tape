Output demo.gif

Require micro
Require fzf
Require rg
Require bat

Set FontSize 16
Set Width 1200
Set Height 700
Set Padding 20
Set BorderRadius 10
Set WindowBar ColorfulRight
Set Theme "Catppuccin Mocha"
Set TypingSpeed 70ms
Set Margin 10
Set BorderRadius 10

# Open fzfswitch.lua
Type "micro fzfswitch.lua"
Sleep 1s
Enter
Sleep 1.2s

# Fuzzy search + bat preview
Ctrl+P
Sleep 2s
Type "help"
Sleep 1s
Enter
Sleep 1.2s

# Instant last-file toggle (MRU + active buffer demoted)
Ctrl+P
Sleep 2s
Enter
Sleep 1s

# Multi-select with Tab into new tabs
Ctrl+P
Sleep 2s
Tab
Sleep 450ms
Tab
Sleep 1s
Down
Tab
Sleep 1s
Enter
Sleep 1.8s

# Exit cleanly
Hide
Ctrl+R
Sleep 200ms
Type@5ms "quitall"
Enter
Sleep 300ms
