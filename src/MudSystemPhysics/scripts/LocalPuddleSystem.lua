-- Server-owned surface reservoirs. No field-water/terrain editing and no
-- third-party assets: rendering uses the base game's rice-water material.
LocalPuddleSystem = {
    enabled = true,
    waterFreezingEnabled = true,
    wheelSprayEnabled = true,
    rutWaterEnabled = true,
    fieldRutWaterEnabled = true,
    fieldRutMode = 1,
    fieldRutRadius = 12,
    SOIL_STORAGE_METERS = 0.12,
    MIN_BASIN_DEPTH = 0.06,
    MAX_DEPTH = 0.65,
    SIMPLE_CAPACITY_FACTOR = 0.25,
    SIMPLE_RAIN_FACTOR = 0.5,
    SIMPLE_DRYING_FACTOR = 3,
    DRAIN_DURATION_MS = 8000,
    MAP_WATER_DEPTH_TOLERANCE = 0.05,
    INFILTRATION_METERS_PER_HOUR = 0.002,
    SNOW_WATER_EQUIVALENT = 0.25,
    MAX_MELTWATER_METERS_PER_HOUR = 0.02,
    ICE_MODEL_VERSION = 3,
    ICE_COVER_THICKNESS = 0.08,
    MAX_ICE_THICKNESS = 0.12,
    WORK_PER_FRAME = 512,
    SAVE_FILE = "mudSystemPuddles.xml",
    SAVE_ROOT = "mudSystemPuddles",
    revision = 0
}

local function finite(v)
    return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

local function deadline()
    return getTimeSec ~= nil and getTimeSec() + 0.002 or nil
end

local function expired(t)
    return t ~= nil and getTimeSec() >= t
end

-- A binary min heap bounds priority-flood/sorting work across frames.
local function push(heap, index, value)
    heap.ids, heap.values = heap.ids or {}, heap.values or {}
    local ids, values = heap.ids, heap.values
    heap.count = (heap.count or 0) + 1
    local pos = heap.count
    while pos > 1 do
        local parent = math.floor(pos / 2)
        if values[parent] <= value then break end
        ids[pos], values[pos] = ids[parent], values[parent]
        pos = parent
    end
    ids[pos], values[pos] = index, value
end

local function pop(heap)
    local count = heap.count or 0
    if count == 0 then return nil end
    local ids, values = heap.ids, heap.values
    local firstId, firstValue, lastId, lastValue = ids[1], values[1], ids[count], values[count]
    ids[count], values[count], heap.count = nil, nil, count - 1
    count = count - 1
    if count > 0 then
        local pos = 1
        while pos * 2 <= count do
            local child = pos * 2
            if child < count and values[child + 1] < values[child] then child = child + 1 end
            if values[child] >= lastValue then break end
            ids[pos], values[pos] = ids[child], values[child]
            pos = child
        end
        ids[pos], values[pos] = lastId, lastValue
    end
    return firstId, firstValue
end

function LocalPuddleSystem:isActive()
    return self.enabled == true and FieldLocalWetness ~= nil
end

local neighborX = {-1, 0, 1, -1, 1, -1, 0, 1}
local neighborZ = {-1, -1, -1, 0, 0, 1, 1, 1}

function LocalPuddleSystem:startTopology(layer)
    -- Preserve existing reserves across a terrain rescan by stable grid seed.
    local previous
    if self.ready and self.sourceCells ~= nil and #self.sourceCells == #layer.cells
        and self.topologyCellMeters == layer.cellMeters and self.topologyMinCoord == layer.minCoord then
        previous = {cells = self.sourceCells, basins = self.basins, basinAt = self.basinAt}
    end
    if previous == nil and self.startupPreview == nil and self.clearVisuals ~= nil then self:clearVisuals() end
    if self.ready then self.restoreStats = nil end
    if self.ready and previous == nil then
        self.saved = {}
        for id, basin in pairs(self.basins) do
            self.saved[id] = {volume = basin.volume, ice = basin.ice or 0, cooling = basin.cooling or 0, floor = basin.floor, spill = basin.spill}
        end
    end
    self.layer, self.sourceCells = layer, layer.cells
    self.topologyCellMeters, self.topologyMinCoord = layer.cellMeters, layer.minCoord
    if previous ~= nil and g_server == nil then
        self.snapshotReceived, self.requestAt = false, 0
    end
    self.ready = false
    self.basins, self.basinAt, self.receiver, self.basinList = {}, {}, {}, {}
    self.generation = (self.generation or 0) + 1
    self.build = {stage = "seed", cursor = 1, heap = {}, flood = {}, parent = {}, order = {},
        previous = previous, crest = previous ~= nil and {} or nil, drainHeap = {}, transfers = {}, targets = {}}
end

function LocalPuddleSystem:floorAt(index)
    local c = self.layer.cells[index]
    return c.terrainMinimum or c.surfaceHeight or c.height
end

-- Native query filters CollisionFlag.WATER. Our visual planes have no
-- collision, so they cannot be mistaken for an existing lake or stream.
function LocalPuddleSystem:mapWaterHeightAt(x, z, terrainHeight)
    local areas = g_currentMission ~= nil and g_currentMission.environmentAreaSystem or nil
    if areas == nil or areas.getWaterYAtWorldPosition == nil then return nil end
    local ice = MapWaterIce
    local y
    if raycastAll ~= nil and ice ~= nil and ice.solidNodes ~= nil and next(ice.solidNodes) ~= nil
        and (ice.mayIntersectIce == nil or ice:mayIntersectIce(x, z, 2)) then
        -- Count frozen map water as a puddle exclusion without exposing it to gameplay water rays.
        y = ice:getWaterMaskHeight(x, terrainHeight, z)
    else
        y = areas:getWaterYAtWorldPosition(x, terrainHeight, z)
    end
    return finite(y) and y or nil
end

function LocalPuddleSystem:cellHasOpenMapWater(index)
    local areas = g_currentMission ~= nil and g_currentMission.environmentAreaSystem or nil
    if areas == nil or areas.getWaterYAtWorldPosition == nil then return false end
    local cell = self.layer.cells[index]
    local x, z = cell.terrainMinimumX or cell.x, cell.terrainMinimumZ or cell.z
    local floor = self:floorAt(index)
    -- Synthetic/older cell providers may lack the exact minimum position.
    if cell.terrainMinimumX == nil then floor = getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z) end
    local water = self:mapWaterHeightAt(x, z, floor)
    if water ~= nil and water - floor > self.MAP_WATER_DEPTH_TOLERANCE + 0.000001 then return true end
    if x ~= cell.x or z ~= cell.z then
        local center = getTerrainHeightAtWorldPos(g_terrainNode, cell.x, 0, cell.z)
        water = self:mapWaterHeightAt(cell.x, cell.z, center)
        if water ~= nil and water - center > self.MAP_WATER_DEPTH_TOLERANCE + 0.000001 then return true end
    end
    return false
end

