-- Realistic Physics (FS25) - potkocsi tengelyek: merev tengely latvany
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- MEREV TENGELY LATVANY (csak vizualis): a lengo (rugozott) tengelyu potkocsikon, eszkozokon es kamionokon a kerekek nem
-- doldnek a kaszni dolesevel, hanem a tengely vonalat (a tengely ket oldalan levo kerek rugohossz-kulonbsege) koveti, mint egy
-- merev tengelynel. Minden lengo potkocsikerek ele egy lathatatlan csomopont kerul, es a tengely (azonos z-n levo kerekek)
-- rugohossz-kulonbsegebol szamolt dolesszoggel a kerekeket a sajat kozeppontjuk korul elforgatja.
-- A forgatas a JARMU hossztengelye korul tortenik, barmilyen iranyba all is a kerek szulo-csomopontja (az elso, kormanyzott /
-- forgozsamolyos tengelyen is), az irany es a kozeppont-kompenzacio pedig a motoron probaforgatassal van beallitva.
-- Erinti: a categories-ban felsorolt kategoriak, es minden motor nelkuli, csatolhato, legalabb 2 kerekes eszkoz (a vasuti
-- kocsik kivetelevel). A fizika nem valtozik. Konzol: rsAxle [on|off|flip] (kerekenkenti adatokat is kiir)
-- sign = 1 vagy -1: ha a kerekek a kaszni dolese helyett tobb dolest mutatnak, allitsd -1-re (rsAxle flip).
---------------------------------------------------------------------
RealisticPhysics.axleVisual = {
    enabled = true,
    categories = {TRAILERS = true, TRAILERSSEMI = true, TRUCKS = true},
    sign = 1,
    maxAngleDeg = 7,       -- ennyi foknal tobbet nem dont a kerekeken
    minTravel = 0,         -- m: csak azok a kerekek, amelyeknek ennyi lengese van (0 = minden kerek; a merev tengely dolesszoge ugyis ~0)
    groupZ = 0.25,         -- m: az ennyin belul levo kerekek egy tengelyhez tartoznak
    minTrack = 0.6,        -- m: legalabb ekkora nyomtav kell a tengelyhez
    minChange = 0.0003,    -- rad: ennel kisebb valtozasnal nem frissit
}

local function axleNormalize(x, y, z)
    local l = math.sqrt(x * x + y * y + z * z)
    if l < 0.000001 then
        return nil
    end
    return x / l, y / l, z / l
end

-- A kerek sajat kozeppontja korul elforgatashoz szukseges eltolas: t = p - R*p (R: forgatas a k egysegvektor korul, phi szoggel;
-- hand = +1 / -1: a motor forgatasi iranya a jobbkez-szabalyhoz kepest)
local function axleCompensate(k, hand, phi, px, py, pz)
    local kx, ky, kz = k[1], k[2], k[3]
    local a = phi * hand
    local c, s = math.cos(a), math.sin(a)
    local kdp = kx * px + ky * py + kz * pz
    local rx = px * c + (ky * pz - kz * py) * s + kx * kdp * (1 - c)
    local ry = py * c + (kz * px - kx * pz) * s + ky * kdp * (1 - c)
    local rz = pz * c + (kx * py - ky * px) * s + kz * kdp * (1 - c)
    return px - rx, py - ry, pz - rz
end

-- A forgato csomopont elforgatasa a k tengely korul phi szoggel (setQuaternion; ennek hianyaban a z tengely korul)
local function axleSetLiftRotation(lift, k, phi)
    if setQuaternion ~= nil then
        local h = phi * 0.5
        local sh = math.sin(h)
        setQuaternion(lift, k[1] * sh, k[2] * sh, k[3] * sh, math.cos(h))
    else
        setRotation(lift, 0, 0, phi)
    end
end

