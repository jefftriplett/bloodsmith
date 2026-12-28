# Handoff: 2026-12-28

Work moved from the Mini to the Studio. See [README.md](README.md) for use and layout.

## Where things stand

- Goal: replace the window parts of Hammerspoon. The old config is in the
  dotfiles repo at `home/.hammerspoon/` and has not been changed.
- Bloodsmith is installed at `~/Applications/Bloodsmith.app` on the Studio and
  was running there at handoff. It was copied from the Mini with `just deploy`.
- Shortcuts match Hammerspoon's: hyper is ctrl+alt+cmd. Hammerspoon was not
  running on the Studio. It still runs on the Mini, where Bloodsmith is stopped.
- There is no `~/.config/bloodsmith/config.toml` yet, so the bundled
  `config.default.toml` is in use. **Edit Config…** in the menu creates one.

## Not working or not proven

**No real window move has been seen yet.** The user reported it was not
working; at that point it was only running on the Mini, whose screen was locked.
It has not been tried on the Studio.

1. Click a window and press ctrl+alt+cmd+left.
2. Allow Bloodsmith in System Settings > Privacy & Security > Accessibility
   when asked, then press it again. **Allow Accessibility Access…** in the
   hammer menu also asks. That item disappears once access is on.
3. A beep means no focused window was found, the move was refused, or there was
   nothing to undo.
4. For a scripted check, run the app binary with `--selftest PID` from a
   terminal that has Accessibility access. It moves that process's focused
   window through every shortcut and puts it back.

Also untested: the grid picker with real typing and mouse dragging (it was
driven with synthetic key events), and margins or gaps on real windows.

Tested: 11 Blood tests, check and lint; all 15 hotkeys register; live reload,
including keeping the last good config when the file is broken; `--plan` gives
sensible frames for the Studio's four displays.

## Setting up the Studio to build

The installed app runs without Blood. Building needs Blood 0.0.25 in `~/.blood`,
which was not on the Studio at handoff. The installer was read before use on the
Mini (SHA-256 `274a4dcb8b763c0f565110f77aa764f26b1d46dd071cbed569ecf195ede8adb3`):

```shell
curl -fsSL https://blood-lang.org/install.sh -o install.sh
shasum -a 256 install.sh
sh install.sh --version 0.0.25
```

Then `just test` and `just run`. `just run` starts `build/Bloodsmith.app`, so
quit the copy in `~/Applications` first or both will answer the shortcuts.

If `just test` says the toml dependency is not cached, run `blood pkg fetch` in `core/`.

Run `just certificate` once per Mac so rebuilds keep the same signature, which is
what Accessibility access is tied to. Done on the Studio, not on the Mini.

## Not built yet

- App toggles (hyper+S for Slack and so on), suggested next
- Overview: a map of all displays and their windows
- Shortcut cheat sheet (hyper+/) and window hints (hyper+.)
- The Studio's 2x2 display layout and the hyper+F swap of the two identical WQX
  panels, from `display_grid.lua`. It should only run on the Studio.
- Start at login

## Good to know

- Syncthing mirrors `~/Projects/bloodsmith`, including `.git`, between the Macs.
  Work on one Mac at a time, and check `git status` is clean before starting.
  The repo is also on GitHub: `jefftriplett/bloodsmith`, private.
- The user asked for TOML config, with sizes, grids and hotkeys configurable.
- The user asked whether Swift is needed. Answer given: not strictly, since Blood
  can call macOS APIs, but keep it for now. No decision to change it.
- `region` is a reserved word in Blood, so the code says `part`.
- With the screen locked, Accessibility returns the app in place of its window
  and no window gets keyboard focus, so window tests fail.
- Display names differ by Mac. The Studio's KVM shows up as `GLKVM` and uses the
  default 3x2 grid.
