-- Realistic Physics (FS25) - GUMINYOMAS (alacsony / kozepes / magas): MINDEN motoros gep (traktor, kombajn, rakodo, erdeszeti gep, teherauto, auto...) kerekeinek rugoja, csillapitasa es tapadasa, gombnyomasra
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- MIT CSINAL
-- Minden motoros gepben (allMotorized; a lanctalpas gepek kivetelevel: skipTracks) egy gombbal (alapbol bal Alt + T, a beallitasokban atallithato) korbe lehet leptetni a GUMINYOMAS harom fokozatat:
--   alacsony (1)  puha gumi: a rugo x mult[1] (alapbol 0.9 = -10%), a csillapitas erteke + damper[1] (alapbol -2), a tapadas x grip[1] (alapbol 1.3 = +30%), a gep 5,5 cm-rel lejjebb ul es a gumi laposabb (lower[1])
--   kozepes (2)   a gep 3 cm-rel lejjebb ul (lower[2]), a csillapitas es a tapadas valtozatlan - ez az alap
--   magas (3)     kemeny gumi (a mod alap-magassaga, lower[3] = 0): a rugo x mult[3] (alapbol 1.1 = +10%), a csillapitas + damper[3] (alapbol +2), a tapadas x grip[3] (alapbol 0.9 = -10%)
-- A MAGASSAGOT a kerek fizikai sugaranak csokkentesevel allitjuk: a gep teste lejjebb ul, a kerekek a talajon maradnak, a gumi vele latvanyosan laposodik.
-- A lapulas a kerek meretehez igazodik: a gep legnagyobb kereke kapja a lower ertekeit, a kisebbek arányosan kevesebbet (sizeBased), es egy kerek sosem lapulhat tobbet, mint a
-- SAJAT sugaranak maxRadiusRatio-szorosa (alapbol 6,5%: a nagy traktor-kereken nem kotott, a kis kerekeknel - minirakodo, targonca, auto - kevesebb a lapulas).
-- A kerek RUGOJA fokozatonkent kicsit valtozik (mult: alacsony -10%, kozepes valtozatlan, magas +10%); a gep lejjebb ulese (lower) ettol fuggetlen, nem fugg a tomegtol.
-- A CSILLAPITAS a mod damper-szakaszanak "value" ertekehez (alapbol 6) kepest valtozik: alacsony 4, kozepes 6, magas 8. A kerek tobbi csillapitas-mezoje
-- (relaxation high, compression low / high) a jatek szabalya szerint aranyosan kovet. Csak a kerekeket erinti (a kabin- es uleshuzast nem).
-- A TAPADAS a valos (g-ben mert) csucs-tapadast valtoztatja a megadott aranyban (a mod grip-szakaszanak korlatja UTAN): az alacsony nyomas tobb, a magas
-- kevesebb tapadast ad. A jatek tapadas-gorbeje (mu ~ fs^k) miatt a surlodasi szorzot a megfelelo hatvanyra emeljuk (grip.k).
-- A szorzok a jatek sajat szorzoin (WheelPhysics.updateBase / updateTireFriction) mennek at, a legutolso lepesben, igy minden mas modul (Gepek,
-- Hidraulikus futomu, Csillapitas...) beallitasa UTAN, azokat nem irja felul. Csak a vezetett gepre hat (nem a csatolt munkagepekre).
-- A valasztas jarmunkent mentodik (a mentesben) es tobbjatekosban szinkronizalodik: a gomb egy eseményt kuld a szervernek, az atirja, es mindenkinek
-- visszakuldi; a csatlakozo jatekos a jarmu betoltesekor megkapja.
-- MUD SYSTEM PHYSICS (FS25_MudSystemPhysics): az is a kerek sugarat irja (sarban sullyedes), es folyamatosan visszaallitja az eredetire. Ha az o kozos sugar-osszegzoje
-- (_G.__MudRadiusCombiner) jelen van, a lapulast az o "tp" csatornajan adjuk at (wp.__tpOrigRadius / wp.__tpDesiredRadius), az o apply()-ja pedig a csatornak KISEBBIKET irja:
-- a sar-sullyedes es a guminyomas igy egyetlen sugarba szamolodik, nem irjak felul egymast. Ha nincs jelen (vagy mudCompat = false), a regi, kozvetlen irast hasznaljuk.
-- Konzol: rsTyrePressure [1|2|3|alacsony|kozepes|magas]  (a vezetett jarmure)
---------------------------------------------------------------------
RealisticPhysics.tyrePressure = {
    enabled = true,
    groups = {"TRACTORS", "HARVESTERS"},   -- a jarmu-csoportok (lasd groups szakasz), amelyeken a gomb MINDENKEPP elerheto (ezek a lanctalpas gepeken is)
    allMotorized = true,                    -- true: minden MOTOROS jarmun elerheto (rakodo, erdeszeti gep, teherauto, auto, onjaro permetezo...), nem csak a groups csoportokon; false: csak a groups
    excludeCategories = {"CARS", "TRUCKS", "MOTORBIKES"},   -- ezeken a bolti kategoriakon NINCS guminyomas (a groups-t is felulirja): alapbol az autok, a kamionok es a motorok. Ures lista = nincs kivetel
    skipTracks = true,                      -- allMotorized eseten: a lanctalpas gepeken (CRAWLER kerek) nem; a groups csoportok lanctalpasai valtozatlanul megkapjak
    maxRadiusRatio = 0.065,                 -- egy kerek legfeljebb a sajat sugaranak ennyiszerese lehet lapos (0 = nincs korlat): kis keréknel (minirakodo, targonca, auto) kevesebb a lapulas
    mudCompat = true,                       -- true: ha a Mud System Physics mod is be van toltve, a lapulast az o kozos sugar-osszegzojen (tp csatorna) keresztul adjuk at, igy nem harcolunk vele a kerek sugaraert; false: mindig kozvetlenul irjuk a sugarat
    mult = {0.9, 1.0, 1.1},                 -- a kerek-rugo szorzoja: alacsony -10%, kozepes valtozatlan, magas +10%
    lower = {0.055, 0.03, 0},               -- ennyivel (m) lejjebb ul a gep es ennyivel laposabb a gumi (a kerek fizikai sugara csokken): alacsony 5,5 cm, kozepes 3 cm, magas 0 (alap); a rugohoz nem nyul, nem fugg a tomegtol
    rate = 0.07,                            -- a magassag-valtas sebessege (m/s): 0.07 = 5,5 cm kb. 0.8 s alatt
    grip = {1.3, 1.0, 0.9},                 -- a csucs-tapadas szorzoja (g): alacsony +30%, magas -10%
    damper = {-2, 0, 2},                   -- a csillapitas erteke ennyivel valtozik (a damper-szakasz "value" ertekehez kepest, alapbol 6)
    sizeBased = true,                      -- true: a lapulas / lejjebb ules a kerek meretehez igazodik (a legnagyobb kerek kapja a lower ertekeit, a kisebbek arányosan kevesebbet); false: minden kerek ugyanannyi
    sizeMin = 0.3,                         -- a legkisebb arany (a legnagyobb kerek ennyiszerese)
    default = 2,                           -- az uj jarmu fokozata (2 = kozepes)
    notify = true,                         -- true: valtaskor ertesites a kepernyon
}

