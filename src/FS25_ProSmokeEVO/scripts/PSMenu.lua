-- ProSmoke EVO: settings menu at the right edge of the screen. The tractor stays visible: every change shows at once, the
-- opacity meter at the top records the smoke of the vehicle and the test button blips the throttle.
-- Mouse: drag a slider, wheel over a row = fine steps, right click = original value. Keys: arrows, Tab, Escape.
PSMenu = {}
local M = PSMenu
local D, S = PSDraw, PSSettings
local clamp, lerp = PSUtil.clamp, PSUtil.lerp

M.CONTEXT = "PROSMOKEEVO_MENU"
M.W = 468
M.MARGIN = 24
M.PAD = 22
M.HEADER, M.METER, M.SCOPE, M.PRESETS, M.TABS, M.ROW, M.HELP, M.FOOTER = 92, 146, 48, 74, 58, 53, 66, 84
M.MAX_ROWS = 6
M.H = M.HEADER + M.METER + M.SCOPE + M.PRESETS + M.TABS + M.ROW * M.MAX_ROWS + M.HELP + M.FOOTER
M.FADE = 170                 -- ms
M.TRACE = 102                -- columns of the meter (3 px each) ...
M.TRACE_TIME = 10200         -- ms ... for this time
M.ESCAPE_TIME = 300
M.OPACITY = 2.3
M.MESSAGE_TIME = 3500        -- ms, also the time for the second click of a question

local c = D.rgb
M.C = {
    panel = c(17, 17, 18, 0.93), inset = c(9, 9, 10, 0.75), line = c(255, 255, 255, 0.09), hover = c(255, 255, 255, 0.055), track = c(255, 255, 255, 0.17),
    button = c(255, 255, 255, 0.09), buttonHover = c(255, 255, 255, 0.17),
    text = c(240, 236, 230), muted = c(170, 164, 156), dim = c(118, 113, 107),
    amber = c(245, 166, 48), amberHover = c(255, 190, 88), ink = c(26, 20, 12), red = c(222, 42, 38), white = c(255, 255, 255), soot = c(22, 18, 17)
}

M.isOpen, M.isReady, M.suspended = false, false, false
M.scope = "vehicle"          -- "vehicle": changes go to the vehicle of the menu, "all": to all vehicles
M.ids = {}                   -- all vehicles of the savegame
M.tab = 1
M.row = nil                  -- row of the keyboard
M.hover = nil
M.hits = {}
M.trace = {}
M.traceTimer = 0
M.alpha = 0
M.openTime = 0
M.escapeTime = -100000
M.toggleTime = -100000
M.mx, M.my = -1000, -1000
M.meter = {soot = 0, rpm = 0, load = 0, boost = 0}
M.message = nil

local function T(key, ...)
    return PSUtil.getText(key, ...)
end

---------------------------------------------------------------------------------------------------
-- life
---------------------------------------------------------------------------------------------------
function M.load()
    M.isReady = D.load()
    for i = 1, M.TRACE do
        M.trace[i] = 0
    end
    -- Escape closes the menu and does not open the pause menu of the game
    for _, class in ipairs({FSBaseMission or false, BaseMission or false}) do
        if type(class) == "table" and type(rawget(class, "onToggleMenu")) == "function" then
            if not rawget(class, "proSmokeEvoMenu") then
                class.proSmokeEvoMenu = true
                local old = class.onToggleMenu
                class.onToggleMenu = function(mission, ...)
                    if M.isOpen and not M.suspended then
                        M.escapeTime = g_time or 0
                        M.close()
                        return
                    end
                    if (g_time or 0) - M.escapeTime < M.ESCAPE_TIME then
                        return
                    end
                    return old(mission, ...)
                end
            end
            break
        end
    end
end

function M.unload()
    M.close()
    M.isReady = false
    D.unload()
end

function M.toggle()
    local now = g_time or 0
    if math.abs(now - M.toggleTime) < 250 then
        return
    end
    M.toggleTime = now
    if M.isOpen then
        M.close()
    else
        M.open()
    end
