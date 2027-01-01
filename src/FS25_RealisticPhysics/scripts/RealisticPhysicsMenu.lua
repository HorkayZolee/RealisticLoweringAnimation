-- Realistic Physics (FS25) - JATEKON BELULI BEALLITAS (Esc -> Beallitasok -> Altalanos): "Realistic Physics" szekcio
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- MIT CSINAL
-- Az Esc -> Beallitasok -> Altalanos oldalon uj szekciot ad: "Realistic Physics":
--   Tapadas mod:  Gyari / Realisztikus / Egyeni
--     Gyari:        a mod a gumi tapadasahoz nem nyul (a jatek sajat tapadasa hat)
--     Realisztikus: a jatek gyari tapadasa talajonkent FIX, elore beallitott szazalekokkal modosul (ut 75, kemeny 75, szanto 80, sar 40, homok 70, fu 80, ho 100, nedves 80); a lenti sorok ilyenkor csak kijelzik
--     Egyeni:       ugyanez, de a lenti szazalekokat a jatekos allitja
--   Tapadas: ut (%), kemeny talaj (%), szanto (%), sar (%), homok (%), fu (%), ho (%), nedves talaj (%)  -  30..150% (5%-os lepes), 100% = gyari; csak az Egyeni modban allithatok
--     (a nedves %: a talaj nedvessegevel aranyosan hat: szaraz = nincs hatas, teljesen nedves = a beallitott %)
--   ABS: be / ki (billentyuzetes jatekosoknak; mindenki a sajat gepen allitja, nem csak a host)
-- Az Egyeni mod szazalekai a Gyari / Realisztikus modban is elmentodnek (az Egyenire kapcsolva ervenyesek).
-- A beallitas globalis, es a Settings fajl U.grip ertekeinel erosebb: a valasztas a felhasznalo modSettings mappajaba mentodik
-- (modSettings/FS25_RealisticPhysics/settings.xml). Tobbjatekosban a tapadast a szerver (host) vagy a bejelentkezett ADMIN allithatja
-- (dedikalt szerveren: Tobbjatekos attekintes -> Admin bejelentkezes). A kliens a valtoztatast halozati esemenyben kuldi a szervernek, az
-- ellenorzi az admin-jogot, ervenyesiti, a SAJAT modSettings mappajaba menti, es mindenkinek szetkuldi; a csatlakozo jatekos megkapja az aktualis
-- allast, a kliens menuje ezt mutatja (a szervertol kapott ertek NEM kerul a kliens sajat fajljaba). Az ABS kliensenkent sajat.
-- Technika: a jatek egy meglevo be/ki listajat (a hang-beallitasok egyiket) klonozza, es sajat szoveget / visszahivast kot ra.
---------------------------------------------------------------------
RealisticPhysicsMenu = {}

local MOD_NAME = g_currentModName or "FS25_RealisticPhysics"
local PREFIX = "rsMenu"

local PCT_MIN, PCT_MAX, PCT_STEP = 30, 150, 5
local PCT_COUNT = (PCT_MAX - PCT_MIN) / PCT_STEP + 1

