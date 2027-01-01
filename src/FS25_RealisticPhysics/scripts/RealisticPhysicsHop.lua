-- Realistic Physics (FS25) - kipoergeskori ugralas (hop)
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- PATTOGAS KIPOERGESKOR (valodi fuggoleges loke, ha a kerek kaparva forog).
-- Konzol: rsHop [on|off]    (finomhangolas: rsGet hop / rsSet hop.<kulcs> <ertek>, azonnal hat)
-- A kipoerges = a kerek keruleti sebessege - a jarmu sebessege. Az ugralas ERO-ja a kipoergestol, a motorterheleshez, a talajhoz es a
-- vontatott teherhez; a RITMUS alapbol a kerek fordulatszama szerint no (tengelyenkent kozos fazis; rpmFollow = false: fix ritmus a kerek merete szerint).
---------------------------------------------------------------------
RealisticPhysics.hop = {
    enabled = true,
    cars = false,          -- true: a szemelyautok / sportautok / terepjarok / kisteherautok (CARS kategoria) is pattognak; false: autoknal nincs pattogas
    minSlipSpeed = 0.2,    -- m/s: ennyivel kell gyorsabban forognia a kerek keruletenek, mint a jarmu halad (ennel kisebb kipoerges nem pattog)
    minWheelSpeed = 0.2,   -- m/s, ez alatt nem vizsgalja
    -- RITMUS (alap, rpmFollow = true): az EGESZ gepnek egyetlen KOZOS frekvenciaja van (a kis elso es a nagy hatso kerek ugyanannyi Hz-cel ugrik), a pattogo
    -- kerekek KERULETI SEBESSEGEVEL (fordulat x sugar) no: frequency Hz, ha a keruleti sebesseg refSpeed; ketszer gyorsabb = ketszer gyorsabb ugras.
    -- A tengelyek ugyanazon a frekvencian, de kulon fazison mennek (egy tengely bal + jobb kereke egyutt ugrik). A hatarok (minFrequency / maxFrequency) minden kerekre
    -- egyformak. A talaj szerint lassul: groundFreq (szanto / ho: lassu, selymes hullamzas).
    -- rpmFollow = false: fix ritmus a kerek MERETE szerint (kisebb kerek = gyorsabb ugras), a fordulatszamtol fuggetlen (a regi viselkedes).
    rpmFollow = true,
    frequency = 2.0,       -- Hz a referencia keruleti sebessegnel (rpmFollow = false: fix ritmus a refRadius sugaru kerekre)
    refRadius = 0.77,      -- m: a referencia kerek sugara (traktor hatso kerek); csak a fix ritmusnal (rpmFollow = false) szamit
    refSpeed = 3.0,        -- m/s (10.8 km/h): ennyi keruleti sebessegnel (kerek-felulet, nem a jarmu sebessege) ugrik pontosan 'frequency' Hz-cel
    rpmExp = 1.0,          -- a frekvencia ~ (keruleti sebesseg / refSpeed)^rpmExp (1 = aranyos, kisebb = laposabb)
    radiusExp = 1.0,       -- rpmFollow = false: a frekvencia ~ (refRadius / sugar)^radiusExp (0 = nem fugg a merettol)
    freqSmoothMs = 250,    -- ms: a keruleti sebesseg-zaj simitasa (a ritmus ennyi ido alatt koveti a valtozast; talajvaltasnal is ennyi ido alatt lassul / gyorsul)
    minFrequency = 2.0,    -- Hz, also korlat (utra / kemeny talajra; a talaj-szorzo (groundFreq) ezutan szorozza)
    maxFrequency = 3.5,    -- Hz, felso korlat (utra / kemeny talajra)
    fullSlipSpeed = 5.0,   -- m/s kerek-csuszas: ennel a kiporgesi sebessegnel (kerek keruleti seb. - jarmu seb.) teljes a pattogas (5 m/s = 18 km/h)
    baseline = 0.05,       -- a pattogas ereje a kikapcsolasi kuszobnel (minSlipSpeed): mar lassu kerekforgasnal is van egy pici hatas
    curve = 2.0,           -- a hop erosodese a kipoergessel: 1 = egyenletes, 2 = negyzetes (lassu kipoergesnel kicsi, gyorsnal gyorsan no)
    -- Talajtipus szerinti szorzo (a pattogas erossegere). Osztalyok: road (beton/aszfalt), hard (kemeny: kavics, kemeny fold),
    -- field (szanto/muvelt fold), soft (puha: homok, sar, fu). Kapcsolo: groundEnabled.
    groundEnabled = true,
    ground = {road = 1.0, hard = 0.7, field = 0.2, soft = 0.15, snow = 0.07},
    -- Talajtipus szerinti RITMUS-szorzo (a min / max frekvencia utan): 1 = az uton szokasos ritmus, 0.4 = 40%-os frekvencia (lassu hullamzas). A kerekek talajanak
    -- (a pattogas erosseggel sulyozott) atlagabol szamol, simitva. Kapcsolo: groundEnabled.
    groundFreq = {road = 1.0, hard = 1.0, field = 0.4, soft = 0.4, snow = 0.3},
    fieldDensityMin = 2,   -- densityType ettol felfele = muvelt fold (beton: 1, szantott fold: 5 a logok szerint)
    roadCoeff = 1.1,       -- a kerek alatti surlodasi egyutthato (tireGroundFrictionCoeff) ettol felfele = road
    hardCoeff = 0.8,       -- ettol felfele (de roadCoeff alatt) = hard, alatta soft
    -- Motor-terheles: nagy nyomatek / teljes gaz = erosebb pattogas, finom gazadas = gyengebb.
    loadEnabled = true,
    loadMin = 0.3,         -- ennyi marad a pattogasbol alacsony terhelesnel / gazadasnal (0 = semennyi)
    -- Vontatott / felcsatolt teher: a kerekekre nehezedo tobblet-suly javitja a tapadast -> gyengebb pattogas.
    -- Hatulra kapcsolt eszkoz teljes sullyal, elore kapcsolt towFrontWeight-tel szamit.
    towEnabled = true,
    towReduction = 0.2,    -- a legnagyobb csokkenes (0.5 = -50%)
    towFullRatio = 1.0,    -- ekkora (csatolt tomeg / sajat tomeg) aranynal ervenyes a teljes csokkenes
    towFrontWeight = 0.2,
    fadeStartSpeed = 1.39, -- m/s (5 km/h): ettol a jarmu-sebessegtol kezd csengeni lefele a pattogas (allo/lassu jarmunel a legnagyobb)
    fadeEndSpeed = 2.78,   -- m/s (10 km/h): ennel a sebessegnel mar nincs pattogas; a ketto kozott sima (S-gorbes) lecsengés
    kick = 15.0,           -- VALODI fuggoleges loke a kerekeknel (m/s2, a jarmu tomegevel aranyos); 0 = ki. Nagyobb = nagyobb pattogas
    -- A kerek forgasi sebessegenek forrasa: false = a kerek csomopontjanak elforgatasa frame-rol frame-re (a regi, jol mukodo
    -- modszer); true = a motor sajat fuggvenye (getWheelShapeAxleSpeed), ez pillanatnyi, zajosabb ertek.
    useMotorSpeed = false,
    -- KAMION-PROFIL: a 'categories' bolti kategoriaju (TRUCKS) motoros jarmuveken a hop mas: a nehez kamion merev (laprugos / tandem) tengelye GYORSAN, kis kiteressel
    -- razkodik (tengely-razkodas), nem lassan, nagyot ugral, mint a traktor. A 'set' tabla kulcsai FELULIRJAK a fenti hop-ertekeket CSAK a kamionoknal (barmelyik fenti
    -- kulcs lehet: frequency, minFrequency, maxFrequency, kick, fullSlipSpeed, towReduction, ground, groundFreq ...); ami nincs a 'set'-ben, az a hop alapja.
    -- A mozgas kiteresse ~ kick / (2 * pi * frekvencia)^2: gyors ritmusnal ugyanaz a loke sokkal kisebb mozgast ad, ezert a kamion 'kick'-je szamszeruen nagyobb a traktorenal.
    -- Gyorsabb / kisebb: rsSet hop.truck.set.frequency / .minFrequency / .maxFrequency (Hz), kisebb ugralas: rsSet hop.truck.set.kick; ki: rsSet hop.truck.enabled off
    truck = {
        enabled = true,
        categories = {TRUCKS = true},
        cargoReduction = 0.6,  -- a kamion SAJAT rakomanya (teli plato / kasztni) ennyivel csokkenti a pattogast (0.6 = -60%); ures kamionnal nincs csokkenes
        cargoFullRatio = 1.0,  -- ekkora (rakomany tomege / ures tomeg) aranynal ervenyes a teljes csokkenes
        set = {
            frequency = 6.0,      -- Hz a referencia keruleti sebessegnel (refSpeed)
            minFrequency = 6.0,   -- Hz, also korlat
            maxFrequency = 9.0,   -- Hz, felso korlat
            kick = 18.0,          -- gyors ritmusnal ez is kis mozgast ad (kiteres ~ kick / (2 * pi * Hz)^2); kisebb = finomabb razkodas
            towReduction = 0.6,   -- a vontatott (csatolt) potkocsi tomege jobban csokkenti (alap: 0.2)
        },
    },
}