end

function M.onToggleAction()
    M.toggle()
end

local function readVehicle()
    local vehicle, data = ProSmokeEVO.getMenuVehicle(M.vehicle)
    if vehicle ~= M.vehicle then
        M.drag = nil
    end
    M.vehicle, M.data = vehicle, data
    M.modelKey = vehicle ~= nil and PSUtil.getModelKey(vehicle) or nil
    M.id = vehicle ~= nil and (data ~= nil and data.id or ProSmokeEVO.getVehicleId(vehicle)) or nil
end

function M.setScope(scope)
    M.scope = scope
    M.row, M.drag, M.message, M.confirmTime = nil, nil, nil, nil
    M.ids = ProSmokeEVO.getVehicleIds()
end

function M.open()
    if M.isOpen or not M.isReady or g_gui == nil or g_gui:getIsGuiVisible() or g_inputBinding == nil then
        return false
    end
    -- own input context: the mouse moves the cursor and not the camera, the vehicle keeps its state
    g_inputBinding:setContext(M.CONTEXT, true, false)
    if InputAction.PROSMOKE_MENU ~= nil then
        local _, id = g_inputBinding:registerActionEvent(InputAction.PROSMOKE_MENU, M, M.onToggleAction, false, true, false, true)
        if id ~= nil then
            g_inputBinding:setActionEventTextVisibility(id, false)
        end
    end
    g_inputBinding:setShowMouseCursor(true)
    M.isOpen, M.suspended = true, false
    M.openTime, M.alpha = 0, 0
    M.drag, M.hover, M.row = nil, nil, nil
    M.vehicle = nil
    readVehicle()
    -- always starts with the single vehicle: nobody changes all of them by accident
    M.setScope(M.id ~= nil and "vehicle" or "all")
    M.mx, M.my = -1000, -1000
    return true
end

local function leaveContext()
    local input = g_inputBinding
    if input ~= nil and input.currentContextName == M.CONTEXT then
        input:removeActionEventsByTarget(M)
        input:revertContext(true)
        if g_gui == nil or not g_gui:getIsGuiVisible() then
            input:setShowMouseCursor(false)
        end
    end
end

function M.close()
    if not M.isOpen then
        return
    end
    M.isOpen, M.suspended = false, false
    M.drag, M.hover = nil, nil
    leaveContext()
    S.saveIfDirty()
end

function M.update(dt)
    if not M.isOpen then
        if M.isReady then
            leaveContext()
        end
        return
    end
    if g_gui ~= nil and g_gui:getIsGuiVisible() then
        M.suspended = true
        M.drag = nil
        return
    end
    if g_inputBinding.currentContextName ~= M.CONTEXT then
        -- the game took the input (vehicle left, cutscene ...)
        M.close()
        return
    end
    if M.suspended then
        M.suspended = false
        g_inputBinding:setShowMouseCursor(true)
    end
    M.openTime = math.min(M.openTime + dt, M.FADE)
    M.alpha = 1 - (1 - M.openTime / M.FADE) ^ 3

    readVehicle()
    local m, e = M.meter, M.data ~= nil and M.data.engine or nil
    local on = e ~= nil and e.running
    m.running = on
    -- opacity of the smoke at the pipe like an opacity meter shows it
    m.soot = on and M.data.active and clamp(1 - math.exp(-M.OPACITY * e.soot), 0, 1) or 0
    m.rpm = on and e.rpm or 0
    m.load = on and e.load or 0
    m.boost = on and e.boost or 0
    M.traceTimer = M.traceTimer + dt
    local step = M.TRACE_TIME / M.TRACE
    while M.traceTimer >= step do
        M.traceTimer = M.traceTimer - step
        table.remove(M.trace, 1)
        table.insert(M.trace, m.soot)
    end
end

---------------------------------------------------------------------------------------------------
-- values
---------------------------------------------------------------------------------------------------
function M.getRows()
    local rows = {}
    for _, def in ipairs(S.DEFS) do
        if def.tab == S.TABS[M.tab] and (def.tab ~= "vehicle" or (def.perModel == true) == (M.scope == "vehicle")) then
            table.insert(rows, def)
        end
    end
    return rows
