--- Runs init.lua against a stubbed `hl`, so the pairing arithmetic and the
--- dispatch ORDER can be checked without a compositor. Every case here is a
--- mistake that is easy to make and silent when made.
--
-- Run: lua tests/hyprpeach.test.lua

package.path = "./?/init.lua;./?.lua;" .. package.path

local failures, checks = 0, 0

local function check(parameters)
  checks = checks + 1
  if parameters.got ~= parameters.want then
    failures = failures + 1
    print(string.format("  FAIL %s\n       want: %s\n       got:  %s", parameters.label, tostring(parameters.want), tostring(parameters.got)))
  end
end

--- A fresh stub compositor. `dispatched` records every dispatch in order,
--- which is the only way to catch a paired switch that fires in the wrong one.
local function stub_hyprland(parameters)
  local recorder = { dispatched = {}, rules = {}, bound = {}, unbound = {}, notifications = {} }
  local active_window = parameters.active_window
  local active_workspace = parameters.active_workspace

  _G.hl = {
    dispatch = function(descriptor) recorder.dispatched[#recorder.dispatched + 1] = descriptor end,
    bind = function(keys, _, options) recorder.bound[keys] = options and options.description or true end,
    unbind = function(keys) recorder.unbound[#recorder.unbound + 1] = keys end,
    workspace_rule = function(rule) recorder.rules[#recorder.rules + 1] = rule end,
    get_active_window = function() return active_window end,
    get_active_workspace = function() return active_workspace end,
    get_last_workspace = function() return parameters.last_workspace end,
    get_windows = function() return parameters.windows or {} end,
    get_window = function(selector) return selector end,
    get_monitor = function(name) return (parameters.monitors or {})[name] end,
    notification = { create = function(note) recorder.notifications[#recorder.notifications + 1] = note.text end },
    dsp = {
      focus = function(options) return { kind = "focus", options = options } end,
      window = { move = function(options) return { kind = "move", options = options } end },
      workspace = { swap_monitors = function(options) return { kind = "swap", options = options } end },
    },
  }
  return recorder
end

local BOTTOM, TOP = "desc:BOTTOM-SERIAL", "desc:TOP-SERIAL"

local function fresh_peach(parameters)
  package.loaded.hyprpeach = nil
  local recorder = stub_hyprland(parameters)
  local peach = dofile("init.lua")
  peach.setup({
    desktop_count = 10,
    workspace_band_stride = 10,
    monitors_bottom_to_top = { BOTTOM, TOP },
    yeetmode = parameters.yeetmode,
    notify = false,
    unbind_conflicting_defaults = true,
    keys = {
      focus_desktop_modifier = "SUPER",
      send_window_modifier = "SUPER + SHIFT",
      send_window_silently_modifier = "SUPER + SHIFT + ALT",
      next_desktop = "SUPER + TAB",
      previous_desktop = "SUPER + SHIFT + TAB",
      former_desktop = "SUPER + CTRL + TAB",
      next_desktop_scroll = "SUPER + mouse_down",
      previous_desktop_scroll = "SUPER + mouse_up",
      send_window_to_panel_above = "SUPER + CTRL + UP",
      send_window_to_panel_below = "SUPER + CTRL + DOWN",
      toggle_yeetmode = "SUPER + CTRL + Y",
      swap_panels = "SUPER + CTRL + S",
      gather_rogue_windows = "SUPER + CTRL + G",
    },
  })
  return peach, recorder
end

print("hyprpeach")

-- --------------------------------------------------------------------------
print("\nsetup refuses what it cannot honour")
do
  stub_hyprland({})
  local peach = dofile("init.lua")
  local ok, message = pcall(function() peach.setup({ desktop_count = 10 }) end)
  check({ label = "a missing key is refused", got = ok, want = false })
  check({ label = "and every missing key is named", got = message:find("workspace_band_stride", 1, true) ~= nil, want = true })

  local overlapping = pcall(function()
    peach.setup({
      desktop_count = 10, workspace_band_stride = 8, monitors_bottom_to_top = { BOTTOM, TOP },
      yeetmode = false, notify = false, unbind_conflicting_defaults = false,
      keys = { focus_desktop_modifier = "SUPER", send_window_modifier = "S", send_window_silently_modifier = "S",
        next_desktop = "a", previous_desktop = "b", former_desktop = "c", next_desktop_scroll = "d",
        previous_desktop_scroll = "e", send_window_to_panel_above = "f", send_window_to_panel_below = "g",
        toggle_yeetmode = "h", swap_panels = "i", gather_rogue_windows = "j" },
    })
  end)
  -- Overlapping bands are accepted by Hyprland and pin each workspace to
  -- whichever rule it read last, so the symptom is a desktop on the wrong
  -- screen with nothing reporting it. Refused, not warned about.
  check({ label = "a stride under the desktop count is refused", got = overlapping, want = false })
end

-- --------------------------------------------------------------------------
print("\nworkspace rules pin every desktop to every panel")
do
  local _, recorder = fresh_peach({ yeetmode = false })
  check({ label = "2 panels x 10 desktops = 20 rules", got = #recorder.rules, want = 20 })
  check({ label = "bottom desktop 1 is workspace 1", got = recorder.rules[1].workspace, want = "1" })
  check({ label = "  ...on the bottom monitor", got = recorder.rules[1].monitor, want = BOTTOM })
  check({ label = "  ...and is the default", got = recorder.rules[1].default, want = true })
  check({ label = "bottom desktop 2 is NOT default", got = recorder.rules[2].default, want = false })
  check({ label = "top desktop 1 is workspace 11", got = recorder.rules[11].workspace, want = "11" })
  check({ label = "  ...on the top monitor", got = recorder.rules[11].monitor, want = TOP })
  check({ label = "top desktop 10 is workspace 20", got = recorder.rules[20].workspace, want = "20" })
  -- Without this an emptied workspace is destroyed and forgets its monitor.
  check({ label = "every rule is persistent", got = recorder.rules[7].persistent, want = true })
end

-- --------------------------------------------------------------------------
print("\nthe number row is unbound BY KEYCODE")
do
  local _, recorder = fresh_peach({ yeetmode = false })
  local unbound = table.concat(recorder.unbound, " ")
  -- An unbind naming "SUPER + 1" matches nothing, leaves the default in place,
  -- and then BOTH bindings fire on one press.
  check({ label = "desktop 1 unbinds code:10", got = unbound:find("SUPER + code:10", 1, true) ~= nil, want = true })
  check({ label = "desktop 10 unbinds code:19", got = unbound:find("SUPER + code:19", 1, true) ~= nil, want = true })
  check({ label = "no unbind names a bare digit", got = unbound:find("SUPER %+ %d") == nil, want = true })
  check({ label = "the monitor-hopping TAB is unbound", got = unbound:find("SUPER + TAB", 1, true) ~= nil, want = true })
  check({ label = "desktop 1 is bound", got = recorder.bound["SUPER + code:10"], want = "Focus desktop 1" })
end

-- --------------------------------------------------------------------------
print("\nfocus_desktop moves every panel, bottom LAST")
do
  local peach, recorder = fresh_peach({ yeetmode = false })
  peach.focus_desktop({ desktop = 3 })
  check({ label = "one dispatch per panel", got = #recorder.dispatched, want = 2 })
  -- Focus follows whichever half switched last, and eye level is the bottom
  -- panel. Reverse these two lines and your focus lands on the wrong screen
  -- every single time.
  check({ label = "top panel (13) switches first", got = recorder.dispatched[1].options.workspace, want = "13" })
  check({ label = "bottom panel (3) switches last", got = recorder.dispatched[2].options.workspace, want = "3" })
end

-- --------------------------------------------------------------------------
print("\nsending a window keeps it on its own panel")
do
  -- A window on the TOP panel: workspace 15 is top's desktop 5.
  local peach, recorder = fresh_peach({ yeetmode = false, active_window = { workspace = { id = 15 } } })
  peach.send_active_window_to_desktop({ desktop = 2, follow = false })
  check({ label = "a top-panel window goes to top's desktop 2 (12)", got = recorder.dispatched[1].options.workspace, want = "12" })
  -- The move dispatcher's own follow switches the window's monitor and only
  -- that one, which is the split the whole library exists to prevent.
  check({ label = "the move itself never follows", got = recorder.dispatched[1].options.follow, want = false })
  check({ label = "follow=false dispatches nothing else", got = #recorder.dispatched, want = 1 })

  local bottom_peach, bottom_recorder = fresh_peach({ yeetmode = false, active_window = { workspace = { id = 5 } } })
  bottom_peach.send_active_window_to_desktop({ desktop = 2, follow = false })
  check({ label = "a bottom-panel window goes to bottom's desktop 2", got = bottom_recorder.dispatched[1].options.workspace, want = "2" })
end

-- --------------------------------------------------------------------------
print("\nyeetmode decides whether your eyes follow")
do
  local peach, recorder = fresh_peach({ yeetmode = false, active_window = { workspace = { id = 5 } } })
  peach.send_active_window_to_desktop({ desktop = 8, follow = true })
  -- move, then both panels, then re-focus the window it just sent.
  check({ label = "following = move + 2 panels + refocus", got = #recorder.dispatched, want = 4 })
  check({ label = "  ...and ends on the window", got = recorder.dispatched[4].options.window ~= nil, want = true })

  check({ label = "yeetmode starts off", got = peach.is_yeetmode(), want = false })
  peach.toggle_yeetmode()
  check({ label = "and toggles live", got = peach.is_yeetmode(), want = true })
end

-- --------------------------------------------------------------------------
print("\nthrowing a window at the other panel keeps its desktop")
do
  -- Bottom panel, desktop 5 (workspace 5) -> top panel, still desktop 5 (15).
  local peach, recorder = fresh_peach({ yeetmode = false, active_window = { workspace = { id = 5 } } })
  peach.send_active_window_to_panel({ step = 1, follow = false })
  check({ label = "bottom desktop 5 -> top desktop 5 (15)", got = recorder.dispatched[1].options.workspace, want = "15" })

  -- There is no panel above the top one, and wrapping to the bottom would be a
  -- surprise, so this does nothing rather than something clever.
  local top_peach, top_recorder = fresh_peach({ yeetmode = false, active_window = { workspace = { id = 15 } } })
  top_peach.send_active_window_to_panel({ step = 1, follow = false })
  check({ label = "off the top of the stack does nothing", got = #top_recorder.dispatched, want = 0 })
end

-- --------------------------------------------------------------------------
print("\ndesktops wrap, special workspaces are left alone")
do
  local peach, recorder = fresh_peach({ yeetmode = false, active_workspace = { id = 1 } })
  peach.step_desktop({ step = -1 })
  -- Lua's % is non-negative for a positive divisor, so this needs no special case.
  check({ label = "stepping back off desktop 1 wraps to 10", got = recorder.dispatched[2].options.workspace, want = "10" })

  local wrap_peach, wrap_recorder = fresh_peach({ yeetmode = false, active_workspace = { id = 10 } })
  wrap_peach.step_desktop({ step = 1 })
  check({ label = "stepping past desktop 10 wraps to 1", got = wrap_recorder.dispatched[2].options.workspace, want = "1" })

  -- A scratchpad has no desktop to bring the other panels to.
  local special_peach, special_recorder = fresh_peach({ yeetmode = false, active_workspace = { id = -99 } })
  special_peach.step_desktop({ step = 1 })
  check({ label = "a special workspace dispatches nothing", got = #special_recorder.dispatched, want = 0 })
  check({ label = "and has no desktop", got = special_peach.current_desktop(), want = nil })
end

-- --------------------------------------------------------------------------
print("\nstranded windows are rescued, paired windows are not touched")
do
  local windows = {
    { workspace = { id = 5 } },    -- bottom desktop 5, fine
    { workspace = { id = 15 } },   -- top desktop 5, fine
    { workspace = { id = 47 } },   -- outside every band: a monitor went away
    { workspace = { id = -3 } },   -- special: not stranded, deliberately elsewhere
  }
  local peach, recorder = fresh_peach({ yeetmode = false, windows = windows, active_workspace = { id = 2 } })
  peach.gather_rogue_windows()
  check({ label = "only the stranded window is moved", got = #recorder.dispatched, want = 1 })
  check({ label = "onto the desktop in front of you", got = recorder.dispatched[1].options.workspace, want = "2" })
end

-- --------------------------------------------------------------------------
print("\ndescribe() names a split the bars cannot show")
do
  local monitors = {
    [BOTTOM] = { active_workspace = { id = 5 } },
    [TOP] = { active_workspace = { id = 15 } },
  }
  local peach = fresh_peach({ yeetmode = false, monitors = monitors })
  check({ label = "matching desktops read as paired", got = peach.describe():find("[paired]", 1, true) ~= nil, want = true })

  monitors[TOP] = { active_workspace = { id = 17 } }
  local split_peach = fresh_peach({ yeetmode = false, monitors = monitors })
  check({ label = "a split is called out loudly", got = split_peach.describe():find("PANELS DISAGREE", 1, true) ~= nil, want = true })
end

print(string.format("\n%s  %d checks, %d failed", failures == 0 and "PASS" or "FAIL", checks, failures))
os.exit(failures == 0 and 0 or 1)
