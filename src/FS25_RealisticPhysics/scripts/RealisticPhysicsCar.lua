-- Realistic Physics (FS25) - szemelyauto / terepjaro / kisteherauto futomu: bolti tipusvalasztas, tomeg szerinti rugo es csillapitas
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- AUTO FUTOMU. A bolti kategoriaja CARS (motoros, legalabb 4 kerekes) jarmuvek lengo kerekei a bolti "Futomu" valasztas szerinti tipus
-- ertekeit kapjak. Tipusok (a bolti lista sorrendje): street (szemelyauto, utcai), sport (sportauto), offroad (terepjaro), van (kisteherauto).
-- Alapertelmezett (ha nincs bolti valasztas, pl. a mentesben mar meglevo autonal): default.
-- SULYELOSZLAS (frontShare): a cel-sulyeloszlast a Stab modul allitja be (a sulypont hosszirany eltolasaval), lasd rsStab. MAGASSAG (height): a kocsi
-- gyarihoz kepesti magassaga, a kerek-alap (deltaY) eltolasaval: + = magasabb, - = alacsonyabb.
-- MINDEN tipushoz tengelyenkent (front / hatso rear) megadhato, a Gepek (Machines) szakasz egysegeivel:
--   spring : rugo (a gyari XML egysegeben, a jatek 10-zel szorozza; pl. 5 = 50 kN/m). 0 = gyari
--   damper : csillapitas (a gyari XML egysege). 0 = gyari
--   travel : suspTravel, a rugoutat / lenges hossza (m). 0 = gyari
--   initialCompression : % (pl. 40): a nyugalmi osszenyomodas a lenges hanyadresze (deltaY = (1 - ic) * lenges). 0 = AUTOMATA: a kocsi a
--     gyari magassagon ul (a puhabb / kemenyebb rugo nyugalmi osszenyomodasat a mod kompenzalja, mint a kamionoknal)
-- TOMEG SZERINTI SKALAZAS: a megadott ertekek a refT (1.5 t) tomegu auto ertekei. Minden mas auto (ures tomeg, minT..maxT koze szoritva) az
-- ertekeket (tomeg / refT) ^ kitevo szorzoval kapja (exponents): spring 1 = egyenesen aranyos (a ketszer nehezebb auto rugoja ketszeres, igy
-- ugyanannyira ul be, a sajatfrekvencia allando), damper 1 = a csillapitasi tenyezo is allando (c ~ sqrt(rugo * tomeg) ~ tomeg), travel 0 =
-- a rugoutat nem skalazodik. 0 = nincs skalazas (minden auto ugyanazt kapja), 0.5 = fele annyira.
-- Egy tipus sajat refT / minT / maxT / exponents ertekkel feluliirhatja a kozosot.
-- ALAPERTEKEK: a rugo a kerek nyugalmi terhelesebol (1.5 t-os auto: kerekenkent kb. 0.375 t) a kivant sajatfrekvenciabol szamolva:
--   rugo (XML egyseg) = 1.48 * f^2 (f Hz-ben), csillapitas = zeta * 4.71 * f. A lenges olyan hosszu, hogy a nyugalmi osszenyomodas a lenges
--   kb. 35-45%-a. Az elso a puhabb, a hatso kicsit kemenyebb tengely. Ez a jatek mertekegysegeinek becslese: jatek kozben az rsCar
--   kiirja kerekenkent a gyari es az uj rugot / csillapitast / rugout -> a kapott ertekeket ird at ide, ha mas erzes kell.
-- Biztonsagi hatarok: a rugo a gyari springMin - springMax-szorosa koze esik; a nyugalmi osszenyomodas legfeljebb a lenges maxCompressFrac
-- resze (ennel kemenyebbre emeli a rugot); a csillapitas a gyari damperMin - damperMax-szorosa koze esik. A nagyon rovid (< minFactoryTravel)
-- lengesu, merev kerekekhez nem nyul. Kiegeszito: az rsCar kiirja a jarmu tomeget es a skalazo szorzokat.
-- A kerek-fizika csak a szerveren / egyjatekos modban modosul. Konzol:
--   rsCar                              - a vezetett auto tipusa, tomege, kerekei (gyari -> uj)
--   rsCar on|off                       - a modul ki / bekapcsolasa (minden autora)
--   rsCar type <street|sport|offroad|van|auto>  - a vezetett autora ideiglenesen masik tipus (kiprobalashoz; "auto" = a bolti valasztas)
--   rsCar set <tipus> <front|rear> <spring|damper|travel|initialCompression> <ertek>  - elo atiras, es azonnal ujraszamol
--   rsCar reapply                      - minden auto ujraszamolasa a tablaza ertekeibol
---------------------------------------------------------------------
RealisticPhysics.car = {
    enabled = true,
    categories = {CARS = true},
    minWheels = 4,
    minFactoryTravel = 0.03,   -- m: ennel kisebb gyari lengesu kerekhez nem nyul (merev tengely)
    minRestT = 0.05,           -- t: ennel kisebb nyugalmi terhelesu kereket kihagy (nincs megbizhato adat)
    refT = 1.5,                -- t: az ertekek ennek az autonak a tomegere vonatkoznak
    minT = 0.6,                -- t: ennel konnyebb auto ugy szamit, mintha minT lenne (a skalazas also hatara)
    maxT = 6.0,                -- t: ennel nehezebb auto ugy szamit, mintha maxT lenne (felso hatar)
    exponents = {spring = 1, damper = 1, travel = 0},
    default = "street",
    -- biztonsagi hatarok
    maxCompressFrac = 0.55,    -- nyugalmi allapotban legfeljebb a lenges ennyi resze nyomodik ossze
    springMin = 0.1,           -- a rugo a gyari rugo ennyi - ennyiszerese koze esik
    springMax = 8.0,
    damperMin = 0.1,           -- a csillapitas a gyari ennyi - ennyiszerese koze esik
    damperMax = 8.0,
    -- Minden tipushoz: frontShare = a cel-sulyeloszlas (az elso tengelyre eso resz, 0.60 = 60/40), height = a kocsi magassaga a gyarihoz kepest (m, + = magasabb,
    -- - = alacsonyabb), tengelyenkent spring / damper / travel / initialCompression. A rugo es a csillapitas a kerekenkenti terhelesbol szamolva (1.5 t-os autora):
    --   rugo (XML egyseg) = kerek-tomeg(kg) * 0.0039478 * f^2   csillapitas = 4.712 * zeta * f * kerek-tomeg(kg) / 375    (f = sajatfrekvencia Hz-ben)
    -- szemelyauto 60/40 (elso 450 kg, hatso 300 kg kerekenkent): f elol kb. 1.70 / hatul kb. 1.90 Hz (a hatso kicsit kemenyebb: lapos menet), zeta 0.35
    -- sportauto 50/50 (375 kg): f kb. 2.45 / 2.65 Hz, zeta 0.45, rovid lenges, 2.5 cm-rel alacsonyabb
    -- terepjaro 55/45 (412 / 338 kg): f kb. 1.60 / 1.70 Hz, zeta 0.35, hosszabb lenges, 2.5 cm-rel magasabb
    -- kisteherauto 60/40 (ures, 450 / 300 kg): elol kb. 1.70 Hz, hatul kb. 2.6 Hz (erosen kemeny laprugo, a nagy rakomanyra meretezve), 1 cm-rel magasabb
    types = {
        street = {
            frontShare = 0.60, height = 0,
            front = {spring = 5.10, damper = 3.36, travel = 0.20, initialCompression = 0},
            rear  = {spring = 4.30, damper = 2.51, travel = 0.18, initialCompression = 0},
        },
        sport = {
            frontShare = 0.50, height = -0.025,
            front = {spring = 8.77, damper = 5.17, travel = 0.12, initialCompression = 0},
            rear  = {spring = 10.36, damper = 5.62, travel = 0.12, initialCompression = 0},
        },
        offroad = {
            frontShare = 0.55, height = 0.025,
            front = {spring = 4.10, damper = 2.88, travel = 0.24, initialCompression = 0},
            rear  = {spring = 3.82, damper = 2.51, travel = 0.24, initialCompression = 0},
        },
        van = {
            frontShare = 0.60, height = 0.01,
            front = {spring = 5.10, damper = 3.07, travel = 0.20, initialCompression = 0},
            rear  = {spring = 8.02, damper = 2.94, travel = 0.18, initialCompression = 0},
        },
    },
}