end

-- vehicle the values belong to, nil = all vehicles
local function getTarget()
    if M.scope == "vehicle" then
        return M.id, M.modelKey
    end
    return nil, nil
end

local function hasTarget()
    return M.scope == "all" or M.id ~= nil
end

local function getValue(def)
    local id, modelKey = getTarget()
    return S.get(def.name, id, modelKey)
end

local function isEnabled(def)
    return S.enabled and (not def.own or hasTarget())
end

local function format(def, value)
    if def.unit == "meter" then
        return string.format("%d m", value)
    end
    return string.format("%d %%", math.floor(value * 100 + 0.5))
end

function M.setValue(def, value)
    if isEnabled(def) then
        local id, modelKey = getTarget()
        S.set(def.name, value, id, modelKey, M.ids)
    end
end

function M.nudge(def, direction)
    local value = getValue(def)
    if def.kind == "switch" then
        M.setValue(def, direction > 0)
    elseif def.kind == "choice" then
        M.setValue(def, value + direction)
    else
        M.setValue(def, value + def.step * direction)
    end
end

local function setFromMouse(def, x)
    local x0, w = M.PAD, M.W - 2 * M.PAD
    M.setValue(def, lerp(def.min, def.max, clamp((x - x0) / w, 0, 1)))
end

function M.test()
    if M.data == nil or not M.data.engine.running or not M.data.active then
        M.message = {text = T("ps_testNeedsEngine"), time = g_time}
        return
    end
    M.data.engine.test = 0
end

local function setTab(i)
    M.tab = (i - 1) % #S.TABS + 1
    M.row, M.drag = nil, nil
end

function M.restoreDefaults()
    local id, modelKey = getTarget()
    if M.scope == "vehicle" then
        if id ~= nil then
            S.restoreVehicle(id, modelKey)
        end
        return
    end
    -- the values of single vehicles are gone for good: a second click has to confirm it
    if S.hasOwn(M.ids) and (M.confirmTime == nil or g_time - M.confirmTime > M.MESSAGE_TIME) then
        M.confirmTime = g_time
        M.message = {text = T("ps_confirmDefaults"), time = g_time}
        return
    end
    M.confirmTime, M.message = nil, nil
    S.restoreDefaults(M.ids)
end

local ACTIONS = {
    close = function() M.close() end,
    power = function() S.setEnabled(not S.enabled) end,
    test = function() M.test() end,
    defaults = function() M.restoreDefaults() end
}

---------------------------------------------------------------------------------------------------
-- input
---------------------------------------------------------------------------------------------------
local function hitAt(x, y)
    for i = #M.hits, 1, -1 do
        local h = M.hits[i]
        if x >= h.x and x <= h.x + h.w and y >= h.y and y <= h.y + h.h then
            return h
        end
    end
    return nil
end

function M.mouseEvent(posX, posY, isDown, isUp, button)
    if not M.isOpen or M.suspended then
        return
    end
    local x, y = D.toDesign(posX, posY)
    M.mx, M.my = x, y
    if M.drag ~= nil then
        setFromMouse(M.drag, x)
        if isUp and button == Input.MOUSE_BUTTON_LEFT then
            M.drag = nil
        end
        return
    end
    local h = hitAt(x, y)
    M.hover = h
    if not isDown or h == nil then
        return
    end
    if button == Input.MOUSE_BUTTON_LEFT then
        if h.action ~= nil then
            ACTIONS[h.action]()
        elseif h.preset ~= nil then
            if S.enabled and hasTarget() then
                local id, modelKey = getTarget()
                S.applyPreset(h.preset, id, modelKey, M.ids)
            end
        elseif h.scope ~= nil then
            if h.scope == "all" or M.id ~= nil then
                M.setScope(h.scope)
            end
        elseif h.tab ~= nil then
            setTab(h.tab)
        elseif h.reset ~= nil then
            M.setValue(h.reset, h.reset.default)
        elseif h.choice ~= nil then
            M.setValue(h.def, h.choice)
        elseif h.def ~= nil and isEnabled(h.def) then
            if h.def.kind == "switch" then
                M.setValue(h.def, not getValue(h.def))
            elseif h.def.kind == "slider" and y >= h.y + 24 then
                M.drag = h.def
                setFromMouse(h.def, x)
            end
        end
    elseif h.def ~= nil then
        if button == Input.MOUSE_BUTTON_RIGHT then
            M.setValue(h.def, h.def.default)
        elseif button == Input.MOUSE_BUTTON_WHEEL_UP then
            M.nudge(h.def, 1)
        elseif button == Input.MOUSE_BUTTON_WHEEL_DOWN then
            M.nudge(h.def, -1)
        end
    end
