# micro plugin template

A template for a plugin for the [micro][micro-github] editor.

## Usage

1. Use this template to quickly initialize a repository.

2. Clone the repo and symlink it into the micro's plugins folder (`~/.config/micro/plug/`)

    > `TIP`: You can clone it directly into the plugins folder.

3. Find and Replace the placeholders:
    - `__PLACEHOLDER_PLUGIN_NAME__`
    - `__PLACEHOLDER_GITHUB_OWNER__`

4. Start working on your plugin. Your plugin will be loaded by Micro automatically.

## Development

> [!TIP]
> When developing with VS Code, you can use the [Lua extension][Lua-Extension] and the [`micro-plugin-dev`][micro-plugin-dev] library so that you're are not developing in the dark. It helps with intellisense, auto-complete and docs.
>
> Clone the [`micro-plugin-dev`][micro-plugin-dev] repo somewhere.
> ```sh
> git clone https://github.com/Shresht7/micro-plugin-dev.git ~/.config/micro/micro-plugin-dev
> ```
> Install and enable the [Lua Extension][Lua-Extension] in VS Code.
>
> Then point your `Lua.workspace.library` setting in [`.vscode/settings.json`](.vscode/settings.json) to it. 
>
> ```json
> {
>   "Lua.workspace.library": [
>       "~/.config/micro/micro-plugin-dev"
>   ]
> }
> ```

---

## Reference

- [Micro Plugin Docs][micro-plugin-docs]
- [Micro Built-ins](https://github.com/micro-editor/micro/tree/master/runtime)
- [Updated Plugins for Micro v2](https://github.com/micro-editor/updated-plugins)
- [micro-plugin-dev][micro-plugin-dev]

[micro-github]: https://github.com/micro-editor/micro
[micro-plugin-docs]: https://github.com/micro-editor/micro/blob/master/runtime/help/plugins.md
[micro-plugin-dev]: https://github.com/Shresht7/micro-plugin-dev
[Lua-Extension]: https://marketplace.visualstudio.com/items?itemName=sumneko.lua
