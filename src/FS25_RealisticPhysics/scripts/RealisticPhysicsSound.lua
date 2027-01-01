-- Realistic Physics (FS25) - futomuhangok tobbjatekos-tovabbitasa
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- A futomu (hidraulika, potkocsi futomu, legrugo) a szerveren szamolodik, a hanglejatszas viszont kliensoldali. Egyjatekos modban
-- es a hostnal (listen server) ez egybeesik; a csatlakozo jatekosoknal viszont a szerver nem tud hangot lejatszani, ezert az
-- inditast halozati esemenyben kuldi el a klienseknek, es ott ugyanaz a hanglejatszo fut le.
--   modul-azonosito: 1 = hidraulika, 2 = potkocsi futomu, 3 = legrugo
-- A modulok a registerSoundModule-lal jelentkeznek be (play(vehicle, st, kind), tick(st, dt)). Hiba eseten a hang marad el, a
-- futomu tobbi resze igy is mukodik.
---------------------------------------------------------------------
RealisticPhysics.soundModules = {}

function RealisticPhysics.registerSoundModule(id, kinds, play, tick)
    RealisticPhysics.soundModules[id] = {kinds = kinds, play = play, tick = tick}
end

local function kindIndex(mod, kind)
    for i, k in ipairs(mod.kinds) do
        if k == kind then
            return i
        end
    end
    return nil
end

---------------------------------------------------------------------
-- ESEMENY
---------------------------------------------------------------------
RealisticPhysicsSoundEvent = {}
local RealisticPhysicsSoundEvent_mt = nil
if Class ~= nil and Event ~= nil and InitEventClass ~= nil then
    RealisticPhysicsSoundEvent_mt = Class(RealisticPhysicsSoundEvent, Event)
    InitEventClass(RealisticPhysicsSoundEvent, "RealisticPhysicsSoundEvent")
end

function RealisticPhysicsSoundEvent.emptyNew()
    return Event.new(RealisticPhysicsSoundEvent_mt)
end

function RealisticPhysicsSoundEvent.new(vehicle, moduleId, kindIdx)
    local self = RealisticPhysicsSoundEvent.emptyNew()
    self.vehicle, self.moduleId, self.kindIdx = vehicle, moduleId, kindIdx
    return self
end

function RealisticPhysicsSoundEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteUIntN(streamId, self.moduleId, 4)
    streamWriteUIntN(streamId, self.kindIdx, 4)
end

function RealisticPhysicsSoundEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    self.moduleId = streamReadUIntN(streamId, 4)
    self.kindIdx = streamReadUIntN(streamId, 4)
    self:run(connection)
end

function RealisticPhysicsSoundEvent:run(connection)
    -- csak a kliens fogad (a szerver nem kap ilyet)
    if connection ~= nil and connection.getIsServer ~= nil and not connection:getIsServer() then
        return
    end
    local ok, err = pcall(RealisticPhysics.soundRemote, self.vehicle, self.moduleId, self.kindIdx)
    if not ok and not RealisticPhysics.soundRemoteWarned then
        RealisticPhysics.soundRemoteWarned = true
        print("RealisticPhysics: a futomuhang fogadasa nem sikerult, hang nelkul folytatja: " .. tostring(err))
    end
end

---------------------------------------------------------------------
-- KULDES (szerver) - a hanglejatszo fuggvenyek hivjak, mielott a sajat (kliens) lejatszast vegeznek
---------------------------------------------------------------------
function RealisticPhysics.soundRelay(vehicle, moduleId, kind)
    if vehicle == nil or not vehicle.isServer or g_server == nil or RealisticPhysicsSoundEvent_mt == nil then
        return
    end
    local m = g_currentMission
    local info = m ~= nil and m.missionDynamicInfo or nil
    if info ~= nil and info.isMultiplayer == false then
        return    -- egyjatekos mod: nincs kinek kuldeni
    end
    local mod = RealisticPhysics.soundModules[moduleId]
    local idx = mod ~= nil and kindIndex(mod, kind) or nil
    if idx == nil then
        return
    end
    local ok, err = pcall(function()
        -- sendLocal=false: a host sajat gepen a kozvetlen lejatszas szol; a ghostObject: csak azok a kliensek kapjak, akiknel a jarmu letezik
        g_server:broadcastEvent(RealisticPhysicsSoundEvent.new(vehicle, moduleId, idx), false, nil, vehicle)
    end)
    if not ok and not RealisticPhysics.soundRelayWarned then
        RealisticPhysics.soundRelayWarned = true
        print("RealisticPhysics: a futomuhang kuldese nem sikerult, a tobbi jatekos nem hallja: " .. tostring(err))
    end
end

---------------------------------------------------------------------
-- FOGADAS (kliens)
---------------------------------------------------------------------
function RealisticPhysics.soundRemote(vehicle, moduleId, kindIdx)
    if vehicle == nil or not vehicle.isClient then
        return
    end
    local mod = RealisticPhysics.soundModules[moduleId]
    local kind = mod ~= nil and mod.kinds[kindIdx] or nil
    if kind == nil then
        return
    end
    local remote = vehicle.rsSndRemote
    if remote == nil then
        remote = {}
        vehicle.rsSndRemote = remote
    end
    local st = remote[moduleId]
    if st == nil then
        -- a kliensnek nincs futomu-allapota: csak a hang adatai (snd) kellenek; a tobbi mezo a modulok hangfuggvenyeinek biztonsagos alapertelmezese
        st = {remote = true, soundGapMs = 0, hasAir = true, age = 0}
        remote[moduleId] = st
    end
    mod.play(vehicle, st, kind)
    if vehicle.raiseActive ~= nil then
        vehicle:raiseActive()    -- hogy a leallitasi idozito fusson
    end
end

-- a kliensen a lejatszas leallitasa (a szerveroldali tickerek itt nem futnak)
function RealisticPhysics.soundRemoteTick(vehicle, dt)
    local remote = vehicle.rsSndRemote
    if remote == nil or dt == nil or not vehicle.isClient then
        return
    end
    local playing = false
    for id, st in pairs(remote) do
        local mod = RealisticPhysics.soundModules[id]
        if mod ~= nil and mod.tick ~= nil then
            mod.tick(st, dt)
        end
        if st.snd ~= nil and st.snd.playing ~= nil then
            playing = true
        end
    end
    if playing and vehicle.raiseActive ~= nil then
        vehicle:raiseActive()
    end
end

function RealisticPhysics.soundRemoteDelete(vehicle)
    local remote = vehicle.rsSndRemote
    if remote == nil or g_soundManager == nil then
        return
    end
    for _, st in pairs(remote) do
        if st.snd ~= nil and st.snd.samples ~= nil then
            for _, sample in pairs(st.snd.samples) do
                pcall(g_soundManager.deleteSample, g_soundManager, sample)
            end
            st.snd.samples = {}
            st.snd.playing = nil
        end
    end
    vehicle.rsSndRemote = nil
end

RealisticPhysics.addTicker("futomu_hang_kliens", RealisticPhysics.soundRemoteTick, {client = true, attached = true})

if Wheels ~= nil and Wheels.onDelete ~= nil then
    Wheels.onDelete = Utils.appendedFunction(Wheels.onDelete, function(self, ...)
        pcall(RealisticPhysics.soundRemoteDelete, self)
    end)
end