local G = 9.81

local function clamp(x, lo, hi)
    return math.max(lo, math.min(hi, x))
end

local function springScale()
    return (Vehicle ~= nil and tonumber(Vehicle.SPRING_SCALE)) or 10
end

-- Auto-e (motoros, CARS kategoria, legalabb minWheels kerek, nem kizart)
function RealisticPhysics.carEligible(vehicle)
    local C = RealisticPhysics.car
    if vehicle == nil or vehicle.spec_wheels == nil or vehicle.spec_motorized == nil then
        return false, "nem motoros jarmu"
    end
    local spec = vehicle.spec_wheels
    if spec.wheels == nil or #spec.wheels < C.minWheels then
        return false, "kevesebb mint " .. C.minWheels .. " kerek"
    end
    local excluded, why = RealisticPhysics.isExcluded(vehicle)
    if excluded then
        return false, why
    end
    local cat = RealisticPhysics.getCategoryName(vehicle)
    if cat == nil or C.categories[cat] ~= true then
        return false, "a kategoria (" .. tostring(cat) .. ") nem auto"
    end
    return true
end

-- A jarmu tipusa: konzolos felulbiralas, bolti valasztas, vagy az alap
function RealisticPhysics.carTypeKey(vehicle)
    local C = RealisticPhysics.car
    if vehicle.rsCarForce ~= nil and C.types[vehicle.rsCarForce] ~= nil then
        return vehicle.rsCarForce
    end
    local fn = RealisticPhysics.suspensionChoice
    if fn ~= nil then
        local ok, c, _, kind = pcall(fn, vehicle)
        if ok and c ~= nil and kind == "car" and C.types[c.key] ~= nil then
            return c.key
        end
    end
    return C.default