local SM = RealisticPhysics.tyrePressure
local ACTION = "RS_TYRE_PRESSURE"

local function modeCount()
    return #SM.mult
end

local function clampMode(m)
    m = math.floor(tonumber(m) or SM.default or 2)
    return math.max(1, math.min(modeCount(), m))
end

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

local function modeName(m)
    local keys = {"rs_tyre_soft", "rs_tyre_medium", "rs_tyre_hard"}
    local fallback = {"Low", "Medium", "High"}
    return text(keys[m] or "", fallback[m] or tostring(m))
end

local function modeLabel(m)
    return ("%s: %s"):format(text("rs_tyre_title", "Tyre pressure"), modeName(m))
end

-- Lanctalpas-e a gep (van CRAWLER gumitipusu kereke)? Az eredmeny csak akkor tarolodik, ha minden kerek mar betoltott
local function hasTracks(vehicle)
    if vehicle.rsTyreTracked ~= nil then
        return vehicle.rsTyreTracked
    end
    local tracked, ready = false, true
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local p = wheel.physics
        if p == nil or p.tireType == nil then
            ready = false
        elseif WheelsUtil ~= nil and WheelsUtil.getTireTypeName ~= nil then
            local ok, n = pcall(WheelsUtil.getTireTypeName, p.tireType)
            if ok and n ~= nil and string.upper(tostring(n)) == "CRAWLER" then
                tracked = true
            end
        end
    end
    if ready or tracked then
        vehicle.rsTyreTracked = tracked
    end
    return tracked