-- A szazalek-soroknak: kulcs (a grip.pct tablaban), l10n szoveg, tartalek szoveg, visszahivas neve
local PCT_ROWS = {
    {key = "road", label = "rs_menu_pct_road", labelFb = "Grip: road (%)", tip = "rs_menu_pct_road_tip",
     tipFb = "Percentage of the factory grip on road. Editable in Custom mode only. 100% = factory.", cb = "onRoadChanged"},
    {key = "hard", label = "rs_menu_pct_hard", labelFb = "Grip: hard ground (%)", tip = "rs_menu_pct_hard_tip",
     tipFb = "Percentage of the factory grip on hard ground. Editable in Custom mode only. 100% = factory.", cb = "onHardChanged"},
    {key = "field", label = "rs_menu_pct_field", labelFb = "Grip: field (%)", tip = "rs_menu_pct_field_tip",
     tipFb = "Percentage of the factory grip on fields. Editable in Custom mode only. 100% = factory.", cb = "onFieldChanged"},
    {key = "mud", label = "rs_menu_pct_mud", labelFb = "Grip: mud (%)", tip = "rs_menu_pct_mud_tip",
     tipFb = "Percentage of the factory grip on painted mud ground. Editable in Custom mode only. 100% = factory.", cb = "onMudChanged"},
    {key = "sand", label = "rs_menu_pct_sand", labelFb = "Grip: sand (%)", tip = "rs_menu_pct_sand_tip",
     tipFb = "Percentage of the factory grip on painted sand ground. Editable in Custom mode only. 100% = factory.", cb = "onSandChanged"},
    {key = "grass", label = "rs_menu_pct_grass", labelFb = "Grip: grass (%)", tip = "rs_menu_pct_grass_tip",
     tipFb = "Percentage of the factory grip on painted grass ground. Editable in Custom mode only. 100% = factory.", cb = "onGrassChanged"},
    {key = "snow", label = "rs_menu_pct_snow", labelFb = "Grip: snow (%)", tip = "rs_menu_pct_snow_tip",
     tipFb = "Percentage of the factory grip on snow. Editable in Custom mode only. 100% = factory.", cb = "onSnowChanged"},
    {key = "wet", label = "rs_menu_pct_wet", labelFb = "Grip: wet ground (%)", tip = "rs_menu_pct_wet_tip",
     tipFb = "Extra grip change on wet ground (rain). Scales with the wetness: dry = no effect, fully wet = this percentage. 100% = factory.", cb = "onWetChanged"},
}

local function text(key, fallback)
    local ok, has = pcall(function()
        return g_i18n ~= nil and g_i18n:hasText(key)
    end)
    if ok and has then
        local ok2, s = pcall(g_i18n.getText, g_i18n, key)
        if ok2 and type(s) == "string" and s ~= "" then
            return s
        end
    end
    return fallback
end

local function settingsPath()
    local base = getUserProfileAppPath ~= nil and getUserProfileAppPath() or nil
    if base == nil then
        return nil
    end
    return base .. "modSettings/" .. MOD_NAME .. "/settings.xml", base .. "modSettings/" .. MOD_NAME .. "/"
end

local function G()
    return RealisticPhysics.grip
end

local function pctToState(pct)
    return math.max(1, math.min(PCT_COUNT, math.floor((pct - PCT_MIN) / PCT_STEP + 0.5) + 1))
end

local function stateToPct(state)
    return PCT_MIN + (state - 1) * PCT_STEP
end

---------------------------------------------------------------------
-- MENTES / BETOLTES
---------------------------------------------------------------------
-- Egyjatekos / host / dedikalt szerver: true. Csatlakozott kliens (tobbjatekos): false
local function isServer()
    local s = true
    pcall(function()
        s = g_currentMission == nil or g_currentMission:getIsServer()
    end)
    return s
end

-- A tapadas-beallitas pillanatkepe: mode (1 Gyari / 2 Realisztikus / 3 Egyeni) + az Egyeni mod szazalekai
local function gripSnapshot()
    local g = G()
    if g == nil then
        return nil
    end
    local snap = {mode = g.real and (g.custom and 3 or 2) or 1, pct = {}}
    for _, row in ipairs(PCT_ROWS) do
        snap.pct[row.key] = tonumber(g.pct[row.key]) or 100
    end
    return snap
end

-- A SAJAT (helyi) beallitas: csatlakozott kliensen a szervertol kapott tapadas nem kerul a sajat fajlba, ezert a betoltott ertek pillanatkepet mentjuk
local localSnap = nil

