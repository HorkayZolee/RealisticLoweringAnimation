-- Physical ice is independent of graphics and exists on dedicated servers too.
-- Keep stable static trimeshes around vehicles/players; build one tile per frame.
function LocalPuddleSystem:deleteIceCell(entry)
    for _, node in ipairs(entry.nodes) do removeFromPhysics(node);delete(node) end
end

function LocalPuddleSystem:clearIceColliders()
    for _, entry in pairs(self.iceColliders or {}) do self:deleteIceCell(entry) end
    self.iceColliders, self.iceQueue, self.iceSampling = {}, nil, nil
    self.iceLayer = nil
    self.iceRefreshAt, self.iceCursor = 0, 1
end

function LocalPuddleSystem:updateIceColliders(dt)
    if not self.waterFreezingEnabled or not self:isActive() or createPlaneShapeFrom2DContour == nil then return end
    local preview = not self.ready and self.startupPreview or nil
    local layer = self.ready and self.layer or (preview ~= nil and preview.layer or nil)
    if layer == nil then self:clearIceColliders();return end
    local basins, basinAt = preview ~= nil and preview.basins or self.basins, preview ~= nil and preview.basinAt or self.basinAt
    local mission = g_currentMission
    if mission == nil then return end
    self.iceColliders = self.iceColliders or {}
    if self.iceLayer ~= layer then self.iceRefreshAt=0;self.iceSampling=nil;self.iceLayer=layer end
    local now = g_time or 0
    if now >= (self.iceRefreshAt or 0) or self.iceRevision ~= self.revision
        or self.iceReceivedRevision ~= self.receivedRevision then
        self.iceRefreshAt, self.iceRevision, self.iceReceivedRevision = now + 1000, self.revision, self.receivedRevision
        local wanted, priorities, eligible = {}, {}, {}
        local frozen = {}
        for id,basin in pairs(basins) do
            if basin.volume>0 and self:isFrozen(basin) then frozen[id]=true end
        end
        if next(frozen)==nil then
            for _,entry in pairs(self.iceColliders) do self:deleteIceCell(entry) end
            self.iceColliders,self.iceQueue,self.iceSampling={},nil,nil
            return
        end
        local size, n = layer.cellMeters, layer.gridSize
        local radius = math.ceil(48/size)
        local function around(x, z)
            local ix = math.floor((x-layer.minCoord)/size)
            local iz = math.floor((z-layer.minCoord)/size)
            for cz = math.max(0, iz-radius), math.min(n-1, iz+radius) do
                for cx = math.max(0, ix-radius), math.min(n-1, ix+radius) do
                    local i = cz*n+cx+1
                    local basin = eligible[i]
                    if basin == nil then
                        basin = basins[basinAt[i]]
                        local cell = layer.cells[i]
                        if not (basin ~= nil and frozen[basin.id]
                            and (cell.terrainMinimum or cell.height)<basin.level) then basin = false end
                        eligible[i] = basin
                    end
                    if basin then
                        local cell = layer.cells[i]
                        local d = (cell.x-x)^2+(cell.z-z)^2
                        if d <= 48^2 then
                            wanted[i] = basin
                            priorities[i] = math.min(priorities[i] or math.huge,d)
                        end
                    end
                end
            end
        end
        -- Mission.vehicles includes parked and AI vehicles. Stationary machinery
        -- on ice must retain support even if nobody controls it.
        for _, vehicle in ipairs(mission.vehicles or {}) do
            if vehicle.rootNode ~= nil and vehicle.rootNode ~= 0 and vehicle.isAddedToPhysics ~= false then
                local x, _, z = getWorldTranslation(vehicle.rootNode);around(x,z)
            end
        end
        local players = mission.playerSystem ~= nil and mission.playerSystem.players or {}
        local localPlayerListed = false
        for _, player in pairs(players) do
            if player == g_localPlayer then localPlayerListed = true end
            if player.getPosition ~= nil then local x, _, z=player:getPosition();around(x,z) end
        end
        if not localPlayerListed and g_localPlayer ~= nil and g_localPlayer.getPosition ~= nil then
            local x, _, z=g_localPlayer:getPosition();around(x,z)
        end
        local candidates = {}
        for i in pairs(wanted) do candidates[#candidates+1]=i end
        if #candidates>4096 then
            table.sort(candidates,function(a,b) return priorities[a]<priorities[b] or (priorities[a]==priorities[b] and a<b) end)
            for k=4097,#candidates do wanted[candidates[k]]=nil end
        end
        local queue = {}
        for i, basin in pairs(wanted) do
            local old = self.iceColliders[i]
            if old == nil or math.abs(old.level-basin.level)>0.004 then
                queue[#queue+1]={index=i,level=basin.level,distance=priorities[i]}
            end
        end
        table.sort(queue,function(a,b) return a.distance<b.distance or (a.distance==b.distance and a.index<b.index) end)
        for i, entry in pairs(self.iceColliders) do
            if wanted[i]==nil then self:deleteIceCell(entry);self.iceColliders[i]=nil end
        end
        local pending = self.iceSampling
        if pending ~= nil then
            local keep
            for k,item in ipairs(queue) do if item.index==pending.index then keep=k;break end end
            if keep ~= nil then local item=table.remove(queue,keep);table.insert(queue,1,item)
            else self.iceSampling=nil end
        end
        self.iceQueue,self.iceCursor=queue,1
    end
    local item = self.iceQueue ~= nil and self.iceQueue[self.iceCursor] or nil
    if item == nil then return end
    local i, pending = item.index, self.iceSampling
    if self:hasNativeWater(layer.cells[i]) then
        local old=self.iceColliders[i]
        if old ~= nil then self:deleteIceCell(old) end
        self.iceColliders[i]={level=item.level,nodes={}}
        self.iceSampling=nil;self.iceCursor=self.iceCursor+1
        return
    end
    local samples = pending ~= nil and pending.index==i and pending.samples or nil
    -- Share a local client's completed grid, but do not depend on render distance.
    if samples == nil and self.visuals ~= nil and self.visuals[i] ~= nil then samples=self.visuals[i].samples end
    local complete
    samples,complete=self:prepareMapWaterSamples(i,samples,self.VISUAL_SAMPLE_METERS,layer)
    if not complete then self.iceSampling={index=i,samples=samples};return end
    self.iceSampling=nil
    local cell,size=layer.cells[i],layer.cellMeters
    local contours=self:terrainContours(cell.x-size/2,cell.z-size/2,size,item.level,
        function(x,z) return getTerrainHeightAtWorldPos(g_terrainNode,x,0,z) end,samples,
        function(x,z,h) return self:mapWaterHeightAt(x,z,h) end,0)
    local entry={level=item.level,nodes={}}
    for k,contour in ipairs(contours) do
        if k>4 then break end
        local vertices={}
        for at=1,#contour,2 do vertices[at],vertices[at+1]=contour[at]-cell.x,contour[at+1]-cell.z end
        local node=createPlaneShapeFrom2DContour("mudSystemSolidIce",vertices,true)
        if node ~= nil and node ~= 0 then
            removeFromPhysics(node)
            link(getRootNode(),node)
            local x,_,z=getTranslation(node)
            setTranslation(node,x+cell.x,item.level,z+cell.z)
            setRigidBodyType(node,RigidBodyType.STATIC)
            setCollisionFilter(node,CollisionFlag.STATIC_OBJECT,
                CollisionFlag.VEHICLE+CollisionFlag.PLAYER+CollisionFlag.DYNAMIC_OBJECT)
            setIsNonRenderable(node,true)
            addToPhysics(node)
            entry.nodes[#entry.nodes+1]=node
        end
    end
    local old=self.iceColliders[i]
    if old ~= nil then self:deleteIceCell(old) end
    self.iceColliders[i]=entry
    self.iceCursor=self.iceCursor+1
end
