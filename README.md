<div align="center">

# 🍑 hyprpeach

**An opinionated way for monitors and workspaces to interact.**

*Your monitors are one desk, not two computers. Press a key, the whole desk turns.*

<br>

[![Hyprland](https://img.shields.io/badge/Hyprland-%E2%89%A5%200.55-46D9FF?style=flat-square&logo=hyprland&logoColor=white)](https://hypr.land)
[![Lua](https://img.shields.io/badge/pure-Lua-2C2D72?style=flat-square&logo=lua&logoColor=white)](https://www.lua.org/)
[![No plugin](https://img.shields.io/badge/hyprpm-not%20required-FF8A5B?style=flat-square)](#why-not-a-plugin)
[![Dependencies](https://img.shields.io/badge/dependencies-none-2ea043?style=flat-square)](#install)
[![License](https://img.shields.io/badge/license-MIT-black?style=flat-square)](LICENSE)

</div>

<br>

## 1 · How it works

<div align="center">
<img src="docs/hyprpeach.svg" alt="A desktop is a set of workspaces, one pinned to every monitor. Pressing super+2 moves every panel to its own desktop 2 at once, instead of teleporting focus to whichever monitor happened to own workspace 2." width="100%">
</div>

Hyprland cannot show one workspace on two monitors at once. Asked directly, its maintainer's answer was [*"you can't do that"*](https://github.com/hyprwm/Hyprland/discussions/10088).

So stop trying. **A desktop is not a workspace — a desktop is a _set_ of workspaces**, one pinned to each monitor, and every desktop-level action dispatches once per monitor. Ten desktops on two panels means the bottom monitor owns workspaces 1–10 and the top owns 11–20. Press `super+3` and **both panels turn together**, always, whichever one you were looking at.

<br>

## 2 · The keymap

<div align="center">
<img src="docs/keymap.svg" alt="One rule: SUPER moves your view, SUPER plus SHIFT moves the window. Numbers are absolute and arrows are relative; left and right mean desktops, up and down mean panels." width="100%">
</div>

|  | **`SUPER`** — moves your view | **`SUPER + SHIFT`** — moves the window |
|---|---|---|
| **`1` … `0`** | Go to that desktop | Fling the window to that desktop |
| **`←` `→`** | Go to the desktop beside it | Fling it one desktop along |
| **`↑` `↓`** | *(left alone — focuses windows)* | Fling it to the panel above / below |

Nothing else to learn. Your view follows a window you fling; set [`focus_follows_fling`](#configure) to `false` if you would rather it didn't.

<br>

## 3 · Configure

**Only your monitors are required.** Everything else has a default tuned so a stock Omarchy or Hyprland keymap keeps working:

```lua
require("hyprpeach").setup({
  monitors_bottom_to_top = {
    "desc:Samsung Electric Company Odyssey G95NC HNTX101083",  -- bottom
    "desc:Samsung Electric Company Odyssey G95NC HNTW600065",  -- top
  },
})
```

| Option | Default | |
|---|---|---|
| `monitors_bottom_to_top` | — | **Required.** Your monitors in physical order, bottom first. The first one takes the un-offset band, so on it desktop N is simply workspace N. |
| `desktop_count` | `10` | How many desktops, and therefore how wide each monitor's band of workspace IDs is — a band holds exactly one workspace per desktop, so they are the same number. |
| `focus_follows_fling` | `true` | Whether your view follows a window you fling. `false` makes a fling pure tidying: the window leaves, you stay. |
| `notify` | `true` | A Hyprland notification for actions with no other on-screen result. |
| `unbind_conflicting_defaults` | `true` | Clear the stock workspace bindings, which move one panel and leave the other behind. |
| `keys` | *(see [Bindings](#bindings))* | Merged key by key. An unknown name is refused rather than ignored, and `false` frees a key entirely. |

> [!TIP]
> **Use `desc:` selectors with the serial, not `DP-3`.** hyprsplit and split-monitor-workspaces assign bands by connector name or monitor ID, which is fine right up until you own two monitors of the same model: connector names change when cables move ports, and then your desktops silently swap screens with nothing reporting it. `hyprctl monitors all` prints the full description — the trailing token is the serial.

<br>

## Install

No `hyprpm`, no compiler, no daemon, no dependencies. It is Lua that Hyprland already knows how to run.

```bash
git clone https://github.com/hyprpeach/hyprpeach ~/.config/hypr/hyprpeach
```

Then in `~/.config/hypr/hyprland.lua`, **after** your defaults are loaded:

```lua
-- Hyprland's Lua path looks for `name.lua`, not `name/init.lua`, so a cloned
-- directory needs this one line before it can be required. On Omarchy the
-- default path is `~/.config/?.lua`, which would miss this entirely.
package.path = os.getenv("HOME") .. "/.config/hypr/?/init.lua;" .. package.path

require("hyprpeach").setup({ monitors_bottom_to_top = { … } })
```

> [!IMPORTANT]
> It must come **after** whatever binds your number row — Omarchy's `require("default.hypr.omarchy")`, or your own bindings. `setup` clears the stock single-dispatch bindings before installing its own, and an unbind cannot remove a binding that does not exist yet.

<br>

---

<br>

## What you get

|  | Stock Hyprland | 🍑 hyprpeach |
|---|---|---|
| `super+N` | Teleports focus to whichever monitor owns workspace N | Every panel moves to **its own** desktop N |
| Where a workspace lives | Whichever monitor had focus when it was born | Pinned to one monitor, by **EDID serial** |
| An emptied workspace | **Destroyed** — and forgets its monitor | Persists. Always there, always the same screen |
| `super+←` `→` | Focuses a window one place over | Steps the whole desk one desktop, both panels, wrapping |
| Sending a window to another screen | No binding — `moveworkspacetomonitor` moves the *whole workspace* | One window crosses; both desktops stay intact |
| Unplugging a monitor | Its windows are stranded where no key can reach them | `gather_rogue_windows` sweeps them back |
| Flinging a window away | No single-key way to cross screens at all | One key per direction, and your view lands with it |

<br>

## Bindings

**hyprpeach adds four chords** — `SUPER + SHIFT + arrows`. Everything else on the keymap is a chord your compositor already binds, taken over so it means the same thing on every panel; a workspace binding hyprpeach *ignores* is a binding that splits your desk.

### What this displaces

Stock Omarchy bindings, given up on purpose: on a two-panel desk the desktop strip is travelled far more often than a window is nudged one place left.

| Chord | Was | Now |
|---|---|---|
| `SUPER + ←` `→` | Focus left / right window | Previous / next desktop |
| `SUPER + SHIFT + ←` `→` | Swap window left / right | Fling window one desktop along |
| `SUPER + SHIFT + ↑` `↓` | Swap window up / down | Fling window to the panel above / below |

**`SUPER + ↑` `↓` is left alone**, so directional window focus survives on the axis where the panels are stacked.

<details>
<summary><b>Every chord, and its default</b></summary>

<br>

```lua
  -- Merged key by key, so overriding one chord keeps the rest. An unknown
  -- name is refused rather than ignored, and `false` frees a key entirely.
  keys = {
    -- Numbers: absolute.
    focus_desktop_modifier          = "SUPER",
    send_window_modifier            = "SUPER + SHIFT",

    -- Arrows: relative.
    previous_desktop_arrow          = "SUPER + LEFT",
    next_desktop_arrow              = "SUPER + RIGHT",
    send_window_to_previous_desktop = "SUPER + SHIFT + LEFT",
    send_window_to_next_desktop     = "SUPER + SHIFT + RIGHT",
    send_window_to_panel_above      = "SUPER + SHIFT + UP",
    send_window_to_panel_below      = "SUPER + SHIFT + DOWN",

    -- Off: still callable as `peach.*`, just not worth a key.
    send_window_and_follow_modifier = false,
    next_desktop                    = false,
    previous_desktop                = false,
    former_desktop                  = false,
    next_desktop_scroll             = false,
    previous_desktop_scroll         = false,
    swap_panels                     = false,
    gather_rogue_windows            = false,
  },
```

</details>

<br>

### Off by default

`SUPER + TAB`, `SUPER + SHIFT + TAB`, `SUPER + CTRL + TAB`, `SUPER + scroll` and `SUPER + SHIFT + ALT + 1…0` are bound to nothing — the table above already covers the day. Give any of them a chord in `keys` to bring it back.

> [!IMPORTANT]
> Their **stock** bindings are still cleared, and so is the whole ten-key number row even when you have fewer desktops. A chord hyprpeach declines to bind is not a chord that falls silent — it is the stock one, still live, still moving a single panel.

<br>

## API

Everything is callable from your own config, and from `hyprctl eval` — which matters, because a paired switch is *two* dispatches and `hyprctl dispatch` is a wrapper for exactly one.

```lua
local peach = require("hyprpeach")
```

| Function | |
|---|---|
| `peach.focus_desktop({ desktop })` | Bring every panel to that desktop |
| `peach.current_desktop()` | The desktop in front of you, or `nil` on a special workspace |
| `peach.step_desktop({ step })` | Step by ±N, wrapping at both ends |
| `peach.focus_former_desktop()` | Back to the previous desktop |
| `peach.focus_window_with_its_desktop({ window })` | **For status bars.** Focus a window *and* bring every panel to the desktop it lives on |
| `peach.send_active_window_to_desktop({ desktop, follow })` | Move a window between desktops, keeping its panel |
| `peach.send_active_window_to_relative_desktop({ step, follow })` | Fling it ±N desktops along, wrapping, from the window's own desktop |
| `peach.send_active_window_to_panel({ step, follow })` | Move a window between panels, keeping its desktop |
| `peach.swap_panels()` | Swap what the two panels show |
| `peach.gather_rogue_windows()` | Rescue windows stranded outside every band |
| `peach.describe()` | One line of live state, and whether the panels agree |

### Wiring up a status bar

A bar's window list almost certainly dispatches `focus({ window })`, which follows the window onto *its* monitor and says nothing about the others — splitting your panels apart. Point it here instead:

```bash
hyprctl eval 'require("hyprpeach").focus_window_with_its_desktop({ window = "address:0x5f3a21" })'
```

### Catching a split

The panels disagreeing is the one state this model cannot show you: each bar draws its own panel's workspace, so nothing on screen says they have drifted apart. `describe()` is how you find out.

```console
$ hyprctl eval 'return require("hyprpeach").describe()'
panel 1 → desktop 5, panel 2 → desktop 5  [paired]
```

<br>

## On Omarchy

[Omarchy](https://omarchy.org) ships Hyprland with its own Lua defaults, and hyprpeach is built to sit on top of them rather than beside them. The default chords match what Omarchy already binds, so the replacements land on the keys your hands already know, and the additions (`SUPER + CTRL + …`) were picked by checking `/usr/share/omarchy/default/hypr/bindings/` for what was free.

```lua
-- ~/.config/hypr/hyprland.lua, AFTER require("default.hypr.omarchy")
package.path = os.getenv("HOME") .. "/.config/hypr/?/init.lua;" .. package.path
require("hyprpeach").setup({ monitors_bottom_to_top = { … } })
```

> [!WARNING]
> **Order matters.** `setup` unbinds Omarchy's single-dispatch `SUPER+N` before installing its own, and an unbind cannot remove a binding that does not exist yet. Omarchy's defaults must be loaded first.

### The bar

Omarchy's `omarchy.workspaces` widget filters to `id > 0 && id <= 10`, so a second monitor's band is invisible to it — every bar on every screen draws the *first* monitor's workspaces. And clicking one dispatches a single focus, splitting the pair.

**[omarchy-desktops](https://github.com/hyprpeach/omarchy-desktops)** is the companion bar widget that fixes both, and tells empty, occupied and current apart by shape — a dim numeral, a numeral in a ring, and a numeral inverted out of a filled disc:

```bash
omarchy plugin add https://github.com/hyprpeach/omarchy-desktops --enable
omarchy plugin disable omarchy.workspaces
```

> [!NOTE]
> Omarchy "plugins" are Quickshell **bar** plugins, a different extension point from Hyprland's Lua config. hyprpeach is a config library and is installed with `git clone`; only the bar widget is an `omarchy plugin`.

<br>

## Why not a plugin

Because it does not need to be. Hyprland 0.55 made Lua a first-class config language, and everything here — workspace rules, keybindings, dispatchers, notifications, live window and monitor queries — is reachable from it.

A `hyprpm` plugin is native code linked against Hyprland's internals, which means it breaks on **every** Hyprland release until someone rebuilds it. This is a file you `git clone` once. hyprsplit and split-monitor-workspaces both reached the same conclusion and moved to Lua; this library started there.

<br>

## Prior art, and what was taken from where

This library owes a great deal to work done in the open, and the debts are specific.

### [hyprsplit](https://github.com/shezdy/hyprsplit) — *shezdy*

The direct ancestor, and the better starting point if you want the other model.

- **`persistent_workspaces`** — the single most important line in this library. Without persistence Hyprland destroys an emptied workspace and the monitor it was pinned to is forgotten with it, so the mapping is not merely arbitrary, it is *amnesiac*. hyprsplit named this and made it an option; `hyprpeach` makes it unconditional, because there is no version of this model that works without it.
- **`grab_rogue_windows`** — named a failure mode that is easy to not think about until it costs you: unplug a monitor and its windows sit on workspaces no keybinding can reach. Reimplemented here as `gather_rogue_windows`.
- **`monitor_priority`** — the idea of reserving a deterministic band of workspace IDs per monitor. `hyprpeach` keys those bands to EDID serials rather than names, which is a *difference*, not an improvement in judgement: hyprsplit's choice is the right one when your monitors are distinguishable.
- **`swap_monitors`** — hyprsplit shipped this as a dispatcher first. It is native to Hyprland now, and `peach.swap_panels()` is a thin wrapper that knows which two monitors you meant.

### [split-monitor-workspaces](https://github.com/zjeffer/split-monitor-workspaces) — *zjeffer, originally Duckonaut*

The original awesome/dwm-like workspaces for Hyprland, and the project that established per-monitor workspace bands as a thing Hyprland users want. It also pioneered detecting a tiling plugin at runtime and deferring to its dispatchers — a good idea `hyprpeach` does not yet implement.

### [pyprland](https://github.com/hyprland-community/pyprland)

Its `shift_monitors` plugin rotates workspaces across every screen in one command — the first place I saw the insight that a multi-monitor action should be *one* user-level gesture that fans out, rather than N gestures the user has to sequence.

### [Hyprland](https://github.com/hyprwm/Hyprland) — *vaxerski and contributors*

For the Lua config API this is built on, and for a straight answer about what the compositor will not do, which is worth more than a workaround.

> **The difference in one sentence:** hyprsplit and split-monitor-workspaces give each monitor its **own independent** set of workspaces, where `super+N` moves only the screen you are looking at. `hyprpeach` binds the monitors **together** into one desk that turns as a unit. Both are correct; they are answers to different questions about what a second monitor is *for*. If you want independent screens, use hyprsplit — it is mature, well-tested and does that job properly.

<br>

## License

[MIT](LICENSE).