end

local function wheelIsFront(vehicle, p)
    local wheel = p.wheel
    if wheel == nil or vehicle.rootNode == nil then
        return nil
    end
    local node = wheel.driveNode or wheel.repr or wheel.node
    if node == nil then
        return nil
    end
    local ok, _, _, z = pcall(localToLocal, node, vehicle.rootNode, 0, 0, 0)
    if not ok or z == nil then
        return nil
    end
    local center = 0
    if vehicle.size ~= nil and vehicle.size.lengthOffset ~= nil then
        center = vehicle.size.lengthOffset
    end
    return z > center
end

local function setDamper(p, v)
    p.damperRelaxationLowSpeed = v
    p.damperRelaxationHighSpeed = v * 0.7
    p.damperCompressionLowSpeed = v * 0.9
    p.damperCompressionHighSpeed = p.damperCompressionLowSpeed * 0.2
end

-- A tomeg szerinti szorzok: visszaadja a tomeget (t), a forrasat es a rugo / csillapitas / lenges szorzokat
local function carScales(vehicle, typeDef)
    local C = RealisticPhysics.car
    local refT = tonumber(typeDef.refT) or C.refT
    local minT, maxT = tonumber(typeDef.minT) or C.minT, tonumber(typeDef.maxT) or C.maxT
    local ex = typeDef.exponents or C.exponents
    local mass, src = RealisticPhysics.getEmptyMass(vehicle)
    local ratio = 1
    if mass ~= nil and refT > 0 then
        ratio = clamp(mass, minT, maxT) / refT
    end
    local function pw(e)
        e = tonumber(e) or 0
        if e == 0 or ratio == 1 then
            return 1
        end
        return ratio ^ e
    end
    return {mass = mass, src = src, refT = refT, ratio = ratio, spring = pw(ex.spring), damper = pw(ex.damper), travel = pw(ex.travel)}
end