-- Kerek forgasi sebessege (rad/s) es a forras neve. Alapbol (regi mod): a kerek csomopontjanak elforgatasa frame-rol frame-re
-- (ez mindig mukodik, ha a kerek vizualisan forog). useMotorSpeed = true: getWheelShapeAxleSpeed, ennek hianyaban a rotacio.
function RealisticPhysics.getWheelAxleSpeed(wheel, st, dt)
    local p = wheel.physics
    local h = RealisticPhysics.hop
    if h.useMotorSpeed and getWheelShapeAxleSpeed ~= nil and p ~= nil and wheel.node ~= nil and p.wheelShape ~= nil
        and p.wheelShape ~= 0 and p.wheelShapeCreated then
        local ok, v = pcall(getWheelShapeAxleSpeed, wheel.node, p.wheelShape)
        if ok and type(v) == "number" then
            return v, "motor"
        end
    end
    local node = wheel.driveNode or wheel.repr
    if node ~= nil and st ~= nil and dt ~= nil and dt > 0 then
        local rx = getRotation(node)
        st.lastRot = st.lastRot or {}
        local last = st.lastRot[wheel]
        st.lastRot[wheel] = rx
        if last ~= nil then
            local d = rx - last
            while d > math.pi do d = d - 2 * math.pi end
            while d < -math.pi do d = d + 2 * math.pi end
            return d / (dt * 0.001), "rotacio"
        end
    end
    return nil, nil