end

-- Elerheto-e a jarmun a rugozas-mod: motoros, kerekes, a mod nem kapcsolta ki, es vagy a csoportja szerepel a listaban (groups), vagy allMotorized (lanctalpasok nelkul)
local function eligible(vehicle)
    if vehicle == nil or not SM.enabled or vehicle.spec_wheels == nil or vehicle.spec_wheels.wheels == nil
        or vehicle.spec_motorized == nil then
        return false
    end
    if RealisticPhysics.isExcluded ~= nil and RealisticPhysics.isExcluded(vehicle) then
        return false
    end
    if type(SM.excludeCategories) == "table" and #SM.excludeCategories > 0 and RealisticPhysics.getCategoryName ~= nil then
        local okc, cat = pcall(RealisticPhysics.getCategoryName, vehicle)
        if okc and cat ~= nil then
            for _, c in ipairs(SM.excludeCategories) do
                if string.upper(tostring(c)) == cat then
                    return false
                end
            end
        end
    end
    local ok, group = pcall(RealisticPhysics.getGroup, vehicle)
    if ok and group ~= nil then
        for _, g in ipairs(SM.groups) do
            if g == group then
                return true
            end
        end
    end
    if SM.allMotorized and not (SM.skipTracks and hasTracks(vehicle)) then
        return true
    end
    return false
end
RealisticPhysics.tyrePressureEligible = eligible

function RealisticPhysics.getTyrePressure(vehicle)
    return clampMode(vehicle ~= nil and vehicle.rsTyrePressure or nil)
end

---------------------------------------------------------------------
-- FIZIKA (csak a szerveren): a kerek rugo-szorzoja. A jatek WheelPhysics.updateBase: spring = self.spring * self.springMultiplier
---------------------------------------------------------------------
if WheelPhysics ~= nil and WheelPhysics.updateBase ~= nil then
    WheelPhysics.updateBase = Utils.overwrittenFunction(WheelPhysics.updateBase, function(self, superFunc, ...)
        local m, d = self.rsTyreSpring, self.rsTyreDamp
        if (type(m) ~= "number" or m == 1) and (type(d) ~= "number" or d == 0) then
            return superFunc(self, ...)
        end
        local oldS, oldD = self.springMultiplier, self.dampingMultiplier
        if type(m) == "number" then
            self.springMultiplier = (oldS or 1) * m
        end
        if type(d) == "number" and d ~= 0 then
            -- a csillapitas ERTEKE d-vel valtozik: szorzo = (ertek + d) / ertek, az ertek a kerek jelenlegi (a mod altal beallitott) csillapitasa
            local base = tonumber(self.damperRelaxationLowSpeed) or 0
            if base > 0 then
                self.dampingMultiplier = (oldD or 1) * math.max(0.1, (base + d) / base)
            end
        end
        local ok, err = pcall(superFunc, self, ...)
        self.springMultiplier, self.dampingMultiplier = oldS, oldD
        if not ok then
            error(err, 0)
        end
    end)
else
    print("RealisticPhysics: FIGYELEM: a WheelPhysics.updateBase nem erheto el, a rugozas-mod nem aktiv")
end

-- A tapadas szorzoja (csak a jatek sajat frissitese alatt, utana visszaall)
if WheelPhysics ~= nil and WheelPhysics.updateTireFriction ~= nil then
    WheelPhysics.updateTireFriction = Utils.overwrittenFunction(WheelPhysics.updateTireFriction, function(self, superFunc, ...)
        local mul = self.rsTyreGrip
        local old = self.frictionScale
        if type(mul) ~= "number" or mul == 1 or type(old) ~= "number" then
            return superFunc(self, ...)
        end
        self.frictionScale = old * mul
        local ok, err = pcall(superFunc, self, ...)
        self.frictionScale = old
        if not ok then
            error(err, 0)
        end
    end)
end

