LocalPuddleStateEvent = {}
local LocalPuddleStateEvent_mt = Class(LocalPuddleStateEvent, Event)
InitEventClass(LocalPuddleStateEvent, "MudSystemPhysics.LocalPuddleStateEvent")

function LocalPuddleStateEvent.emptyNew()
    return Event.new(LocalPuddleStateEvent_mt)
end

function LocalPuddleStateEvent.new(request, reset, complete, revision, entries)
    local self = LocalPuddleStateEvent.emptyNew()
    self.request, self.reset, self.complete = request == true, reset == true, complete == true
    self.revision, self.entries = revision or 0, entries or {}
    return self
end

function LocalPuddleStateEvent:writeStream(streamId, connection)
    streamWriteBool(streamId, self.request)
    if self.request then return end
    streamWriteBool(streamId, self.reset)
    streamWriteBool(streamId, self.complete)
    streamWriteUInt32(streamId, self.revision)
    streamWriteUIntN(streamId, #self.entries, 7)
    for _, entry in ipairs(self.entries) do
        streamWriteUInt32(streamId, entry[1])
        streamWriteFloat32(streamId, entry[2])
        streamWriteFloat32(streamId, entry[3] or 0)
    end
end

function LocalPuddleStateEvent:readStream(streamId, connection)
    self.request = streamReadBool(streamId)
    if not self.request then
        self.reset = streamReadBool(streamId)
        self.complete = streamReadBool(streamId)
        self.revision = streamReadUInt32(streamId)
        self.entries = {}
        local count = streamReadUIntN(streamId, 7)
        for i = 1, count do
            local id, volume = streamReadUInt32(streamId), streamReadFloat32(streamId)
            local ice = streamReadFloat32(streamId)
            if i <= 64 then self.entries[#self.entries + 1] = {id, volume, ice} end
        end
    end
    self:run(connection)
end

function LocalPuddleStateEvent:run(connection)
    if connection == nil or LocalPuddleSystem == nil or not LocalPuddleSystem:isActive() then return end
    if self.request then
        if g_server ~= nil and not connection:getIsServer() then
            LocalPuddleSystem.requestTimes = LocalPuddleSystem.requestTimes or setmetatable({}, {__mode = "k"})
            local now = g_time or 0
            if now >= (LocalPuddleSystem.requestTimes[connection] or 0) then
                LocalPuddleSystem.requestTimes[connection] = now + 4000
                LocalPuddleSystem:sendSnapshot(connection)
            end
        end
    elseif g_server == nil and connection:getIsServer() then
        LocalPuddleSystem:receive(self.reset, self.complete, self.revision, self.entries)
    end
end