end

-- Motor terheltseg 0..1: a motor sajat terheles-erteke, vagy a gazpedal allasa. Ismeretlen: 1.
function RealisticPhysics.getMotorLoad(vehicle)
    local m = vehicle.spec_motorized
    local load = m ~= nil and (m.actualLoadPercentage or m.smoothedLoadPercentage) or nil
    local dr = vehicle.spec_drivable
    local throttle = dr ~= nil and dr.axisForward or nil
    if load == nil and throttle == nil then
        return 1
    end
    return math.max(0, math.min(1, math.max(load or 0, math.abs(throttle or 0))))
end

-- Csatolt eszkozok sulyozott tomege a jarmu sajat tomegehez kepest (az elore kapcsoltak kisebb sullyal)
function RealisticPhysics.getAttachedMassRatio(vehicle)
    if vehicle.getAttachedImplements == nil or vehicle.getTotalMass == nil then
        return 0
    end
    local own = vehicle:getTotalMass(true)
    if own == nil or own <= 0 then
        return 0
    end
    local h = RealisticPhysics.hop
    local aj = vehicle.spec_attacherJoints
    local weighted = 0
    for _, imp in ipairs(vehicle:getAttachedImplements()) do
        local obj = imp.object
        if obj ~= nil and obj.getTotalMass ~= nil then
            local w = 1
            local joint = aj ~= nil and aj.attacherJoints ~= nil and aj.attacherJoints[imp.jointDescIndex] or nil
            if joint ~= nil and joint.jointTransform ~= nil and vehicle.rootNode ~= nil then
                local ok, _, _, z = pcall(localToLocal, joint.jointTransform, vehicle.rootNode, 0, 0, 0)
                if ok and z ~= nil and z > 0 then
                    w = h.towFrontWeight
                end
            end
            weighted = weighted + w * (obj:getTotalMass(false) or 0)
        end
    end
    return weighted / own