local function saveSettings()
    local path, dir = settingsPath()
    if path == nil or G() == nil then
        return
    end
    local snap
    if not isServer() and localSnap ~= nil then
        snap = localSnap
    else
        snap = gripSnapshot()
        localSnap = snap
    end
    pcall(function()
        createFolder(dir)
        local xml = createXMLFile("rsSettings", path, "rsSettings")
        if xml ~= nil and xml ~= 0 then
            setXMLInt(xml, "rsSettings.grip#mode", snap.mode)
            setXMLBool(xml, "rsSettings.grip#real", snap.mode >= 2)
            if RealisticPhysics.abs ~= nil then
                setXMLBool(xml, "rsSettings.abs#enabled", RealisticPhysics.abs.enabled == true)
            end
            for _, row in ipairs(PCT_ROWS) do
                setXMLInt(xml, "rsSettings.grip#" .. row.key, math.floor((tonumber(snap.pct[row.key]) or 100) + 0.5))
            end
            saveXMLFile(xml)
            delete(xml)
        end
    end)
end

local function loadSettings()
    local path = settingsPath()
    local g = G()
    if path == nil or g == nil then
        return
    end
    pcall(function()
        if fileExists(path) then
            local xml = loadXMLFile("rsSettings", path)
            if xml ~= nil and xml ~= 0 then
                local real = getXMLBool(xml, "rsSettings.grip#real")
                local mode = getXMLInt(xml, "rsSettings.grip#mode")
                local absOn = getXMLBool(xml, "rsSettings.abs#enabled")
                local vals = {}
                for _, row in ipairs(PCT_ROWS) do
                    vals[row.key] = getXMLInt(xml, "rsSettings.grip#" .. row.key)
                end
                delete(xml)
                for key, v in pairs(vals) do
                    if v ~= nil and RealisticPhysics.setGripPct ~= nil then
                        RealisticPhysics.setGripPct(key, v)
                    end
                end
                if mode == nil and real ~= nil then
                    -- regi mentes (mod nelkul): kikapcsolva = Gyari; bekapcsolva = Realisztikus, de ha a mentett szazalekok elternek a fix Realisztikustol, Egyeni
                    mode = 1
                    if real then
                        mode = 2
                        for key, pv in pairs(g.preset or {}) do
                            if vals[key] ~= nil and vals[key] ~= pv then
                                mode = 3
                            end
                        end
                    end
                end
                if mode ~= nil and mode >= 1 and mode <= 3 then
                    g.real = mode >= 2
                    g.custom = mode >= 3
                    local P = RealisticPhysics.getGripPct ~= nil and RealisticPhysics.getGripPct() or g.pct
                    print(("RealisticPhysics: tapadas mod a jatek beallitasaibol: %s | ut %d%%, kemeny %d%%, szanto %d%%, sar %d%%, homok %d%%, fu %d%%, ho %d%%, nedves %d%%"):format(
                        mode == 1 and "GYARI" or (mode == 2 and "REALISZTIKUS" or "EGYENI"), P.road, P.hard, P.field, P.mud or 100, P.sand or 100, P.grass or 100, P.snow, P.wet or 100))
                end
                if absOn ~= nil and RealisticPhysics.abs ~= nil then
                    RealisticPhysics.abs.enabled = absOn
                    print("RealisticPhysics: ABS a jatek beallitasaibol: " .. (absOn and "BE" or "KI"))
                end
            end
        end
    end)
end
loadSettings()
localSnap = gripSnapshot()

---------------------------------------------------------------------
-- MENU
---------------------------------------------------------------------
-- Allithatja-e a tapadast: az egyjatekos / host / dedikalt szerver, vagy a bejelentkezett admin kliens
local function canEdit()
    if isServer() then
        return true
    end
    local ok, admin = pcall(function()
        return g_currentMission ~= nil and g_currentMission.isMasterUser == true
    end)
    return ok and admin == true
end

