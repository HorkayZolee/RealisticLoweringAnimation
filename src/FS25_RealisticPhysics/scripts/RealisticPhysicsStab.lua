-- Realistic Physics (FS25) - motoros jarmuvek sulypont-korrekcioja (traktor, kamion, auto, kombajn, rakodo)
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- MIT CSINAL
-- Minden jarmu a sajat XML-jeben kapja a sulypontjat (modellenkent mas, a modoknal gyakran becsult vagy tul magas). Ez a modul a
-- jarmu allo helyzeteben kiszamolja a valos hatarokat a kerekekbol (kerek sugar, tengelyek helye), es CSAK AKKOR mozdit a sulyponton,
-- ha az a hatarokon kivul esik. Ami mar valosagh u, azt nem bantja.
--   MAGASSAG   - a sulypont magassaga a talajtol legfeljebb  osztaly-szorzo * a legnagyobb kerek sugara  (traktor: 1.15 x) lehet;
--                efolott lejjebb huzza (legfeljebb maxLower meterrel). Ez csokkenti az oldalra borulast.
--   HOSSZIRANY - az elso tengelyre eso sulyarany (a sulypont tavolsaga a hatso tengelytol / tengelytav) frontShare tartomanyon belul marad.
--   OLDALIRANY - a sulypont legfeljebb latTol (2 cm) meterre lehet a kerekek kozepvonalatol (nyomtav-kozep); ha ennel messzebb van (pl. rosszul osszeallitott modnal a modell
--                el van tolva a fizikai gyokerhez kepest, ettol a jarmu az egyik oldalra dol), teljesen a kozepre huzza (legfeljebb maxLat meterrel).
-- AUTOK (CARS): a hosszirany nem tartomany, hanem CEL: az auto tipusa (szemelyauto 60/40, sportauto 50/50, terepjaro 55/45, kisteherauto 60/40; lasd
-- RealisticPhysics.car.types[..].frontShare) szerinti sulyeloszlas, a sulypont hosszirany eltolasaval (legfeljebb maxLong meter). Kapcsolo: carShare.
-- Csak a vezetett jarmu SAJAT sulypontjat modositja (a legnehezebb komponensen, ha az a tomeg legalabb minComponentShare resze).
-- Tobb komponensu (csuklos) jarmuveket, lancos jarmuveket es a gyari-gepeket (Machines) kihagyja. Potkocsikat nem erint (azokat a
-- Trailer / Cog fajl kezeli). Az eltolas a kozos sulypont-kezelovel megy (RealisticPhysics.comSetOffset, kulcs: "stab"): ki- / bekapcsolhato.
-- Csak a szerveren / egyjatekos modban szamol.
-- Konzol: rsStab [on|off|h <osztaly> <szorzo>|reapply]   - kiirja a vezetett jarmu mert adatait (magassag, tengelyarany, kerek-sugar)
---------------------------------------------------------------------
RealisticPhysics.stab = {
    enabled = true,
    minComponentShare = 0.85,   -- a legnehezebb komponens tomege ennyi resze legyen a jarmu tomegenek (kulonben kihagyja)
    minWheels = 3,
    heightTol = 0.05,           -- m: ennyivel a hatar folott meg nem nyul hozza
    maxLower = 0.35,            -- m: legfeljebb ennyivel huzza lejjebb
    frontShare = {0.25, 0.65},  -- az elso tengelyre eso sulyarany (0 = hatso tengely, 1 = elso tengely) megengedett tartomanya
    carShare = true,            -- true: az autoknal (CARS) a cel-sulyeloszlas a tipus szerint (RealisticPhysics.car.types[tipus].frontShare, pl. 0.60 = 60/40) - nem csak a tartomanyba huz
    carShareTol = 0.01,         -- ennyi (1 = 100%) elteres alatt nem mozdit az auto sulypontjan
    maxLong = 0.5,              -- m: hosszirany legfeljebb ennyit mozdul
    latTol = 0.02,              -- m: a kerekek kozepvonalatol (nyomtav-kozep) megengedett oldaleltérés; ennel nagyobbnal a sulypontot TELJESEN a kozepre huzza
    maxLat = 0.3,               -- m: oldalirany legfeljebb ennyit mozdul
    minWheelbase = 1.0,         -- m: ennel rovidebb tengelytavnal a hosszirany kimarad
    standKmh = 1.0,             -- km/h: ennel lassabban "all" a jarmu (ekkor merunk)
    -- sulypont magassaga / a legnagyobb kerek sugara - legfeljebb (csoportonkent; a RealisticPhysics.getGroup neveivel). Becsult ertekek,
    -- a konzol (rsStab) kiirja a vezetett jarmu valodi arant, ezek alapjan hangolhato.
    heightFactor = {
        TRACTORS = 1.15, HARVESTERS = 1.6, TRUCKS = 2.4, CARS = 1.7, MOTORBIKES = 1.7,
        FRONTLOADERVEHICLES = 1.2, WHEELLOADERVEHICLES = 1.2, TELELOADERVEHICLES = 1.4, SKIDSTEERS = 1.3, FORKLIFTS = 1.5,
        LOADERS = 1.2, FORESTRY = 1.4,
        DEFAULT = 1.6,
    },
}

