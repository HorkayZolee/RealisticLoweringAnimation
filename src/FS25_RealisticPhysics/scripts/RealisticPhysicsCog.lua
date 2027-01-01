-- Realistic Physics (FS25) - potkocsi sulypont: ahogy telik a potkocsi, ugy emelkedik a sulypontja
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- SULYPONT-EMELKEDES: a rakomany a potkocsi fole kerul, ezert minel jobban megtelik a potkocsi, annal magasabbra kerul a
-- teljes (potkocsi + rakomany) sulypont. A jatek a rakomany tomeget hozzaadja a komponens tomegehez, de a sulypont helyet nem
-- mozditja, ezt potoljuk: a legnehezebb komponens sulypontjat felfele toljuk.
--   emelkedes = rakomany aranya a teljes tomegbol * (baseOffset + fullRise * telitettseg)
-- (az osszetett sulypont keplete: a rakomany sulypontja az ures potkocsi sulypontja folott baseOffset + fullRise*telitettseg
-- magassagban van; a telitettseg a toltottseg / befogadokepesseg aranya, 0..1.)
-- Erinti: ugyanazokat a potkocsikat, mint a sulyeloszlas (Trailer fajl). Csak a szerveren / egyjatekos modban szamol.
-- Konzol: rsCog [on|off]
---------------------------------------------------------------------
RealisticPhysics.cog = {
    enabled = true,
    baseOffset = 0.15,   -- m: a rakomany sulypontja ennyivel van az ures potkocsi sulypontja folott, alig toltott allapotban
    fullRise = 0.7,      -- m: ennyivel emelkedik meg ez teljesen tele allapotra
    maxRise = 0.8,       -- m: a sulypont legfeljebb ennyivel emelkedhet
    minLoadT = 0.05,     -- t: ennyi rakomany alatt nincs emelkedes
    minStep = 0.02,      -- m: ennel kisebb valtozasnal nem frissit
    updateS = 1.0,       -- s: legfeljebb ilyen gyakran frissit
    maxStepM = 0.1,      -- m: egy frissitesnel legfeljebb ennyivel mozdul a sulypont (nincs hirtelen ugras, pl. megrakva vasarolt kocsinal)
}

---------------------------------------------------------------------
-- KOZOS SULYPONT-KEZELO: tobb funkcio (sulyeloszlas, sulypont-emelkedes) kulon-kulon kulcson adhat eltolast ugyanannak a
-- komponensnek a sulypontjahoz. Az eltolasok a komponens HELYI koordinatarendszereben vannak; a valtozas (uj - regi)
-- kerul a jelenlegi sulyponthoz, igy a funkciok nem irjak felul egymas eltolasat. Az eltolas 0-ra allitasa visszaadja az eredetit.
---------------------------------------------------------------------
function RealisticPhysics.comSetOffset(vehicle, node, key, ox, oy, oz)
    if vehicle == nil or node == nil or getCenterOfMass == nil or setCenterOfMass == nil then
        return false
    end
    local st = vehicle.rsCom
    if st == nil then
        st = {node = node, off = {}}
        vehicle.rsCom = st
    end
    if st.node ~= node then
        return false
    end
    local old = st.off[key] or {0, 0, 0}
    local dx, dy, dz = ox - old[1], oy - old[2], oz - old[3]
    if math.abs(dx) + math.abs(dy) + math.abs(dz) < 0.00001 then
        return true
    end
    local ok, cx, cy, cz = pcall(getCenterOfMass, node)
    if not ok or cz == nil then
        return false
    end
    if st.orig == nil then
        st.orig = {cx, cy, cz}
    end
    local nx, ny, nz = cx + dx, cy + dy, cz + dz
    if not pcall(setCenterOfMass, node, nx, ny, nz) then
        return false
    end
    st.off[key] = {ox, oy, oz}
    -- ellenorzes: a motor tenyleg a megadott erteket tartja-e
    local ok2, rx, ry, rz = pcall(getCenterOfMass, node)
    if ok2 and rz ~= nil and math.abs(rx - nx) + math.abs(ry - ny) + math.abs(rz - nz) > 0.001 then
        st.mismatch = true
        if not RealisticPhysics.comWarned then
            RealisticPhysics.comWarned = true
            print("RealisticPhysics: a sulypont-beallitas nem tartott (az ertek visszaolvasva elter)")
        end
    end
    return true
end

-- A legnehezebb komponens csomopontja (ugyanazzal a szaballyal, mint a sulyeloszlasnal)
local function cogHeavyNode(vehicle)
    local best, bm = nil, 0
    if type(vehicle.components) == "table" then
        for _, c in ipairs(vehicle.components) do
            local m = tonumber(c.defaultMass) or tonumber(c.mass) or 0
            if c.node ~= nil and m > bm then
                best, bm = c.node, m
            end
        end
    end
    return best
end

