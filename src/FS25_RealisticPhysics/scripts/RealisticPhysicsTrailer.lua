-- Realistic Physics (FS25) - potkocsi besorolas + tomegeloszlas
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- POTKOCSI BESOROLAS: a categories / types mondja meg, mi szamit potkocsinak; a hitchShare a vontato altal hordott tomegreszt adja
-- (a futomu - TrailerSusp - ebbol szamolja a kerekek nyugalmi terheleset; a bolti futomu-valaszto is ebbol ismeri fel a potkocsikat).
-- POTKOCSI TOMEGELOSZLAS (orrnehez potkocsik javitasa): sok potkocsi komponenseinek sulypontja es tomege miatt a tomeg tul nagy
-- resze a vonofejen (rudon / nyeregen) fekszik. A betoltes utan a mod kiszamolja a vonofejre eso aranyt (nyomatek-egyensuly a
-- kerekek es a vonofej kozott, a komponensek tomege es sulypontja alapjan), es ha ez a cel-arany (hitchShare) folott van
-- (tolerance-nal nagyobb mertekben), a legnehezebb komponens sulypontjat hosszirannyban hatrebb tolja, hogy a cel-arany teljesuljon.
-- Csak az ures tomeget korrigalja, a rakomany tomege a sulyponton ul. Csak a potkocsikra hat (motor nelkuli, csatolhato,
-- legalabb 2 kerekes eszkoz, amelynek kategoriaja a categories-ban, vagy tipusa a types-ban van).
-- Konzol: rsBalance [on|off] - kiirja a komponensek tomeget / sulypontjat, az eredeti es a jelenlegi vonofej-aranyt.
---------------------------------------------------------------------
RealisticPhysics.trailer = {
    categories = {TRAILERS = true, TRAILERSSEMI = true, LOWLOADERS = true, AUGERWAGONS = true, SLURRYTANKS = true,
                  MANURESPREADERS = true},
    types = {trailer = true, trailerliftableaxle = true, augerwagon = true, tippingaugerwagon = true,
             livestocktrailer = true, manuretrailer = true, manurebarrel = true, manurespreader = true,
             watertrailer = true, fueltrailer = true, foragewagon = true, overloadingforagewagon = true,
             mixerwagon = true, baleloader = true, transporttrailer = true, hooklifttrailer = true,
             hookliftcontainertrailer = true, cranetrailer = true, forwardertrailer = true,
             semitrailerfront = true, dolly = true},      -- (kisbetuvel; a tipus utolso, pont utani resze)
    hitchShare = {TRAILERS = 0.08, TRAILERSSEMI = 0.2},   -- a tomeg ekkora reszet a vontato hordja (rudterheles / nyeregterheles)
    hitchShareDefault = 0.1,
    maxComponents = 2,     -- ennel TOBB komponensu potkocsinal (pl. HW 80.11: 3) nem nyul a sulyponthoz (a ketto-hat komponens elcsuszik egymashoz kepest)
    updateS = 1.0,         -- s: legfeljebb ilyen gyakran probalkozik, amig nincs meresi adat
}

RealisticPhysics.trailerBalance = {
    enabled = true,
    tolerance = 0.03,      -- ennyi (arany) eltereset nem javit (0.03 = 3 szazalekpont)
    minArm = 0.8,          -- m: a vonofej es a kerekek kozti tavolsag legalabb ennyi legyen (kulonben nem szamol)
    maxShift = 1.2,        -- m: a sulypontot legfeljebb ennyivel tolja el a komponensben
    onlyNoseHeavy = true,  -- true: csak az orrnehez potkocsit javitja, a farnehezhez nem nyul
    -- Fokozatos eltolas: a sulypontot NEM egy lepesben, hanem rampStepM-es lepesekben, rampEveryS-enkent mozgatja a celhoz
    -- (egy nagy, egyszeri ugras megrantja a kocsit: a rugok visszarugnak). rampMinM alatt egy lepesben.
    rampStepM = 0.03,
    rampEveryS = 0.1,
    rampMinM = 0.1,
    logShiftM = 0.6,       -- ekkora (vagy nagyobb) eltolasnal egy sort ir a logba
}