function LocalPuddleSystem:stepTopology(maximum)
    local b = self.build
    if b == nil then return end
    local n, count = self.layer.gridSize, #self.layer.cells
    local stop = deadline()
    for work = 1, maximum or self.WORK_PER_FRAME do
        if b.stage == "seed" then
            local i = b.cursor
            local x, z = (i - 1) % n, math.floor((i - 1) / n)
            -- Existing open water is a drainage outlet, not a new reservoir.
            -- A buried map-wide plane and a <=5cm film are deliberately allowed.
            if self:cellHasOpenMapWater(i) or x == 0 or z == 0 or x == n - 1 or z == n - 1 then
                b.flood[i] = self:floorAt(i)
                push(b.heap, i, b.flood[i])
            end
            b.cursor = i + 1
            if b.cursor > count then b.stage = "flood" end
        elseif b.stage == "flood" then
            local index, value = pop(b.heap)
            if index == nil then b.stage, b.cursor = "groups", 1
            else
                b.order[#b.order + 1] = index
                local x, z = (index - 1) % n, math.floor((index - 1) / n)
                for direction = 1, 8 do
                    local nx, nz = x + neighborX[direction], z + neighborZ[direction]
                    if nx >= 0 and nx < n and nz >= 0 and nz < n then
                        local j = nz * n + nx + 1
                        if b.flood[j] == nil then
                            b.parent[j] = index
                            b.flood[j] = math.max(value, self:floorAt(j))
                            push(b.heap, j, b.flood[j])
                        end
                    end
                end
            end
        elseif b.stage == "groups" then
            local i = b.queue ~= nil and b.queue[b.head] or nil
            if i ~= nil then
                local basin = b.current
                local floor = self:floorAt(i)
                basin.floor = math.min(basin.floor, floor)
                local x, z = (i - 1) % n, math.floor((i - 1) / n)
                for direction = 1, 8 do
                    local nx, nz = x + neighborX[direction], z + neighborZ[direction]
                    if nx >= 0 and nx < n and nz >= 0 and nz < n then
                        local j = nz * n + nx + 1
                        if self.basinAt[j] == nil and b.flood[j] - self:floorAt(j) > 0.005
                            and math.abs(b.flood[j] - b.flood[i]) < 0.001 then
                            self.basinAt[j] = basin.id
                            b.queue[#b.queue + 1] = j
                        end
                    end
                end
                b.head = b.head + 1
            elseif b.queue ~= nil then
                local basin = b.current
                basin.valid = basin.spill - basin.floor >= self.MIN_BASIN_DEPTH
                -- Deep valleys must not turn this feature into unlimited floods.
                basin.spill = math.min(basin.spill, basin.floor + self.MAX_DEPTH)
                b.queue, b.current = nil, nil
            else
                local i = b.cursor
                if i > count then b.stage, b.cursor = "receivers", 1
                else
                    if self.basinAt[i] == nil and b.flood[i] - self:floorAt(i) > 0.005 then
                        local basin = {id = i, floor = math.huge, spill = b.flood[i], indices = {},
                            floors = {}, sums = {}, volume = 0, ice = 0}
                        self.basins[i] = basin
                        self.basinAt[i] = i
                        b.queue, b.head, b.current = {i}, 1, basin
                    end
                    b.cursor = i + 1
                end
            end
        elseif b.stage == "receivers" then
            local i = b.order[b.cursor]
            local own = self.basins[self.basinAt[i]]
            if own ~= nil and own.valid then
                local floor = self:floorAt(i)
                self.receiver[i] = own.id
                if floor < own.spill then
                    push(b.heap, i, floor)
                else
                    -- The depth cap limits standing water, not the catchment.
                    self.basinAt[i] = nil
                end
            else
                self.basinAt[i] = nil
                local parent = b.parent[i]
                self.receiver[i] = self.receiver[parent]
            end
            b.cursor = b.cursor + 1
            if b.cursor > count then b.stage = "curves" end
        elseif b.stage == "curves" then
            local index, value = pop(b.heap)
            if index ~= nil then
                local basin = self.basins[self.basinAt[index]]
                local k = #basin.floors + 1
                basin.floors[k] = value
                basin.indices[k] = index
                basin.sums[k] = (basin.sums[k - 1] or 0) + value
                if b.crest ~= nil and g_server ~= nil then
                    b.crest[index] = value
                    push(b.drainHeap, index, value)
                end
            else b.stage, b.cursor = "finish", 1 end
        elseif b.stage == "finish" then
            -- One cell per work unit; no large synchronous basin sort/scan.
            local basin = self.basins[b.cursor]
            if basin ~= nil then
                if basin.valid and #basin.floors > 0 then
                    self.basinList[#self.basinList + 1] = basin.id
                    local area = self.layer.cellMeters ^ 2
                    basin.capacity = math.max(0, (#basin.floors * basin.spill - basin.sums[#basin.floors]) * area)
                    local saved = self.saved ~= nil and self.saved[basin.id] or nil
                    if b.previous == nil and saved ~= nil and math.abs(saved.floor - basin.floor) < 0.03
                        and math.abs(saved.spill - basin.spill) < 0.03 then
                        basin.volume = math.min(basin.capacity, math.max(0, saved.volume))
                        basin.ice = math.min(basin.volume, saved.ice or 0)
                        basin.cooling = saved.cooling or 0
                        if self.restoreStats ~= nil then
                            self.restoreStats.restored = self.restoreStats.restored + 1
                            self.restoreStats.volume = self.restoreStats.volume + basin.volume
                        end
                    end
                    local pending = self.pending ~= nil and self.pending[basin.id] or nil
                    if pending ~= nil and g_server == nil then
                        basin.volume = math.min(basin.capacity, pending)
                        basin.ice = math.min(basin.volume, (self.pendingIce or {})[basin.id] or 0)
                    end
                    basin.level = self:levelForVolume(basin, basin.volume)
                else self.basins[b.cursor] = nil end
            end
            b.cursor = b.cursor + 1
            if b.cursor > count then
                b.stage, b.cursor = b.previous ~= nil and g_server ~= nil and "drainPaths" or "complete", 1
            end
        elseif b.stage == "drainPaths" then
            -- Find the lowest crest connecting each catchment cell to its new
            -- storage. A cut above the old water line cannot drain the pool.
            local index, crest = pop(b.drainHeap)
            if index == nil then
                b.stage = "remap"
            else
                local x, z = (index - 1) % n, math.floor((index - 1) / n)
                local receiver = self.receiver[index]
                for direction = 1, 8 do
                    local nx, nz = x + neighborX[direction], z + neighborZ[direction]
                    if nx >= 0 and nx < n and nz >= 0 and nz < n then
                        local j = nz * n + nx + 1
                        if b.crest[j] == nil and self.receiver[j] == receiver then
                            local height = math.max(crest, self:floorAt(j))
                            b.crest[j] = height
                            push(b.drainHeap, j, height)
                        end
                    end
                end
            end
        elseif b.stage == "remap" then
            local i = b.cursor
            local old = b.previous.basins[b.previous.basinAt[i]]
            if old ~= nil and old.volume > 0 then
                local cell = b.previous.cells[i]
                local floor = cell.terrainMinimum or cell.surfaceHeight or cell.height
                local volume = math.max(0, old.level - floor) * self.layer.cellMeters ^ 2
                local id = self.receiver[i]
                local target = self.basins[id]
                if target ~= nil and volume > 0 and b.crest[i] ~= nil and b.crest[i] <= old.level + 0.005 then
                    local transfer = b.transfers[id] or {volume = 0, ice = 0, cooling = 0}
                    transfer.volume = transfer.volume + volume
                    transfer.ice = transfer.ice + volume * (old.ice or 0) / old.volume
                    transfer.cooling = math.max(transfer.cooling, old.cooling or 0)
                    b.transfers[id] = transfer
                end
            end
            b.cursor = i + 1
            if b.cursor > count then b.stage, b.cursor = "transfer", 1 end
        elseif b.stage == "transfer" then
            local id = self.basinList[b.cursor]
            if id == nil then
                b.stage = "complete"
            else
                local transfer = b.transfers[id]
                if transfer ~= nil then
                    local basin, old = self.basins[id], b.previous.basins[id]
                    local capacity = basin.capacity
                    if FieldLocalWetness.enabled ~= true then
                        capacity = math.min(capacity, math.max(capacity * self.SIMPLE_CAPACITY_FACTOR, old ~= nil and old.volume or 0))
                    end
                    transfer.volume = math.min(transfer.volume, capacity)
                    transfer.ice = math.min(transfer.ice, transfer.volume)
                    if old ~= nil and math.abs(old.volume - transfer.volume) < 0.00001
                        and math.abs(old.floor - basin.floor) < 0.001 and math.abs(old.spill - basin.spill) < 0.001
                        and math.abs(old.capacity - basin.capacity) < 0.00001 then
                        basin.volume, basin.ice, basin.cooling = transfer.volume, transfer.ice, transfer.cooling
                        basin.level = self:levelForVolume(basin, basin.volume)
                    elseif transfer.volume > 0 then
                        b.targets[id] = transfer
                    end
                end
                b.cursor = b.cursor + 1
            end
        else
            self.ready, self.build, self.pending, self.saved = true, nil, nil, nil
            if b.previous ~= nil then
                local now = g_time or 0
                self.visualRefreshAt, self.visualSampling = 0, nil
                if g_server ~= nil and next(b.targets) ~= nil then
                    self.drain = {start = now, nextAt = now, targets = b.targets}
                end
                self.drainSurface = {start = now, old = b.previous, samples = {}}
            end
            if self.restoreStats ~= nil and Logging ~= nil then
                Logging.info("[LocalPuddles] Restored %d/%d reservoirs, %.3f m3; rejected geometry records=%d",
                    self.restoreStats.restored, self.restoreStats.read, self.restoreStats.volume,
                    self.restoreStats.read - self.restoreStats.restored)
            end
            if g_server ~= nil then self:publish(true) end
            return
        end
        if (b.stage == "seed" or work % 16 == 0) and expired(stop) then break end
    end
end

function LocalPuddleSystem:levelForVolume(basin, volume)
    if volume <= 0 or #basin.floors == 0 then return basin.floor, 0 end
    local area = self.layer.cellMeters ^ 2
    local low, high = 1, #basin.floors
    while low < high do
        local middle = math.floor((low + high + 1) / 2)
        local needed = (basin.floors[middle] * middle - basin.sums[middle]) * area
        if needed <= volume then low = middle else high = middle - 1 end
    end
    return math.min(basin.spill, (volume / area + basin.sums[low]) / low), low
end

function LocalPuddleSystem:getWetArea(basin)
    local size = self.layer.cellMeters
    if basin.wetAreaVolume ~= basin.volume or basin.wetAreaFloors ~= basin.floors
        or basin.wetAreaSums ~= basin.sums or basin.wetAreaCellSize ~= size then
        local _, wetCells = self:levelForVolume(basin, basin.volume)
        basin.wetArea = math.max(1, wetCells) * size ^ 2
        basin.wetAreaVolume, basin.wetAreaFloors = basin.volume, basin.floors
        basin.wetAreaSums, basin.wetAreaCellSize = basin.sums, size
    end
    return basin.wetArea
end

function LocalPuddleSystem:advanceDrain(now, finish)
    local drain = self.drain
    if drain == nil or now < drain.nextAt and not finish then return end
    drain.nextAt = now + 500
    local progress = finish and 1 or math.min(1, (now - drain.start) / self.DRAIN_DURATION_MS)
    for id, transfer in pairs(drain.targets) do
        local basin = self.basins[id]
        basin.volume, basin.ice = transfer.volume * progress, transfer.ice * progress
        basin.cooling = transfer.cooling
        basin.level = self:levelForVolume(basin, basin.volume)
    end
    self:publish(false, drain.targets)
    if progress >= 1 then self.drain = nil end
end

-- Observe the native exact snow height, never quantized heaps or ploughed snow.
-- A queued melt depth is consumed only when the hydrology pass commits.
function LocalPuddleSystem:observeSnow()
    if g_server == nil or FieldLocalWetnessLayer == nil or FieldLocalWetnessLayer._missionReady == false then return end
    local mission = g_currentMission
    local weather = mission ~= nil and mission.environment ~= nil and mission.environment.weather or nil
    local height = weather ~= nil and weather.snowHeight or nil
    if not finite(height) then return end
    height = math.max(0, height)
    if self.lastSnowHeight ~= nil and height < self.lastSnowHeight
        and (mission.missionInfo == nil or mission.missionInfo.isSnowEnabled ~= false)
        and self:isActive() then
        local temperature = weather.getCurrentTemperature ~= nil and weather:getCurrentTemperature() or 0
        if temperature > 0 then
            self.pendingMelt = (self.pendingMelt or 0) + (self.lastSnowHeight - height) * self.SNOW_WATER_EQUIVALENT
        end
    end
    self.lastSnowHeight = height
end

function LocalPuddleSystem:prepareMelt(job)
    if not self:isActive() then
        job.meltDepth = 0
        return 0
    end
    self:observeSnow()
    job.meltDepth = math.min(self.pendingMelt or 0, self.MAX_MELTWATER_METERS_PER_HOUR * job.stepHours)
    return job.meltDepth / self.SOIL_STORAGE_METERS
end

-- Cold requires a continuous game hour; warmth thaws immediately at a
-- temperature-dependent rate. Accelerated game time counts normally. Reloads
-- preserve the hold but never count wall time while the game is closed.
function LocalPuddleSystem:captureThermalTime(timeMs, temperature)
    if not self.waterFreezingEnabled or not finite(timeMs) or not finite(temperature) then return end
    local previous, oldTemperature = self.thermalTime, self.thermalTemperature
    self.thermalTime, self.thermalTemperature = timeMs, temperature
    local function regime(t) return t <= -3 and -1 or (t >= 0 and 1 or 0) end
    if previous == nil then
        if self.thermalRegime ~= regime(temperature) then self.thermalHoldHours=0 end
        self.thermalRegime=regime(temperature)
        return
    end
    if timeMs < previous then self.thermalHoldHours=0;return end
    if timeMs == previous then return end
    local hours, cuts = (timeMs-previous)/3600000, {0,1}
    if temperature ~= oldTemperature then
        for _,threshold in ipairs({-3,0}) do
            local t=(threshold-oldTemperature)/(temperature-oldTemperature)
            if t>0 and t<1 then cuts[#cuts+1]=t end
        end
    end
    table.sort(cuts)
    for k=2,#cuts do
        local mean=oldTemperature+(temperature-oldTemperature)*(cuts[k]+cuts[k-1])*0.5
        local current=regime(mean)
        if self.thermalRegime ~= current then self.thermalHoldHours=0 end
        self.thermalRegime=current
        local duration=hours*(cuts[k]-cuts[k-1])
        local hold=self.thermalHoldHours or 0
        local eligible=current==1 and duration or (current==-1 and math.max(0,duration-math.max(0,1-hold)) or 0)
        self.thermalHoldHours=current~=0 and math.min(1,hold+duration) or 0
        if current==-1 then self.pendingCold=(self.pendingCold or 0)+eligible*math.max(1,-mean/3)
        -- 0C: 0.03m/h; +15C: 0.90m/h (a full 12cm lid melts in 8 minutes).
        elseif current==1 then self.pendingWarm=(self.pendingWarm or 0)+eligible*(1+29*(math.max(0,mean)/15)^2) end
    end
end

function LocalPuddleSystem:applyThermalPhase(force)
    if not self.waterFreezingEnabled or not self.ready or not self:isActive() or g_server==nil then return end
    if not force and (self.layer._simulationJob~=nil or (g_time or 0)<(self.thermalApplyAt or 0)) then return end
    local cold,warm=self.pendingCold or 0,self.pendingWarm or 0
    if cold<=0 and warm<=0 then return end
    self.pendingCold,self.pendingWarm=0,0
    self.thermalApplyAt=(g_time or 0)+250
    local changed,coverChanges={},0
    for id,basin in pairs(self.basins) do
        if basin.volume>0 then
            local before=self:isFrozen(basin)
            local area=self:getWetArea(basin)
            local old=basin.ice or 0
            -- Freeze a surface lid, not the entire depth of the reservoir.
            -- Normalize older over-thick ice into liquid without losing water.
            local capacity=math.min(basin.volume,self.MAX_ICE_THICKNESS*area)
            local ice=math.min(capacity,old+cold*0.04*area)
            basin.ice=math.max(0,ice-warm*0.03*area)
            if math.abs(basin.ice-old)>0.000001 then changed[id]=basin.volume end
            if before~=self:isFrozen(basin) then coverChanges=coverChanges+1 end
        end
    end
    if next(changed)~=nil then
        self.visualRefreshAt,self.iceRefreshAt=0,0
        self:publish(false,changed)
    end
    if coverChanges>0 and Logging~=nil then
        Logging.info("[LocalPuddles] Ice cover updated live: %d reservoirs, hold=%.2fh regime=%d",
            coverChanges,self.thermalHoldHours or 0,self.thermalRegime or 0)
    end
end

function LocalPuddleSystem:observeTemperature()
    if not self.waterFreezingEnabled then return end
    if g_server == nil or not self:isActive() or not self.ready then
        self.thermalTime, self.thermalTemperature = nil, nil
        return
    end
    local environment = g_currentMission ~= nil and g_currentMission.environment or nil
    local weather = environment ~= nil and environment.weather or nil
    if environment ~= nil and environment.currentMonotonicDay ~= nil and environment.dayTime ~= nil
        and weather ~= nil and weather.getCurrentTemperature ~= nil then
        local clock=environment.currentMonotonicDay*86400000+environment.dayTime
        if self.thermalTime~=nil and clock>=self.thermalTime and clock-self.thermalTime<60000 then return end
        self:captureThermalTime(clock,weather:getCurrentTemperature())
    end
end

function LocalPuddleSystem:beginStep(job)
    if self.ready and self:isActive() and self.sourceCells == self.layer.cells and next(self.basins) ~= nil then
        job.ponds = {generation = self.generation, inflow = {}, soil = {}, volumes = {}, ice = {},
            cursor = 1, cellCursor = 1, overflow = 0, evaporated = 0}
    end
end

function LocalPuddleSystem:captureRunoff(job, index, normalizedWater)
    local state = job.ponds
    if state == nil or state.generation ~= self.generation or not self:isActive() then return false end
    local id = self.receiver[index]
    if id == nil or self.basins[id] == nil then return false end
    state.inflow[id] = (state.inflow[id] or 0) + math.max(0, normalizedWater)
        * self.SOIL_STORAGE_METERS * self.layer.cellMeters ^ 2
    return true
end

function LocalPuddleSystem:balanceStep(job, maximum, sharedDeadline)
    local state = job.ponds
    if state == nil or state.generation ~= self.generation or not self:isActive() then
        job.ponds = nil
        return true
    end
    local area = self.layer.cellMeters ^ 2
    local stop = sharedDeadline or deadline()
    if expired(stop) then return false end
    for work = 1, maximum do
        local id = self.basinList[state.cursor]
        if id == nil then return true end
        local basin = self.basins[id]
        if job.simple then
            -- Direct rainfall only: no catchment routing or soil moisture writes.
            local volume = basin.volume + math.max(0, job.precipitation or 0)
                * self.SOIL_STORAGE_METERS * #basin.floors * area * self.SIMPLE_RAIN_FACTOR
            local ice = math.min(volume, basin.ice or 0)
            local _, wetCells = self:levelForVolume(basin, volume)
            local loss = self:isFrozen(basin) and 0 or (
                job.potentialDrying * (job.puddleDryingMultiplier or 1) * self.SOIL_STORAGE_METERS
                + self.INFILTRATION_METERS_PER_HOUR * job.stepHours)
                * wetCells * area * self.SIMPLE_DRYING_FACTOR
            volume = math.max(ice, volume - loss)
            -- Existing full-mode reserves recede naturally after switching;
            -- the simple mode cannot refill above its smaller capacity.
            volume = math.min(volume, math.max(basin.volume, basin.capacity * self.SIMPLE_CAPACITY_FACTOR))
            state.volumes[id], state.ice[id] = volume, math.min(ice, volume)
            state.cursor = state.cursor + 1
        elseif basin.volume <= 0 and (state.inflow[id] or 0) <= 0 then state.cursor = state.cursor + 1
        elseif state.cellCursor == 1 then
            local volume = basin.volume + (state.inflow[basin.id] or 0)
            local level, wetCells = self:levelForVolume(basin, volume)
            local ice = math.min(volume, basin.ice or 0)
            local covered = self:isFrozen(basin)
            local evaporated = covered and 0 or math.min(volume - ice, job.potentialDrying
                * (job.puddleDryingMultiplier or 1) * self.SOIL_STORAGE_METERS * wetCells * area)
            volume = volume - evaporated
            state.evaporated = state.evaporated + evaporated
            state.overflow = state.overflow + math.max(0, volume - basin.capacity)
            state.currentVolume, state.currentLevel = math.min(basin.capacity, volume), level
            state.currentIce = math.min(ice, state.currentVolume)
            state.currentCovered = covered
            state.currentWetCells = wetCells
            state.cellCursor = 2
        else
            local offset = state.cellCursor - 1
            local index = offset <= state.currentWetCells and basin.indices[offset] or nil
            if index == nil or state.currentVolume <= state.currentIce or state.currentCovered then
                state.volumes[basin.id] = state.currentVolume
                state.ice[basin.id] = state.currentIce
                state.cursor, state.cellCursor = state.cursor + 1, 1
            else
                local cell = self.layer.cells[index]
                if self:floorAt(index) < state.currentLevel and state.currentVolume > 0 then
                    local nextSoil = self.layer._nextMoistureBuffer ~= nil
                        and self.layer._nextMoistureBuffer[index] or cell.moisture
                    local deficit = math.max(0, job.maximum - nextSoil)
                    local intake = math.min(state.currentVolume - state.currentIce,
                        self.INFILTRATION_METERS_PER_HOUR * job.stepHours * area,
                        deficit * area * self.SOIL_STORAGE_METERS)
                    state.currentVolume = state.currentVolume - intake
                    state.soil[index] = intake / (area * self.SOIL_STORAGE_METERS)
                end
                state.cellCursor = state.cellCursor + 1
            end
        end
        if state.cursor > #self.basinList then return true end
        if work % 16 == 0 and expired(stop) then break end
    end
    return false
end

function LocalPuddleSystem:commitStep(job)
    if job.meltDepth ~= nil then self.pendingMelt = math.max(0, (self.pendingMelt or 0) - job.meltDepth) end
    local state = job.ponds
    if state == nil or state.generation ~= self.generation or not self:isActive() then return end
    for id, volume in pairs(state.volumes) do
        local basin = self.basins[id]
        basin.volume = volume
        basin.ice = state.ice[id] or 0
        basin.level = self:levelForVolume(basin, volume)
    end
    self:publish(false, state.volumes)
    self:applyThermalPhase(true)
end

function LocalPuddleSystem:getDrainingSurface(index)
    local drain = self.drainSurface
    local old = drain ~= nil and drain.old.basins[drain.old.basinAt[index]] or nil
    if old == nil or old.volume <= 0 then return nil end
    local elapsed = (g_time or 0) - drain.start
    if elapsed >= self.DRAIN_DURATION_MS then return nil end
    local tick = math.floor(elapsed / 500)
    local sample = drain.samples[old.id]
    if sample == nil or sample.tick ~= tick then
        local volume = old.volume * (1 - tick * 500 / self.DRAIN_DURATION_MS)
        sample = {tick = tick, volume = volume, level = self:levelForVolume(old, volume),
            previewFrozen = self:isFrozen(old)}
        drain.samples[old.id] = sample
    end
    return sample
end

function LocalPuddleSystem:getDepthAt(x, z, sourceLayer, i)
    if not self.ready or not self:isActive() then return 0 end
    if sourceLayer ~= self.layer or i == nil then
        local _, _, index = self.layer:getWorldIndex(x, z)
        i = index
    end
    local basin = self.basins[self.basinAt[i]]
    local draining = self:getDrainingSurface(i)
    if draining ~= nil and (basin == nil or basin.volume <= 0 or draining.level > basin.level) then
        basin = draining
    end
    if basin == nil or basin.volume <= 0 or self:isFrozen(basin) then return 0 end
    return math.max(0, basin.level - getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z))
end

-- Wheel-local soil classification. Water above a road/slab does not turn its
-- bearing surface into mud. Unknown terrain layers fail closed outside fields.
function LocalPuddleSystem:getWheelMudStrength(wheel, x, z)
    if not self.ready or not self:isActive() or wheel == nil or wheel.physics == nil then return 0 end
    local wp = wheel.physics
    local contact = wp.contact
    if contact == nil and wp.netInfo ~= nil then contact = wp.netInfo.contact end
    if contact == ((WheelContactType ~= nil and WheelContactType.OBJECT) or 2)
        or contact == ((WheelContactType ~= nil and WheelContactType.NONE) or 1)
        or contact == ((WheelContactType ~= nil and WheelContactType.GROUND_HEIGHT) or 4)
        or wp.hasGroundContact == false
        or (wp.hasGroundContact == nil and wp.netInfo ~= nil and wp.netInfo.hasGroundContact == false) then return 0 end
    if x == nil or z == nil then
        if FieldGroundMudPhysics == nil then return 0 end
        local px, _, pz = FieldGroundMudPhysics:getWheelContactPos(wheel)
        x, z = px, pz
    end
    if x == nil or z == nil then return 0 end
    local now, cache = g_time or 0, wheel.__localPuddleSoil
    local density = wp.densityType or (wp.netInfo ~= nil and wp.netInfo.densityType or nil)
    local valid = cache ~= nil and cache.generation == self.generation and cache.revision == self.revision
        and cache.contact == contact and cache.density == density and now >= cache.time and now - cache.time < 150
        and (x-cache.x)^2 + (z-cache.z)^2 < 0.35^2
    if valid and cache.strength == 0 then return 0 end
    if FieldGroundMudPhysics ~= nil and FieldGroundMudPhysics.isHardWinterFrozen ~= nil
        and FieldGroundMudPhysics:isHardWinterFrozen() then return 0 end
    if valid then return cache.strength end
    cache = cache or {}
    wheel.__localPuddleSoil = cache
    cache.generation, cache.revision, cache.contact, cache.density = self.generation, self.revision, contact, density
    cache.time, cache.x, cache.z, cache.strength = now, x, z, 0
    local depth = self:getDepthAt(x, z)
    if depth <= 0.008 or getTerrainNumOfLayers == nil or getTerrainLayerAtWorldPos == nil
        or getTerrainLayerName == nil then return 0 end
    if self.soilSurfaceLayers == nil then
        self.soilSurfaceLayers = {}
        local hard = {"CONCRETE", "ASPHALT", "GRAVEL", "STONE", "ROCK", "PAV", "TILE", "PLATE", "COBBLE", "BRICK", "PEBBLE", "BALLAST", "GRIT"}
        local soft = {"GRASS", "MEADOW", "DIRT", "MUD", "SOIL", "EARTH", "SAND", "LOAM", "CLAY", "FOREST", "LEAVES"}
        for id = 0, getTerrainNumOfLayers(g_terrainNode) - 1 do
            local name, kind = string.upper(getTerrainLayerName(g_terrainNode, id) or ""), "unknown"
            for _, token in ipairs(soft) do if string.find(name, token, 1, true) then kind = "soft";break end end
            for _, token in ipairs(hard) do if string.find(name, token, 1, true) then kind = "hard";break end end
            self.soilSurfaceLayers[#self.soilSurfaceLayers+1] = {id=id, kind=kind}
        end
    end
    local soft, hard, unknown = 0, 0, 0
    for _, layer in ipairs(self.soilSurfaceLayers) do
        local weight = getTerrainLayerAtWorldPos(g_terrainNode, layer.id, x, 0, z) or 0
        if layer.kind == "hard" then hard = math.max(hard, weight)
        elseif layer.kind == "soft" then soft = math.max(soft, weight)
        else unknown = math.max(unknown, weight) end
    end
    -- A substantial hard overlay wins even with grass/soil painted underneath.
    if hard >= 0.20 or hard >= math.max(soft, unknown) then return 0 end
    local fieldSoil = FieldGroundType ~= nil and density ~= nil and density ~= FieldGroundType.NONE
    if soft <= 0.01 or (unknown > soft and not fieldSoil) then return 0 end
    local blend = math.max(0, math.min(1, (depth-0.008)/0.042))
    cache.strength = (0.80 + 0.20*math.min(1, depth/0.25)) * blend
    return cache.strength
end

function LocalPuddleSystem:isFrozen(basin)
    if not self.waterFreezingEnabled then return false end
    if basin.previewFrozen ~= nil then return basin.previewFrozen end
    -- Most reservoirs have no ice. Skip the volume/area search for liquid water.
    if (basin.ice or 0) <= 0 then return false end
    local area = self:getWetArea(basin)
    local thickness = math.min(self.ICE_COVER_THICKNESS, math.max(0.02, basin.volume / area * 0.98))
    return (basin.ice or 0) > 0 and (basin.ice or 0) >= area * thickness
end

function LocalPuddleSystem:getStatus()
    local count, volume = 0, 0
    for _, basin in pairs(self.basins or {}) do
        if basin.volume > 0 then count, volume = count + 1, volume + basin.volume end
    end
    return string.format("puddles=%s/%s wetBasins=%d water=%.2fm3", tostring(self.enabled), tostring(self.ready), count, volume)
end

function LocalPuddleSystem:resetWater()
    if g_server == nil then return end
    self.pendingMelt = 0
    self.drain, self.drainSurface = nil, nil
    for _, basin in pairs(self.basins or {}) do basin.volume, basin.level, basin.ice = 0, basin.floor, 0 end
    if self.clearVisuals ~= nil then self:clearVisuals() end
    self:publish(true)
end

function LocalPuddleSystem:save()
    if g_server == nil or not self.ready or not self:isActive() then return end
    local info = g_currentMission ~= nil and g_currentMission.missionInfo or nil
    if info == nil or info.savegameDirectory == nil then return end
    local xml = createXMLFile("MudSystemPuddles", info.savegameDirectory .. "/" .. self.SAVE_FILE, self.SAVE_ROOT)
    if xml == nil or xml == 0 then
        if Logging ~= nil then Logging.warning("[LocalPuddles] Could not save reservoir state; previous file must be retained") end
        return
    end
    local root, count = self.SAVE_ROOT, 0
    self:observeSnow()
    self:observeTemperature()
    setXMLInt(xml, root .. "#iceModelVersion", self.ICE_MODEL_VERSION)
    setXMLInt(xml, root .. "#thermalRegime", self.thermalRegime or 0)
    setXMLFloat(xml, root .. "#thermalHoldHours", self.thermalHoldHours or 0)
    setXMLFloat(xml, root .. "#pendingCold", self.pendingCold or 0)
    setXMLFloat(xml, root .. "#pendingWarm", self.pendingWarm or 0)
    setXMLFloat(xml, root .. "#pendingMelt", self.pendingMelt or 0)
    if self.lastSnowHeight ~= nil then setXMLFloat(xml, root .. "#lastSnowHeight", self.lastSnowHeight) end
    setXMLInt(xml, root .. "#gridSize", self.layer.gridSize)
    setXMLFloat(xml, root .. "#terrainSize", self.layer.terrainSize)
    local clock = self.layer.simulationTimeMs or self.layer.lastSavedTimeMs
    if finite(clock) and clock >= 0 then
        clock = math.floor(clock + 0.5)
        local day = math.floor(clock / 86400000)
        setXMLInt(xml, root .. "#simulationDay", day)
        setXMLInt(xml, root .. "#simulationDayTimeMs", clock - day * 86400000)
    end
    for id, basin in pairs(self.basins) do
        local transfer = self.drain ~= nil and self.drain.targets[id] or nil
        local volume = transfer ~= nil and transfer.volume or basin.volume
        if volume > 0 then
            local key = string.format("%s.basin(%d)", root, count)
            setXMLInt(xml, key .. "#id", id)
            setXMLFloat(xml, key .. "#volume", volume)
            setXMLFloat(xml, key .. "#ice", transfer ~= nil and transfer.ice or basin.ice or 0)
            setXMLFloat(xml, key .. "#cooling", transfer ~= nil and transfer.cooling or basin.cooling or 0)
            setXMLFloat(xml, key .. "#floor", basin.floor)
            setXMLFloat(xml, key .. "#spill", basin.spill)
            setXMLFloat(xml, key .. "#level", self:levelForVolume(basin, volume))
            setXMLInt(xml, key .. "#frozen", self:isFrozen(basin) and 1 or 0)
            count = count + 1
        end
    end
    setXMLInt(xml, root .. "#count", count)
    self:saveStartupVisualCache(xml)
    saveXMLFile(xml)
    delete(xml)
end

function LocalPuddleSystem:saveStartupVisualCache(xml)
    local tiles, n, pad = {}, self.layer.gridSize, self.SHORE_TERRAIN_PADDING or 0.25
    local function add(index, basin)
        local own = self.basins[self.basinAt[index]]
        if own ~= nil and own.volume > 0 then basin = own end
        if self:floorAt(index) >= basin.level + pad then return end
        local previous = tiles[index]
        if previous == nil or previous.level < basin.level then tiles[index] = basin end
    end
    for _, basin in pairs(self.basins) do
        if basin.volume > 0 then
            for _, index in ipairs(basin.indices) do
                if self:floorAt(index) < basin.level + pad then
                    local x, z = (index - 1) % n, math.floor((index - 1) / n)
                    for dz = -1, 1 do for dx = -1, 1 do
                        if x + dx >= 0 and x + dx < n and z + dz >= 0 and z + dz < n then
                            add((z + dz) * n + x + dx + 1, basin)
                        end
                    end end
                end
            end
        end
    end
    setXMLInt(xml, self.SAVE_ROOT .. "#visualCacheVersion", 1)
    for index, basin in pairs(tiles) do
        local key = self.SAVE_ROOT .. ".preview.c" .. index
        setXMLInt(xml, key .. "#basin", basin.id)
        setXMLFloat(xml, key .. "#floor", self:floorAt(index))
    end
end

function LocalPuddleSystem:closeStartupPreview()
    if self.startupPreview ~= nil then delete(self.startupPreview.xml) end
    self.startupPreview = nil
end

function LocalPuddleSystem:loadStartupPreview(layer)
    if self.previewAttempted or g_server == nil
        or layer == nil or layer.geometryReady ~= true or layer._missionReady ~= true then return end
    local info = g_currentMission ~= nil and g_currentMission.missionInfo or nil
    if info == nil or info.savegameDirectory == nil then return end
    self.previewAttempted = true
    local path = info.savegameDirectory .. "/" .. self.SAVE_FILE
    if not fileExists(path) then return end
    local xml = loadXMLFile("MudSystemPuddleStartup", path)
    if xml == nil or xml == 0 then return end
    local root, n = self.SAVE_ROOT, layer.gridSize
    if getXMLInt(xml, root .. "#visualCacheVersion") ~= 1
        or getXMLInt(xml, root .. "#gridSize") ~= n
        or math.abs((getXMLFloat(xml, root .. "#terrainSize") or 0) - layer.terrainSize) > 0.01 then
        delete(xml);return
    end
    local view = {xml = xml, basins = {}, basinAt = {}}
    local count = math.min(n * n, math.max(0, getXMLInt(xml, root .. "#count") or 0))
    for k = 0, count - 1 do
        local key = string.format("%s.basin(%d)", root, k)
        local id, level = getXMLInt(xml, key .. "#id"), getXMLFloat(xml, key .. "#level")
        local floor, spill = getXMLFloat(xml, key .. "#floor"), getXMLFloat(xml, key .. "#spill")
        local volume = getXMLFloat(xml, key .. "#volume")
        if id ~= nil and id >= 1 and id <= n * n and finite(level) and finite(floor) and finite(spill)
            and level >= floor and level <= spill + 0.001 and finite(volume) and volume > 0 then
            view.basins[id] = {id = id, level = level, floor = floor, volume = volume,
                previewFrozen = self.waterFreezingEnabled and (getXMLInt(xml, root .. "#iceModelVersion") or 0) >= 2
                    and getXMLInt(xml, key .. "#frozen") == 1}
        end
    end
    local size, minCoord = layer.cellMeters, layer.minCoord
    view.layer = {gridSize = n, cellMeters = size, minCoord = minCoord, terrainSize = layer.terrainSize}
    -- Direct XML keys allow player-local reads without decoding the whole map.
    view.layer.cells = setmetatable({}, {__index = function(cells, index)
        if type(index) ~= "number" or index < 1 or index > n * n then return nil end
        local key = root .. ".preview.c" .. index
        local id, floor = getXMLInt(xml, key .. "#basin"), getXMLFloat(xml, key .. "#floor")
        if view.basins[id] == nil or not finite(floor) then id, floor = false, math.huge end
        view.basinAt[index] = id
        local cell = {x = minCoord + ((index - 1) % n + 0.5) * size,
            z = minCoord + (math.floor((index - 1) / n) + 0.5) * size, terrainMinimum = floor}
        cells[index] = cell
        return cell
    end})
    setmetatable(view.basinAt, {__index = function(map, index)
        local cell = view.layer.cells[index]
        return cell ~= nil and rawget(map, index) or false
    end})
    self.startupPreview = view
end

function LocalPuddleSystem:loadSaved()
    self.saved = {}
    self.restoreStats = nil
    if g_server == nil then return end
    local info = g_currentMission ~= nil and g_currentMission.missionInfo or nil
    local path = info ~= nil and info.savegameDirectory ~= nil and info.savegameDirectory .. "/" .. self.SAVE_FILE or nil
    if path == nil or not fileExists(path) then return end
    local xml = loadXMLFile("MudSystemPuddles", path)
    if xml == nil or xml == 0 then return end
    local root = self.SAVE_ROOT
    if getXMLInt(xml, root .. "#gridSize") == self.layer.gridSize
        and math.abs((getXMLFloat(xml, root .. "#terrainSize") or 0) - self.layer.terrainSize) < 0.01 then
        local count = math.min(#self.layer.cells, math.max(0, getXMLInt(xml, root .. "#count") or 0))
        self.restoreStats = {read = count, restored = 0, volume = 0}
        local iceVersion=getXMLInt(xml, root .. "#iceModelVersion") or 0
        local thermalCompatible = iceVersion>=2
        local restoreIce = self.waterFreezingEnabled and thermalCompatible
        local restoreThermalHistory = self.waterFreezingEnabled and iceVersion == self.ICE_MODEL_VERSION
        local cold, warm = getXMLFloat(xml, root .. "#pendingCold"), getXMLFloat(xml, root .. "#pendingWarm")
        self.pendingCold = restoreThermalHistory and finite(cold) and math.max(0, cold) or 0
        self.pendingWarm = restoreThermalHistory and finite(warm) and math.max(0, warm) or 0
        local hold=getXMLFloat(xml,root .. "#thermalHoldHours")
        local regime=getXMLInt(xml,root .. "#thermalRegime")
        self.thermalHoldHours=restoreThermalHistory and finite(hold) and math.max(0,math.min(1,hold)) or 0
        self.thermalRegime=restoreIce and (regime==-1 or regime==1) and regime or 0
        if not thermalCompatible and Logging ~= nil then
            Logging.info("[LocalPuddles] Migrating legacy ice model: retained water volume; reset unverified ice history")
        end
        local melt, snow = getXMLFloat(xml, root .. "#pendingMelt"), getXMLFloat(xml, root .. "#lastSnowHeight")
        self.pendingMelt = finite(melt) and math.max(0, melt) or 0
        self.lastSnowHeight = finite(snow) and math.max(0, snow) or nil
        local day, dayTime = getXMLInt(xml, root .. "#simulationDay"), getXMLInt(xml, root .. "#simulationDayTimeMs")
        local soilClock = self.layer.lastSavedTimeMs
        if day ~= nil and day >= 0 and dayTime ~= nil and dayTime >= 0 and dayTime < 86400000
            and finite(soilClock) and math.abs(day * 86400000 + dayTime - soilClock) > 1 and Logging ~= nil then
            Logging.warning("[LocalPuddles] Soil and reservoir save cursors differ; retaining recorded water volumes")
        end
        for i = 0, count - 1 do
            local key = string.format("%s.basin(%d)", root, i)
            local id, volume = getXMLInt(xml, key .. "#id"), getXMLFloat(xml, key .. "#volume")
            local floor, spill = getXMLFloat(xml, key .. "#floor"), getXMLFloat(xml, key .. "#spill")
            if id ~= nil and id >= 1 and id <= #self.layer.cells and finite(volume) and volume >= 0
                and finite(floor) and finite(spill) then
                local ice = restoreIce and getXMLFloat(xml, key .. "#ice") or 0
                local cooling = restoreIce and getXMLFloat(xml, key .. "#cooling") or 0
                self.saved[id] = {volume = volume, ice = finite(ice) and math.min(volume, math.max(0, ice)) or 0,
                    cooling = finite(cooling) and math.max(0, math.min(10000, cooling)) or 0, floor = floor, spill = spill}
            end
        end
    elseif Logging ~= nil then
        Logging.warning("[LocalPuddles] Reservoir file belongs to a different terrain/grid; no volumes were applied")
    end
    delete(xml)
end

function LocalPuddleSystem:sendSnapshot(connection)
    if not self.ready or not self:isActive() then return end
    self:sendEntries(connection, true)
end

function LocalPuddleSystem:sendEntries(connection, reset)
    if LocalPuddleStateEvent == nil then return end
    local entries, first = {}, reset
    local function send(last)
        local event = LocalPuddleStateEvent.new(false, first, last, self.revision, entries)
        if connection ~= nil then connection:sendEvent(event)
        else g_server:broadcastEvent(event) end
        entries, first = {}, false
    end
    for id, basin in pairs(self.basins) do
        if (reset and basin.volume > 0) or (not reset and (basin.sentVolume ~= basin.volume or basin.sentIce ~= (basin.ice or 0))) then
            entries[#entries + 1] = {id, basin.volume, basin.ice or 0}
            if connection == nil then basin.sentVolume, basin.sentIce = basin.volume, basin.ice or 0 end
            if #entries == 64 then send(false) end
        end
        if reset and connection == nil then basin.sentVolume, basin.sentIce = basin.volume, basin.ice or 0 end
    end
    if reset or #entries > 0 then send(true) end
end

function LocalPuddleSystem:publish(reset, changed)
    if g_server == nil then return end
    self.revision = self.revision + 1
    if reset then self.netPending, self.netReset = {}, true end
    self.netPending = self.netPending or {}
    for id in pairs(changed or self.basins) do
        local basin = self.basins[id]
        if (reset and basin.volume > 0) or (not reset and (basin.sentVolume ~= basin.volume or basin.sentIce ~= (basin.ice or 0))) then
            self.netPending[id] = {id, basin.volume, basin.ice or 0}
        end
        basin.sentVolume, basin.sentIce = basin.volume, basin.ice or 0
    end
end

function LocalPuddleSystem:flushNetwork()
    if g_server == nil or LocalPuddleStateEvent == nil then return end
    if not self.netReset and next(self.netPending or {}) == nil then return end
    -- Coalesce accelerated-time changes by reservoir, at most 128 states/frame.
    for page = 1, 2 do
        local entries = {}
        for id, entry in pairs(self.netPending or {}) do
            entries[#entries + 1] = type(entry) == "table" and entry or {id, entry, 0}
            self.netPending[id] = nil
            if #entries == 64 then break end
        end
        if #entries == 0 and not self.netReset then return end
        local complete = next(self.netPending or {}) == nil
        g_server:broadcastEvent(LocalPuddleStateEvent.new(false, self.netReset, complete, self.revision, entries))
        self.netReset = false
        if complete then return end
    end
end

function LocalPuddleSystem:hasRutWaterEnabled()
    return self.rutWaterEnabled or (self.fieldRutWaterEnabled and (self.fieldRutMode == 2 or self:isActive()))
end

function LocalPuddleSystem:onRutSettingsChanged()
    local state = self.rutWater
    if state ~= nil and self.clearRutWater ~= nil and (state.brushEnabled ~= self.rutWaterEnabled
        or state.fieldEnabled ~= self.fieldRutWaterEnabled or state.fieldMode ~= self.fieldRutMode
        or state.fieldRadius ~= self.fieldRutRadius) then self:clearRutWater() end
end

function LocalPuddleSystem:resetThermalHistory()
    self.pendingCold, self.pendingWarm, self.thermalTime, self.thermalTemperature = 0, 0, nil, nil
    self.thermalRegime, self.thermalHoldHours, self.thermalApplyAt = 0, 0, 0
end

local function thawBasins(basins)
    for _, basin in pairs(basins or {}) do
        basin.ice, basin.cooling = 0, 0
        if basin.previewFrozen ~= nil then basin.previewFrozen = false end
    end
end

function LocalPuddleSystem:onWaterFreezingChanged()
    if self.waterFreezingEnabled == self.settingsWaterFreezingEnabled then return end
    self.settingsWaterFreezingEnabled = self.waterFreezingEnabled
    if self.rutWater ~= nil then self.rutWater.weatherAt = 0 end
    if self.waterFreezingEnabled then return end

    self:resetThermalHistory()
    self.pendingIce = {}
    thawBasins(self.basins)
    thawBasins(self.saved)
    if self.build ~= nil then
        thawBasins(self.build.transfers)
        if self.build.previous ~= nil then thawBasins(self.build.previous.basins) end
    end
    if self.drain ~= nil then thawBasins(self.drain.targets) end
    if self.drainSurface ~= nil then
        thawBasins(self.drainSurface.old.basins)
        self.drainSurface.samples = {}
    end
    if self.startupPreview ~= nil then thawBasins(self.startupPreview.basins) end
    if self.clearIceColliders ~= nil then self:clearIceColliders() end
    self.visualRefreshJob, self.visualQueue, self.visualSampling = nil, nil, nil
    if self.setVisualPhase ~= nil then
        for _, entry in pairs(self.visuals or {}) do self:setVisualPhase(entry, false) end
    end
    if g_server ~= nil and self.ready then self:publish(false) end
end

function LocalPuddleSystem:onSettingsChanged()
    self:onRutSettingsChanged()
    self:onWaterFreezingChanged()
    local active = self:isActive()
    local wasActive = self.settingsPuddlesActive
    self.settingsPuddlesActive = active
    -- Recompute from the last committed soil/reservoir state when a setting
    -- changes mid-pass; never publish half a water transfer.
    if FieldLocalWetnessLayer ~= nil then FieldLocalWetnessLayer:cancelSimulationJob(false) end
    if not active then
        self:advanceDrain(g_time or 0, true)
        self.drainSurface = nil
        self.thermalTime, self.thermalTemperature, self.lastSnowHeight = nil, nil, nil
        self:closeStartupPreview()
        self.previewAttempted = false
        self._visualLayer, self._visualBasins, self._visualBasinAt = nil, nil, nil
        self.netPending, self.netReset = {}, false
        self.snapshotReceived, self.snapshotInProgress, self.requestAt = false, false, 0
        self.requestTimes = nil
        if self.clearIceColliders ~= nil then self:clearIceColliders() end
        if self.clearVisuals ~= nil then self:clearVisuals() end
    elseif wasActive == false and self.ready and g_server ~= nil then
        self:publish(true)
    end
    self.visualRefreshAt = 0
end

function LocalPuddleSystem:receive(reset, complete, revision, entries)
    if not self:isActive() then return end
    if revision < (self.receivedRevision or 0) then return end
    self.visualReceivedVersion = (self.visualReceivedVersion or 0) + 1
    self.receivedRevision = revision
    self.pending = self.pending or {}
    self.pendingIce = self.pendingIce or {}
    if reset then
        self.snapshotInProgress = true
        self.pending, self.pendingIce = {}, {}
        for _, basin in pairs(self.basins or {}) do basin.volume, basin.level, basin.ice = 0, basin.floor, 0 end
    end
    for _, entry in ipairs(entries) do
        local id, volume, ice = entry[1], entry[2], entry[3] or 0
        if finite(volume) and volume >= 0 and finite(ice) and ice >= 0 and id >= 1 and id <= 65536 then
            if not self.waterFreezingEnabled then ice = 0 end
            self.pending[id], self.pendingIce[id] = volume, math.min(volume, ice)
            local basin = self.basins ~= nil and self.basins[id] or nil
            if self.ready and basin ~= nil then
                basin.volume = math.min(volume, basin.capacity)
                basin.ice = math.min(basin.volume, ice)
                basin.level = self:levelForVolume(basin, basin.volume)
            end
        end
    end
    if complete and self.snapshotInProgress then
        self.snapshotReceived, self.snapshotInProgress = true, false
    end
end

function LocalPuddleSystem:loadMap()
    self.serverRutProbe = nil
    if self.clearIceColliders ~= nil then self:clearIceColliders() end
    self:resetThermalHistory()
    self.settingsWaterFreezingEnabled = nil
    self.soilSurfaceLayers = nil
    self.wheelFoam = nil
    self.settingsPuddlesActive = nil
    self:closeStartupPreview()
    self.previewAttempted = false
    self.previewNearReady = false
    self.reportedFirstVisual = false
    self.visualDiagnosticAt, self.visualDiagnosticReported = nil, false
    self.visualEmptyCells, self.visualNativeSkipped, self.visualShapeFailures = 0, 0, 0
    self._visualLayer, self._visualBasins, self._visualBasinAt = nil, nil, nil
    self.visualFocusNode, self.visualFocusX, self.visualFocusZ = nil, nil, nil
    self.basins, self.basinAt, self.receiver, self.pending, self.basinList = {}, {}, {}, {}, {}
    self.ready, self.sourceCells, self.build, self.saved = false, nil, nil, nil
    self.revision, self.receivedRevision = 0, 0
    self.visualSelection, self.visualReceivedVersion = nil, nil
    self.snapshotReceived, self.snapshotInProgress, self.requestAt = false, false, 0
    self.requestTimes = nil
    self.restoreStats = nil
    self.drain, self.drainSurface = nil, nil
    self.pendingMelt, self.lastSnowHeight, self.pendingIce = 0, nil, {}
    self.netPending, self.netReset = {}, false
    self.waterMaterial, self.mirrorMaterial, self.materialRetryAt = nil, nil, nil
    self.visualRefreshAt = 0
end

function LocalPuddleSystem:update(dt)
    if not self:isActive() then
        if self:hasRutWaterEnabled() and self.updateIndependentRutVisuals ~= nil then self:updateIndependentRutVisuals() end
        return
    end
    self:observeTemperature()
    local now = g_time or 0
    self:advanceDrain(now)
    if self.drainSurface ~= nil and now - self.drainSurface.start >= self.DRAIN_DURATION_MS then
        self.drainSurface = nil
        self.visualRefreshAt = 0
    end
    if self.drain == nil then self:applyThermalPhase(false) end
    -- Initial observation must follow loadSaved, otherwise it can erase queued melt.
    if self.sourceCells ~= nil then self:observeSnow() end
    self:flushNetwork()
    local layer = FieldLocalWetnessLayer
    if layer == nil or not layer.ready then
        if self.ready and layer ~= nil and self.sourceCells ~= layer.cells then return end
        self:loadStartupPreview(layer)
        if self.updateVisuals ~= nil then self:updateVisuals(dt) end
        if self.updateIceColliders ~= nil then self:updateIceColliders(dt) end
        return
    end
    self:loadStartupPreview(layer)
    if self.sourceCells ~= layer.cells then
        local first = self.sourceCells == nil
        self:startTopology(layer)
        if first then self:loadSaved() end
    end
    if self.build ~= nil then
        self:stepTopology()
        if self.build ~= nil and self.build.previous ~= nil then return end
    end
    if self.ready and g_server == nil and not self.snapshotReceived and g_client ~= nil and (g_time or 0) >= self.requestAt then
        self.requestAt = (g_time or 0) + 5000
        local connection = g_client:getServerConnection()
        if connection ~= nil then connection:sendEvent(LocalPuddleStateEvent.new(true)) end
    end
    if self.updateVisuals ~= nil then self:updateVisuals(dt) end
    if self.updateIceColliders ~= nil then self:updateIceColliders(dt) end
    if self.ready and g_dedicatedServer ~= nil and self.startupPreview ~= nil then self:closeStartupPreview() end
end

function LocalPuddleSystem:deleteMap()
    if self.clearVisuals ~= nil then self:clearVisuals() end
    if self.iceHolder ~= nil then delete(self.iceHolder) end
    self.iceHolder, self.iceMaterial = nil, nil
    self:loadMap()
    self.layer = nil
end

addModEventListener(LocalPuddleSystem)