-- Egy kerek ele a forgato csomopont. Visszaadja, hogy sikerult-e (hiba eseten it.liftWhy-ben az ok).
function RealisticPhysics.axleMakeLift(vehicle, it)
    -- vonatkoztatasi csomopont: a kerek sajat komponense (pl. kormanyzott / forgozsamolyos elso tengely: ez a komponens a jarmu
    -- tobbi reszehez kepest elfordul, ezert a hossz- es oldaliranyt az o koordinatarendszeresben kell venni)
    local root = it.ref or vehicle.rootNode
    local ok, res = pcall(function()
        local parent = it.parent
        -- a komponens hossz- (elore) es oldal (x) iranya a szulo-csomopont koordinatarendszereben
        local kx, ky, kz = localDirectionToLocal(root, parent, 0, 0, 1)
        local ax, ay, az = localDirectionToLocal(root, parent, 1, 0, 0)
        if kx == nil or ax == nil then
            return "nincs irany-adat"
        end
        local axis
        if setQuaternion ~= nil then
            local nx, ny, nz = axleNormalize(kx, ky, kz)
            if nx == nil then
                return "ervenytelen irany"
            end
            axis = {nx, ny, nz}
        else
            if math.abs(kz) < 0.98 then
                return "nincs setQuaternion, es a szulo-csomopont el van forditva"
            end
            axis = {0, 0, 1}
        end

        local lift = createTransformGroup("rsAxleLift")
        link(parent, lift, getChildIndex(it.repr))
        setTranslation(lift, 0, 0, 0)
        setRotation(lift, 0, 0, 0)
        link(lift, it.repr)

        local px, py, pz = getTranslation(it.repr)
        local wx0, wy0, wz0 = getWorldTranslation(it.repr)

        -- (a) a forgatas iranya: a pozitiv szog a jarmu +x oldalat emelje (a motor forgatasi iranyatol fuggetlenul)
        axleSetLiftRotation(lift, axis, 0.1)
        local _, dy = localDirectionToLocal(lift, root, ax, ay, az)
        it.rotSign = (dy ~= nil and dy < 0) and -1 or 1

        -- (b) a kozeppont-kompenzacio iranya: amelyik nem mozditja el a kereket a forgatasnal
        it.hand = 1
        local bestErr = nil
        for _, hand in ipairs({1, -1}) do
            local tx, ty, tz = axleCompensate(axis, hand, 0.1, px, py, pz)
            setTranslation(lift, tx, ty, tz)
            local wx, wy, wz = getWorldTranslation(it.repr)
            local err = math.abs(wx - wx0) + math.abs(wy - wy0) + math.abs(wz - wz0)
            if bestErr == nil or err < bestErr then
                bestErr = err
                it.hand = hand
            end
        end

        -- vissza az alaphelyzetbe
        axleSetLiftRotation(lift, axis, 0)
        setTranslation(lift, 0, 0, 0)
        it.lift, it.axis, it.calibErr = lift, axis, bestErr
        return true
    end)
    if ok and res == true then
        return true
    end
    it.liftWhy = ok and tostring(res) or ("hiba: " .. tostring(res))
    return false
end