-- A jarmu modjanak ervenyesitese a kerekeken (ha valtozott, a kerek a kovetkezo postUpdate-ben ujraepul)
local function applyMode(vehicle, dt)
    local spec = vehicle.spec_wheels
    if spec == nil or spec.wheels == nil then
        return
    end
    local st = vehicle.rsTyreState
    if st == nil then
        st = {t = 1e9}
        vehicle.rsTyreState = st
    end
    st.t = st.t + dt
    if st.t < 500 then
        return
    end
    st.t = 0
    local want, dwant, gwant = 1, 0, 1
    if eligible(vehicle) then
        local mode = RealisticPhysics.getTyrePressure(vehicle)
        want = tonumber(SM.mult[mode]) or 1
        dwant = tonumber(SM.damper ~= nil and SM.damper[mode] or 0) or 0
        local g = tonumber(SM.grip ~= nil and SM.grip[mode] or 1) or 1
        if g > 0 and g ~= 1 then
            -- a valos tapadas (mu) valtozzon g-szeresere: mu ~ fs^k  =>  fs szorzo = g^(1/k)
            local k = RealisticPhysics.grip ~= nil and tonumber(RealisticPhysics.grip.k) or 0.55
            gwant = g ^ (1 / (k > 0.05 and k or 0.55))
        end
    end
    if want <= 0 then
        want = 1
    end
    local target = want ~= 1 and want or nil
    local dtarget = dwant ~= 0 and dwant or nil
    local gtarget = gwant ~= 1 and gwant or nil
    if st.applied == target and st.appliedD == dtarget and st.appliedG == gtarget and st.appliedOnce then
        return
    end
    for _, wheel in ipairs(spec.wheels) do
        local p = wheel.physics
        if p ~= nil then
            if p.rsTyreSpring ~= target or p.rsTyreDamp ~= dtarget then
                p.rsTyreSpring, p.rsTyreDamp = target, dtarget
                p.isPositionDirty = true      -- csak ha tenyleg valtozott (a nem erintett jarmuveken semmi nem ujraepul)
            end
            if p.rsTyreGrip ~= gtarget then
                p.rsTyreGrip = gtarget
                p.isFrictionDirty = true
            end
        end
    end
    st.applied, st.appliedD, st.appliedG, st.appliedOnce = target, dtarget, gtarget, true
end

RealisticPhysics.addTicker("tyrePressure", applyMode, {server = true})

-- MAGASSAG + GUMI-DEFORMACIO: a kerek FIZIKAI sugarat E-vel csokkentjuk (a jatek a wheel shape-et a sugarral epiti ujra: a gep teste E-vel lejjebb ul),
-- a gumi LATVANYOS deformaciojat (shader morph) pedig ugyanennyivel noveljuk a jatek sajat, terheles szerinti ertekehez kepest. A kerekagyhoz nem nyulunk:
-- a kisebb fizikai sugar es a laposabb gumi egymast kiegyenlitik, a kerek talpa a talajon marad. Szerveren es kliensen is fut; a valtas lassan,
-- SM.rate m/s sebesseggel megy vegbe (nem ugrik). A sugar legfeljebb az eredeti 85%-aig csokkenthet.
local function tyreParts(vehicle, fn)
    local spec = vehicle.spec_wheels
    if spec == nil or spec.wheels == nil then
        return
    end
    for _, wheel in ipairs(spec.wheels) do
        local list = wheel.visualWheels
        if type(list) == "table" then
            for _, vw in ipairs(list) do
                if type(vw) == "table" and type(vw.visualParts) == "table" then
                    for _, part in ipairs(vw.visualParts) do
                        if type(part) == "table" and tonumber(part.maxDeformation) ~= nil and tonumber(part.initialDeformation) ~= nil then
                            fn(part, wheel)
                        end
                    end
                end
            end
        end
    end
end

-- A kerek eredeti fizikai sugara (a mi csokkentesunk nelkul)
local function wheelRadius(wheel)
    local p = wheel ~= nil and wheel.physics or nil
    if p == nil then
        return nil
    end
    local r = tonumber(p.rsTyreR0) or tonumber(p.radius)
    if r ~= nil and r > 0 then
        return r
    end
    return nil
end