local function findControl(page, id)
    for _, control in ipairs(page.controlsList or {}) do
        if control ~= nil then
            if control.id == id then
                return control
            end
            if control.id == id .. "Box" and control.elements ~= nil then
                local opt = control.elements[1]
                if opt ~= nil and opt.id == id then
                    return opt
                end
            end
        end
    end
    return nil
end

local function focusIds(control)
    pcall(function()
        FocusManager:loadElementFromCustomValues(control)
    end)
end

local menu = {installed = false, failed = false, modeElement = nil, pctElements = {}, absElement = nil}
RealisticPhysicsMenu.menu = menu

---------------------------------------------------------------------
-- HALOZAT (tobbjatekos): a tapadas-beallitas (mod + az Egyeni mod szazalekai) szinkronja
--   KIND_SET:     a beallitas - kliens -> szerver: ADMIN kerese (a szerver ellenorzi); szerver -> kliens(ek): az ervenyes allapot
--   KIND_REQUEST: a kliens elkeri az aktualis allast (a szerver visszakuldi)
-- Dedikalt szerveren a kliens igy allithat (admin bejelentkezes utan); a szerver menti a SAJAT modSettings fajljaba.
---------------------------------------------------------------------
RealisticPhysicsGripEvent = {}
local GripEvent_mt = nil
if Class ~= nil and Event ~= nil and InitEventClass ~= nil then
    GripEvent_mt = Class(RealisticPhysicsGripEvent, Event)
    InitEventClass(RealisticPhysicsGripEvent, "RealisticPhysicsGripEvent")
end

local KIND_SET, KIND_REQUEST = 0, 1

function RealisticPhysicsGripEvent.emptyNew()
    return Event.new(GripEvent_mt)
end

function RealisticPhysicsGripEvent.new(kind, snap)
    local self = RealisticPhysicsGripEvent.emptyNew()
    self.kind, self.snap = kind, snap
    return self
end

function RealisticPhysicsGripEvent:writeStream(streamId, connection)
    streamWriteUIntN(streamId, self.kind, 2)
    if self.kind == KIND_SET then
        local snap = self.snap
        streamWriteUIntN(streamId, math.max(1, math.min(3, snap.mode)), 2)
        for _, row in ipairs(PCT_ROWS) do
            streamWriteUIntN(streamId, math.max(0, math.min(511, math.floor((tonumber(snap.pct[row.key]) or 100) + 0.5))), 9)
        end
    end
end

function RealisticPhysicsGripEvent:readStream(streamId, connection)
    self.kind = streamReadUIntN(streamId, 2)
    if self.kind == KIND_SET then
        local snap = {mode = streamReadUIntN(streamId, 2), pct = {}}
        for _, row in ipairs(PCT_ROWS) do
            snap.pct[row.key] = streamReadUIntN(streamId, 9)
        end
        self.snap = snap
    end
    self:run(connection)
end

-- Az allapot alkalmazasa (a szazalekok, majd a mod)
local function applySnap(snap)
    if snap == nil or RealisticPhysics.setGripMode == nil or RealisticPhysics.setGripPct == nil then
        return
    end
    for key, v in pairs(snap.pct or {}) do
        RealisticPhysics.setGripPct(key, v)
    end
    RealisticPhysics.setGripMode(math.max(1, math.min(3, math.floor(tonumber(snap.mode) or 1))))
end

-- A szerver oldalan: admin-e a kuldo kapcsolat (vagy a host sajat kapcsolata)
local function isAdminConnection(connection)
    local ok, res = pcall(function()
        if connection.getIsLocal ~= nil and connection:getIsLocal() then
            return true
        end
        local um = g_currentMission ~= nil and g_currentMission.userManager or nil
        if um == nil then
            return false
        end
        if um.getUserByConnection ~= nil then
            local user = um:getUserByConnection(connection)
            if user ~= nil and user.getIsMasterUser ~= nil then
                return user:getIsMasterUser() == true
            end
        end
        if um.getIsConnectionMasterUser ~= nil then
            return um:getIsConnectionMasterUser(connection) == true
        end
        return false
    end)
    return ok and res == true