end

function M.keyEvent(unicode, sym, modifier, isDown)
    if not isDown or not M.isOpen or M.suspended then
        return
    end
    local rows = M.getRows()
    if sym == Input.KEY_esc then
        M.escapeTime = g_time or 0
        M.close()
    elseif sym == Input.KEY_tab then
        setTab(M.tab + 1)
        M.row = 1
    elseif sym == Input.KEY_down then
        M.row = M.row == nil and 1 or M.row % #rows + 1
        M.hover = nil
    elseif sym == Input.KEY_up then
        M.row = M.row == nil and #rows or (M.row - 2) % #rows + 1
        M.hover = nil
    elseif (sym == Input.KEY_left or sym == Input.KEY_right) and M.row ~= nil then
        M.nudge(rows[M.row], sym == Input.KEY_right and 1 or -1)
    end
end

---------------------------------------------------------------------------------------------------
-- drawing
---------------------------------------------------------------------------------------------------
local function hit(x, y, w, h, t)
    t.x, t.y, t.w, t.h = x, y, w, h
    table.insert(M.hits, t)
    return M.drag == nil and M.mx >= x and M.mx <= x + w and M.my >= y and M.my <= y + h
end

local function drawToggle(x, y, on, enabled)
    local C = M.C
    local a = enabled and 1 or 0.4
    D.round(x, y - 11, 42, 22, 11, on and C.amber or C.track, a)
    D.disc(on and x + 31 or x + 11, y, 8, on and C.ink or C.text, a)
end

local function drawHeader()
    local C, P = M.C, M.PAD
    D.image("header", M.W - 330, 0, 330, M.HEADER, C.white, 0.95)
    D.text(P, 33, 27, "ProSmoke", C.text, true)
    D.text(P + D.width(27, "ProSmoke ", true), 33, 27, "EVO", C.red, true)
    local name = PSUtil.getVehicleName(M.vehicle)
    D.textFit(P, 64, 15, name ~= "" and name or T("ps_noVehicle"), M.W - 190, C.muted)
    -- (the name is recorded in the row of the model as well)
    local hover = hit(M.W - 128, 18, 62, 32, {action = "power", help = "ps_help_power"})
    drawToggle(M.W - 118, 34, S.enabled, true)
    if hover then
        D.round(M.W - 128, 18, 62, 32, 16, C.hover)
    end
    hover = hit(M.W - 56, 18, 34, 32, {action = "close"})
    D.round(M.W - 56, 18, 34, 32, 8, hover and C.buttonHover or C.button)
    D.icon("close", M.W - 39, 34, 17, C.text)
end