-- ennyivel (m) lapul / ul lejjebb az adott kerek: a jarmu legnagyobb kerekehez kepest a kerek meretenek arányaban (kisebb kerek = kisebb lapulas),
-- igy a kicsi elso es a nagy hatso kerek ugyanannyira latszik laposnak. SM.sizeBased = false: minden kerek ugyanannyi (a regi mukodes).
local function wheelExtra(vehicle, wheel, extra)
    if extra <= 0 then
        return extra
    end
    local spec = vehicle.spec_wheels
    local r = wheelRadius(wheel)
    local out = extra
    if SM.sizeBased and spec ~= nil and spec.wheels ~= nil and r ~= nil then
        local rMax = 0
        for _, w in ipairs(spec.wheels) do
            local rw = wheelRadius(w)
            if rw ~= nil and rw > rMax then
                rMax = rw
            end
        end
        if rMax > 0 then
            out = extra * math.max(tonumber(SM.sizeMin) or 0.3, math.min(1, r / rMax))
        end
    end
    -- egy kerek sosem lapulhat tobbet, mint a sajat sugaranak maxRadiusRatio-szorosa (kis kerek = kevesebb lapulas)
    local ratio = tonumber(SM.maxRadiusRatio) or 0
    if ratio > 0 and r ~= nil then
        out = math.min(out, ratio * r)
    end
    return out
end

-- A Mud System Physics kozos sugar-osszegzoje (ha a mod be van toltve es a mudCompat be van kapcsolva), kulonben nil
local function mudCombiner()
    if SM.mudCompat == false then
        return nil
    end
    local c = _G ~= nil and _G.__MudRadiusCombiner or nil
    if type(c) == "table" and type(c.apply) == "function" then
        return c
    end
    return nil
end

-- A kerek eredeti sugara: ha a Mud System jelen van, a jatek sajat radiusOriginal erteke (az o sullyedese nem torzitja), kulonben a pillanatnyi sugar
local function originalRadius(p, preferOriginal)
    if preferOriginal then
        local ro = tonumber(p.radiusOriginal)
        if ro ~= nil and ro > 0.05 then
            return ro
        end
    end
    return p.radius
end

local function applyHeight(vehicle, dt)
    local spec = vehicle.spec_wheels
    if spec == nil or spec.wheels == nil then
        return
    end
    local target = 0
    if eligible(vehicle) then
        target = tonumber(SM.lower ~= nil and SM.lower[RealisticPhysics.getTyrePressure(vehicle)] or 0) or 0
    end
    local cur = vehicle.rsTyreLowCur
    if cur == nil then
        cur = target                       -- az elso ertek ugras nelkul (betoltes)
    elseif cur ~= target then
        local step = math.max(0.001, tonumber(SM.rate) or 0.05) * (dt or 16) / 1000
        if cur < target then
            cur = math.min(target, cur + step)
        else
            cur = math.max(target, cur - step)
        end
    end
    vehicle.rsTyreLowCur = cur
    if vehicle.rsTyreLowApplied == cur then
        return
    end
    vehicle.rsTyreLowApplied = cur
    local extra = math.max(0, cur)
    if vehicle.isServer then
        -- FIZIKA: a kerek fizikai sugara ennyivel kisebb (a jatek a wheel shape-et a sugarral epiti ujra), igy a gep teste lejjebb ul
        local combiner = mudCombiner()
        -- a Mud System csak akkor irja a sugarat, ha a jarmu mar a fizikaban van; addig kozvetlenul irunk (mint mudCompat nelkul)
        local viaCombiner = combiner ~= nil and vehicle.isAddedToPhysics == true
        for _, wheel in ipairs(spec.wheels) do
            local p = wheel.physics
            if p ~= nil and type(p.radius) == "number" then
                if extra > 0 then
                    if p.rsTyreR0 == nil then
                        p.rsTyreR0 = originalRadius(p, combiner ~= nil)
                    end
                    local want = math.max(p.rsTyreR0 * 0.85, p.rsTyreR0 - wheelExtra(vehicle, wheel, extra))
                    if combiner ~= nil then
                        -- a csatorna mindig be van allitva (a Mud System a sajat frissitesekor is ebbol szamol); az apply() irja a sugarat
                        p.__tpOrigRadius = p.rsTyreR0
                        p.__tpDesiredRadius = want
                    end
                    if viaCombiner then
                        combiner.apply(p, 0.0001)
                    elseif math.abs(p.radius - want) > 0.00005 then
                        p.radius = want
                        p.isPositionDirty = true
                    end
                elseif p.rsTyreR0 ~= nil then
                    local r0 = p.rsTyreR0
                    if combiner ~= nil then
                        -- visszaallitas: a csatorna "nincs csokkentes" ertekkel (r0), igy az apply az eredeti sugarat adja (a Mud System sullyedese marad); utana a csatornat toroljuk
                        p.__tpOrigRadius = r0
                        p.__tpDesiredRadius = r0
                        if viaCombiner then
                            combiner.apply(p, 0.0001)
                        end
                        p.__tpOrigRadius = nil
                        p.__tpDesiredRadius = nil
                    end
                    if not viaCombiner then
                        p.radius = r0
                        p.isPositionDirty = true
                    end
                    p.rsTyreR0 = nil
                end
            end
        end
    end
    tyreParts(vehicle, function(part, wheel)
        part.rsExtraDef = wheelExtra(vehicle, wheel, extra)
    end)