-- Toltottseg: a toltoanyag-egysegek szintjenek es befogadokepessegenek aranya (0..1), vagy nil
local function cogFillRatio(vehicle)
    local units = nil
    if vehicle.getFillUnits ~= nil then
        local ok, u = pcall(vehicle.getFillUnits, vehicle)
        if ok then
            units = u
        end
    end
    if units == nil and vehicle.spec_fillUnit ~= nil then
        units = vehicle.spec_fillUnit.fillUnits
    end
    if type(units) ~= "table" then
        return nil
    end
    local level, cap = 0, 0
    for _, fu in pairs(units) do
        local c = tonumber(fu.capacity) or 0
        if c > 0 and c < 10000000 then
            cap = cap + c
            level = level + (tonumber(fu.fillLevel) or 0)
        end
    end
    if cap <= 0 then
        return nil
    end
    return math.max(0, math.min(1, level / cap))
end

function RealisticPhysics.cogTick(vehicle, dt)
    local C = RealisticPhysics.cog
    if vehicle.rsCogOk == false or not vehicle.isServer or dt == nil then
        return
    end
    if vehicle.rsCogOk == nil then
        if not RealisticPhysics.comShiftEligible(vehicle) then
            vehicle.rsCogOk = false
            return
        end
        local node = cogHeavyNode(vehicle)
        if node == nil then
            vehicle.rsCogOk = false
            return
        end
        vehicle.rsCogOk = true
        vehicle.rsCog = {applied = 0, target = 0, load = 0, ratio = 0, t = 0, node = node}
    end
    local st = vehicle.rsCog
    st.t = st.t - dt
    if st.t > 0 then
        return
    end
    st.t = C.updateS * 1000

    local rise = 0
    if C.enabled then
        local empty, src = RealisticPhysics.getEmptyMass(vehicle)
        local ok, total = false, nil
        if vehicle.getTotalMass ~= nil then
            ok, total = pcall(vehicle.getTotalMass, vehicle, true)
        end
        if empty ~= nil and src ~= "total" and ok and type(total) == "number" and total > 0 then
            local load = total - empty
            if load > C.minLoadT then
                local ratio = cogFillRatio(vehicle) or 0
                rise = (load / total) * (C.baseOffset + C.fullRise * ratio)
                rise = math.max(0, math.min(C.maxRise, rise))
                st.load, st.ratio = load, ratio
            else
                st.load, st.ratio = 0, 0
            end
        end
    end
    st.target = rise
    if math.abs(rise - st.applied) < C.minStep and not (rise == 0 and st.applied ~= 0) then
        return
    end
    -- egy frissitesnel csak maxStepM-nyit mozdul (a tobbit a kovetkezo frissitesek hozzak)
    local step = math.max(-C.maxStepM, math.min(C.maxStepM, rise - st.applied))
    local nextRise = st.applied + step
    if math.abs(rise - nextRise) < 0.0005 then
        nextRise = rise
    end
    -- a fuggoleges eltolas atszamitasa a komponens helyi koordinatarendszerebe
    local ok, ox, oy, oz = pcall(localDirectionToLocal, vehicle.rootNode, st.node, 0, nextRise, 0)
    if ok and oz ~= nil then
        if RealisticPhysics.comSetOffset(vehicle, st.node, "lift", ox, oy, oz) then
            st.applied = nextRise
        end
    end
end

RealisticPhysics.addTicker("sulypont", RealisticPhysics.cogTick, {server = true, attached = true})

function RealisticPhysics:consoleCog(arg)
    local C = RealisticPhysics.cog
    local mode = arg ~= nil and string.lower(arg) or nil
    if mode == "on" then
        C.enabled = true
    elseif mode == "off" then
        C.enabled = false
    end
    local role = g_server ~= nil and "" or " | KLIENS: a potkocsi-fizika a szerveren (host) szamolodik, itt nincs adat"
    local lines = {("Potkocsi sulypont-emelkedes: %s | rakomany-sulypont %.2f m + %.2f m teljes teleknel, legfeljebb %.2f m | rsCog [on|off]%s"):format(
        C.enabled and "BE" or "KI", C.baseOffset, C.fullRise, C.maxRise, role)}
    local list = RealisticPhysics.listChain(function(v)
        if v.rsCogOk == false then
            local _, why = RealisticPhysics.comShiftEligible(v)
            return "nem erinti (" .. tostring(why or "nincs komponens") .. ")"
        end
        local st = v.rsCog
        if st == nil then
            return "meg nem futott"
        end
        local cur = ""
        local com = v.rsCom
        if com ~= nil and com.node ~= nil and com.orig ~= nil then
            local ok, _, cy = pcall(getCenterOfMass, com.node)
            if ok and cy ~= nil then
                cur = (" | sulypont y (helyi): eredeti %.2f, most %.2f%s"):format(com.orig[2], cy, com.mismatch and " (FIGYELEM: nem tart)" or "")
            end
        end
        return ("rakomany %.1f t | toltottseg %.0f%% | emelkedes: cel %.2f m, beallitva %.2f m%s"):format(
            st.load or 0, (st.ratio or 0) * 100, st.target or 0, st.applied or 0, cur)
    end)
    for _, l in ipairs(list) do
        lines[#lines + 1] = l
    end
    return table.concat(lines, "\n")
end

addConsoleCommand("rsCog", "Potkocsi sulypont-emelkedes a telitettseg szerint: rsCog [on|off]", "consoleCog", RealisticPhysics)
