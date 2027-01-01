-- Realistic Physics (FS25) - ABS billentyuzetes jatekosoknak
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- MIT CSINAL
-- A billentyuzet digitalis: a fek 0 vagy 1 (a jatek 0.4 s alatt simitja), ezert a kerekek fekezeskor szinte azonnal blokkolnak. Ez a modul egy ABS-t ad:
-- KEREKENKENT, a jatek sajat fekero-hivasaba (WheelPhysics.updatePhysics) kapcsolodik, es a fekerot a kerek csuszasanak (slip) megfeleloen szabalyozza:
--   - csuszas = 1 - (a kerek keruleti sebessege / a jarmu sebessege). Ha ez a talaj csucs-csuszasa (a Gumifizika modul adatai: ut 0.12, kemeny 0.16,
--     szanto 0.22, puha 0.30) fole megy (hiFactor), a fekero gyorsan (releaseS) csokken; ha alatta van (loFactor), lassan (applyS) no vissza. Igy a kerek a
--     tapadasi hatar kozeleben marad, nem blokkol, es a jarmu kormanyozhato marad fekezes kozben.
--   - 8 km/h alatt nem dolgozik (megallas elott a kerekek ugyis megallnak).
--   - CSAK billentyuzetes jatekosnak es csak a sajat (jatekos altal vezetett) jarmunek: a gamepad / kormany analog fekje magatol szabalyozhato, ott
--     nem avatkozik be (keyboardOnly = false -> mindenkinek). A jarmu kocsijai (potkocsi, munkagep) kereke is szabalyozott.
--   - Tobbjatekos modban a vendeg jatekos jarmuvet a szerveren szamolja a fizika, annak a billentyuzet-valtozata nem ismert: ott nincs ABS (csak a sajat gepen).
-- Kapcsolo: jatek-beallitas (Esc -> Beallitasok -> Altalanos -> Realistic Physics -> ABS); alapbol BE. Mindenki a sajat gepen allitja.
-- Konzol: rsAbs [on|off|all|keyboard]   - ki / be, mindenkinek / csak billentyuzetnek; kiirja a vezetett jarmu kerekeinek csuszasat es a fekero-szorzot
-- ALAPBOL a CSUSZAS-SZABALYOZAS megy (slipControl): a fekero-szorzot folyamatosan a talaj csucs-csuszasa (grip.kappa) koruli szinten tartja, igy a fekero
--   atlaga magasabb (rovidebb fekut), de a kerek soha nem blokkol. A fekero erosseget nem kell ismernie: a szorzot a csuszas alapjan maga keresi meg.
--   rsSet abs.slipControl off  -> a regi sav-szabalyozas (hiFactor / loFactor / releaseS / applyS); azzal a regi ABS erzet jon vissza.
-- ELO HANGOLAS: rsSet abs.slipRelease 40 (gyorsabb kioldas), rsSet abs.slipApply 30 (gyorsabb visszaepites = rovidebb fekut, durvabb), rsSet abs.slipTarget 1.1
--   (rsGet abs: az osszes ertek; ami bevalt, a Settings fajl U.abs blokkjaba kell beirni)
-- A fekut korlatja a gumi tapadasa (Tapadas szazalek): az ABS csak a kereket tartja a tapadasi hatar kozeleben.
---------------------------------------------------------------------
RealisticPhysics.abs = {
    enabled = true,
    keyboardOnly = true,       -- true: csak billentyuzetes bemenetnel; false: gamepadnel / kormanynal is
    minSpeedKmh = 8,           -- km/h: ennel lassabban nincs ABS
    hiFactor = 1.25,           -- a csucs-csuszas ennyiszerese folott a fekero csokken
    loFactor = 0.85,           -- a csucs-csuszas ennyiszerese alatt a fekero no vissza
    releaseS = 0.05,           -- s: ennyi ido alatt oldja ki teljesen a fekeret (kicsi = gyors ABS)
    applyS = 0.22,             -- s: ennyi ido alatt epiti vissza teljesen (nagy = lagyabb pulzalas)
    minMul = 0.02,             -- a fekero szorzo also hatara (NE emeld: eros fekeknel a kerek nem tudna kioldani, olyan, mintha nem is lenne ABS)
    holdFrac = 0.85,           -- RITMUS-EMLEKEZET: kioldas utan a fekero GYORSAN visszaall arra a szintre, ahol a kerek legutobb elkezdett blokkolni (ennek a szazalekara), csak e felett lassu a visszaepites; 0 = ki (a regi viselkedes)
    holdApplyS = 0.06,         -- s: a gyors visszaepites ideje a fenti szintig (kicsi = gyorsabb)
    slipControl = true,        -- CSUSZAS-SZABALYOZAS: a fekero folyamatosan a tapadasi hatar (cel-csuszas) koruli szinten tartja a kereket (rovidebb fekut); false = a regi sav-szabalyozas (kioldas / visszaepites)
    slipTarget = 1.0,          -- cel-csuszas a talaj csucs-csuszasanak ennyiszerese
    slipRelease = 25,          -- 1/s: ennyire gyorsan oldja a fekeret, ha a csuszas a cel folott van (nagy = gyorsabb kioldas)
    slipApply = 20,            -- 1/s: ennyire gyorsan epiti vissza, ha a csuszas a cel alatt van (kicsi = lagyabb)
    defaultKappa = 0.12,       -- a csucs-csuszas, ha a Gumifizika modul adata nincs meg
}