-- Egy kerek terve a tengely-ertekekbol (egyszer szamolva, a gyari adatokbol): uj rugo, csillapitas, lenges, nyugalmi helyzet
local function wheelPlan(p, axle, sc, typeDef)
    local C = RealisticPhysics.car
    local o = p.rsC
    local rest = o.rest0
    local plan = {}
    -- lenges
    local travel1 = o.travel0
    if (tonumber(axle.travel) or 0) > 0 then
        travel1 = axle.travel * sc.travel
    end
    plan.travel = travel1
    -- rugo (tarolt egyseg = XML * SPRING_SCALE)
    local k = o.spring0
    if (tonumber(axle.spring) or 0) > 0 then
        k = axle.spring * sc.spring * springScale()
    end
    k = math.max(k, rest * G / (C.maxCompressFrac * travel1))
    k = clamp(k, o.spring0 * C.springMin, o.spring0 * C.springMax)
    plan.k = k
    -- csillapitas
    local c = o.damper0
    if (tonumber(axle.damper) or 0) > 0 then
        c = axle.damper * sc.damper
    end
    plan.c = clamp(c, o.damper0 * C.damperMin, o.damper0 * C.damperMax)
    -- nyugalmi helyzet
    local ic = tonumber(axle.initialCompression) or 0
    if ic > 0 then
        plan.delta = math.max(0.002, (1 - math.min(100, ic) / 100) * travel1)
        plan.auto = false
    else
        -- a gyari magassag megtartasa: a nyugalmi osszenyomodas kulonbsege (uj rugo - gyari rugo) a deltaY-ban
        local comp = o.comp0 + (rest * G / k - rest * G / o.spring0)
        comp = clamp(comp, 0.005, math.max(0.006, travel1 - 0.002))
        plan.delta = math.max(0.002, travel1 - comp)
        plan.auto = true
    end
    -- a kocsi magassaga (a gyarihoz kepest): magasabb = kisebb deltaY, alacsonyabb = nagyobb deltaY
    local h = tonumber(typeDef ~= nil and typeDef.height or 0) or 0
    plan.height = h
    if h ~= 0 then
        plan.delta = clamp(plan.delta - h, 0.002, travel1 + 0.08)
    end
    return plan
end

local function wheelApply(p)
    local plan = p.rsC.plan
    p.spring = plan.k
    setDamper(p, plan.c)
    p.suspTravel = plan.travel
    p.deltaYOriginal = plan.delta
    p.deltaY = plan.delta + (p.sink or 0)
    RealisticPhysics.markDirty(p, "Car")
    if p.updateBase ~= nil then
        pcall(p.updateBase, p)
    end
end

local function wheelRestore(p)
    local o = p.rsC
    if o == nil then
        return
    end
    p.spring = o.spring0
    p.suspTravel = o.travel0
    p.deltaYOriginal = o.delta0
    p.deltaY = o.delta0 + (p.sink or 0)
    setDamper(p, o.damper0)
    RealisticPhysics.markDirty(p, "Car")
    if p.updateBase ~= nil then
        pcall(p.updateBase, p)
    end
end

