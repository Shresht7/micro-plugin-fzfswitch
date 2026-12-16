# fzfswitch

Fuzzy file switcher for `micro` powered by `fzf`.

Combines in-editor Most Recently Used (MRU) history with file-system recency sorting.

## Requirements

- `fzf` (required) fuzzy-finder
- `rg` (overridable with `fzfswitch.cmd`) file lister
- `bat` (required, as of now) for previewing files
- `git` (optional) for repo root detection with `fzfswitch.root = "git"`

## Command

To manually launch the switcher, open the command palette (default <kbd>Ctrl</kbd>+<kbd>E</kbd>) and run `fzfswitch`

## Keybinding

**Default**: <kbd>Ctrl</kbd>+<kbd>p</kbd>

Override the keybinding in your micro config if needed. (`~/.config/micro/bindings.json`)

```json
{
    "Alt-f": "command:fzfswitch"
}
```

## Behaviour

Fuzzy switcher will show recently used files first, then fall back to file-system recency.

Can open multiple files at once.
Use <kbd>Tab</kbd> to select more files.
Press <kbd>Enter</kbd> to open them.
Use <kbd>Esc</kbd> to cancel.

When inside a Git repository, files are listed relative to repository root by default.

## Options

Options can be configured using the `set <option> <value>` command or by editing your micro config. (`~/.config/micro/settings.json`)

### `fzfswitch.opts`

Options passed to `fzf` via `FZF_DEFAULT_OPTS` environment variable. This can be used to configure the `fzf` command.

Example: `--height 40% --reverse`

### `fzfswitch.inherit_opts`

Whether to inherit `FZF_DEFAULT_OPTS`. Default is `false`.

If `true`, `fzf` will use the options from `FZF_DEFAULT_OPTS` as well as `fzfswitch.opts` together.

### `fzfswitch.cmd`

Custom file-listing command.

Example: `find . -type f`

This will list all files under the current directory.

By default, it uses ripgrep (`rg`) to list and sort files (based on [`fzfswitch.sort`][fzfswitch.sort]).

Default: `rg --files --sortr <fzfswitch.sort>`
    
### `fzfswitch.sort`

Sorting method for ripgrep. Default is `modified`.

Options: `modified`, `accessed`

### `fzfswitch.root`

The root determination mode for the project. Can be `git` or `cwd`.

`git` uses the nearest git repository root, `cwd` uses current directory.

Default: `git`

Options: `git`, `cwd`

### `fzfswitch.open`

Single File Open Mode. How should a single file selection be opened?

Options: `current`, `tab`, `vsplit`, `hsplit`

### `fzfswitch.reuse`

Whether to jump to an existing tab/pane on single-file selections.

Default: `true`

### `fzfswitch.multi`

Whether to allow multiple file selection.

Default: `true`

### `fzfswitch.multi_open`

Fallback mode for multi-file selections when `fzfswitch.open` is `"current"`: `"tab"`, `"vsplit"`, or `"hsplit"`.

Options: `tab`, `vsplit`, `hsplit`

Default: `tab`

### `fzfswitch.mru`

Enable in-editor MRU tracking and list merging.

Default: `true`

### `fzfswitch.mru_limit`

Maximum number of paths persisted in `fzfswitch_mru.txt` cache.

Default: `200`

### `fzfswitch.mru_scope`

`"cwd"` (entries within the search root) or `"global"` (all recorded files).

Default: `"cwd"`

Example `~/.config/micro/settings.json`:

```json
{
    "fzfswitch.sort": "modified",
    "fzfswitch.root": "git",
    "fzfswitch.multi_open": "tab",
    "fzfswitch.mru_scope": "cwd",
    "fzfswitch.opts": "--layout reverse --tiebreak index --height 80% --border --preview 'bat {} --style plain --color always'"
}
```
