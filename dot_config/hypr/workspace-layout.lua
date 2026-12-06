-- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- --
-- WORKSPACE -> MONITOR LAYOUT
--
--   1 2 3 4 5  -> primary monitor
--   6 7        -> second monitor
--   8 9        -> third monitor
--
-- The slots are ordinal, not tied to a specific port:
--   * primary prefers the Lenovo S27e-20 (matched by description, so the
--     port name can change) and otherwise falls back to the first
--     connected monitor.
--   * second prefers the internal laptop panel (AU Optronics / eDP-1).
--   * third prefers the LG 16EN33.
--
-- If a slot's monitor is missing (unplugged, or a different model was
-- connected instead), that slot's workspaces cascade to the previous one
-- instead of becoming unreachable:
--   third -> second -> primary, and second -> primary.
--
-- The layout is re-applied whenever a monitor is added or removed, so
-- workspaces 6,7 stay on "the second monitor" and 8,9 on "the third one"
-- even when the screens or their port names change.
-- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- -- --

-- Preference lists. Matched case-insensitively against the monitor
-- description, model and output name. Order inside a list is priority.
local PREF = {
    primary = { "S27e-20", "Lenovo" },
    second  = { "AU Optronics", "eDP-1" },
    third   = { "16EN33", "LG Electronics" },
}

-- Rotated outputs. Physical panel turned 90 degrees (transform 3 = 270).
local ROTATION = {
    { pattern = "16EN33", transform = 3 },
    { pattern = "LG Electronics", transform = 3 },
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

local function rotation_for(monitor)
    for _, rule in ipairs(ROTATION) do
        if haystack(monitor):find(rule.pattern:lower(), 1, true) then
            return rule.transform
        end
    end
    return 0
end

-- Logical size after applying the rotation we are about to set.
local function logical_size(monitor)
    local width, height = monitor.width or 0, monitor.height or 0
    local transform = rotation_for(monitor)
    if transform == 1 or transform == 3 then
        width, height = height, width
    end
    return width, height
end

-- Every real output, sorted by name for a deterministic fallback order.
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

local function place(monitor, x, y)
    hl.monitor({
        output    = monitor.name,
        mode      = "preferred",
        position  = string.format("%dx%d", math.floor(x), math.floor(y)),
        scale     = 1,
        transform = rotation_for(monitor),
        cm        = "srgb",
    })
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

    -- Position: primary at the origin, second to its right, third to its left.
    place(primary, 0, 0)

    if second then
        place(second, logical_size(primary), 0)
    end

    if third then
        place(third, -logical_size(third), 0)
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