local function drawMeter(y)
    local C, P, m = M.C, M.PAD, M.meter
    local cx, cw, ch = P + 118, M.W - 2 * P - 118, 92
    local opacity = math.floor(m.soot * 100 + 0.5)
    local number = tostring(opacity)
    D.text(P - 2, y + 34, 46, number, m.running and C.text or C.dim, true)
    D.text(P + 2 + D.width(46, number, true), y + 42, 19, "%", C.muted, true)
    D.textFit(P, y + 74, 14, T("ps_opacity"), 108, C.muted)
    -- the smoke of the last seconds against the evening sky
    D.image("sky", cx, y, cw, ch, C.white)
    local w, trace = cw / M.TRACE, M.trace
    for i = 1, M.TRACE do
        local t = trace[i]
        local s = 0.25 * (trace[i - 1] or t) + 0.5 * t + 0.25 * (trace[i + 1] or t)
        if s > 0.01 then
            local h, a = 3 + (ch - 20) * s, 0.25 + 0.70 * s
            local x = cx + (i - 1) * w
            D.rect(x, y + ch - h - 6, w, 3, C.soot, a * 0.25)
            D.rect(x, y + ch - h - 3, w, 3, C.soot, a * 0.60)
            D.rect(x, y + ch - h, w, h, C.soot, a)
        end
    end
    D.rect(cx, y + ch - 1.5, cw, 1.5, C.soot, 0.9)
    -- readouts
    local ry = y + ch + 24
    local items = {
        {T("ps_m_rpm"), string.format("%d", math.floor(m.rpm / 10 + 0.5) * 10)},
        {T("ps_m_load"), string.format("%d %%", math.floor(m.load * 100 + 0.5))},
        {T("ps_m_boost"), string.format("%d %%", math.floor(m.boost * 100 + 0.5))}
    }
    local iw = (M.W - 2 * P) / 3
    for i, item in ipairs(items) do
        local x = P + (i - 1) * iw
        local vw = D.width(15, item[2], true)
        local size, label = D.fit(14, item[1], iw - vw - 20)
        D.text(x, ry, size, label, C.muted)
        D.text(x + D.width(size, label) + 7, ry, 15, item[2], m.running and C.text or C.dim, true)
    end
end

-- which vehicles the values belong to, the dot marks a vehicle with values of its own
local function drawScope(y)
    local C, P = M.C, M.PAD
    local w = (M.W - 2 * P) * 0.5
    D.round(P, y, w * 2, 34, 9, C.track, 0.55)
    for i, scope in ipairs({"vehicle", "all"}) do
        local x = P + (i - 1) * w
        local on = M.scope == scope
        local a = (scope == "all" or M.id ~= nil) and 1 or 0.4
        local hover = hit(x, y, w, 34, {scope = scope, help = "ps_help_scope_" .. scope})
        if on or hover then
            D.round(x + 3, y + 3, w - 6, 28, 7, on and C.text or C.buttonHover, a)
        end
        D.textFit(x + w * 0.5, y + 17, 15, T("ps_scope_" .. scope), w - 52, on and C.ink or C.text, on, "center", a)
        if scope == "vehicle" and M.id ~= nil and S.vehicles[M.id] ~= nil then
            D.disc(x + 17, y + 17, 4.5, C.red)
        end
    end
end

