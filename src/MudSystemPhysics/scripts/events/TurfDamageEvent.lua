TurfDamageEvent = {}
local TurfDamageEvent_mt = Class(TurfDamageEvent, Event)
InitEventClass(TurfDamageEvent, "MudSystemPhysics.TurfDamageEvent")

function TurfDamageEvent.emptyNew()
    return Event.new(TurfDamageEvent_mt)
end

function TurfDamageEvent.new(x0, z0, x1, z1, x2, z2, vehicle, wheelIndex)
    local self = TurfDamageEvent.emptyNew()
    self.area = {x0, z0, x1, z1, x2, z2}
    self.vehicle = vehicle
    self.wheelIndex = wheelIndex or 0
    return self
end

function TurfDamageEvent:writeStream(streamId, connection)
    for i = 1, 6 do streamWriteFloat32(streamId, self.area[i]) end
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteUInt8(streamId, self.wheelIndex)
end

function TurfDamageEvent:readStream(streamId, connection)
    self.area = {}
    for i = 1, 6 do self.area[i] = streamReadFloat32(streamId) end
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    self.wheelIndex = streamReadUInt8(streamId)
    self:run(connection)
end

function TurfDamageEvent:run(connection)
    -- Clients cannot request arbitrary terrain edits; only the server decides.
    if connection == nil or not connection:getIsServer() or g_server ~= nil then return end
    if TurfDamageSystem == nil then return end
    TurfDamageSystem:applyArea(unpack(self.area))
    TurfDamageSystem:showBurst(self.vehicle, self.wheelIndex)
end
