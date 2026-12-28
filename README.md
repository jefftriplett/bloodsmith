# Bloodsmith

Arrange your Mac's windows from the keyboard. Snap them to halves, thirds and
quarters, pick any area on a grid, or put every app in its place with one shortcut.

![Windows snapped to halves, quarters and thirds, each showing its shortcut](https://github.com/user-attachments/assets/6addfe12-c6f9-447c-b984-7bf1fee5f8a6)

| [Pick any area on a grid](#grid-picker) | [Jump to a window by letter](#window-hints) | [See every shortcut](#cheat-sheet) |
| :---: | :---: | :---: |
| ![A 6x4 grid over a window, with the first cell chosen](https://github.com/user-attachments/assets/fcb171af-8315-46ef-a574-68bbbddfd2d9) | ![Four windows, each with a letter and its title](https://github.com/user-attachments/assets/ff7aebcd-49bb-4a0c-9a4d-d8ad0bdfcf73) | ![The cheat sheet, listing shortcuts under Resize, Move, Apps, Commands and Bloodsmith](https://github.com/user-attachments/assets/ac586ddf-1722-4d9e-ae9d-8f9b16452d17) |

- **[Snap](#snap-windows)** windows to halves, quarters, thirds or your own regions
- **[Grid picker](#grid-picker)** for any other size, with its own grid for each display
- **[Layouts](#layouts)** that put the windows of several apps in place at once
- **[Several displays](#snap-windows)**: send a window to the next one, and undo any move
- **[Focus](#focus-by-direction)** the window to the left, right, above or below, or [by letter](#window-hints)
- **[Apps and commands](#apps)**: show, hide or start an app, or run a shell command
- **[Settings window](#settings)** and a [config file](#config) that reloads when you save it
- **[Themes](#themes)**: three built in, or your own colors

It lives in the menu bar and needs macOS 15 or later on Apple Silicon. There is no
download yet, so [build it from source](#build-and-install).

## Snap windows

These are the default shortcuts. `hyper` is `ctrl+alt+cmd`, and you can change all of them.

| Shortcut | Window goes to |
| -------- | -------------- |
| `hyper` + arrow | Left, right, top or bottom half |
| `ctrl+alt+shift` + arrow | A quarter |
| `hyper+1`, `2`, `3` | Left, center or right third |
| `hyper+4`, `5` | Left or right two thirds |
| `hyper+m`, `hyper+c` | The whole display, or its center |
| `hyper+shift` + arrow | That edge, without resizing |
| `ctrl+alt+right`, `ctrl+alt+left` | The next or previous display |
| `hyper+z`, `hyper+shift+z` | Undo the last move, or go back to where it started |

Add your own places in `[regions]`, as fractions of a display. A window whose app
won't shrink that far keeps its size and stays on the display.

### Several regions on one shortcut

Give a shortcut a list, and each press moves the window to the next region:

```toml
[hotkeys]
"hyper+left" = ["left", "left-third", "left-two-thirds"]
```

After the last it goes back to the first. It also starts at the first when the
window has been moved some other way since. A list can only have regions, not commands.

## Grid picker

`hyper+g` shows the grid on every display. Press the keys of two cells, or drag
over them, and the window fills everything between. Press one key twice for a
single cell. Tab moves to the next display and Escape closes.

### Grid sizes

A grid is columns x rows, up to 10x4. Set one for every display, by resolution,
or for one display by name:

```toml
[grid]
default = "3x2"

[grid.resolutions]
"1920x1080" = "4x2"     # exactly this size
"2560x1440+" = "6x4"    # at least this wide and this tall
"3440+" = "8x4"         # at least this wide, any height
"1080x1920" = "2x3"     # a rotated display is its own size

[grid.displays]
"Studio Display" = "8x4"
```

Each display gets the first of these that fits:

1. Its name, in `[grid.displays]`. `"Studio Display"` also matches
   `Studio Display (2)`, unless that name has its own line.
2. Its exact resolution.
3. The widest resolution with a plus. If two are equally wide, the taller one.
4. `default`, or 3x2 without one.

Resolutions are the "looks like" size in System Settings > Displays, not the
panel's pixels. A 4K display that looks like 2560x1440 counts as 2560x1440.

The Displays tab in [Settings](#settings) shows each display's name, resolution and
grid, and why it got that grid.

## Layouts

A layout puts the windows of several apps in place at once:

```toml
[layouts.work]
"Safari" = { region = "left-two-thirds", display = "Studio Display" }
"Slack" = "right-third"
"Notes" = { region = { x = 0.7, y = 0.5, w = 0.3, h = 0.5 } }

[hotkeys]
"hyper+0" = "work"
"hyper+shift+0" = "copy-layout"
```

To make one from the windows you have open, use `copy-layout` or run `just layout`.
Paste the result into the config and change `NAME`. It has the front window of each app.

- Apps go by their name in Finder or their bundle ID. Ones that are not running stay closed.
- All of an app's windows on this Space go to the same place, except minimized ones and dialogs.
- Without `display`, or when that display is not connected, a window stays on the one it is on.
- `undo` and `restore` work on each window by itself.

## Window hints

`hyper+w` puts a letter on each window of the app you are in. Press the letter to
bring that window to the front. A is the current window and S the one behind it.
Minimized windows are included; windows on other Spaces are not. Escape closes.

## Focus by direction

`focus-left`, `focus-right`, `focus-up` and `focus-down` bring the nearest window
that way to the front, whatever app it belongs to and on any display. They have no
shortcuts until you choose some:

```toml
[hotkeys]
"ctrl+alt+h" = "focus-left"
"ctrl+alt+j" = "focus-down"
"ctrl+alt+k" = "focus-up"
"ctrl+alt+l" = "focus-right"
```

Of two windows that are equally near, the one in front wins. Minimized windows and
windows on other Spaces are left out.

## Apps

A shortcut can bring an app to the front, starting it if needed. When it is already
in front, the same shortcut hides it. Use its name in Finder or its bundle ID:

```toml
[apps]
"hyper+s" = "Slack"
"hyper+u" = "us.zoom.xos"
```

## Your own commands

A shortcut can run any shell command:

```toml
[commands]
"hyper+l" = { name = "Turn off displays", run = "pmset displaysleepnow" }
"hyper+i" = "ipconfig getifaddr en0"
```

`name` is what the cheat sheet and menu show. Bloodsmith shows the last line the
command prints, or its last error if it fails. Commands run with `/bin/sh` in your
home folder, as you, so only add ones you trust.

## Cheat sheet

`hyper+/` shows every shortcut in your config, and what `hyper` stands for. Any key or click closes it.

## Settings

Choose **Settings…** in the menu to start Bloodsmith when you log in, and to set
where its icon is, the theme, margins, gap and default grid. Changes apply right
away.

![The Settings tab, with Start at login, icon, theme, margin, gap and grid](https://github.com/user-attachments/assets/4d9f0250-96b4-4210-b303-be01dde45d62)

These are saved in the config file below, one line at a time, so your comments and
everything else in it stay as they are. You can use both: the window follows edits
made in the file. Shortcuts, regions, apps, commands, your own themes and
[rules for a size and up](#grid-sizes) are only in the file.

The **Displays** tab draws your displays as they are arranged, each with its grid.
Choose a grid for each one below the map, and who it is for:

- **Only this display**, saved by name
- **Every** display with that resolution
- The rule it would follow otherwise: a size "and up", or the default grid

![The Displays tab, with a map of three displays and the grid of each](https://github.com/user-attachments/assets/a469eddd-0394-4dd3-b75c-276851c900ba)

## Config

Choose **Edit Config…** in the menu. That creates
`~/.config/bloodsmith/config.toml` from [config.default.toml](config.default.toml),
which documents every setting. Saving it or pressing `hyper+r` reloads it, and a
short message on screen confirms that. If it has a mistake, the message and the
menu say what is wrong and the last good config stays in use.

| Section | Sets |
| ------- | ---- |
| `hyper` | What `hyper` means in shortcuts |
| `show-in` | Where the icon is: `menu-bar` (the default), `dock`, `both` or `none` |
| `theme` | Colors of everything Bloodsmith shows. See [Themes](#themes) |
| `[themes.NAME]` | [Your own theme](#your-own-theme) |
| `[layout]` | Margin at display edges, together or one by one, and gap between windows |
| `[regions]` | Named places, as fractions of a display |
| `[layouts.NAME]` | [Places for several apps](#layouts) at once |
| `[grid]` | Picker grid size: by default, by resolution, and by display name |
| `[hotkeys]` | Shortcut to region name, layout name or command, or to [several regions](#several-regions-on-one-shortcut) |
| `[apps]` | Shortcut to an app: brings it to the front, or hides it when it is already there |
| `[commands]` | Shortcut to a [command of your own](#your-own-commands) |

## Themes

Set `theme` near the top of the config, above the first `[section]`. It colors
the cheat sheet, grid picker, window hints, setup window and messages.

| Theme | Look |
| ----- | ---- |
| `blood` | Near-black with reds and a little amber. The default. |
| `blood-light` | The same reds on a pale background |
| `dracula` | [Dracula](https://draculatheme.com)'s purple, pink and cyan |

![The cheat sheet in the blood, blood-light and dracula themes](https://github.com/user-attachments/assets/0a0a7c6d-4b80-41f3-a486-13715d59bac9)

### Your own theme

Add a `[themes.NAME]` section and set `theme` to that name. Start from a built-in
theme with `base`, and list only the colors you want to change:

```toml
theme = "midnight"

[themes.midnight]
base = "dracula"          # blood when left out
background = "#0f1626"
line = "#24304d"
title = "#7aa2f7"
section = "#7dcfff"
key = "#ff9e64"
```

![The cheat sheet in the custom midnight theme](https://github.com/user-attachments/assets/7db8052c-0baa-4454-b4d3-776e936b132b)

| Color | Used for |
| ----- | -------- |
| `background` | Behind everything |
| `line` | Borders, key caps and the second button |
| `text` | Main text |
| `quiet` | Details and footers |
| `title` | Headings, grid and hint outlines, and the main button |
| `on-title` | Text on the main button |
| `section` | Section names in the cheat sheet |
| `key` | Keys, and the chosen part of the grid |
| `good`, `warn`, `bad` | Marks for OK, warnings and problems |

Colors are written as `"#rrggbb"`. Save the config to see the change. A mistake,
such as a misspelled color name, is shown on screen and the old theme stays.

## Coming from SizeUp

| SizeUp | Bloodsmith |
| ------ | ---------- |
| Split and quarter screen | `left`, `top-left` and the other regions |
| Full Screen, Center | `maximize`, `center` |
| Multi-monitor | `next-display`, `previous-display` |
| SnapBack | `restore`; `undo` goes back one move |
| Margins | `margin` and `gap` in `[layout]` |
| Thirds | `left-third` and the other thirds, or the grid picker |
| Anchors | `anchor-left` and the other anchors |
| Spaces | Not supported: macOS has no public way to move a window to another Space |
| AppleScript | Not supported |

## Accessibility access and problems

Bloodsmith needs Accessibility access and never asks for it by itself. Choose
**Fix Accessibility Access…** in the menu, which also clears an entry left by an
older build, then turn Bloodsmith on in System Settings. The menu bar
icon is a warning triangle while access is off, the config has a mistake, or a
shortcut could not be registered. **Check Setup…** in the menu lists every check,
including whether Hammerspoon or a second copy of Bloodsmith is running.
Opening Bloodsmith while it is running shows its window, on this list if there is
a problem and on [Settings](#settings) otherwise. That helps when a menu bar
manager hides the icon or `show-in` is `"none"`. With a Dock icon, clicking it
does the same, right-clicking it shows the menu, and a problem adds a `!` badge.

![The Setup tab with Accessibility access off and a button to fix it](https://github.com/user-attachments/assets/c719e76f-1894-4d05-aeae-7d90c07ca03b)

## Build and install

You need:

- macOS 15 or later on Apple Silicon, with Xcode
- [just](https://github.com/casey/just)
- Blood 0.0.25 in `~/.blood`. Blood is pre-alpha, so other versions may not build this.

To install Blood, download the installer, read it, then run it:

```shell
curl -fsSL https://blood-lang.org/install.sh -o install.sh
sh install.sh --version 0.0.25
```

If `just test` says the toml dependency is not cached, run
`~/.blood/bin/blood pkg fetch` in `core/`. The installed app runs without Blood.

Then build it, copy it to `~/Applications` and start it:

```shell
just certificate    # once on each Mac that builds it
just install
```

Bloodsmith can move windows once you turn on [Accessibility access](#accessibility-access-and-problems).

### Signing

`just certificate` adds a self-signed certificate to the login keychain, and builds
use it from then on. It asks for your login password, so `codesign` can use the key. If signing fails
with `errSecInternalComponent`, run it again.
Without one, builds are ad hoc signed and macOS drops Accessibility access after
a rebuild. Set `BLOODSMITH_IDENTITY` to use another certificate.

### Recipes

```shell
just install        # build, copy to ~/Applications, and start it there
just run            # build and start from build/, for development
just test           # check, lint and test the Blood core
just check-config ~/.config/bloodsmith/config.toml
just deploy HOST    # build, copy to another Mac over ssh, and start it there
just doctor         # report missing permissions and conflicts
just plan           # print where each hotkey would put a window; moves nothing
just selftest       # move a test window through every shortcut and check it
just selftest-focus # move the focus between test windows; takes the keyboard
just layout         # print where your windows are now, as a layout
just icon           # redraw the app icon
just bump           # move to the next version
```

`just doctor ~/Applications/Bloodsmith.app` checks an installed copy.

## Development

The config and the frame maths are written in [Blood](https://blood-lang.org). A small
Swift app handles hotkeys, windows and everything on screen.

| Path | Contents |
| ---- | -------- |
| `core/lib.blood` | Regions, grids, display moves, and the C functions Swift calls |
| `core/config.blood` | Reads and checks the TOML config |
| `app/` | The Swift app |
| `tools/icon.swift` | Draws the app icon |
| `tools/testwindow.swift` | The window `just selftest` moves |
| `tools/selftest.toml`, `tools/selftest-layouts.toml` | Shortcuts and layouts it tries besides the default ones |

### Versions

Versions are the year, the month and a number that starts again at 1 each month,
such as `2026.12.1`. **About Bloodsmith** in the menu shows the one you are running,
and `just doctor` prints it.

`just bump` moves to the next version with a commit and a tag, and needs
[uv](https://docs.astral.sh/uv/). It does not push, so run
`git push --follow-tags` or push the tag by name afterwards. `just bump-dry` only
shows the change.