local A = RealisticPhysics.abs

local function clamp(v, lo, hi)
    return math.max(lo, math.min(hi, v))
end

local function keyboardInput()
    if g_inputBinding == nil or g_inputBinding.getLastInputMode == nil or GS_INPUT_HELP_MODE_KEYBOARD == nil then
        return true     -- nem ismert: billentyuzetnek vesszuk (a jatek alap-bemenete)
    end
    local ok, mode = pcall(g_inputBinding.getLastInputMode, g_inputBinding)
    return not ok or mode == GS_INPUT_HELP_MODE_KEYBOARD
end

-- Az ABS aktiv-e erre a jarmure (a sajat gepen vezetett jarmu, billentyuzettel)
local function vehicleActive(vehicle)
    local root = vehicle
    if vehicle.getRootVehicle ~= nil then
        local ok, r = pcall(vehicle.getRootVehicle, vehicle)
        if ok and r ~= nil then
            root = r
        end
    end
    if root.getIsEntered == nil then
        return false
    end
    local ok, entered = pcall(root.getIsEntered, root)
    if not ok or not entered then
        return false
    end
    return (not A.keyboardOnly) or keyboardInput()
end

-- A kerek fekero-szorzoja (1 = nincs beavatkozas). A kerek allapota p.rsAbs-ben.
local function wheelMul(wp)
    local st = wp.rsAbs
    if st == nil then
        st = {m = 1, t = g_time or 0, k = 0, rel = false}
        wp.rsAbs = st
    end
    local vehicle = wp.vehicle
    if vehicle == nil or not vehicleActive(vehicle) then
        st.m, st.k, st.on, st.hold, st.rel = 1, 0, false, nil, false
        return 1
    end
    local v = (tonumber(vehicle.lastSpeedReal) or 0) * 1000
    if v * 3.6 < A.minSpeedKmh or getWheelShapeAxleSpeed == nil or wp.wheel == nil or wp.wheelShape == nil then
        st.m, st.k, st.on, st.hold, st.rel = 1, 0, false, nil, false
        return 1
    end
    local okw, omega = pcall(getWheelShapeAxleSpeed, wp.wheel.node, wp.wheelShape)
    local r = tonumber(wp.radius)
    if not okw or omega == nil or r == nil or r <= 0.05 then
        return 1
    end
    local kappa = clamp(1 - math.abs(omega) * r / math.max(v, 0.1), 0, 1)
    st.k = kappa
    st.on = true
    local now = g_time or 0
    local dt = clamp((now - (st.t or now)) / 1000, 0, 0.05)
    st.t = now
    if dt <= 0 then
        return st.m
    end
    local peak = A.defaultKappa
    local G = RealisticPhysics.grip
    if G ~= nil and G.kappa ~= nil and wp.rsGripClass ~= nil and G.kappa[wp.rsGripClass] ~= nil then
        peak = tonumber(G.kappa[wp.rsGripClass]) or peak
    end
    -- aranyos szabalyozas: minel messzebb van a csuszas a savtol, annal gyorsabb a valtoztatas (kis tulloves = kis lepes -> nincs mely pulzalas)
    local band = math.max(0.02, peak * 0.5)
    local hi, lo = peak * A.hiFactor, peak * A.loFactor
    if A.slipControl then
        -- folyamatos szabalyozas: a fekero-szorzo aranyosan (szorzo-szeruen) valtozik a cel-csuszashoz kepesti elteressel, ezert barmilyen eros fekhez alkalmazkodik
        local e = clamp((peak * A.slipTarget - kappa) / math.max(0.02, peak), -3, 1)
        local rate = e < 0 and A.slipRelease or A.slipApply
        st.m = clamp(st.m * math.exp(rate * e * dt), A.minMul, 1)
        return st.m
    end
    if kappa > hi then
        if not st.rel then
            st.rel = true
            if st.m > A.minMul + 0.02 then
                st.hold = st.m          -- ezen a szinten kezdett blokkolni a kerek: ez a fekero hatara kb.
            end
        end
        st.m = math.max(A.minMul, st.m - dt / math.max(0.005, A.releaseS) * clamp((kappa - hi) / band + 0.25, 0.25, 1))
    elseif kappa < lo then
        st.rel = false
        local gain = clamp((lo - kappa) / band + 0.25, 0.25, 1)
        local hold = (A.holdFrac or 0) > 0 and st.hold or nil
        local target = hold ~= nil and hold * A.holdFrac or nil
        if target ~= nil and st.m < target then
            -- gyorsan vissza a tapadasi hatar kozeli szintre (kozben a kerek ujra gyorsul), onnan felfele lassan
            st.m = math.min(target, st.m + dt / math.max(0.01, A.holdApplyS or 0.06) * gain)
        else
            st.m = math.min(1, st.m + dt / math.max(0.01, A.applyS) * gain)
        end
    end
    return st.m