end

-- Kliens -> szerver
local function sendToServer(kind, snap)
    if GripEvent_mt == nil then
        return
    end
    pcall(function()
        local conn = g_client ~= nil and g_client:getServerConnection() or nil
        if conn ~= nil then
            conn:sendEvent(RealisticPhysicsGripEvent.new(kind, snap))
        end
    end)
end

-- Szerver -> minden kliens (egyjatekos modban nincs kinek)
local function broadcastState()
    if g_server == nil or GripEvent_mt == nil then
        return
    end
    local m = g_currentMission
    local info = m ~= nil and m.missionDynamicInfo or nil
    if info ~= nil and info.isMultiplayer == false then
        return
    end
    pcall(function()
        g_server:broadcastEvent(RealisticPhysicsGripEvent.new(KIND_SET, gripSnapshot()), false)
    end)
end

function RealisticPhysicsGripEvent:run(connection)
    local fromClient = connection ~= nil and connection.getIsServer ~= nil and not connection:getIsServer()
    if fromClient then
        -- a szerver kapta egy klienstol
        if self.kind == KIND_SET then
            if isAdminConnection(connection) then
                applySnap(self.snap)
                saveSettings()
                broadcastState()
                print(("RealisticPhysics: tapadas-beallitas egy admintol: %s"):format(
                    self.snap.mode == 1 and "GYARI" or (self.snap.mode == 2 and "REALISZTIKUS" or "EGYENI")))
            else
                print("RealisticPhysics: a tapadas-beallitast nem admin kuldte, elutasitva")
                pcall(function()
                    connection:sendEvent(RealisticPhysicsGripEvent.new(KIND_SET, gripSnapshot()))     -- a kuldo menuje visszaall a valodi allasra
                end)
            end
        elseif self.kind == KIND_REQUEST then
            pcall(function()
                connection:sendEvent(RealisticPhysicsGripEvent.new(KIND_SET, gripSnapshot()))
            end)
        end
        return
    end
    -- a kliens kapta a szerverrol
    if isServer() then
        return
    end
    if self.kind == KIND_SET and self.snap ~= nil then
        applySnap(self.snap)
        pcall(menu.refresh, menu)
    end
end

-- Csatlakozaskor a szerver elkuldi az aktualis allast az uj kliensnek (a jatek sendInitialClientState-jenek vegere fuzve; a hivott fuggveny
-- minden script-betoltesnel az ujra mutat)
RealisticPhysics.gripSendInitial = function(connection)
    if connection == nil or g_server == nil or GripEvent_mt == nil then
        return
    end
    pcall(function()
        connection:sendEvent(RealisticPhysicsGripEvent.new(KIND_SET, gripSnapshot()))
    end)
end
if FSBaseMission ~= nil and FSBaseMission.sendInitialClientState ~= nil then
    if not FSBaseMission.rsGripSyncHooked then
        FSBaseMission.rsGripSyncHooked = true
        FSBaseMission.sendInitialClientState = Utils.appendedFunction(FSBaseMission.sendInitialClientState, function(self, connection, user, farm)
            if RealisticPhysics ~= nil and RealisticPhysics.gripSendInitial ~= nil then
                RealisticPhysics.gripSendInitial(connection)
            end
        end)
    end
else
    print("RealisticPhysics: FIGYELEM: az FSBaseMission.sendInitialClientState nem erheto el, a tapadas-beallitas csak a menu megnyitasakor szinkronizalodik")
end

-- Valtoztatas utan: szerveren / hoston ment + szetkuld; admin kliensen elkuldi a szervernek (a szerver ment es szetkuld)
local function commitGrip()
    if isServer() then
        saveSettings()
        broadcastState()
    else
        sendToServer(KIND_SET, gripSnapshot())
    end
end