-- Potkocsi-e a jarmu (a besorolas a trailer tablaban)
function RealisticPhysics.trailerEligible(vehicle)
    local T = RealisticPhysics.trailer
    if vehicle == nil or vehicle.spec_wheels == nil or vehicle.spec_motorized ~= nil then
        return false
    end
    if not RealisticPhysics.implementEligible(vehicle) then
        return false
    end
    local cat = RealisticPhysics.getCategoryName(vehicle)
    if cat ~= nil and T.categories[cat] == true then
        return true
    end
    local typ = RealisticPhysics.getTypeName(vehicle)
    if typ ~= nil and T.types[typ] == true then
        return true
    end
    return false
end

-- Sulypont-eltolasra alkalmas-e: potkocsi, es nincs tul sok komponense. Masodik ertek: az ok, ha nem.
function RealisticPhysics.comShiftEligible(vehicle)
    if not RealisticPhysics.trailerEligible(vehicle) then
        return false, "nem potkocsi, vagy a kategoria / tipus nincs a trailer listaban"
    end
    local n = type(vehicle.components) == "table" and #vehicle.components or 1
    local maxN = RealisticPhysics.trailer.maxComponents
    if maxN ~= nil and n > maxN then
        return false, ("%d komponensu potkocsi (max. %d): a sulypont-eltolas elcsuszast okozna, kihagyva"):format(n, maxN)
    end
    return true
end

