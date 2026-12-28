# Handoff: 2026-12-28

Work moved from the Mini to the Studio. See [README.md](README.md) for use and layout.

## Where things stand

- Goal: replace the window parts of Hammerspoon. The old config is in the
  dotfiles repo at `home/.hammerspoon/` and has not been changed.
- Bloodsmith runs on the Studio from `~/Applications/Bloodsmith.app` and starts at
  login. `just install` rebuilds and replaces it.
- Shortcuts match Hammerspoon's: hyper is ctrl+alt+cmd. Hammerspoon was not
  running on the Studio. It still runs on the Mini, where Bloodsmith is stopped.
- The Studio has its own `~/.config/bloodsmith/config.toml`, so changes to
  `config.default.toml` do not reach it. Add new settings to both.
- The user's app toggles are only in that file, on purpose. `config.default.toml`
  ships none, so another Mac needs a copy of the file to get them.

## What is proven

Moving real windows works on the Studio, confirmed by the user on 2026-12-28.
Accessibility access stays on across rebuilds signed with the local certificate.

If shortcuts stop working, open Bloodsmith again. That shows every setup check
and a button to fix Accessibility access. `just doctor ~/Applications/Bloodsmith.app`
prints the same checks. Thaw hides the menu bar icon by default.

Untested: the grid picker with real typing and mouse dragging (it was
driven with synthetic key events).

App toggles work: `hyper+s` shows and hides Slack. The other ten were only checked to
be installed.

Tested: 17 Blood tests, check and lint; every window shortcut on a real window, also
with margins and a gap (`--selftest`); live reload,
including keeping the last good config when the file is broken; `--plan` gives
sensible frames for the Studio's four displays.

## Setting up a Mac to build

The installed app runs without Blood. Building needs Blood 0.0.25 in `~/.blood`,
now installed on both Macs. The installer was read before use on the
Mini (SHA-256 `274a4dcb8b763c0f565110f77aa764f26b1d46dd071cbed569ecf195ede8adb3`):

```shell
curl -fsSL https://blood-lang.org/install.sh -o install.sh
shasum -a 256 install.sh
sh install.sh --version 0.0.25
```

Then `just test` and `just run`. `just run` and `just install` quit any running
copy first, so two copies never answer the same shortcuts.

If `just test` says the toml dependency is not cached, run `blood pkg fetch` in `core/`.

Run `just certificate` once per Mac so rebuilds keep the same signature, which is
what Accessibility access is tied to. Done on the Studio, not on the Mini.

## Not built yet

- Overview: a map of all displays and their windows
- The Studio's 2x2 display layout and the hyper+F swap of the two identical WQX
  panels, from `display_grid.lua`. It should only run on the Studio.

## Good to know

- Syncthing mirrors `~/Projects/bloodsmith`, including `.git`, between the Macs.
  Work on one Mac at a time, and check `git status` is clean before starting.
  The repo is also on GitHub: `jefftriplett/bloodsmith`, public.
- The user asked for TOML config, with sizes, grids and hotkeys configurable.
- The user asked whether Swift is needed. Answer given: not strictly, since Blood
  can call macOS APIs, but keep it for now. No decision to change it.
- `region` is a reserved word in Blood, so the code says `part`.
- With the screen locked, Accessibility returns the app in place of its window
  and no window gets keyboard focus, so window tests fail.
- Display names differ by Mac. The Studio's KVM shows up as `GLKVM` and uses the
  default 3x2 grid.