-- A jarmu kerekeinek terve; visszaad: kulcs, kerekek listaja (a kezelt kerekek), info (kerekenkent), skalazo adatok. nil: a kerekek meg nem toltottek be
local function carSetup(vehicle)
    local C = RealisticPhysics.car
    local spec = vehicle.spec_wheels
    if spec == nil or spec.wheels == nil or #spec.wheels == 0 then
        return nil
    end
    local key = RealisticPhysics.carTypeKey(vehicle)
    local typeDef = C.types[key]
    local sc = carScales(vehicle, typeDef)
    local wheels, info = {}, {}
    for i, w in ipairs(spec.wheels) do
        local p = w.physics
        if p == nil or p.spring == nil or p.suspTravel == nil or p.damperRelaxationLowSpeed == nil then
            return nil
        end
        if p.rsC == nil then
            local tv = RealisticPhysics.wheelTravelInfo(p)
            p.rsC = {
                spring0 = p.spring, damper0 = p.damperRelaxationLowSpeed, travel0 = tv.travel0, delta0 = tv.delta0, comp0 = tv.comp0,
                rest0 = tonumber(p.restLoad) or 0,
            }
        end
        local o = p.rsC
        local front = wheelIsFront(vehicle, p)
        local row = {index = i, p = p}
        if front == nil then
            row.status = "ismeretlen helyzet"
        elseif o.travel0 < C.minFactoryTravel then
            row.status = ("kimarad: gyari lenges %.1f cm (merev tengely)"):format(o.travel0 * 100)
        elseif o.rest0 < C.minRestT or o.spring0 <= 0 or o.damper0 <= 0 then
            row.status = "kimarad: nincs megbizhato nyugalmi terheles / rugo / csillapitas"
        else
            local axle = typeDef[front and "front" or "rear"]
            o.plan = wheelPlan(p, axle, sc, typeDef)
            row.front = front
            row.status = front and "ELSO" or "HATSO"
            wheels[#wheels + 1] = p
        end
        info[#info + 1] = row
    end
    return key, wheels, info, sc
end

local function carStart(vehicle)
    local st = vehicle.rsCar
    if st ~= nil then
        for _, p in ipairs(st.wheels) do
            wheelRestore(p)
            p.rsC.plan = nil
        end
    end
    vehicle.rsCar, vehicle.rsCarOk, vehicle.rsCarTries = nil, nil, nil
end

function RealisticPhysics.carTick(vehicle, dt)
    local C = RealisticPhysics.car
    if vehicle.rsCarOk == false or not vehicle.isServer then
        return
    end
    local st = vehicle.rsCar
    if vehicle.rsCarOk == nil then
        if not RealisticPhysics.carEligible(vehicle) then
            vehicle.rsCarOk = false
            return
        end
        -- a tomeg a teljes betoltes utan megbizhato: nehany probalkozas, utana tomeg nelkul (szorzo 1)
        local mass = RealisticPhysics.getEmptyMass(vehicle)
        if mass == nil and (vehicle.rsCarTries or 0) < 20 then
            vehicle.rsCarTries = (vehicle.rsCarTries or 0) + 1
            return
        end
        local key, wheels, info, sc = carSetup(vehicle)
        if key == nil then
            vehicle.rsCarTries = (vehicle.rsCarTries or 0) + 1
            if vehicle.rsCarTries >= 40 then
                vehicle.rsCarOk = false
                vehicle.rsCarWhy = "a kerekek fizikaja nem toltott be"
            end
            return
        end
        if #wheels == 0 then
            vehicle.rsCarOk = false
            vehicle.rsCarWhy = "nincs lengo kerek"
            vehicle.rsCarInfo = info
            return
        end
        st = {key = key, wheels = wheels, info = info, sc = sc, applied = false}
        vehicle.rsCar = st
        vehicle.rsCarOk = true
        if C.enabled then
            for _, p in ipairs(wheels) do
                wheelApply(p)
            end
            st.applied = true
        end
        if not RealisticPhysics.carLogged then
            RealisticPhysics.carLogged = true
            RealisticPhysics.logInfo(("RealisticPhysics: auto futomu: pelda: %s | tipus: %s | tomeg: %s t (szorzo rugo %.2f, csillapitas %.2f)"):format(
                tostring(string.match(tostring(vehicle.configFileName), "[^/]+$")), key,
                sc.mass ~= nil and ("%.2f"):format(sc.mass) or "ismeretlen", sc.spring, sc.damper))
        end
        return
    end
    if st == nil then
        return
    end
    -- kapcsolo (rsCar on|off): csak az allapotvaltaskor ir at
    if not C.enabled and st.applied then
        for _, p in ipairs(st.wheels) do
            wheelRestore(p)
        end
        st.applied = false
    elseif C.enabled and not st.applied then
        for _, p in ipairs(st.wheels) do
            wheelApply(p)
        end
        st.applied = true
    end
end

RealisticPhysics.addTicker("auto_futomu", RealisticPhysics.carTick, {server = true})
RealisticPhysics.addLoadHandler("auto_futomu", function(vehicle)
    RealisticPhysics.carTick(vehicle, nil)
end)

---------------------------------------------------------------------
-- KONZOL: rsCar
---------------------------------------------------------------------
local function describeCar(v)
    local st = v.rsCar
    if st == nil then
        if v.rsCarOk == false then
            return "kihagyva: " .. tostring(v.rsCarWhy or "nem auto / kizart")
        end
        return "meg nem futott"
    end
    local sc = st.sc
    local td = RealisticPhysics.car.types[st.key] or {}
    local out = {("AUTO | tipus: %s%s | cel-sulyeloszlas: %s | magassag: %+.1f cm | tomeg: %s t (ref %.2f t) | szorzo: rugo x%.2f, csillapitas x%.2f, rugout x%.2f | %s"):format(
        st.key, v.rsCarForce ~= nil and " (konzolos felulbiralas)" or "",
        td.frontShare ~= nil and ("%.0f/%.0f"):format(td.frontShare * 100, 100 - td.frontShare * 100) or "-", (tonumber(td.height) or 0) * 100,
        sc.mass ~= nil and ("%.2f"):format(sc.mass) or "ismeretlen (szorzo 1)", sc.refT, sc.spring, sc.damper, sc.travel,
        st.applied and "BE" or "KI")}
    for _, row in ipairs(st.info) do
        local p, o = row.p, row.p.rsC
        if row.front == nil or o.plan == nil then
            out[#out + 1] = ("  kerek %d: %s"):format(row.index, row.status)
        else
            local pl = o.plan
            local scale = springScale()
            out[#out + 1] = ("  kerek %d (%s): rugo %.2f -> %.2f | csillapitas %.2f -> %.2f | rugout %.1f -> %.1f cm | nyugalmi osszenyomodas %.1f cm (gyari %.1f) %s"):format(
                row.index, row.status, o.spring0 / scale, pl.k / scale, o.damper0, pl.c, o.travel0 * 100, pl.travel * 100,
                (pl.travel - pl.delta) * 100, o.comp0 * 100, pl.auto and "[gyari magassag]" or "[initialCompression]")
        end
    end
    return table.concat(out, "\n")
end

local function reapplyCars(vehicleOnly)
    local n = 0
    local list = vehicleOnly ~= nil and {vehicleOnly} or RealisticPhysics.getVehicles()
    for _, v in pairs(list) do
        if type(v) == "table" and v.spec_wheels ~= nil and (v.rsCar ~= nil or v.rsCarOk ~= nil) then
            carStart(v)
            RealisticPhysics.carTick(v, nil)
            n = n + 1
        end
    end
    return n
end
RealisticPhysics.carReapply = reapplyCars

function RealisticPhysics:consoleCar(a1, a2, a3, a4, a5)
    local C = RealisticPhysics.car
    local mode = a1 ~= nil and string.lower(tostring(a1)) or nil
    local note = nil
    local vehicle = RealisticPhysics.controlledVehicle ~= nil and RealisticPhysics.controlledVehicle() or nil
    if mode == "on" or mode == "off" then
        C.enabled = (mode == "on")
        note = "kapcsolo: " .. (C.enabled and "BE" or "KI") .. ", " .. reapplyCars() .. " auto ujraszamolva"
    elseif mode == "reapply" then
        note = reapplyCars() .. " auto ujraszamolva"
    elseif mode == "type" then
        local key = a2 ~= nil and string.lower(tostring(a2)) or nil
        if vehicle == nil then
            note = "nincs vezetett jarmu"
        elseif key == "auto" then
            vehicle.rsCarForce = nil
            reapplyCars(vehicle)
            if RealisticPhysics.stab ~= nil then RealisticPhysics.stab.reapplyAll() end
            note = "a bolti valasztas ervenyes"
        elseif key ~= nil and C.types[key] ~= nil then
            vehicle.rsCarForce = key
            reapplyCars(vehicle)
            if RealisticPhysics.stab ~= nil then RealisticPhysics.stab.reapplyAll() end
            note = "tipus: " .. key
        else
            note = "ismeretlen tipus; ervenyes: street, sport, offroad, van, auto"
        end
    elseif mode == "set" then
        local typeKey = a2 ~= nil and string.lower(tostring(a2)) or nil
        local axleKey = a3 ~= nil and string.lower(tostring(a3)) or nil
        local field = a4
        local value = tonumber(a5)
        local axle = C.types[typeKey or ""] ~= nil and C.types[typeKey][axleKey or ""] or nil
        if axle == nil or field == nil or axle[field] == nil or value == nil then
            note = "hasznalat: rsCar set <street|sport|offroad|van> <front|rear> <spring|damper|travel|initialCompression> <ertek>"
        else
            axle[field] = value
            note = ("%s.%s.%s = %s; %d auto ujraszamolva"):format(typeKey, axleKey, field, tostring(value), reapplyCars())
        end
    end
    local lines = {("Auto futomu: %s | refT %.2f t | rsCar [on|off|type <tipus>|set ...|reapply]%s"):format(
        C.enabled and "BE" or "KI", C.refT, note ~= nil and (" | " .. note) or "")}
    if vehicle ~= nil then
        lines[#lines + 1] = (string.match(tostring(vehicle.configFileName), "[^/]+$") or "?") .. " | " .. describeCar(vehicle)
    else
        lines[#lines + 1] = "(nincs vezetett jarmu)"
    end
    return table.concat(lines, "\n")
end

addConsoleCommand("rsCar", "Auto futomu (utcai / sport / terepjaro / kisteherauto): rsCar [on|off|type <tipus>|set ...|reapply]", "consoleCar", RealisticPhysics)

---------------------------------------------------------------------
-- DIAGNOSZTIKA: rsWheels - a vezetett jarmu kerekenkenti adatai (a rugozas / terheles oldalankenti osszehasonlitasahoz) es hogy melyik RP modul nyult hozza
---------------------------------------------------------------------
function RealisticPhysics:consoleWheels()
    local v = RealisticPhysics.controlledVehicle ~= nil and RealisticPhysics.controlledVehicle() or nil
    if v == nil or v.spec_wheels == nil or v.spec_wheels.wheels == nil then
        return "rsWheels: nincs vezetett jarmu"
    end
    local out = {("rsWheels | %s | csoport: %s | tomeg: %s t"):format(string.match(tostring(v.configFileName), "[^/]+$") or "?",
        tostring(RealisticPhysics.getGroup ~= nil and RealisticPhysics.getGroup(v) or "?"),
        tostring(RealisticPhysics.getEmptyMass ~= nil and RealisticPhysics.getEmptyMass(v) or "?"))}
    local vk = {}
    for k, val in pairs(v) do
        if type(k) == "string" and string.sub(k, 1, 2) == "rs" and val ~= nil and val ~= false then
            vk[#vk + 1] = k
        end
    end
    table.sort(vk)
    out[#out + 1] = "  jarmu RP-allapotok: " .. table.concat(vk, ", ")
    local root = v.rootNode
    local com = ""
    if getCenterOfMass ~= nil and v.components ~= nil and v.components[1] ~= nil then
        local ok, cx, cy, cz = pcall(getCenterOfMass, v.components[1].node)
        if ok and cz ~= nil then
            com = ("sulypont (komponens): x %.3f y %.3f z %.3f"):format(cx, cy, cz)
        end
    end
    out[#out + 1] = "  " .. com
    for i, wheel in ipairs(v.spec_wheels.wheels) do
        local p = wheel.physics
        if p ~= nil then
            local x, y, z = 0, 0, 0
            local node = wheel.repr or wheel.driveNode
            if node ~= nil and root ~= nil then
                pcall(function()
                    x, y, z = localToLocal(node, root, 0, 0, 0)
                end)
            end
            local ni = p.netInfo or {}
            local line = ("  kerek %d: x %+.3f z %+.3f y %+.3f | rugo %.2f x%.2f | csill. x%.2f | rugout %.3f | deltaY %.3f (eredeti %.3f) | sugar %.3f | restLoad %.2f | nyugalmi/aktualis rugohossz %.3f | talaj-erintes %s"):format(
                i, x, z, y, (tonumber(p.spring) or 0) / springScale(), tonumber(p.springMultiplier) or 1, tonumber(p.dampingMultiplier) or 1,
                tonumber(p.suspTravel) or 0, tonumber(p.deltaY) or 0, tonumber(p.deltaYOriginal) or 0, tonumber(p.radius) or 0, tonumber(p.restLoad) or 0,
                tonumber(ni.suspensionLength) or 0, tostring(ni.contact or ni.hasGroundContact or p.hasGroundContact))
            local pk = {}
            for k, val in pairs(p) do
                if type(k) == "string" and string.sub(k, 1, 2) == "rs" and val ~= nil and type(val) ~= "table" then
                    pk[#pk + 1] = k .. "=" .. tostring(val)
                end
            end
            table.sort(pk)
            if #pk > 0 then
                line = line .. " | RP: " .. table.concat(pk, " ")
            end
            out[#out + 1] = line
        end
    end
    return table.concat(out, "\n")
end

addConsoleCommand("rsWheels", "Kerekenkenti adatok a vezetett jarmuvon (diagnosztika): rsWheels", "consoleWheels", RealisticPhysics)