local function drawPresets(y)
    local C, P = M.C, M.PAD
    local id, modelKey = getTarget()
    local active = S.getPreset(id, modelKey)
    local enabled = S.enabled and hasTarget()
    local gap = 6
    local w = (M.W - 2 * P - gap * (#S.PRESETS - 1)) / #S.PRESETS
    for i, p in ipairs(S.PRESETS) do
        local x = P + (i - 1) * (w + gap)
        local hover = hit(x, y, w, 38, {preset = p.name, help = "ps_help_preset_" .. p.name})
        local on = active == p.name
        D.round(x, y, w, 38, 8, on and C.amber or (hover and C.buttonHover or C.button), enabled and 1 or 0.45)
        D.textFit(x + w * 0.5, y + 19, 15, T("ps_preset_" .. p.name), w - 12, on and C.ink or C.text, on, "center", enabled and 1 or 0.45)
    end
end

local function drawTabs(y)
    local C, P = M.C, M.PAD
    local n = #S.TABS
    local w = (M.W - 2 * P) / n
    D.rect(P, y + M.TABS - 10, M.W - 2 * P, 1, C.line)
    for i, name in ipairs(S.TABS) do
        local x = P + (i - 1) * w
        local hover = hit(x, y, w, M.TABS - 10, {tab = i})
        local on = i == M.tab
        local color = on and C.amber or (hover and C.text or C.muted)
        D.icon(name, x + w * 0.5, y + 13, 21, color)
        D.textFit(x + w * 0.5, y + 34, 13.5, T("ps_tab_" .. name), w - 6, color, on, "center")
        if on then
            D.rect(x + 6, y + M.TABS - 11.5, w - 12, 2.5, C.amber)
        end
    end
end

local function drawRow(def, y, index)
    local C, P = M.C, M.PAD
    local enabled = isEnabled(def)
    local a = enabled and 1 or 0.38
    local value = getValue(def)
    local hover = hit(8, y, M.W - 16, M.ROW, {def = def, help = "ps_help_" .. def.name})
    local focus = M.drag == def or (M.drag == nil and (hover or (M.hover == nil and M.row == index)))
    if focus and enabled then
        D.round(8, y, M.W - 16, M.ROW - 2, 8, C.hover)
    end
    local right = M.W - P
    if def.kind == "switch" then
        D.textFit(P, y + M.ROW * 0.5 - 1, 16, T("ps_" .. def.name), M.W - 2 * P - 60, C.text, false, nil, a)
        drawToggle(right - 42, y + M.ROW * 0.5 - 1, value, enabled)
        return
    end
    if def.kind == "choice" then
        D.textFit(P, y + 13, 16, T("ps_" .. def.name), M.W - 2 * P, C.text, false, nil, a)
        local n, gap = #def.options, 4
        local w = (M.W - 2 * P - gap * (n - 1)) / n
        for i, key in ipairs(def.options) do
            local x = P + (i - 1) * (w + gap)
            local h = hit(x, y + 25, w, 22, {def = def, choice = i, help = "ps_help_" .. def.name})
            local on = value == i
            D.round(x, y + 25, w, 22, 6, on and C.amber or (h and C.buttonHover or C.button), a)
            D.textFit(x + w * 0.5, y + 36, 13.5, T(key), w - 8, on and C.ink or C.text, on, "center", a)
        end
        return
    end
    -- slider
    local text = format(def, value)
    D.text(right, y + 15, 16, text, C.text, true, "right", a)
    local vw = D.width(16, text, true)
    local room = M.W - 2 * P - vw - 34
    D.textFit(P, y + 15, 16, T("ps_" .. def.name), room, C.text, false, nil, a)
    local isDefault = math.abs(value - def.default) < def.step * 0.5
    if focus and enabled and not isDefault then
        local h = hit(right - vw - 30, y + 3, 24, 24, {reset = def, help = "ps_help_reset"})
        D.icon("reset", right - vw - 18, y + 15, 15, h and C.amberHover or C.muted)
    end
    local x0, w, ty = P, M.W - 2 * P, y + 37
    local k = clamp((value - def.min) / (def.max - def.min), 0, 1)
    local kd = clamp((def.default - def.min) / (def.max - def.min), 0, 1)
    D.round(x0, ty - 2, w, 4, 2, C.track, a)
    D.rect(x0 + w * kd - 1, ty - 6, 2, 12, C.track, a)
    if k > 0.005 then
        D.round(x0, ty - 2, w * k, 4, 2, focus and C.amberHover or C.amber, a)
    end
    D.disc(x0 + w * k, ty, M.drag == def and 9 or (focus and 8 or 7), C.text, a)
end

local function drawHelp(y)
    local C, P = M.C, M.PAD
    local text, color = nil, C.muted
    if M.message ~= nil and g_time - M.message.time < M.MESSAGE_TIME then
        text, color = M.message.text, C.amberHover
    elseif M.drag ~= nil then
        text = T("ps_help_" .. M.drag.name)
    elseif M.hover ~= nil and M.hover.help ~= nil then
        text = T(M.hover.help)
    elseif M.row ~= nil then
        local def = M.getRows()[M.row]
        text = def ~= nil and T("ps_help_" .. def.name) or nil
    end
    text = text or T("ps_hint")
    D.rect(P, y + 2, M.W - 2 * P, 1, C.line)
    for i, line in ipairs(D.wrap(14, text, M.W - 2 * P, 3)) do
        D.text(P, y + 1 + i * 17, 14, line, color)
    end
end

local function drawFooter(y)
    local C, P = M.C, M.PAD
    local w = M.W - 2 * P
    local w1 = w * 0.56
    local hover = hit(P, y, w1, 40, {action = "test", help = "ps_help_test"})
    D.round(P, y, w1, 40, 8, hover and C.amberHover or C.amber, S.enabled and 1 or 0.5)
    local label = T("ps_test")
    local size, text = D.fit(16, label, w1 - 52, true)
    local tw = D.width(size, text, true)
    local x = P + (w1 - tw - 24) * 0.5
    D.icon("play", x + 8, y + 20, 16, C.ink)
    D.text(x + 24, y + 20, size, text, C.ink, true)
    hover = hit(P + w1 + 8, y, w - w1 - 8, 40, {action = "defaults", help = M.scope == "all" and "ps_help_defaults" or "ps_help_defaults_vehicle"})
    D.round(P + w1 + 8, y, w - w1 - 8, 40, 8, hover and C.buttonHover or C.button)
    D.textFit(P + w1 + 8 + (w - w1 - 8) * 0.5, y + 20, 15, T("ps_defaults"), w - w1 - 28, C.text, false, "center")
    local sw = D.width(13, "RacheT", true)
    local nw = D.width(13, "13", true)
    D.text(M.W - P - nw - sw, y + 60, 13, "RacheT", C.muted, true)
    D.text(M.W - P - nw, y + 60, 13, "13", C.red, true)
    D.textFit(P, y + 60, 12.5, T("ps_keys"), w - sw - nw - 16, C.dim)
end

function M.draw()
    if not M.isOpen or M.suspended or (g_gui ~= nil and g_gui:getIsGuiVisible()) then
        return
    end
    local ux, uy = D.unit()
    M.hits = {}
    D.setOrigin(1 / ux - M.W - M.MARGIN + (1 - M.alpha) * 18, (1 / uy - M.H) * 0.5, M.alpha)
    local C = M.C
    D.image("shadow", -34, -34, M.W + 68, M.H + 68, C.white, 0.75)
    D.round(0, 0, M.W, M.H, 16, C.panel)
    drawHeader()
    local y = M.HEADER
    drawMeter(y)
    y = y + M.METER
    drawScope(y)
    y = y + M.SCOPE
    drawPresets(y)
    y = y + M.PRESETS - 16
    drawTabs(y)
    y = y + M.TABS
    local rows = M.getRows()
    for i, def in ipairs(rows) do
        drawRow(def, y + (i - 1) * M.ROW, i)
    end
    if M.scope == "vehicle" and S.TABS[M.tab] == "video" then
        D.textFit(M.PAD, y + #rows * M.ROW + 16, 14, T("ps_noteVideo"), M.W - 2 * M.PAD, C.amber)
    end
    drawHelp(M.H - M.FOOTER - M.HELP + 6)
    drawFooter(M.H - M.FOOTER + 6)
end

---------------------------------------------------------------------------------------------------
-- key of the menu, on foot and in vehicles
---------------------------------------------------------------------------------------------------
if not PSUtil.isDedicatedServer() and PlayerInputComponent ~= nil and type(PlayerInputComponent.registerGlobalPlayerActionEvents) == "function" then
    local target = {}
    PlayerInputComponent.registerGlobalPlayerActionEvents = Utils.appendedFunction(PlayerInputComponent.registerGlobalPlayerActionEvents, function()
        if InputAction.PROSMOKE_MENU == nil or not M.isReady then
            return
        end
        g_inputBinding:removeActionEventsByTarget(target)
        local _, id = g_inputBinding:registerActionEvent(InputAction.PROSMOKE_MENU, target, M.onToggleAction, false, true, false, true)
        if id ~= nil then
            g_inputBinding:setActionEventTextPriority(id, GS_PRIO_VERY_LOW)
            g_inputBinding:setActionEventText(id, T("input_PROSMOKE_MENU"))
        end
    end)
end
