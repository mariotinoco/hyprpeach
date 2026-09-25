--- hyprpeach 🍑 — an opinionated way for monitors and workspaces to interact.
---
--- THE ONE IDEA. Hyprland cannot show a single workspace on two monitors at
--- once; asked directly, its maintainer's answer was "you can't do that"
--- (Hyprland discussion #10088). So a *desktop* here is not a workspace. A
--- desktop is a SET of workspaces, one pinned to each monitor, and every
--- desktop-level action dispatches once per monitor. Press the key for desktop
--- 3 and every panel shows its own desktop 3, together, always.
---
--- WHAT THIS IS NOT. hyprsplit and split-monitor-workspaces implement the
--- awesome/dwm model, where each monitor browses its own workspaces
--- independently and the number keys move only the focused one. That model is
--- good and this is not a replacement for it. This is the other model: the
--- panels move as one surface. Pick whichever matches how you think about a
--- multi-monitor desk. See README.md for credits and prior art.
---
--- CONVENTIONS. Every function takes a single table and every documented field
--- is REQUIRED — there are no optional parameters and no defaults to remember,
--- so a call site says exactly what will happen without a trip to this file.
--- `setup` refuses to run with a key missing and names every one it wanted.

local peach = {}

--- Populated by `setup`. Nothing here is written anywhere else.
local state = {
  desktop_count = nil,
  workspace_band_stride = nil,
  --- Bottom-to-top. A paired switch walks this BACKWARDS so the bottom panel
  --- switches last and therefore keeps the focus; on a desk with stacked
  --- monitors the bottom one is at eye level.
  bands = nil,
  yeetmode = nil,
  notify = nil,
}

local REQUIRED_OPTIONS = {
  "desktop_count",
  "workspace_band_stride",
  "monitors_bottom_to_top",
  "yeetmode",
  "notify",
  "unbind_conflicting_defaults",
  "keys",
}

local REQUIRED_KEYS = {
  "focus_desktop_modifier",
  "send_window_modifier",
  "send_window_silently_modifier",
  "next_desktop",
  "previous_desktop",
  "former_desktop",
  "next_desktop_scroll",
  "previous_desktop_scroll",
  "send_window_to_panel_above",
  "send_window_to_panel_below",
  "toggle_yeetmode",
  "swap_panels",
  "gather_rogue_windows",
}

-- ---------------------------------------------------------------------------
-- notification
-- ---------------------------------------------------------------------------

--- Hyprland's own notification, so the library needs no notification daemon and
--- no external command. `text` is the key that carries the message: an unknown
--- key in a Lua options table is not an error, it is simply absent, so a
--- misspelling here would produce a silent empty toast rather than a failure.
local function announce(parameters)
  if not state.notify then return end
  hl.notification.create({ text = "🍑 " .. parameters.text, time = 1400 })
end

-- ---------------------------------------------------------------------------
-- the pairing arithmetic, stated once
-- ---------------------------------------------------------------------------

--- Which band — which monitor, as a 1-based index into `state.bands` — a
--- workspace ID belongs to.
local function band_index_of_workspace(parameters)
  return math.floor((parameters.workspace_id - 1) / state.workspace_band_stride) + 1
end

--- The workspace ID that shows `desktop` on the band at `band_index`.
local function workspace_id_for(parameters)
  return state.bands[parameters.band_index].workspace_band_start + parameters.desktop
end

--- The desktop a workspace shows, or nil when that workspace is not part of any
--- band. Special and named workspaces carry IDs <= 0 and a scratchpad has no
--- desktop to bring the other panels to, so nil is the honest answer rather
--- than a plausible-looking 1.
local function desktop_of_workspace(parameters)
  local workspace_id = parameters.workspace_id
  if workspace_id < 1 then return nil end
  if state.bands[band_index_of_workspace({ workspace_id = workspace_id })] == nil then return nil end
  local desktop = ((workspace_id - 1) % state.workspace_band_stride) + 1
  if desktop > state.desktop_count then return nil end
  return desktop
end

-- ---------------------------------------------------------------------------
-- the public surface
-- ---------------------------------------------------------------------------

--- The desktop currently in front of you, or nil if you are on a special
--- workspace.
function peach.current_desktop()
  return desktop_of_workspace({ workspace_id = hl.get_active_workspace().id })
end

--- Bring EVERY panel to `desktop`.
---
--- Backwards through the bands, so the bottom panel switches last: focus
--- follows whichever half switched most recently. That is also why no
--- "focus this monitor" dispatch is needed anywhere in this file — the
--- workspace switch carries the focus with it, which is the behaviour that
--- makes a single-dispatch SUPER+N feel broken and the thing this library
--- turns to its advantage.
function peach.focus_desktop(parameters)
  for band_index = #state.bands, 1, -1 do
    hl.dispatch(hl.dsp.focus({ workspace = tostring(workspace_id_for({ band_index = band_index, desktop = parameters.desktop })) }))
  end
end

--- Step the desktop by `step`, wrapping at both ends. Lua's `%` is
--- non-negative for a positive divisor, so stepping backwards off desktop 1
--- needs no special case.
function peach.step_desktop(parameters)
  local current = peach.current_desktop()
  if current == nil then return end
  peach.focus_desktop({ desktop = ((current - 1 + parameters.step) % state.desktop_count) + 1 })
end

--- Return to the desktop you were on before this one. Hyprland remembers the
--- last WORKSPACE; the desktop that workspace belonged to is the pair to
--- return to.
function peach.focus_former_desktop()
  local last = hl.get_last_workspace()
  if last == nil then return end
  local desktop = desktop_of_workspace({ workspace_id = last.id })
  if desktop ~= nil then peach.focus_desktop({ desktop = desktop }) end
end

--- Focus a window and bring every panel to the desktop it lives on.
---
--- The desktop is read from the WINDOW rather than from the active workspace,
--- so this is correct for a window on any panel seen from any starting desktop.
--- This is the entry point a status bar or a window switcher wants: the obvious
--- call, `focus({ window })`, follows the window onto its own monitor and says
--- nothing about the others, which splits the panels apart.
---
--- `parameters.window` is anything `hl.get_window` accepts, including the
--- `"address:0x…"` string a bar has to hand.
function peach.focus_window_with_its_desktop(parameters)
  local window = hl.get_window(parameters.window)
  if window == nil or window.workspace == nil then return end
  local desktop = desktop_of_workspace({ workspace_id = window.workspace.id })
  if desktop ~= nil then peach.focus_desktop({ desktop = desktop }) end
  hl.dispatch(hl.dsp.focus({ window = window }))
end

--- Send the focused window to `desktop`, keeping it on its own panel.
---
--- The target band is read from the WINDOW, so a window on the top panel moves
--- to the top panel's copy of that desktop. The window changes desktop; it
--- never changes monitor.
---
--- `follow = false` on the move and then following by hand is load-bearing: the
--- move dispatcher's own follow switches the window's monitor and only that one,
--- which is exactly the split this library exists to prevent. The option is
--- spelled `follow`, not `silent` — Hyprland derives silence from it — and
--- because an unknown key is silently absent rather than an error, a
--- misspelling here fails OPEN into the loud behaviour.
---
--- The window is named EXPLICITLY in the move because `focus_desktop` runs
--- afterwards and moves focus: "the active window" is a different window by the
--- end of this function.
function peach.send_active_window_to_desktop(parameters)
  local window = hl.get_active_window()
  if window == nil or window.workspace == nil then return end
  local band_index = band_index_of_workspace({ workspace_id = window.workspace.id })
  if state.bands[band_index] == nil then return end
  hl.dispatch(hl.dsp.window.move({
    window = window,
    workspace = tostring(workspace_id_for({ band_index = band_index, desktop = parameters.desktop })),
    follow = false,
  }))
  if parameters.follow then
    peach.focus_desktop({ desktop = parameters.desktop })
    hl.dispatch(hl.dsp.focus({ window = window }))
  end
end

--- Throw the focused window at the panel `step` positions away (+1 is the next
--- band up), keeping the desktop it is already on.
---
--- Hyprland has no binding for this out of the box: `moveworkspacetomonitor`
--- moves an entire workspace between monitors, which in this model would tear a
--- desktop in half. This moves one window across and leaves both desktops
--- intact. Panels do not wrap — there is no panel above the top one, and
--- silently sending a window to the bottom of the stack would be a surprise.
function peach.send_active_window_to_panel(parameters)
  local window = hl.get_active_window()
  if window == nil or window.workspace == nil then return end
  local desktop = desktop_of_workspace({ workspace_id = window.workspace.id })
  if desktop == nil then return end
  local target_band_index = band_index_of_workspace({ workspace_id = window.workspace.id }) + parameters.step
  if state.bands[target_band_index] == nil then
    announce({ text = "no panel that way" })
    return
  end
  hl.dispatch(hl.dsp.window.move({
    window = window,
    workspace = tostring(workspace_id_for({ band_index = target_band_index, desktop = desktop })),
    follow = false,
  }))
  -- The desktop does not change, so there is no pair to re-synchronise; the
  -- only question is whether your eyes follow the window to the other panel.
  if parameters.follow then hl.dispatch(hl.dsp.focus({ window = window })) end
end

--- Swap what the panels are showing on the current desktop.
---
--- `swap_monitors` is native to Hyprland now; hyprsplit shipped the idea first
--- as a plugin dispatcher, and it belongs in the desktop model too — "these two
--- windows are on the wrong screens" is a thought you have several times a day.
--- Only meaningful with exactly two panels, which is the shape this is for.
function peach.swap_panels()
  if #state.bands ~= 2 then
    announce({ text = "swap needs exactly two panels" })
    return
  end
  hl.dispatch(hl.dsp.workspace.swap_monitors({ monitor1 = state.bands[1].monitor, monitor2 = state.bands[2].monitor }))
end

--- Sweep windows stranded outside every band onto the desktop in front of you.
---
--- Unplugging a monitor leaves its windows on workspaces no panel owns, and no
--- binding in this file can reach them — they are simply gone. Taken from
--- hyprsplit's `grab_rogue_windows`, which named a failure mode worth handling.
function peach.gather_rogue_windows()
  local destination = hl.get_active_workspace()
  if destination == nil then return end
  local gathered = 0
  for _, window in ipairs(hl.get_windows()) do
    local workspace = window.workspace
    if workspace ~= nil and workspace.id > 0 and desktop_of_workspace({ workspace_id = workspace.id }) == nil then
      hl.dispatch(hl.dsp.window.move({ window = window, workspace = tostring(destination.id), follow = false }))
      gathered = gathered + 1
    end
  end
  announce({ text = gathered == 0 and "no stranded windows" or ("gathered " .. gathered .. " stranded window(s)") })
end

--- Is yeetmode on?
function peach.is_yeetmode()
  return state.yeetmode
end

--- Flip yeetmode and say so.
---
--- YEETMODE. Off, sending a window takes you with it — you wanted to work on
--- it somewhere else. On, the window leaves and you do not move: you are
--- clearing your desk, not following the paperwork. Two genuinely different
--- intentions on one key, which is why it is a mode rather than a second
--- binding nobody would remember.
function peach.toggle_yeetmode()
  state.yeetmode = not state.yeetmode
  announce({ text = state.yeetmode and "yeetmode ON — windows leave, you stay" or "yeetmode off — you follow the window" })
end

--- A one-line description of the live pairing, for a bar or a `hyprctl eval`.
--- Reports each panel's desktop and whether the panels agree, which is the one
--- state this model cannot otherwise show: each bar draws its own panel's
--- workspace, so nothing on screen says the panels have drifted apart.
function peach.describe()
  local descriptions = {}
  local desktops = {}
  for band_index, band in ipairs(state.bands) do
    local monitor = hl.get_monitor(band.monitor)
    local desktop = monitor ~= nil and monitor.active_workspace ~= nil
      and desktop_of_workspace({ workspace_id = monitor.active_workspace.id })
      or nil
    descriptions[#descriptions + 1] = "panel " .. band_index .. " → desktop " .. tostring(desktop)
    desktops[tostring(desktop)] = true
  end
  local distinct = 0
  for _ in pairs(desktops) do distinct = distinct + 1 end
  return table.concat(descriptions, ", ") .. (distinct > 1 and "  [PANELS DISAGREE]" or "  [paired]")
end

-- ---------------------------------------------------------------------------
-- setup
-- ---------------------------------------------------------------------------

local function refuse(parameters)
  error("hyprpeach: " .. parameters.reason .. "\nsee README.md for a complete setup() call", 0)
end

local function check_required(parameters)
  local missing = {}
  for _, key in ipairs(parameters.required) do
    if parameters.given[key] == nil then missing[#missing + 1] = key end
  end
  if #missing > 0 then
    refuse({ reason = parameters.label .. " is missing: " .. table.concat(missing, ", ") })
  end
end

--- Pin every desktop to every panel, permanently.
---
--- `persistent` is the load-bearing word. Without it Hyprland DESTROYS a
--- workspace the moment it empties, and the monitor it was pinned to is
--- forgotten with it — the next switch re-creates it on whichever panel happens
--- to hold focus, so the mapping is not merely arbitrary, it is amnesiac. This
--- is the single most important line in the library and it took measuring a
--- misbehaving desk to find. hyprsplit calls the same thing
--- `persistent_workspaces`.
---
--- `default` brings every panel up on desktop 1 at login.
local function create_workspace_rules()
  for _, band in ipairs(state.bands) do
    for desktop = 1, state.desktop_count do
      hl.workspace_rule({
        workspace = tostring(band.workspace_band_start + desktop),
        monitor = band.monitor,
        default = desktop == 1,
        persistent = true,
      })
    end
  end
end

--- Unbind the stock single-dispatch bindings this library replaces.
---
--- The number row is bound BY KEYCODE (`code:10` is `1`, `code:19` is `0`) both
--- here and by Hyprland's and Omarchy's defaults, because a keycode survives a
--- keyboard-layout change. An unbind naming `SUPER + 1` matches nothing, leaves
--- the default in place, and then BOTH bindings fire on one press.
local function unbind_conflicting_defaults(parameters)
  local keys = parameters.keys
  for desktop = 1, state.desktop_count do
    local keycode = "code:" .. tostring(desktop + 9)
    hl.unbind(keys.focus_desktop_modifier .. " + " .. keycode)
    hl.unbind(keys.send_window_modifier .. " + " .. keycode)
    hl.unbind(keys.send_window_silently_modifier .. " + " .. keycode)
  end
  -- Every one of these is a single dispatch in the stock config, so every one
  -- of them splits the panels apart. `e+1` is the clearest: it walks to the next
  -- workspace that EXISTS, which on a two-panel desk is usually on the other
  -- monitor, making the "next workspace" key a monitor hop in disguise.
  for _, key in ipairs({ keys.next_desktop, keys.previous_desktop, keys.former_desktop, keys.next_desktop_scroll, keys.previous_desktop_scroll }) do
    hl.unbind(key)
  end
end

local function create_bindings(parameters)
  local keys = parameters.keys

  for desktop = 1, state.desktop_count do
    local keycode = "code:" .. tostring(desktop + 9)

    hl.bind(keys.focus_desktop_modifier .. " + " .. keycode, function()
      peach.focus_desktop({ desktop = desktop })
    end, { description = "Focus desktop " .. desktop })

    -- Yeetmode is read HERE, at press time, not captured when the binding was
    -- created — that is what makes the toggle live rather than a restart away.
    hl.bind(keys.send_window_modifier .. " + " .. keycode, function()
      peach.send_active_window_to_desktop({ desktop = desktop, follow = not state.yeetmode })
    end, { description = "Send window to desktop " .. desktop })

    hl.bind(keys.send_window_silently_modifier .. " + " .. keycode, function()
      peach.send_active_window_to_desktop({ desktop = desktop, follow = false })
    end, { description = "Send window to desktop " .. desktop .. " without following" })
  end

  hl.bind(keys.next_desktop, function() peach.step_desktop({ step = 1 }) end, { description = "Next desktop" })
  hl.bind(keys.previous_desktop, function() peach.step_desktop({ step = -1 }) end, { description = "Previous desktop" })
  hl.bind(keys.next_desktop_scroll, function() peach.step_desktop({ step = 1 }) end, { description = "Next desktop" })
  hl.bind(keys.previous_desktop_scroll, function() peach.step_desktop({ step = -1 }) end, { description = "Previous desktop" })
  hl.bind(keys.former_desktop, function() peach.focus_former_desktop() end, { description = "Former desktop" })

  hl.bind(keys.send_window_to_panel_above, function()
    peach.send_active_window_to_panel({ step = 1, follow = not state.yeetmode })
  end, { description = "Send window to the panel above" })
  hl.bind(keys.send_window_to_panel_below, function()
    peach.send_active_window_to_panel({ step = -1, follow = not state.yeetmode })
  end, { description = "Send window to the panel below" })

  hl.bind(keys.toggle_yeetmode, function() peach.toggle_yeetmode() end, { description = "Toggle yeetmode" })
  hl.bind(keys.swap_panels, function() peach.swap_panels() end, { description = "Swap what the panels show" })
  hl.bind(keys.gather_rogue_windows, function() peach.gather_rogue_windows() end, { description = "Gather stranded windows" })
end

--- Configure hyprpeach and install its workspace rules and bindings.
---
--- `monitors_bottom_to_top` is a list of monitor selectors in PHYSICAL order,
--- bottom first. The first entry takes the un-offset band, so on that monitor
--- desktop N is simply workspace N.
---
--- PREFER `desc:` SELECTORS WITH THE SERIAL. hyprsplit and
--- split-monitor-workspaces assign bands by connector name or monitor ID, which
--- is fine until two monitors are the same model: connector names change when
--- cables move ports, and then the desktops silently swap screens with nothing
--- reporting it. `hyprctl monitors all` prints the full description; the
--- trailing token is the serial.
function peach.setup(options)
  check_required({ given = options, required = REQUIRED_OPTIONS, label = "setup()" })
  check_required({ given = options.keys, required = REQUIRED_KEYS, label = "setup().keys" })

  if #options.monitors_bottom_to_top < 1 then
    refuse({ reason = "monitors_bottom_to_top is empty; name at least one monitor" })
  end
  -- A stride shorter than the desktop count makes two bands overlap, and
  -- Hyprland would accept the rules and pin each workspace to whichever rule it
  -- read last. The symptom is a desktop quietly appearing on the wrong panel,
  -- so this is refused rather than warned about.
  if options.workspace_band_stride < options.desktop_count then
    refuse({
      reason = "workspace_band_stride ("
        .. options.workspace_band_stride
        .. ") is smaller than desktop_count ("
        .. options.desktop_count
        .. "), so the monitors' workspace bands would overlap",
    })
  end

  state.desktop_count = options.desktop_count
  state.workspace_band_stride = options.workspace_band_stride
  state.yeetmode = options.yeetmode
  state.notify = options.notify
  state.bands = {}
  for index, monitor in ipairs(options.monitors_bottom_to_top) do
    state.bands[index] = { monitor = monitor, workspace_band_start = (index - 1) * options.workspace_band_stride }
  end

  create_workspace_rules()
  if options.unbind_conflicting_defaults then unbind_conflicting_defaults({ keys = options.keys }) end
  create_bindings({ keys = options.keys })

  return peach
end

return peach