-- Egy beallitas-sor (cimke + lista) klonozasa a jatek egy meglevo soraibol
local function addOption(page, layout, template, id, labelText, tipText, texts, callbackName)
    local opt = findControl(page, id)
    if opt == nil then
        local box = template:clone(layout)
        box.id = id .. "Box"
        opt = box.elements[1]
        opt.id = id
        local label = box.elements[2]
        if label ~= nil then
            label:setText(labelText)
        end
        local tip = opt.elements[1]
        if tip ~= nil then
            tip:setText(tipText)
        end
        focusIds(box)
        table.insert(page.controlsList, box)
    end
    opt.target = menu
    opt:setCallback("onClickCallback", callbackName)
    opt:setTexts(texts)
    return opt
end

function menu:install()
    if self.installed then
        return true
    end
    local ok, err = pcall(function()
        local inGameMenu = g_gui ~= nil and g_gui.screenControllers ~= nil and g_gui.screenControllers[InGameMenu] or nil
        if inGameMenu == nil or inGameMenu.pageSettings == nil then
            return
        end
        local page = inGameMenu.pageSettings
        local layout = page.generalSettingsLayout
        if layout == nil then
            return
        end
        page.controlsList = page.controlsList or {}
        local template = page.multiVolumeVoiceBox or page.soundVolumeEnvironmentBox
        if template == nil or template.clone == nil then
            return
        end
        pcall(function()
            FocusManager:setGui("ingameMenuSettings")
        end)

        local headerId = PREFIX .. "_header"
        if findControl(page, headerId) == nil then
            for _, element in ipairs(layout.elements) do
                if element.name == "sectionHeader" and element.clone ~= nil then
                    local header = element:clone(layout)
                    header.id = headerId
                    header:setText(text("rs_menu_title", "Realistic Physics"))
                    focusIds(header)
                    table.insert(page.controlsList, header)
                    break
                end
            end
        end

        self.modeElement = addOption(page, layout, template, PREFIX .. "_gripMode",
            text("rs_menu_mode", "Grip mode"),
            text("rs_menu_mode_tip", "Factory: the game's own grip, the mod does not change it. Realistic: the factory grip is scaled per ground type with fixed percentages. Custom: the same, but you set the percentages below."),
            {text("rs_menu_mode_factory", "Factory"), text("rs_menu_mode_real", "Realistic"), text("rs_menu_mode_custom", "Custom")}, "onModeChanged")

        local texts = {}
        for pct = PCT_MIN, PCT_MAX, PCT_STEP do
            texts[#texts + 1] = ("%d%%"):format(pct)
        end
        self.pctElements = {}
        for _, row in ipairs(PCT_ROWS) do
            self.pctElements[row.key] = addOption(page, layout, template, PREFIX .. "_pct_" .. row.key,
                text(row.label, row.labelFb), text(row.tip, row.tipFb), texts, row.cb)
        end
        self.absElement = addOption(page, layout, template, PREFIX .. "_abs",
            text("rs_menu_abs", "ABS"),
            text("rs_menu_abs_tip", "Anti-lock braking for keyboard players: the wheels do not lock up when braking. Off: the game's own braking."),
            {text("rs_menu_off", "Off"), text("rs_menu_on", "On")}, "onAbsChanged")
        layout:invalidateLayout()
        self.installed = true
    end)
    if not ok then
        print("[RealisticPhysics] hiba a jatek-beallitasi menu letrehozasakor: " .. tostring(err))
        self.failed = true
    end
    if self.installed then
        print("[RealisticPhysics] jatek-beallitasi menu letrehozva (Altalanos oldal)")
        self:refresh()
    end
    return self.installed
end

function menu:refresh()
    local g = G()
    if not self.installed or self.modeElement == nil or g == nil then
        return
    end
    pcall(function()
        local server = canEdit()
        local P = RealisticPhysics.getGripPct ~= nil and RealisticPhysics.getGripPct() or g.pct
        self.modeElement:setState(g.real and (g.custom and 3 or 2) or 1)
        self.modeElement:setDisabled(not server)
        for key, el in pairs(self.pctElements) do
            el:setState(pctToState(tonumber(P[key]) or 100))
            local mudOff = RealisticPhysics.gripYieldsPct ~= nil and RealisticPhysics.gripYieldsPct(key)   -- nedves / ho / szanto: a Mud System veszi at
            el:setDisabled(not server or not (g.real and g.custom) or mudOff == true)     -- csak az Egyeni modban allithato
        end
        if self.absElement ~= nil and RealisticPhysics.abs ~= nil then
            self.absElement:setState(RealisticPhysics.abs.enabled and 2 or 1)
        end
    end)
end

function menu:onModeChanged(state, element)
    if RealisticPhysics.setGripMode == nil then
        return
    end
    if not canEdit() then
        self:refresh()       -- nem admin: vissza a kijelzett ertekre
        return
    end
    RealisticPhysics.setGripMode(state)
    commitGrip()
    self:refresh()       -- a szazalek-sorok: Egyeni = szerkesztheto, Realisztikus = a fix ertekeket mutatjak
end

function menu:onAbsChanged(state, element)
    if RealisticPhysics.abs == nil then
        return
    end
    RealisticPhysics.abs.enabled = (state == 2)
    saveSettings()
end

local function onPct(key, state)
    local g = G()
    if RealisticPhysics.setGripPct == nil or g == nil then
        return
    end
    if not (g.real and g.custom) or not canEdit() then
        menu:refresh()       -- csak az Egyeni modban (es szerveren / adminnak) allithato: vissza a kijelzett ertekre
        return
    end
    RealisticPhysics.setGripPct(key, stateToPct(state))
    commitGrip()
end

function menu:onRoadChanged(state, element)
    onPct("road", state)
end

function menu:onHardChanged(state, element)
    onPct("hard", state)
end

function menu:onFieldChanged(state, element)
    onPct("field", state)
end

function menu:onMudChanged(state, element)
    onPct("mud", state)
end

function menu:onSandChanged(state, element)
    onPct("sand", state)
end

function menu:onGrassChanged(state, element)
    onPct("grass", state)
end

function menu:onSnowChanged(state, element)
    onPct("snow", state)
end

function menu:onWetChanged(state, element)
    onPct("wet", state)
end

-- a jatek beallitas-oldalanak megnyitasakor (egyszer, a mentesek kozott is megmarado osztalyra)
if InGameMenuSettingsFrame ~= nil and InGameMenuSettingsFrame.onFrameOpen ~= nil then
    InGameMenuSettingsFrame.rsMenuInstance = menu         -- az ujratoltott script uj peldanyra mutat
    if not InGameMenuSettingsFrame.rsMenuHooked then
        InGameMenuSettingsFrame.rsMenuHooked = true
        InGameMenuSettingsFrame.onFrameOpen = Utils.prependedFunction(InGameMenuSettingsFrame.onFrameOpen, function()
            local m = InGameMenuSettingsFrame.rsMenuInstance
            if not isServer() then
                sendToServer(KIND_REQUEST)          -- kliens: az aktualis tapadas-beallitas kerese a szerverrol (a valasz frissiti a menut)
            end
            if m ~= nil then
                if not m.installed and not m.failed then
                    pcall(m.install, m)
                else
                    pcall(m.refresh, m)
                end
            end
        end)
    end
else
    print("RealisticPhysics: FIGYELEM: az InGameMenuSettingsFrame nem erheto el, a jatek-beallitasi menupont nem aktiv")
end

-- minden palyabetoltesnel ujra felepul (az oldal ujra letrejohet)
local listener = {}
function listener:loadMap()
    menu.installed, menu.failed, menu.modeElement, menu.pctElements, menu.absElement = false, false, nil, {}, nil
end
if addModEventListener ~= nil then
    addModEventListener(listener)
end