end
RealisticPhysics.absWheelMul = wheelMul

local okHook, errHook = pcall(function()
    WheelPhysics.updatePhysics = Utils.overwrittenFunction(WheelPhysics.updatePhysics, function(self, superFunc, brakeForce, torque)
        if A.enabled and brakeForce ~= nil and brakeForce > 0 then
            local ok, mul = pcall(wheelMul, self)
            if ok and type(mul) == "number" then
                brakeForce = brakeForce * mul
            end
        elseif self.rsAbs ~= nil and self.rsAbs.m ~= 1 then
            self.rsAbs.m = 1      -- nincs fek: a kovetkezo fekezes teljes erovel indul
            self.rsAbs.hold, self.rsAbs.rel = nil, false
        end
        return superFunc(self, brakeForce, torque)
    end)
end)
if not okHook then
    A.enabled = false
    print("RealisticPhysics: FIGYELEM: az ABS nem kotheto be (WheelPhysics.updatePhysics): " .. tostring(errHook))
end

---------------------------------------------------------------------
-- KONZOL
---------------------------------------------------------------------
function RealisticPhysics:consoleAbs(what)
    local w = what ~= nil and string.lower(what) or nil
    local note
    if w == "on" then
        A.enabled = true
        note = "BE"
    elseif w == "off" then
        A.enabled = false
        note = "KI"
    elseif w == "all" then
        A.keyboardOnly, A.enabled = false, true
        note = "mindenkinek (billentyuzet, gamepad, kormany)"
    elseif w == "keyboard" or w == "billentyu" then
        A.keyboardOnly, A.enabled = true, true
        note = "csak billentyuzetnek"
    end
    local lines = {("ABS: %s | %s | rsAbs [on|off|all|keyboard]%s"):format(A.enabled and "BE" or "KI", A.keyboardOnly and "csak billentyuzet" or "minden bemenet",
        note ~= nil and (" | " .. note) or "")}
    local v = RealisticPhysics.controlledVehicle ~= nil and RealisticPhysics.controlledVehicle() or nil
    if v ~= nil and v.spec_wheels ~= nil and v.spec_wheels.wheels ~= nil then
        lines[#lines + 1] = ("jarmu: %s | aktiv: %s | billentyuzet: %s"):format(string.match(tostring(v.configFileName), "[^/]+$") or "?",
            tostring(vehicleActive(v)), tostring(keyboardInput()))
        for i, wheel in ipairs(v.spec_wheels.wheels) do
            local st = wheel.physics ~= nil and wheel.physics.rsAbs or nil
            if st ~= nil then
                lines[#lines + 1] = ("  kerek %d: csuszas %.2f | fekero-szorzo %.2f | %s"):format(i, st.k or 0, st.m or 1, st.on and "szabalyoz" or "nem aktiv")
            end
        end
    end
    local text = table.concat(lines, "\n")
    print(text)
    return text
end

addConsoleCommand("rsAbs", "ABS (billentyuzetes jatekosnak): rsAbs [on|off|all|keyboard]", "consoleAbs", RealisticPhysics)