local M = RealisticPhysics.stab

local function clamp(v, lo, hi)
    return math.max(lo, math.min(hi, v))
end

local warned = {}
local function warnOnce(key, text)
    if not warned[key] then
        warned[key] = true
        print("RealisticPhysics stab: " .. text)
    end
end

-- A legnehezebb komponens: csomopont es tomegarany
local function heavyNode(vehicle)
    local best, bm, total = nil, 0, 0
    if type(vehicle.components) == "table" then
        for _, c in ipairs(vehicle.components) do
            local m = tonumber(c.defaultMass) or tonumber(c.mass) or 0
            total = total + m
            if c.node ~= nil and m > bm then
                best, bm = c.node, m
            end
        end
    end
    if best == nil or total <= 0 then
        return nil, 0
    end
    return best, bm / total
end

local function eligible(vehicle)
    local ok = vehicle.rsStabElig
    if ok ~= nil then
        return ok, vehicle.rsStabWhy
    end
    local function no(why)
        vehicle.rsStabElig, vehicle.rsStabWhy = false, why
        return false, why
    end
    if vehicle.spec_motorized == nil then
        return no("nem motoros jarmu")
    end
    local spec = vehicle.spec_wheels
    if spec == nil or spec.wheels == nil or #spec.wheels < M.minWheels then
        return no("kevesebb mint " .. M.minWheels .. " kerek")
    end
    -- lancos jarmu: csak ha tenyleg vannak lancai (a spec_crawlers a jatekban sok kerekes jarmu tipusanal is ott van, ures listaval)
    local cr = vehicle.spec_crawlers
    if cr ~= nil and type(cr.crawlers) == "table" and #cr.crawlers > 0 then
        return no("lancos jarmu")
    end
    if RealisticPhysics.machineFactory ~= nil and RealisticPhysics.machineFactory(vehicle) then
        return no("gyari gep")
    end
    local node, share = heavyNode(vehicle)
    if node == nil then
        return no("nincs komponens-adat")
    end
    if share < M.minComponentShare then
        return no(("tobb komponensu jarmu (a legnehezebb %.0f%%)"):format(share * 100))
    end
    vehicle.rsStabElig, vehicle.rsStabNode = true, node
    return true
end

local function groupName(vehicle)
    local g = RealisticPhysics.getGroup ~= nil and RealisticPhysics.getGroup(vehicle) or nil
    if g ~= nil and M.heightFactor[g] ~= nil then
        return g
    end
    return "DEFAULT"
end

