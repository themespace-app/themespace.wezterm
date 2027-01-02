<a href="https://themespace.app"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/readme/wezterm-dark.svg"><img src="docs/readme/wezterm-light.svg" width="100%" alt="ThemeSpace for WezTerm: pick themes inside WezTerm"></picture></a>

<p>
  <a href="LICENSE"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/readme/license-dark.svg"><img src="docs/readme/license-light.svg" height="22" alt="license: MIT"></picture></a>
  <a href="https://themespace.app/explore"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/readme/themes-dark.svg"><img src="docs/readme/themes-light.svg" height="22" alt="themes: 661"></picture></a>
</p>

Open WezTerm's command palette with `Ctrl` `Shift` `P`, choose **ThemeSpace: Themes**,
and type a theme's name or open a tab. It's on at once, in every window.

- **661 themes come with it.** WezTerm's own schemes and the ones you added are in the same list.
- **Tabs** for your favorites, your own, ThemeSpace's, what people share, and collections. In each, type
  to find a theme. Esc goes a step back.
- **Favorites.** Put a theme on, and the list of tabs has a row that makes it one.
- **More online.** Community has what people publish on [themespace.app](https://themespace.app/explore).
  Import takes a theme's code or link. What you put on or import stays, also without internet.
- **Different themes for light and dark**, from the palette too. WezTerm follows your computer.
- **"My own settings"**, last in All, goes back to what you had. Your `wezterm.lua` never changes.

It works offline. Only Community and importing contact ThemeSpace. They send what you typed, and need curl.

## Install it

In `wezterm.lua`, just before `return config`:

```lua
wezterm.plugin.require("https://github.com/themespace-app/themespace.wezterm").apply_to_config(config)
```

It's for Linux and macOS.

## With the ThemeSpace hub

If the [hub](https://github.com/themespace-app/hub) has WezTerm, a theme picked here is for every app
in WezTerm's group, and the list says which. The hub adds this itself, so you don't need to install it too.

## Working on it

`tests/run.sh` tries it in the real WezTerm, in a home of its own. The themes are written by
[core](https://github.com/themespace-app/core): `scripts/themes.sh` writes them again, from the
commit in `core.txt`. The hub ships `plugin/themespace-list.lua` as it is here.

[MIT](LICENSE)