-- A tengelyek felderitese es a forgato csomopontok letrehozasa (egyszer, az elso frissitesnel)
function RealisticPhysics.axleSetup(vehicle)
    local A = RealisticPhysics.axleVisual
    local spec = vehicle.spec_wheels
    local root = vehicle.rootNode
    if spec == nil or spec.wheels == nil or root == nil then
        return nil
    end
    local items, all = {}, {}
    for i, w in ipairs(spec.wheels) do
        local p = w.physics
        local repr = w.repr
        if p ~= nil and repr ~= nil and repr ~= 0 then
            local travel = tonumber(p.suspTravel) or 0
            local parent = getParent(repr)
            local wx, wy, wz = getWorldTranslation(repr)
            -- a kerek komponense (a tobbi komponenstol fuggetlenul elfordulhat): ebben a rendszerben szamolunk x / z-t
            local ref, otherComp = root, false
            if vehicle.getParentComponent ~= nil then
                local okc, comp = pcall(vehicle.getParentComponent, vehicle, repr)
                if okc and type(comp) == "number" and comp ~= 0 and comp ~= root then
                    ref, otherComp = comp, true
                end
            end
            local x, _, z = worldToLocal(ref, wx, wy, wz)
            local info = {index = i, x = x, z = z, travel = travel, status = ""}
            all[#all + 1] = info
            if travel >= A.minTravel and parent ~= nil and parent ~= 0 then
                items[#items + 1] = {p = p, repr = repr, parent = parent, x = x, z = z, index = i, otherComp = otherComp, ref = ref, info = info}
            else
                info.status = ("kimarad: gyari lenges %.1f cm, minimum %.1f cm"):format(travel * 100, A.minTravel * 100)
            end
        else
            all[#all + 1] = {index = i, status = "kimarad: nincs repr / physics"}
        end
    end
    vehicle.rsAxleWheels = all
    -- komponensenkent kulon csoportosit (a ket komponens z-je nem hasonlithato ossze), azon belul z szerint
    local refRank, nRank = {}, 0
    for _, it in ipairs(items) do
        if refRank[it.ref] == nil then
            nRank = nRank + 1
            refRank[it.ref] = nRank
        end
    end
    table.sort(items, function(a, b)
        local ra, rb = refRank[a.ref], refRank[b.ref]
        if ra ~= rb then return ra < rb end
        return a.z < b.z
    end)
    local groups, cur = {}, nil
    for _, it in ipairs(items) do
        if cur ~= nil and cur.ref == it.ref and it.z - cur.z0 <= A.groupZ then
            cur.items[#cur.items + 1] = it
        else
            cur = {z0 = it.z, items = {it}, ang = 0, t = 0, ref = it.ref}
            groups[#groups + 1] = cur
        end
    end
    local out = {}
    for _, g in ipairs(groups) do
        local minX, maxX = math.huge, -math.huge
        for _, it in ipairs(g.items) do
            minX = math.min(minX, it.x)
            maxX = math.max(maxX, it.x)
        end
        if #g.items >= 2 and maxX - minX >= A.minTrack then
            for _, it in ipairs(g.items) do
                RealisticPhysics.axleMakeLift(vehicle, it)
                it.info.status = "tengelyben (z " .. ("%+.2f"):format(g.z0) .. ")"
            end
            out[#out + 1] = g
        else
            local why = #g.items < 2 and "kimarad: egyedul van azon a z-n (nincs parja)"
                or ("kimarad: tul keskeny nyomtav (%.2f m, min. %.2f m)"):format(maxX - minX, A.minTrack)
            for _, it in ipairs(g.items) do
                it.info.status = why
            end
        end
    end
    return out
end

-- A kerek elforgatasa ang szoggel a sajat kozeppontja korul
function RealisticPhysics.axleApply(it, ang)
    local px, py, pz = getTranslation(it.repr)
    local phi = ang * it.rotSign
    axleSetLiftRotation(it.lift, it.axis, phi)
    local tx, ty, tz = axleCompensate(it.axis, it.hand, phi, px, py, pz)
    setTranslation(it.lift, tx, ty, tz)
end

function RealisticPhysics.axleTick(vehicle, dt)
    local A = RealisticPhysics.axleVisual
    if vehicle.rsAxle == false or vehicle.isClient == false or dt == nil then
        return
    end
    if vehicle.rsAxle == nil then
        if not A.enabled then
            return
        end
        local cat = RealisticPhysics.getCategoryName(vehicle)
        local allowed = cat ~= nil and A.categories[cat] == true
        if allowed then
            local excluded, why = RealisticPhysics.isExcluded(vehicle)
            if excluded then
                vehicle.rsAxle = false
                vehicle.rsAxleWhy = why
                return
            end
        else
            local ok, why = RealisticPhysics.implementEligible(vehicle)
            if not ok then
                vehicle.rsAxle = false
                vehicle.rsAxleWhy = why
                return
            end
        end
        local groups = RealisticPhysics.axleSetup(vehicle)
        if groups == nil or #groups == 0 then
            vehicle.rsAxle = false
            vehicle.rsAxleWhy = "nincs lengo, azonos tengelyen levo kerekpar (min. lengesi " .. tostring(A.minTravel)
                .. " m es " .. tostring(A.minTrack) .. " m nyomtav kell)"
            return
        end
        vehicle.rsAxle = {groups = groups}
    end
    local k = A.enabled and (A.sign or 1) or 0
    local maxA = math.rad(A.maxAngleDeg)
    for _, g in ipairs(vehicle.rsAxle.groups) do
        local ang = 0
        if k ~= 0 then
            -- a kerekkozeppontok magassaga a kaszni szerint (rugohossz alapjan); egyenes illesztes a tengely vonalara
            local n, sx, sy, xs, ys = 0, 0, 0, {}, {}
            for _, it in ipairs(g.items) do
                local ni = it.p.netInfo
                local sl = ni ~= nil and tonumber(ni.suspensionLength) or nil
                if sl ~= nil then
                    n = n + 1
                    xs[n] = it.x
                    ys[n] = (tonumber(it.p.positionY) or 0) + (tonumber(it.p.deltaY) or 0) - sl
                    sx = sx + xs[n]
                    sy = sy + ys[n]
                    it.dbgSl, it.dbgY = sl, ys[n]
                end
            end
            if n >= 2 then
                local mx, my, num, den = sx / n, sy / n, 0, 0
                for i = 1, n do
                    num = num + (xs[i] - mx) * (ys[i] - my)
                    den = den + (xs[i] - mx) * (xs[i] - mx)
                end
                if den > 0.01 then
                    ang = k * math.max(-maxA, math.min(maxA, math.atan(num / den)))
                end
            end
        end
        g.t = g.t + dt
        if math.abs(ang - g.ang) > A.minChange or (ang ~= 0 and g.t > 150) or (ang == 0 and g.ang ~= 0) then
            g.ang, g.t = ang, 0
            for _, it in ipairs(g.items) do
                if it.lift ~= nil then
                    RealisticPhysics.axleApply(it, ang)
                end
            end
        end
    end
end

RealisticPhysics.addTicker("tengely", RealisticPhysics.axleTick, {client = true, attached = true})

function RealisticPhysics:consoleAxle(arg)
    local A = RealisticPhysics.axleVisual
    local mode = arg ~= nil and string.lower(arg) or nil
    if mode == "on" or mode == "off" then
        A.enabled = (mode == "on")
    elseif mode == "flip" then
        A.sign = -(A.sign or 1)
    end
    local lines = {("Merev tengely latvany (potkocsi, kamion): %s, irany: %s  |  rsAxle [on|off|flip]"):format(
        A.enabled and "BE" or "KI", (A.sign or 1) > 0 and "+" or "-")}
    local list = RealisticPhysics.listChain(function(v)
        if type(v.rsAxle) == "table" then
            local parts = {}
            for _, g in ipairs(v.rsAxle.groups) do
                parts[#parts + 1] = ("%.1f"):format(math.deg(g.ang))
            end
            local out = {("AKTIV: %d tengely, dolesszog (fok): %s"):format(#v.rsAxle.groups, table.concat(parts, ", "))}
            -- tengelyenkent (elol = nagyobb z): kerekenkent a rugohossz (cm), a kerek kozepenek magassaga a kaszni szerint, lift
            for gi = #v.rsAxle.groups, 1, -1 do
                local g = v.rsAxle.groups[gi]
                local ws = {}
                for _, it in ipairs(g.items) do
                    ws[#ws + 1] = ("k%d (x %+.2f, rug %s cm, y %s m, %s%s)"):format(it.index, it.x,
                        it.dbgSl ~= nil and ("%.1f"):format(it.dbgSl * 100) or "?",
                        it.dbgY ~= nil and ("%+.2f"):format(it.dbgY) or "?",
                        it.lift ~= nil and "lift OK" or ("LIFT HIBA: " .. tostring(it.liftWhy)),
                        it.otherComp and ", masik komponens" or "")
                end
                out[#out + 1] = ("  tengely z %+.2f: %s"):format(g.z0, table.concat(ws, "; "))
            end
            for _, info in ipairs(v.rsAxleWheels or {}) do
                out[#out + 1] = ("  kerek %d: x %s, z %s, gyari lenges %s cm -> %s"):format(info.index,
                    info.x ~= nil and ("%+.2f"):format(info.x) or "?", info.z ~= nil and ("%+.2f"):format(info.z) or "?",
                    info.travel ~= nil and ("%.1f"):format(info.travel * 100) or "?", tostring(info.status))
            end
            return table.concat(out, "\n")
        elseif v.rsAxle == false then
            local out = {"kihagyva: " .. tostring(v.rsAxleWhy)}
            for _, info in ipairs(v.rsAxleWheels or {}) do
                out[#out + 1] = ("  kerek %d: x %s, z %s, gyari lenges %s cm -> %s"):format(info.index,
                    info.x ~= nil and ("%+.2f"):format(info.x) or "?", info.z ~= nil and ("%+.2f"):format(info.z) or "?",
                    info.travel ~= nil and ("%.1f"):format(info.travel * 100) or "?", tostring(info.status))
            end
            return table.concat(out, "\n")
        end
        return "meg nem futott"
    end)
    for _, l in ipairs(list) do
        lines[#lines + 1] = l
    end
    return table.concat(lines, "\n")
end

addConsoleCommand("rsAxle", "Potkocsi merev tengely latvany: rsAxle [on|off|flip]", "consoleAxle", RealisticPhysics)