-- A jarmu merese a jarmu (root) koordinatarendszereben. A sulypont az ESETLEGES MAR ALKALMAZOTT eltolas nelkuli (eredeti) ertek.
-- Visszaad egy tablat (h = sulypont magassaga a talajtol, R = legnagyobb kerek-sugar, f = elso tengely-arany, e = oldaleltérés, ...), vagy nil, hibaszoveg.
function M.measure(vehicle, node)
    local root = vehicle.rootNode
    if root == nil or node == nil or getCenterOfMass == nil or localToLocal == nil then
        return nil, "nincs gyoker / csomopont / getCenterOfMass"
    end
    local sumY, n, sumX = 0, 0, 0
    local zF, zR, Rmax = nil, nil, 0
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local p = wheel.physics
        local r = tonumber(p ~= nil and p.radius or nil) or tonumber(wheel.radius)
        local wn = wheel.repr or wheel.driveNode or wheel.node
        if r ~= nil and r > 0.05 and wn ~= nil then
            local ok, x, y, z = pcall(localToLocal, wn, root, 0, 0, 0)
            if ok and z ~= nil then
                sumY = sumY + (y - r)
                sumX = sumX + x
                n = n + 1
                zF = (zF == nil) and z or math.max(zF, z)
                zR = (zR == nil) and z or math.min(zR, z)
                Rmax = math.max(Rmax, r)
            end
        end
    end
    if n < M.minWheels then
        return nil, "a kerekek helye / sugara nem olvashato"
    end
    local cx, cy, cz
    local com = vehicle.rsCom
    if com ~= nil and com.node == node and com.orig ~= nil then
        cx, cy, cz = com.orig[1], com.orig[2], com.orig[3]
    else
        local ok, a, b, c = pcall(getCenterOfMass, node)
        if not ok or c == nil then
            return nil, "getCenterOfMass hiba"
        end
        cx, cy, cz = a, b, c
    end
    local ok, rx, ry, rz = pcall(localToLocal, node, root, cx, cy, cz)
    if not ok or rz == nil then
        return nil, "a sulypont nem szamolhato at"
    end
    local m = {h = ry - sumY / n, R = Rmax, e = rx - sumX / n, zF = zF, zR = zR, L = zF - zR, rx = rx, ry = ry, rz = rz, wheels = n}
    if m.L > M.minWheelbase then
        m.f = (rz - zR) / m.L
    end
    return m
end

-- A szukseges eltolas (a jarmu koordinatarendszereben: dx, dy, dz) a meres alapjan
function M.target(vehicle, m)
    local group = groupName(vehicle)
    local k = M.heightFactor[group] or M.heightFactor.DEFAULT
    local hMax = k * m.R
    local dx, dy, dz = 0, 0, 0
    if m.h > hMax + M.heightTol then
        dy = -math.min(M.maxLower, m.h - hMax)
    end
    local carShare = nil
    if M.carShare and group == "CARS" and RealisticPhysics.car ~= nil and RealisticPhysics.carEligible ~= nil and RealisticPhysics.carEligible(vehicle) then
        local def = RealisticPhysics.car.types[RealisticPhysics.carTypeKey(vehicle)]
        carShare = def ~= nil and tonumber(def.frontShare) or nil
    end
    if m.f ~= nil and carShare ~= nil then
        if math.abs(carShare - m.f) > M.carShareTol then
            dz = clamp((carShare - m.f) * m.L, -M.maxLong, M.maxLong)
        end
    elseif m.f ~= nil then
        local lo, hi = M.frontShare[1], M.frontShare[2]
        if m.f < lo then
            dz = math.min(M.maxLong, (lo - m.f) * m.L)
        elseif m.f > hi then
            dz = -math.min(M.maxLong, (m.f - hi) * m.L)
        end
    end
    if math.abs(m.e) > M.latTol then
        -- a jarmu szimmetrikus: a sulypont a kerekek kozepvonalara kerul (a rosszul osszeallitott modok egyik oldalra dolese ellen)
        dx = -clamp(m.e, -M.maxLat, M.maxLat)
    end
    return dx, dy, dz, group, hMax
