-- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- --
-- WORKSPACE -> MONITOR LAYOUT
--
--   1 2 3 4 5  -> primary monitor
--   6 7        -> second monitor
--   8 9        -> third monitor
--
-- OWNERSHIP
--   Monitor geometry (position, mode, rotation, scale, which output is
--   main) is owned by HyprMod's Monitors page, written to
--   hyprland-gui.lua. Arrange displays there; this file never moves,
--   rotates or re-enables an output.
--
--   This file owns only which workspaces belong to which slot, and it
--   tracks the *device*, not its position: re-arranging monitors in
--   HyprMod keeps workspaces on the same physical screen.
--
-- SLOT RESOLUTION
--   Slots are matched by EDID description, so a display keeps its slot
--   when it is plugged into a different port. A slot's workspaces
--   cascade to the previous slot when its monitor is absent or disabled,
--   so they stay reachable instead of stranding on a disconnected output:
--     third -> second -> primary, and second -> primary.
--
-- ADDING A NEW MONITOR
--   1. Arrange it in HyprMod's Monitors page (position, rotation, main).
--   2. It appears immediately: any slot without its usual monitor takes
--      the new one, so 6,7 and 8,9 keep working with no edit here.
--   3. For a fixed slot, add its description to PREF below. Run
--      `hyprctl monitors` and copy the "description:" line, e.g.
--        primary = { "S27e-20", "Lenovo" },
--   then reload: hyprctl reload
-- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- --

-- Preference lists. Matched case-insensitively against the monitor
-- description, model and output name. Order inside a list is priority.
local PREF = {
    primary = { "S27e-20", "Lenovo" },
    second  = { "AU Optronics", "eDP-1" },
    third   = { "16EN33", "LG Electronics" },
}

local SLOTS = {
    { slot = "primary", workspaces = { 1, 2, 3, 4, 5 } },
    { slot = "second",  workspaces = { 6, 7 } },
    { slot = "third",   workspaces = { 8, 9 } },
}

local active_rules = {}
local active_signature = nil
local pending_timer = nil
local applying = false

local function haystack(monitor)
    return string.format("%s|%s|%s", monitor.description or "", monitor.model or "", monitor.name or ""):lower()
end

local function matches(monitor, patterns)
    local hay = haystack(monitor)
    for _, pattern in ipairs(patterns) do
        if hay:find(pattern:lower(), 1, true) then
            return true
        end
    end
    return false
end

-- Enabled outputs only. A monitor disabled in HyprMod is intentionally
-- treated as absent, so its slot cascades and is never re-enabled here.
local function real_monitors()
    local monitors = {}
    for _, monitor in ipairs(hl.get_monitors()) do
        local name = monitor.name or ""
        if name ~= "" then
            monitors[#monitors + 1] = monitor
        end
    end
    table.sort(monitors, function(a, b) return a.name < b.name end)
    return monitors
end

-- Remove and return the first monitor matching one of the patterns.
local function take(monitors, patterns)
    for index, monitor in ipairs(monitors) do
        if matches(monitor, patterns) then
            return table.remove(monitors, index)
        end
    end
    return nil
end

local function apply_rules(targets)
    -- Skip when the resolved layout is unchanged; recreating rules would
    -- briefly drop them and shuffle workspaces.
    local signature = table.concat({
        targets.primary and targets.primary.name or "-",
        targets.second and targets.second.name or "-",
        targets.third and targets.third.name or "-",
    }, "|")
    if signature == active_signature then
        return
    end

    local previous = active_rules
    active_rules = {}

    -- Disable the previous layout first. Removing a rule never moves a
    -- workspace, and this avoids later disables catching the new rules.
    for _, rule in ipairs(previous) do
        pcall(function() rule:set_enabled(false) end)
    end

    for _, slot in ipairs(SLOTS) do
        local monitor = targets[slot.slot]
        if monitor then
            for index, workspace in ipairs(slot.workspaces) do
                local rule = hl.workspace_rule({
                    workspace = tostring(workspace),
                    monitor   = monitor.name,
                    default   = index == 1,
                })
                active_rules[#active_rules + 1] = rule
            end
        end
    end

    active_signature = signature
end

-- Rules route workspaces that do not exist yet. Workspaces that already
-- exist keep their monitor, so move any that sit on the wrong output.
local function move_existing(targets)
    local existing = {}
    for _, workspace in ipairs(hl.get_workspaces()) do
        existing[workspace.name] = workspace
    end

    for _, slot in ipairs(SLOTS) do
        local monitor = targets[slot.slot]
        if monitor then
            for _, workspace in ipairs(slot.workspaces) do
                local current = existing[tostring(workspace)]
                local current_name = current and current.monitor and current.monitor.name
                if current_name and current_name ~= monitor.name then
                    hl.dispatch(hl.dsp.workspace.move({
                        workspace = workspace,
                        monitor   = monitor.name,
                    }))
                end
            end
        end
    end
end

local function apply_layout()
    if applying then return end
    applying = true

    local monitors = real_monitors()
    if #monitors == 0 then
        applying = false
        return
    end

    local primary = take(monitors, PREF.primary) or table.remove(monitors, 1)
    local second  = take(monitors, PREF.second)
    local third   = take(monitors, PREF.third)

    -- Fill any unfilled slot with whatever monitor is still unclaimed, so
    -- a different model connected in place of one of ours still gets that
    -- slot's workspaces instead of leaving them stranded.
    if not second then
        second = table.remove(monitors, 1)
    end
    if not third then
        third = table.remove(monitors, 1)
    end

    -- Cascade missing slots so their workspaces stay reachable.
    local targets = {
        primary = primary,
        second  = second or primary,
        third   = third or second or primary,
    }

    apply_rules(targets)
    move_existing(targets)

    applying = false
end

-- Coalesce bursts of hotplug events into a single relayout.
local function schedule_layout(delay)
    if pending_timer then
        pcall(function() pending_timer:set_timeout(delay or 250) end)
        return
    end

    pending_timer = hl.timer(function()
        pending_timer = nil
        apply_layout()
    end, { timeout = delay or 250, type = "oneshot" })
end

hl.on("hyprland.start", function() schedule_layout(200) end)
hl.on("monitor.added", function() schedule_layout(400) end)
hl.on("monitor.removed", function() schedule_layout(400) end)

-- Apply right away for the monitors already present, then again shortly
-- after startup once the compositor has finished bringing outputs up.
apply_layout()
schedule_layout(1200)