-- Tomegeloszlas merese: a vonofejre eso arany = (sulypont - kerekek) / (vonofej - kerekek), a jarmu hossztengelye menten
function RealisticPhysics.measureBalance(vehicle)
    local root = vehicle.rootNode
    local comps = vehicle.components
    local wheels = vehicle.spec_wheels
    local att = vehicle.spec_attachable
    if root == nil or type(comps) ~= "table" or #comps == 0 or wheels == nil or wheels.wheels == nil or #wheels.wheels == 0
        or att == nil or att.inputAttacherJoints == nil or #att.inputAttacherJoints == 0 then
        return nil, "nincs adat (komponens / kerek / vonofej)"
    end
    if getCenterOfMass == nil or setCenterOfMass == nil or localToLocal == nil then
        return nil, "a motor nem ad getCenterOfMass / setCenterOfMass fuggvenyt"
    end
    local total, mz, heavy, heavyMass, parts = 0, 0, nil, 0, {}
    for i, c in ipairs(comps) do
        local m = tonumber(c.defaultMass) or tonumber(c.mass) or 0
        if c.node ~= nil and m > 0 then
            local ok, cx, cy, cz = pcall(getCenterOfMass, c.node)
            if not ok or cz == nil then
                return nil, "getCenterOfMass hiba"
            end
            local ok2, _, _, rz = pcall(localToLocal, c.node, root, cx, cy, cz)
            if not ok2 or rz == nil then
                return nil, "localToLocal hiba"
            end
            total = total + m
            mz = mz + m * rz
            parts[#parts + 1] = {index = i, mass = m, z = rz}
            if m > heavyMass then
                heavyMass = m
                heavy = {index = i, node = c.node, x = cx, y = cy, z = cz}
            end
        end
    end
    if total <= 0 or heavy == nil then
        return nil, "nincs tomeg"
    end
    local sumA, nA = 0, 0
    for _, w in ipairs(wheels.wheels) do
        local node = w.driveNode or w.repr or w.node
        if node ~= nil then
            local ok, _, _, z = pcall(localToLocal, node, root, 0, 0, 0)
            if ok and z ~= nil then
                sumA = sumA + z
                nA = nA + 1
            end
        end
    end
    if nA == 0 then
        return nil, "nincs kerek-pozicio"
    end
    local zA = sumA / nA
    local zH, best = nil, -1
    for _, j in ipairs(att.inputAttacherJoints) do
        local node = j.node or j.jointTransform
        if node ~= nil then
            local ok, _, _, z = pcall(localToLocal, node, root, 0, 0, 0)
            if ok and z ~= nil and math.abs(z - zA) > best then
                best = math.abs(z - zA)
                zH = z
            end
        end
    end
    if zH == nil then
        return nil, "nincs vonofej-pozicio"
    end
    local arm = zH - zA
    if math.abs(arm) < 0.01 then
        return nil, "a vonofej a kerekek vonalaban van"
    end
    local zC = mz / total
    return {share = (zC - zA) / arm, arm = arm, zCom = zC, zAxle = zA, zHitch = zH, mass = total, heavy = heavy,
            heavyMass = heavyMass, parts = parts}
end

-- Egyszer (betoltes utan) kiszamolja es szukseg eseten javitja a vonofejre eso aranyt
function RealisticPhysics.balanceApply(vehicle)
    local B = RealisticPhysics.trailerBalance
    local T = RealisticPhysics.trailer
    local st = vehicle.rsBal
    if st == nil then
        st = {tries = 0}
        vehicle.rsBal = st
    end
    if st.done then
        return
    end
    st.tries = st.tries + 1
    local r, why = RealisticPhysics.measureBalance(vehicle)
    if r == nil then
        if st.tries >= 20 then
            st.done, st.note = true, "nincs adat: " .. tostring(why)
        end
        return
    end
    st.done = true
    st.enabledAtApply = B.enabled
    st.s0 = r.share
    st.target = T.hitchShare[RealisticPhysics.getCategoryName(vehicle)] or T.hitchShareDefault or 0.1
    if not B.enabled then
        st.note = "kikapcsolva"
        return
    end
    if math.abs(r.arm) < B.minArm then
        st.note = "tul rovid kar, nem szamol"
        return
    end
    local diff = r.share - st.target
    if diff <= B.tolerance and (B.onlyNoseHeavy or -diff <= B.tolerance) then
        st.note = "rendben, nem kell javitani"
        return
    end
    -- a teljes sulypont eltolasa a jarmu hossztengelyen; a legnehezebb komponensre atszamolva
    local dz = (st.target - r.share) * r.arm * r.mass / r.heavyMass
    dz = math.max(-B.maxShift, math.min(B.maxShift, dz))
    local ok, dx, dy, dzl = pcall(localDirectionToLocal, vehicle.rootNode, r.heavy.node, 0, 0, dz)
    if not ok or dzl == nil then
        st.note = "localDirectionToLocal hiba"
        return
    end
    -- a kozos sulypont-kezelon at (a sulypont-emelkedessel egyutt, egymas ertekeit nem irjak felul)
    local len = math.sqrt(dx * dx + dy * dy + dzl * dzl)
    if len > B.rampMinM then
        -- nagy eltolas: fokozatosan (balanceRampTick), nem egy lepesben
        st.ramp = {node = r.heavy.node, dx = dx, dy = dy, dz = dzl, len = len, f = 0, t = 0}
        st.orig = {node = r.heavy.node}
        st.shift, st.heavyIndex = dz, r.heavy.index
        st.note = ("javitva (fokozatosan, %.2f m)"):format(dz)
        if math.abs(dz) >= B.logShiftM then
            RealisticPhysics.logInfo(("RealisticPhysics: sulyeloszlas: %s: nagy sulypont-eltolas (%.2f m, a vonofejre eso arany %.0f%% -> %.0f%%), fokozatosan, kb. %.1f s alatt"):format(
                tostring(string.match(tostring(vehicle.configFileName), "[^/]+$")), dz, r.share * 100, st.target * 100,
                (len / B.rampStepM) * B.rampEveryS))
        end
        return
    end
    if not RealisticPhysics.comSetOffset(vehicle, r.heavy.node, "balance", dx, dy, dzl) then
        st.note = "setCenterOfMass hiba"
        return
    end
    st.orig = {node = r.heavy.node}
    st.shift, st.heavyIndex = dz, r.heavy.index
    st.note = "javitva"
end

-- Visszaallitja az eredeti sulypontot es megszakitja a folyamatban levo fokozatos eltolast (rsBalance off / rsSet trailerBalance.enabled off)
function RealisticPhysics.balanceRelease(vehicle)
    local st = vehicle.rsBal
    if st == nil or st.orig == nil then
        return false
    end
    RealisticPhysics.comSetOffset(vehicle, st.orig.node, "balance", 0, 0, 0)
    st.orig, st.shift, st.heavyIndex, st.ramp = nil, nil, nil, nil
    st.done, st.note = true, "visszaallitva (kikapcsolva)"
    st.enabledAtApply = false
    return true
end

-- A be/ki kapcsolo valtozasat (barmilyen uton: rsBalance, rsSet) kovetve visszaallit, illetve ujraszamoltat
function RealisticPhysics.balanceSync(vehicle)
    local st = vehicle.rsBal
    if st == nil then
        return
    end
    local enabled = RealisticPhysics.trailerBalance.enabled and true or false
    if not enabled then
        if st.orig ~= nil then
            RealisticPhysics.balanceRelease(vehicle)
        end
    elseif st.done and st.enabledAtApply == false then
        vehicle.rsBal = nil
        vehicle.rsBalT = nil
    end
end

-- A fokozatos sulypont-eltolas lepesei (a balanceApply inditja): rampEveryS-enkent rampStepM-nyit mozdit a celhoz
function RealisticPhysics.balanceRampTick(vehicle, dt)
    local st = vehicle.rsBal
    if st == nil or dt == nil or not vehicle.isServer then
        return
    end
    RealisticPhysics.balanceSync(vehicle)
    st = vehicle.rsBal
    local ramp = st ~= nil and st.ramp or nil
    if ramp == nil then
        return
    end
    if vehicle.raiseActive ~= nil then
        vehicle:raiseActive()
    end
    local B = RealisticPhysics.trailerBalance
    ramp.t = ramp.t + dt
    if ramp.t < B.rampEveryS * 1000 then
        return
    end
    ramp.t = 0
    ramp.f = math.min(1, ramp.f + B.rampStepM / math.max(0.01, ramp.len))
    local ok = RealisticPhysics.comSetOffset(vehicle, ramp.node, "balance", ramp.dx * ramp.f, ramp.dy * ramp.f, ramp.dz * ramp.f)
    if not ok then
        st.ramp, st.note = nil, "setCenterOfMass hiba (fokozatos eltolas)"
        return
    end
    if ramp.f >= 1 then
        st.ramp = nil
        st.note = ("javitva (%.2f m)"):format(st.shift or 0)
    end
end

function RealisticPhysics.safeBalanceApply(vehicle)
    local ok, err = pcall(RealisticPhysics.balanceApply, vehicle)
    if not ok then
        local st = vehicle.rsBal or {}
        vehicle.rsBal = st
        st.done, st.note = true, "hiba: " .. tostring(err)
        if not RealisticPhysics.balErr then
            RealisticPhysics.balErr = true
            print("RealisticPhysics: tomegeloszlas hiba: " .. tostring(err))
        end
    end
end

-- Betoltes utan: ha a jarmu potkocsi, elvegzi a tomegeloszlas-javitast (ha meg nincs meresi adat, masodpercenkent ujraprobalja)
function RealisticPhysics.balanceTick(vehicle, dt)
    if vehicle.rsBalOk == false or not vehicle.isServer then
        return
    end
    local spec = vehicle.spec_wheels
    if spec == nil or spec.wheels == nil or #spec.wheels == 0 then
        return
    end
    if vehicle.rsBalOk == nil then
        vehicle.rsBalOk = RealisticPhysics.comShiftEligible(vehicle)
        if not vehicle.rsBalOk then
            return
        end
    end
    local st = vehicle.rsBal
    if st ~= nil and st.done then
        return
    end
    if dt ~= nil then
        vehicle.rsBalT = (vehicle.rsBalT or 0) - dt
        if vehicle.rsBalT > 0 then
            return
        end
        vehicle.rsBalT = RealisticPhysics.trailer.updateS * 1000
    end
    RealisticPhysics.safeBalanceApply(vehicle)
end

RealisticPhysics.addTicker("sulyeloszlas", RealisticPhysics.balanceTick, {server = true, attached = true})
RealisticPhysics.addTicker("sulyeloszlas_rampa", RealisticPhysics.balanceRampTick, {server = true, attached = true})
RealisticPhysics.addLoadHandler("sulyeloszlas", function(vehicle)
    RealisticPhysics.balanceTick(vehicle, nil)
end)

function RealisticPhysics:consoleBalance(arg)
    local B = RealisticPhysics.trailerBalance
    local T = RealisticPhysics.trailer
    local mode = arg ~= nil and string.lower(arg) or nil
    if mode == "on" or mode == "off" then
        B.enabled = (mode == "on")
        for _, v in pairs(RealisticPhysics.getVehicles()) do
            local st = type(v) == "table" and v.rsBal or nil
            if st ~= nil then
                RealisticPhysics.balanceSync(v)
            end
        end
    end
    local function pct(x)
        return x ~= nil and ("%.0f%%"):format(x * 100) or "?"
    end
    local role = g_server ~= nil and "" or " | KLIENS: a potkocsi-fizika a szerveren (host) szamolodik, itt nincs adat"
    local lines = {("Potkocsi tomegeloszlas: %s | cel (vonofejre eso arany): TRAILERS %s, TRAILERSSEMI %s, egyeb %s | tolerancia %s | %s | rsBalance [on|off]%s"):format(
        B.enabled and "BE" or "KI", pct(T.hitchShare.TRAILERS), pct(T.hitchShare.TRAILERSSEMI), pct(T.hitchShareDefault), pct(B.tolerance),
        B.onlyNoseHeavy and "csak orrnehezet javit" or "mindket iranyba javit", role)}
    local list = RealisticPhysics.listChain(function(v)
        if v.rsBalOk == false or v.rsBalOk == nil then
            local okE, why = RealisticPhysics.comShiftEligible(v)
            if not okE then
                return "nem erinti (" .. tostring(why) .. ")"
            end
        end
        local st = v.rsBal
        if st == nil then
            return "meg nincs meresi adat"
        end
        local r = RealisticPhysics.measureBalance(v)
        local parts = {("vonofejre eso arany: eredeti %s, most %s, cel %s%s | %s"):format(pct(st.s0), pct(r and r.share), pct(st.target),
            st.shift ~= nil and (" | sulypont eltolva %+.2f m (komponens #%d)"):format(st.shift, st.heavyIndex or 0) or "",
            tostring(st.note))}
        if r ~= nil then
            local c = {}
            for _, part in ipairs(r.parts) do
                c[#c + 1] = ("#%d %.2f t (z %+.2f)"):format(part.index, part.mass, part.z)
            end
            parts[#parts + 1] = ("  komponensek: %s | sulypont z %+.2f, kerekek z %+.2f, vonofej z %+.2f m"):format(
                table.concat(c, ", "), r.zCom, r.zAxle, r.zHitch)
        end
        return table.concat(parts, "\n")
    end)
    for _, l in ipairs(list) do
        lines[#lines + 1] = l
    end
    return table.concat(lines, "\n")
end

addConsoleCommand("rsBalance", "Potkocsi tomegeloszlas: rsBalance [on|off]", "consoleBalance", RealisticPhysics)