end

-- A kerek alatti talaj osztalya (road / hard / field / soft / snow). Tobb lehetseges mezot megprobal; ha egyiket sem talalja: road.
function RealisticPhysics.getGroundClass(p)
    local h = RealisticPhysics.hop
    local onField = p.isOnField
    if onField == nil and type(p.densityType) == "number" then
        onField = p.densityType >= (h.fieldDensityMin or 2)
    end
    if p.hasSnowContact == true then
        return "snow"
    end
    if p.rsMudField == true then
        return "field"   -- festett sar (a Tapadas modul olvassa): szanto-szeru, nem kemeny
    end
    if onField == true then
        return "field"
    end
    local coeff = p.tireGroundFrictionCoeff
    if type(coeff) == "number" then
        if coeff >= h.roadCoeff then return "road" end
        if coeff >= h.hardCoeff then return "hard" end
        return "soft"
    end
    return "road"
end

-- Tengely-csoport (rpmFollow): az azonos meretu, azonos hosszanti helyzetu kerekek (egy tengely bal + jobb, ikerkerek) kozos ritmust kapnak,
-- igy egyutt ugranak (nem billegnek oldalra); a kulonbozo tengelyek (kisebb elso / nagyobb hatso kerek) kulon ritmusuak.
local function wheelGroup(vehicle, st, wheel, p, h)
    local z = 0
    local nd = wheel.repr or wheel.driveNode or wheel.node
    if nd ~= nil and vehicle.rootNode ~= nil and localToLocal ~= nil then
        local ok, _, _, lz = pcall(localToLocal, nd, vehicle.rootNode, 0, 0, 0)
        if ok and type(lz) == "number" then
            z = lz
        end
    end
    local r = p.radius or h.refRadius
    st.groups = st.groups or {}
    for i, g in ipairs(st.groups) do
        if math.abs(g.z - z) < 0.3 and math.abs(g.r - r) < 0.03 then
            return i
        end
    end
    st.groups[#st.groups + 1] = {z = z, r = r, phase = 0, mi = 0, mn = 0}
    return #st.groups
end

-- A kamion-profil nezete: a hop-tabla ertekei, a 'truck.set' kulcsaival felulirva (elo: a set tabla ertekei azonnal hatnak). Egy kozos nezet minden kamionnak.
local truckView, truckViewBase
local function getTruckView(hb)
    if truckView == nil or truckViewBase ~= hb then
        truckViewBase = hb
        truckView = setmetatable({}, {__index = function(_, k)
            local t = hb.truck
            local s = t ~= nil and t.set or nil
            local v = s ~= nil and s[k] or nil
            if v ~= nil then
                return v
            end
            return hb[k]
        end})
    end
    return truckView
end

-- A jarmu SAJAT rakomanyanak aranya az ures tomeghez kepest (0 = ures; 1 = a rakomany annyi, mint az ures jarmu)
local function ownCargoRatio(vehicle)
    if vehicle.getTotalMass == nil or RealisticPhysics.getEmptyMass == nil then
        return 0
    end
    local empty = RealisticPhysics.getEmptyMass(vehicle)
    local ok, total = pcall(vehicle.getTotalMass, vehicle, true)
    if empty == nil or empty <= 0 or not ok or type(total) ~= "number" then
        return 0
    end
    return math.max(0, total / empty - 1)
end

function RealisticPhysics.updateHop(vehicle, dt)
    local h = RealisticPhysics.hop
    local spec = vehicle.spec_wheels
    if spec == nil or spec.wheels == nil or vehicle.spec_motorized == nil or vehicle.lastSpeedReal == nil or dt == nil then
        return
    end
    local st = vehicle.rsHop
    if st == nil then
        st = {w = {}}
        vehicle.rsHop = st
    end

    -- autoknal (CARS kategoria) nincs pattogas
    if not h.cars then
        if st.isCar == nil then
            local ok, cat = pcall(RealisticPhysics.getCategoryName, vehicle)
            if ok and cat ~= nil then
                st.isCar = (cat == "CARS")
            end
        end
        if st.isCar == true then
            return
        end
    end

    -- kamion-profil: a TRUCKS (categories) kategoriaju jarmuveken a h a kamion-nezet (a truck.set felulirja a hop alapjat)
    local T = h.truck
    local truck = false
    if T ~= nil and T.enabled then
        if st.cat == nil then
            local ok, cat = pcall(RealisticPhysics.getCategoryName, vehicle)
            if ok and cat ~= nil then
                st.cat = cat
            end
        end
        truck = st.cat ~= nil and T.categories ~= nil and T.categories[st.cat] == true
    end
    if truck then
        h = getTruckView(h)
    end

    local vSpeed = math.abs(vehicle.lastSpeedReal) * 1000   -- m/s

    -- jarmu-szintu szorzok: motorterheles, csatolt teher, sebesseg
    local common = 1
    if h.loadEnabled then
        local load = RealisticPhysics.getMotorLoad(vehicle)
        common = common * (h.loadMin + (1 - h.loadMin) * load)
    end
    if h.towEnabled then
        st.towT = (st.towT or 0) - dt
        if st.towT <= 0 then
            st.towT = 500
            st.towRatio = RealisticPhysics.getAttachedMassRatio(vehicle)
        end
        common = common * (1 - h.towReduction * math.max(0, math.min(1, (st.towRatio or 0) / math.max(0.01, h.towFullRatio))))
    end
    if truck and (T.cargoReduction or 0) > 0 then
        st.cargoT = (st.cargoT or 0) - dt
        if st.cargoT <= 0 then
            st.cargoT = 500
            st.cargoRatio = ownCargoRatio(vehicle)
        end
        common = common * (1 - T.cargoReduction * math.max(0, math.min(1, (st.cargoRatio or 0) / math.max(0.01, T.cargoFullRatio or 1))))
    end
    do
        -- sima lecsengés a jarmu sebessegevel: fadeStartSpeed-ig teljes, fadeEndSpeed-ig S-gorbevel (smoothstep) nullara
        local a = h.fadeStartSpeed or 1.39
        local b = math.max(a + 0.1, h.fadeEndSpeed or 2.78)
        local x = math.max(0, math.min(1, (vSpeed - a) / (b - a)))
        common = common * (1 - x * x * (3 - 2 * x))
    end

    local smooth = math.min(1, dt * 0.01)
    local mass = vehicle.getTotalMass ~= nil and vehicle:getTotalMass(true) or nil
    local n = #spec.wheels
    local kickOn = h.kick ~= nil and h.kick > 0 and addForce ~= nil and mass ~= nil and mass > 0 and n > 0
    local rpmMode = h.rpmFollow == true
    if st.groups ~= nil then
        for _, g in ipairs(st.groups) do
            g.mi, g.mn = 0, 0
        end
        -- tengelyenkenti atlagos pattogas-erosseg (az elozo kepkockabol; a w.i simitott, ez nem szamit)
        for _, w0 in pairs(st.w) do
            local g = w0.group ~= nil and st.groups[w0.group] or nil
            if g ~= nil then
                local a = math.min(1, w0.i / math.max(0.01, h.axleActive or 0.15))   -- 0 = all, 1 = poerog (folytonos atmenet)
                g.mi = g.mi + a * w0.i
                g.mn = g.mn + a
            end
        end
        for _, g in ipairs(st.groups) do
            g.mean = g.mn > 0.001 and g.mi / g.mn or 0
        end
    end
    local share = math.max(0, math.min(1, h.axleShare or 0))
    -- jarmu-szintu ritmus-adatok: a pattogo kerekek keruleti sebessege es talaj-szorzoja (a pattogas erosseggel sulyozva)
    local sumI, sumIWS, sumIGF, sumWS, cntWS = 0, 0, 0, 0, 0

    for _, wheel in ipairs(spec.wheels) do
        local p = wheel.physics
        if p ~= nil then
            local w = st.w[wheel]
            if w == nil then
                w = {i = 0, phase = 0}
                st.w[wheel] = w
                w.group = wheelGroup(vehicle, st, wheel, p, h)
            end

            -- ennek a kereknek a kipoergese (m/s), talaja es szogsebessege
            local slip, ground, omega, wsurf = 0, 1, nil, nil
            w.gf = 1
            if h.enabled then
                local axle = RealisticPhysics.getWheelAxleSpeed(wheel, st, dt)
                if axle ~= nil then
                    omega = math.abs(axle)
                    local ws = omega * (p.radius or 0.5)
                    wsurf = ws
                    if ws > h.minWheelSpeed and (ws - vSpeed) > h.minSlipSpeed then
                        slip = ws - vSpeed
                    end
                    if h.groundEnabled then
                        local gc = RealisticPhysics.getGroundClass(p)
                        ground = h.ground[gc] or 1
                        w.gf = (h.groundFreq ~= nil and h.groundFreq[gc]) or 1
                    end
                end
            end

            -- erosseg: 0 a kuszob alatt; a kuszobnel baseline, a teljes kipoergesnel 1; kozte curve-kitevos gorbe
            local target = 0
            if slip > 0 then
                local x = math.max(0, math.min(1, (slip - h.minSlipSpeed) / math.max(0.1, (h.fullSlipSpeed or 5) - h.minSlipSpeed)))
                local base = math.max(0, math.min(1, h.baseline or 0))
                target = base + (1 - base) * x ^ (h.curve or 2)
            end
            target = target * ground * common
            w.i = w.i + (target - w.i) * smooth

            if wsurf ~= nil then
                sumI = sumI + w.i
                sumIWS = sumIWS + w.i * wsurf
                sumIGF = sumIGF + w.i * w.gf
                sumWS = sumWS + wsurf
                cntWS = cntWS + 1
            end

            local g0 = w.group ~= nil and st.groups[w.group] or nil
            local wi = w.i
            if share > 0 and g0 ~= nil then
                local a = math.min(1, w.i / math.max(0.01, h.axleActive or 0.15))
                wi = w.i + ((g0.mean or w.i) - w.i) * share * a   -- a poergo kerekek atlagolnak (nem lokik oldalra); az allo kerek marad onmaga
            end
            if wi > 0.02 then
                local s = math.sin(st.groups[w.group].phase)   -- az azonos tengely kerekei ugyanazzal a fazissal ugranak (nem csuszhatnak el egymashoz kepest)
                w.active = true
                if kickOn then
                    local node = wheel.node
                    local pos = wheel.repr or wheel.driveNode or wheel.node
                    if node ~= nil and pos ~= nil then
                        local x, y, z = getWorldTranslation(pos)
                        addForce(node, 0, mass * h.kick * wi * s / n, 0, x, y, z, false)
                    end
                end
            elseif w.active then
                w.active = false
            end
        end
    end

    -- RITMUS: egyetlen kozos frekvencia az egesz gepre (a kis es a nagy kerek ugyanannyi Hz-cel ugrik); a tengelyek sajat fazist kapnak (egy tengely bal + jobb kereke
    -- kozos fazison megy, kulon fazis oldalra billegtetne a gepet).
    --   alap (rpmFollow): a pattogo kerekek KERULETI SEBESSEGE szerint no; a talaj (szanto, ho) lassitja (groundFreq)
    --   rpmFollow = false: fix frekvencia a kerek merete szerint (kisebb kerek = gyorsabb ugras), tengelyenkent
    if st.groups ~= nil then
        local a = math.min(1, dt / math.max(1, h.freqSmoothMs or 250))
        local lo, hi = h.minFrequency or 0.1, h.maxFrequency or 20
        -- talaj-szorzo: a pattogo kerekek talajanak atlaga (ha egyik sem pattog, az utolso ertek marad)
        if sumI > 0.001 then
            st.gf = sumIGF / sumI
        end
        local gf = h.groundEnabled and (st.gf or 1) or 1
        local vFreq
        if rpmMode then
            if cntWS > 0 then
                local ws = sumI > 0.001 and sumIWS / sumI or sumWS / cntWS   -- a pattogo kerekek keruleti sebessege (ha egyik sem, az osszes atlaga)
                local ft = h.frequency * (ws / math.max(0.1, h.refSpeed or 3.0)) ^ (h.rpmExp or 1)
                ft = math.max(lo, math.min(hi, ft)) * gf
                st.freq = st.freq == nil and ft or st.freq + (ft - st.freq) * a
            end
            vFreq = st.freq or h.frequency * gf
            st.hz = vFreq
            st.phase = ((st.phase or 0) + dt * 0.001 * vFreq * 2 * math.pi) % (2 * math.pi)
        end
        for _, g in ipairs(st.groups) do
            if rpmMode then
                g.hz = vFreq
                g.phase = st.phase
            else
                local freq = h.frequency
                if g.r > 0.05 and (h.radiusExp or 0) ~= 0 then
                    freq = freq * (h.refRadius / g.r) ^ h.radiusExp
                end
                freq = math.max(lo, math.min(hi, freq)) * gf
                g.hz = freq
                g.phase = (g.phase + dt * 0.001 * freq * 2 * math.pi) % (2 * math.pi)
            end
        end
    end
end

RealisticPhysics.addTicker("hop", RealisticPhysics.updateHop, {server = true})

function RealisticPhysics:consoleHop(arg)
    local h = RealisticPhysics.hop
    if arg ~= nil then
        h.enabled = string.lower(arg) ~= "off"
    end
    local out = ("Pattogas kipoergeskor: %s | ritmus: %s (%.1f Hz @ %.1f m/s keruleti seb., %.1f-%.1f Hz) | tengely-atlag %.2f | loke %.1f | teljes pattogas %.1f m/s kipoergesnel | talaj (ero): ut x%.2f, kemeny x%.2f, szanto x%.2f, puha x%.2f, ho x%.2f | talaj (ritmus): szanto x%.2f, puha x%.2f, ho x%.2f  |  rsHop [on|off]"):format(
        h.enabled and "BE" or "KI", h.rpmFollow == true and "keruleti sebesseg szerint, kozos az egesz gepre" or "fix, a kerek merete szerint", h.frequency, h.refSpeed or 0, h.minFrequency or 0, h.maxFrequency or 0,
        h.axleShare or 0, h.kick, h.fullSlipSpeed, h.ground.road or 1, h.ground.hard or 1, h.ground.field or 1, h.ground.soft or 1, h.ground.snow or 1,
        (h.groundFreq or {}).field or 1, (h.groundFreq or {}).soft or 1, (h.groundFreq or {}).snow or 1)
    local T = h.truck
    if T ~= nil then
        local s = T.set or {}
        out = out .. ("\n  kamion-profil: %s | ritmus %.1f-%.1f Hz (%.1f Hz @ refSpeed) | loke %.1f | sajat rakomany: -%.0f%% teli kamionnal | rsSet hop.truck.set.<kulcs> <ertek>, rsSet hop.truck.enabled off"):format(
            T.enabled and "BE" or "KI", s.minFrequency or h.minFrequency or 0, s.maxFrequency or h.maxFrequency or 0, s.frequency or h.frequency or 0, s.kick or h.kick or 0, (T.cargoReduction or 0) * 100)
    end
    return out
end

addConsoleCommand("rsHop", "Pattogas kipoergeskor: rsHop [on|off]", "consoleHop", RealisticPhysics)