end

RealisticPhysics.addTicker("tyreHeight", applyHeight, {})

-- A gumi-resz frissitese: a jatek sajat morph-erteke + E, a kerekagy E-vel lejjebb
if WheelVisualPartTire ~= nil and WheelVisualPartTire.update ~= nil then
    WheelVisualPartTire.update = Utils.overwrittenFunction(WheelVisualPartTire.update, function(self, superFunc, ...)
        local changed, suspensionLength = superFunc(self, ...)
        local E, last = self.rsExtraDef, self.rsExtraApplied
        if (E == nil or E == 0) and (last == nil or last == 0) then
            return changed, suspensionLength
        end
        if self.node == nil or self.tireNodes == nil or Platform == nil or Platform.gameplay == nil or not Platform.gameplay.wheelVisualPressure then
            return changed, suspensionLength
        end
        local def = tonumber(self.deformation) or 0
        local want = (E ~= nil and E > 0) and E or 0
        last = last or 0
        for _, tireNode in ipairs(self.tireNodes) do
            setShaderParameter(tireNode, "morphPos", nil, nil, nil, def + want, false)
            setShaderParameter(tireNode, "prevMorphPos", nil, nil, nil, def + last, false)
        end
        self.rsExtraApplied = want
        if want ~= last then
            changed = true
        end
        return changed, suspensionLength
    end)
else
    print("RealisticPhysics: FIGYELEM: a WheelVisualPartTire.update nem erheto el, a gumi-deformacio latvany nem aktiv")
end

---------------------------------------------------------------------
-- ESEMENY: a gomb (kliens) -> szerver -> mindenki
---------------------------------------------------------------------
RealisticPhysicsTyreEvent = {}
local RealisticPhysicsTyreEvent_mt = nil
if Class ~= nil and Event ~= nil and InitEventClass ~= nil then
    RealisticPhysicsTyreEvent_mt = Class(RealisticPhysicsTyreEvent, Event)
    InitEventClass(RealisticPhysicsTyreEvent, "RealisticPhysicsTyreEvent")
end

function RealisticPhysicsTyreEvent.emptyNew()
    return Event.new(RealisticPhysicsTyreEvent_mt)
end

function RealisticPhysicsTyreEvent.new(vehicle, mode)
    local self = RealisticPhysicsTyreEvent.emptyNew()
    self.vehicle, self.mode = vehicle, mode
    return self
end

function RealisticPhysicsTyreEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteUIntN(streamId, self.mode, 2)
end

function RealisticPhysicsTyreEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    self.mode = streamReadUIntN(streamId, 2)
    self:run(connection)
end

local function notifyMode(vehicle, mode)
    if SM.notify and g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil and FSBaseMission ~= nil then
        local ctl = RealisticPhysics.controlledVehicle ~= nil and RealisticPhysics.controlledVehicle() or nil
        if ctl == nil or ctl == vehicle:getRootVehicle() then
            g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO, modeLabel(mode))
        end
    end
    -- az akciogomb felirata
    local ev = vehicle.rsTyreActions ~= nil and InputAction ~= nil and vehicle.rsTyreActions[InputAction[ACTION]] or nil
    if ev ~= nil and g_inputBinding ~= nil then
        g_inputBinding:setActionEventText(ev.actionEventId, modeLabel(mode))
    end
end