end

local function applyOffset(vehicle, node, dx, dy, dz)
    local ox, oy, oz = dx, dy, dz
    if (dx ~= 0 or dy ~= 0 or dz ~= 0) then
        local ok, a, b, c = pcall(localDirectionToLocal, vehicle.rootNode, node, dx, dy, dz)
        if not ok or c == nil then
            return false
        end
        ox, oy, oz = a, b, c
    end
    return RealisticPhysics.comSetOffset(vehicle, node, "stab", ox, oy, oz)
end

function M.tick(vehicle, dt)
    if not vehicle.isServer or vehicle.rsStabElig == false then
        return
    end
    local st = vehicle.rsStab
    if st == nil then
        st = {state = "new"}
        vehicle.rsStab = st
    end
    if not M.enabled then
        if st.applied then
            local node = vehicle.rsStabNode
            if node ~= nil then
                applyOffset(vehicle, node, 0, 0, 0)
            end
            st.applied = false
            st.state = "new"
        end
        return
    end
    if st.state == "done" then
        return
    end
    local excluded = RealisticPhysics.isExcluded(vehicle)
    if excluded then
        return
    end
    if not eligible(vehicle) then
        return
    end
    local kmh = math.abs(tonumber(vehicle.lastSpeedReal) or 0) * 3600
    if kmh > M.standKmh or vehicle.isAddedToPhysics == false then
        return          -- csak allo jarmunel merunk (a rugozes ilyenkor nyugalmi allasban van)
    end
    st.wait = (st.wait or 0) + (dt or 0)
    if st.wait < 1500 then
        return          -- a betoltes utan egy kis ido, hogy a futomu leszallhasson
    end
    local node = vehicle.rsStabNode
    local m, why = M.measure(vehicle, node)
    if m == nil then
        -- nem sikerult: par masodperc mulva ujra probaljuk (a futomu meg nem all kesz); csak 3 sikertelen kiserlet utan figyelmeztet
        st.tries = (st.tries or 0) + 1
        if st.tries < 3 then
            st.wait = 0
            return
        end
        warnOnce("measure", ("a meres nem sikerult (%s): %s"):format(tostring(vehicle.configFileName), tostring(why)))
        st.state = "done"
        return
    end
    local dx, dy, dz, group, hMax = M.target(vehicle, m)
    st.m, st.group, st.hMax = m, group, hMax
    st.dx, st.dy, st.dz = dx, dy, dz
    if applyOffset(vehicle, node, dx, dy, dz) then
        st.applied = (dx ~= 0 or dy ~= 0 or dz ~= 0)
    end
    st.state = "done"
end

RealisticPhysics.addTicker("stab", M.tick, {server = true})

-- Ujraszamolas minden jarmuvon (konzol / beallitas valtozasa utan)
function M.reapplyAll()
    local n = 0
    for _, v in ipairs(RealisticPhysics.getVehicles()) do
        if type(v) == "table" and v.rsStab ~= nil then
            v.rsStab.state = "new"
            v.rsStab.wait = 9999
            n = n + 1
        end
    end
    return n
end

