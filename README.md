# Vampy

<img src="vampy/assets/vampy.png" width="128" alt="">

A small, fast terminal for Windows, written in [Blood](https://blood-lang.org) on top of
[libghostty](https://github.com/ghostty-org/ghostty), the emulation core of Ghostty.

Tabs, splits, find, a command palette, live config, clickable links, prompt jumping, and a window
drawn with Direct3D 12 and DirectWrite.

![Split panes and the command palette](docs/palette.png)

## Download

Get the installer (`Vampy-Setup-*.exe`) or the portable zip from
[Releases](https://github.com/gcole14/Vampy/releases). The setup wizard installs Vampy for your
user (or all users), registers it with Windows Search and the Start Menu, and can optionally add
`vampy` to `PATH` and an "Open in Vampy" File Explorer menu item. Needs 64-bit Windows 11 and a
processor with AVX2 (most since 2013). The program is not signed, so Windows may ask before the
first run: choose "More info", then "Run anyway".

## Build

Needs Blood 0.0.30 on 64-bit Windows 11. Building the setup wizard also needs
[Inno Setup 6](https://jrsoftware.org/isinfo.php).

    .\build             builds dist\vampy.exe
    .\build test        runs every check and test first
    .\build benchmark   also measures dist\vampy.exe, saved as dist\benchmark-<version>.csv
    .\build installer   also builds dist\Vampy-Setup-<version>.exe

`dist\` is self-contained: keep `ghostty-vt.dll` and `fonts\` beside `vampy.exe` if you run the
portable build directly.

    vampy [--dir PATH] [--config FILE] [-e COMMAND ...]

## Keys

| Keys | |
|---|---|
| Ctrl+Shift+P | command palette: everything below, by name |
| Ctrl+Shift+T / N / W | new tab / new window / close pane |
| Ctrl+Tab, Alt+1 to 9 | switch tab |
| Ctrl+Shift+O / E | split right / down |
| Ctrl+Alt+arrows | move between panes |
| Alt+Shift+arrows | move the divider |
| Ctrl+Shift+Enter | zoom a pane |
| Ctrl+Shift+F | find |
| Ctrl+Shift+Up / Down | jump between prompts |
| Tab | take PowerShell 7's grey suggestion, or complete if there is none |
| Ctrl+C | copy if text is selected, otherwise interrupt |
| Ctrl+V, Ctrl+Shift+V | paste |
| Ctrl+Plus / Minus / 0 | text size |
| Ctrl+click | open a link, or a `file:line:column` from a compiler in VS Code |
| Alt+Enter | full screen |
| Ctrl+Comma | open the config file |

| Mouse | |
|---|---|
| Double-click a tab | rename it. Save an empty name to follow the program's title again |
| Middle-click a tab | close it |
| Drag a tab | reorder |
| Wheel over the tabs | switch tab |
| Double-click a divider | make the panes equal |
| Drop files or folders | paste their paths, quoted for the shell |

A source link opens only if the file exists on a local drive. Without VS Code it opens in Notepad. Paths
that cannot be quoted safely, such as one holding `%` in cmd, are not pasted.

## Config

`%APPDATA%\vampy\vampy.conf`, in Ghostty's `key = value` style. Ctrl+Comma creates it with every
setting listed. Saved changes apply at once, and mistakes are reported in the window, never fatal.

New shells start in `--dir`, then `working-directory`, then the directory Vampy was started in. New tabs
and splits follow the current pane.

| Setting | Default | |
|---|---|---|
| `hide-single-tab` | `false` | no title bar while there is one tab, unless an update is ready |
| `remember-window-size`, `remember-window-position` | `true` | setting `window-width` or `window-height` wins over the remembered size |
| `powershell-tab-suggestions` | `true` | `false` leaves PowerShell's Tab key alone and keeps prompt jumping |
| `font-ligatures` | `false` | joins operators such as `=>` and `!=` in fonts that can |
| `audible-bell`, `visual-bell` | `true` | |
| `auto-update`, `update-interval` | `true`, `24h` | |

Bind a key with `keybind = ctrl+shift+d=split_right`, or free it with `=none`. Commands:

`new_tab` `new_window` `close` `close_tab` `rename_tab` `next_tab` `previous_tab` `last_tab` `goto_tab_1` to
`goto_tab_9` `move_tab_left` `move_tab_right` `split_right` `split_down` `focus_left` `focus_right`
`focus_up` `focus_down` `resize_left` `resize_right` `resize_up` `resize_down` `equalize_splits`
`toggle_split_zoom` `copy` `paste` `select_all` `find` `scroll_page_up` `scroll_page_down`
`scroll_line_up` `scroll_line_down` `scroll_to_top` `scroll_to_bottom` `previous_prompt`
`next_prompt` `clear_screen` `increase_font_size` `decrease_font_size` `reset_font_size`
`command_palette` `open_config` `reload_config` `toggle_fullscreen` `quit`

## Layout

- `ghostty/` safe Blood bindings to libghostty-vt 1.1.0. Knows nothing about windows.
- `vampy/` the app. `io.blood` and `child.blood` run shells, `pane.blood` is one session, `app.blood`
  holds all state, `events.blood` takes input, `draw.blood` paints. `tabs.blood` is the title bar, and
  `window*.blood` with `window.c` handles window bounds, drops, output during a drag and screen readers.

One thread owns the window and all state. A second sleeps on a completion port and forwards finished
reads and writes to it, so there are no locks.

## Known limits

- Screen readers can read the visible text of the focused pane, but new output is not announced and there
  is no reading by word or line.
- No inline images: the console host built into Windows removes Kitty and Sixel images before they reach
  Vampy.
- Emoji are drawn in one colour because Blood's text renderer does not do colour glyphs on Windows.
- The console host built into Windows counts some joined emoji and combining marks as wider than
  Vampy draws them, so the cursor can sit a few cells off when editing a line that contains them.
- Windows PowerShell 5.1 ships an old line editor (PSReadLine 2.0.0) that can put typed text on the
  wrong row after several resizes. The same bytes come out with no terminal attached.

## Credits

libghostty-vt is MIT licensed, copyright Mitchell Hashimoto and Ghostty contributors. The joining
rules for box-drawing characters follow Ghostty's.

The built-in font is [OpenMono](https://openmono.com) Nerd 1.002 by Anomaly, based on Iosevka, under
the SIL Open Font License 1.1. Its icons come from Nerd Fonts. All licences are in
`vampy/assets/fonts/` and travel with the build.

## Licence

MIT: see [LICENSE](LICENSE). The licences of everything Vampy is built from are in
[licenses](licenses/README.md).