-- Beallitja a modot (a szerveren: ervenyesiti es szetkuldi; a kliensen: csak eltarolja)
function RealisticPhysics.setTyrePressure(vehicle, mode, fromServerBroadcast)
    if vehicle == nil then
        return
    end
    mode = clampMode(mode)
    vehicle.rsTyrePressure = mode
    if vehicle.rsTyreState ~= nil then
        vehicle.rsTyreState.t = 1e9     -- azonnal ervenyesiti a kovetkezo frissitesben
    end
    notifyMode(vehicle, mode)
    if vehicle.isServer and not fromServerBroadcast and g_server ~= nil and RealisticPhysicsTyreEvent_mt ~= nil then
        local m = g_currentMission
        local info = m ~= nil and m.missionDynamicInfo or nil
        if info == nil or info.isMultiplayer ~= false then
            pcall(function()
                g_server:broadcastEvent(RealisticPhysicsTyreEvent.new(vehicle, mode), false, nil, vehicle)
            end)
        end
    end
end

function RealisticPhysicsTyreEvent:run(connection)
    local vehicle = self.vehicle
    if vehicle == nil or not eligible(vehicle) then
        return
    end
    if connection ~= nil and connection.getIsServer ~= nil and not connection:getIsServer() then
        -- a szerver kapta egy klienstol: atirja, es szetkuldi (a kuldo kliens is megkapja, igy az o ertesitese is megjon)
        RealisticPhysics.setTyrePressure(vehicle, self.mode)
    else
        RealisticPhysics.setTyrePressure(vehicle, self.mode, true)
    end
end

-- A gomb: a kovetkezo mod
function RealisticPhysics.cycleTyrePressure(vehicle)
    if vehicle == nil or not eligible(vehicle) then
        return
    end
    local nextMode = RealisticPhysics.getTyrePressure(vehicle) % modeCount() + 1
    if vehicle.isServer then
        RealisticPhysics.setTyrePressure(vehicle, nextMode)
    elseif g_client ~= nil and RealisticPhysicsTyreEvent_mt ~= nil then
        g_client:getServerConnection():sendEvent(RealisticPhysicsTyreEvent.new(vehicle, nextMode))
    end
end

---------------------------------------------------------------------
-- GOMB (akcioesemeny a jarmuben). A Wheels specializacio nem regisztral onRegisterActionEvents-et, ezt itt vesszuk fel a jarmu-tipusokra.
---------------------------------------------------------------------
function Wheels.onRegisterActionEvents(self, isActiveForInput, isActiveForInputIgnoreSelection)
    if not self.isClient then
        return
    end
    local actions = self.rsTyreActions
    if actions == nil then
        actions = {}
        self.rsTyreActions = actions
    end
    self:clearActionEventsTable(actions)
    if isActiveForInputIgnoreSelection and InputAction ~= nil and InputAction[ACTION] ~= nil and eligible(self) then
        local _, id = self:addActionEvent(actions, InputAction[ACTION], self, function(vehicle)
            RealisticPhysics.cycleTyrePressure(vehicle)
        end, false, true, false, true, nil)
        if id ~= nil then
            g_inputBinding:setActionEventTextPriority(id, GS_PRIO_NORMAL)
            g_inputBinding:setActionEventText(id, modeLabel(RealisticPhysics.getTyrePressure(self)))
        end
    end
end

if Wheels ~= nil and Wheels.registerEventListeners ~= nil then
    local regCount = 0
    Wheels.registerEventListeners = Utils.appendedFunction(Wheels.registerEventListeners, function(vehicleType)
        SpecializationUtil.registerEventListener(vehicleType, "onRegisterActionEvents", Wheels)
        regCount = regCount + 1
    end)
else
    print("RealisticPhysics: FIGYELEM: a Wheels.registerEventListeners nem erheto el, a rugozas-mod gombja nem aktiv")
end

---------------------------------------------------------------------
-- MENTES (mentes-fajl) / BETOLTES / HALOZAT (csatlakozo jatekos)
---------------------------------------------------------------------
local savePath = "vehicles.vehicle(?).wheels#rsTyrePressure"
local registered = false
local function registerSchema()
    if registered or Vehicle == nil or Vehicle.xmlSchemaSavegame == nil or XMLValueType == nil then
        return
    end
    registered = true
    Vehicle.xmlSchemaSavegame:register(XMLValueType.INT, savePath, "Realistic Physics: tyre pressure mode (1 low, 2 medium, 3 high)")