---------------------------------------------------------------------
-- KONZOL
---------------------------------------------------------------------
function RealisticPhysics:consoleStab(a1, a2, a3)
    local what = a1 ~= nil and string.lower(a1) or nil
    local note = nil
    if what == "on" then
        M.enabled = true
        note = M.reapplyAll() .. " jarmu ujraszamolva"
    elseif what == "off" then
        M.enabled = false
        note = "kikapcsolva (a gyari sulypont visszaall)"
    elseif what == "reapply" then
        note = M.reapplyAll() .. " jarmu ujraszamolva"
    elseif what == "h" then
        local g = a2 ~= nil and string.upper(a2) or nil
        local f = tonumber(a3)
        if g ~= nil and M.heightFactor[g] ~= nil and f ~= nil and f > 0.3 and f < 6 then
            M.heightFactor[g] = f
            note = ("%s: sulypont-magassag legfeljebb %.2f x kerek-sugar; %d jarmu ujraszamolva"):format(g, f, M.reapplyAll())
        else
            note = "hasznalat: rsStab h <TRACTORS|TRUCKS|CARS|HARVESTERS|LOADERS|DEFAULT|...> <szorzo>"
        end
    end
    local lines = {("Motoros jarmu sulypont-korrekcio: %s | rsStab [on|off|h <csoport> <szorzo>|reapply]%s"):format(
        M.enabled and "BE" or "KI", note ~= nil and (" | " .. note) or "")}
    if g_server == nil then
        lines[#lines + 1] = "KLIENS: a sulypont a szerveren (host) szamolodik, itt nincs adat"
    else
        local v = RealisticPhysics.controlledVehicle()
        if v ~= nil and v.getRootVehicle ~= nil then
            v = v:getRootVehicle()
        end
        local name = v ~= nil and (string.match(tostring(v.configFileName), "[^/]+$") or "?") or nil
        if v == nil then
            lines[#lines + 1] = "(nincs vezetett jarmu)"
        else
            local ok, why = eligible(v)
            if not ok then
                lines[#lines + 1] = ("%s: nem erinti (%s)"):format(name, tostring(why))
            else
                local m, err = M.measure(v, v.rsStabNode)
                if m == nil then
                    lines[#lines + 1] = ("%s: a meres nem sikerult (%s)"):format(name, tostring(err))
                else
                    local dx, dy, dz, group, hMax = M.target(v, m)
                    lines[#lines + 1] = ("%s | csoport: %s | kerek-sugar %.2f m, tengelytav %.2f m"):format(name, group, m.R, m.L)
                    lines[#lines + 1] = ("  sulypont (eredeti): magassag %.2f m (%.2f x kerek-sugar, hatar %.2f x = %.2f m) | elso tengely-arany %s | oldaleltérés %+.2f m"):format(
                        m.h, m.h / m.R, M.heightFactor[group] or M.heightFactor.DEFAULT, hMax, m.f ~= nil and ("%.0f%%"):format(m.f * 100) or "?", m.e)
                    if M.carShare and group == "CARS" and RealisticPhysics.car ~= nil and RealisticPhysics.carEligible ~= nil and RealisticPhysics.carEligible(v) then
                        local def = RealisticPhysics.car.types[RealisticPhysics.carTypeKey(v)]
                        if def ~= nil and def.frontShare ~= nil then
                            lines[#lines + 1] = ("  auto cel-sulyeloszlas: %.0f/%.0f (%s)"):format(def.frontShare * 100, 100 - def.frontShare * 100, RealisticPhysics.carTypeKey(v))
                        end
                    end
                    local st = v.rsStab
                    if st ~= nil and st.applied then
                        lines[#lines + 1] = ("  alkalmazott eltolas: magassag %+.2f m, hosszirany %+.2f m, oldal %+.2f m"):format(st.dy or 0, st.dz or 0, st.dx or 0)
                    elseif st ~= nil and st.state == "done" then
                        lines[#lines + 1] = "  nem kellett modositani (a gyari sulypont a hatarokon belul van)"
                    else
                        lines[#lines + 1] = ("  meg nem merte a mod (allo jarmu kell): ha most mozdulna: magassag %+.2f m, hosszirany %+.2f m, oldal %+.2f m"):format(dy, dz, dx)
                    end
                end
            end
        end
    end
    local text = table.concat(lines, "\n")
    print(text)
    return text
end

addConsoleCommand("rsStab", "Motoros jarmu sulypont-korrekcio: rsStab [on|off|h <csoport> <szorzo>|reapply]", "consoleStab", RealisticPhysics)

RealisticPhysics.logInfo("RealisticPhysics: Stab (motoros sulypont-korrekcio) modul betoltve - konzol: rsStab")