end
registerSchema()
if not registered and Wheels ~= nil and Wheels.initSpecialization ~= nil then
    Wheels.initSpecialization = Utils.appendedFunction(Wheels.initSpecialization, registerSchema)
end

if Wheels ~= nil then
    if Wheels.saveToXMLFile ~= nil then
        Wheels.saveToXMLFile = Utils.appendedFunction(Wheels.saveToXMLFile, function(self, xmlFile, key, ...)
            local mode = self.rsTyrePressure
            if registered and mode ~= nil and mode ~= SM.default then
                xmlFile:setValue(key .. "#rsTyrePressure", mode)
            end
        end)
    end
    if Wheels.onLoad ~= nil then
        Wheels.onLoad = Utils.appendedFunction(Wheels.onLoad, function(self, savegame)
            if registered and savegame ~= nil and savegame.xmlFile ~= nil and savegame.key ~= nil then
                local m = savegame.xmlFile:getValue(savegame.key .. ".wheels#rsTyrePressure")
                if m ~= nil then
                    self.rsTyrePressure = clampMode(m)
                end
            end
        end)
    end
    if Wheels.onWriteStream ~= nil then
        Wheels.onWriteStream = Utils.appendedFunction(Wheels.onWriteStream, function(self, streamId, connection)
            if not connection.isServer then
                streamWriteUIntN(streamId, RealisticPhysics.getTyrePressure(self), 2)
            end
        end)
    end
    if Wheels.onReadStream ~= nil then
        Wheels.onReadStream = Utils.appendedFunction(Wheels.onReadStream, function(self, streamId, connection)
            if connection.isServer then
                self.rsTyrePressure = clampMode(streamReadUIntN(streamId, 2))
            end
        end)
    end
end

---------------------------------------------------------------------
-- KONZOL
---------------------------------------------------------------------
function RealisticPhysics:consoleTyrePressure(a1)
    local vehicle = RealisticPhysics.controlledVehicle()
    if vehicle == nil then
        return "Nincs vezetett jarmu"
    end
    if not eligible(vehicle) then
        return "Ezen a jarmun nem elerheto (csak: " .. table.concat(SM.groups, ", ") .. ")"
    end
    local names = {alacsony = 1, low = 1, puha = 1, soft = 1, kozepes = 2, medium = 2, magas = 3, high = 3, kemeny = 3, hard = 3}
    local m = a1 ~= nil and (names[string.lower(a1)] or tonumber(a1)) or nil
    if m == nil then
        local cur = RealisticPhysics.getTyrePressure(vehicle)
        return ("Guminyomas: %s (rugo x%.2f, csillapitas %+d, tapadas x%.2f, magassag %+.0f mm) | rsTyrePressure alacsony|kozepes|magas"):format(modeName(cur), tonumber(SM.mult[cur]) or 1, tonumber(SM.damper ~= nil and SM.damper[cur] or 0) or 0, tonumber(SM.grip ~= nil and SM.grip[cur] or 1) or 1, 1000 * (tonumber(SM.lower ~= nil and SM.lower[cur] or 0) or 0))
    end
    if vehicle.isServer then
        RealisticPhysics.setTyrePressure(vehicle, m)
    elseif g_client ~= nil and RealisticPhysicsTyreEvent_mt ~= nil then
        g_client:getServerConnection():sendEvent(RealisticPhysicsTyreEvent.new(vehicle, clampMode(m)))
    end
    local cur = clampMode(m)
    return ("Guminyomas: %s (rugo x%.2f, csillapitas %+d, tapadas x%.2f, magassag %+.0f mm)"):format(modeName(cur), tonumber(SM.mult[cur]) or 1, tonumber(SM.damper ~= nil and SM.damper[cur] or 0) or 0, tonumber(SM.grip ~= nil and SM.grip[cur] or 1) or 1, 1000 * (tonumber(SM.lower ~= nil and SM.lower[cur] or 0) or 0))
end

addConsoleCommand("rsTyrePressure", "Guminyomas a vezetett jarmure: rsTyrePressure [alacsony|kozepes|magas]", "consoleTyrePressure", RealisticPhysics)
