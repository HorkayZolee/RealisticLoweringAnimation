-- Identify loaded unsupported mods by runtime APIs, including renamed ZIPs.
-- Notices are client-local and repeat after acknowledgement; no mod is changed.
WaterModsConflictDialog = {
    repeatMs = 240000,
    initialDelayMs = 3000,
    targets = {"MapFlood", "RutFlow", "RealTireWear"}
}

local function engineGlobals()
    local meta=getmetatable(_G)
    return type(meta)=="table" and type(meta.__index)=="table" and meta.__index or _G
end

local function hasFunction(value,key)
    return type(rawget(value,key))=="function"
end

local function identify(value)
    if type(value)~="table" then return nil end
    -- RealTireWear's positive marker plus specific core methods separates it
    -- from Reifenverschleiss and from generic tire-wear compatibility code.
    if rawget(value,"__realTireWearCoreLoaded")==true
        and hasFunction(value,"getOriginalPhysicsRadius") and hasFunction(value,"applyNetworkAirState")
        and hasFunction(value,"syncTireWearState") then return "RealTireWear" end
    if hasFunction(value,"getWearAppliedTarget") and hasFunction(value,"getWheelWearValue")
        and hasFunction(value,"getCompatibilityApiVersion") then return "Reifenverschleiss" end
    if hasFunction(value,"startFieldSetup") and hasFunction(value,"createPlaneSet")
        and hasFunction(value,"updateFieldCapacity") and hasFunction(value,"getFloodStartSaturation") then
        return "MapFlood"
    end
    if hasFunction(value,"buildTile") and hasFunction(value,"updateTiles")
        and hasFunction(value,"getWaterLevelAtWorldPos") and hasFunction(value,"readMoistureAt")
        and type(rawget(value,"CONFIG"))=="table" then return "RutFlow" end
    return nil
end

function WaterModsConflictDialog:detect()
    local root=engineGlobals()
    local loaded=root.g_modIsLoaded or g_modIsLoaded or {}
    local manager=root.g_modManager or g_modManager
    local found={MapFlood={},RutFlow={},RealTireWear={},Reifenverschleiss={}}
    local seen={MapFlood={},RutFlow={},RealTireWear={},Reifenverschleiss={}}
    local function accept(value,name)
        local kind=identify(value)
        local owner=kind~=nil and rawget(value,"MOD_NAME") or nil
        -- A compatibility bridge may keep a reference to another mod's API.
        -- Attribute the conflict to the owning loaded mod, not the bridge.
        if type(owner)=="string" and owner~=name then return end
        if kind~=nil and not seen[kind][name] then
            seen[kind][name]=true;found[kind][#found[kind]+1]=name
        end
    end
    for name,active in pairs(loaded) do
        if active and type(name)=="string" then
            local env=rawget(root,name)
            if type(env)~="table" and type(manager)=="table" and type(manager.getModByName)=="function" then
                local mod=manager:getModByName(name)
                env=type(mod)=="table" and (mod.env or mod.environment) or nil
            end
            if type(env)=="table" then
                -- Only own entries: inherited engine globals are not another
                -- mod's exports and must not identify every active mod alike.
                accept(env,name)
                for _,value in pairs(env) do accept(value,name) end
            end
        end
    end
    -- Some loaders export the class directly into the engine registry.
    for _,symbol in ipairs({"MapFlood","RutFlow","WaterInDeepTireTracks","TireWear","ReifenVerschleissCore"}) do
        local value=rawget(root,symbol)
        local name=type(value)=="table" and rawget(value,"MOD_NAME") or nil
        if type(name)=="string" and loaded[name] then accept(value,name) end
    end
    for _,names in pairs(found) do table.sort(names) end
    return found
end

local function text(key,fallback)
    if g_i18n~=nil and g_i18n.hasText~=nil and g_i18n:hasText(key) then return g_i18n:getText(key) end
    return fallback
end

function WaterModsConflictDialog:isClient()
    if g_dedicatedServer~=nil then return false end
    local mission=g_currentMission
    return mission~=nil and mission.getIsClient~=nil and mission:getIsClient() and g_gui~=nil
end

function WaterModsConflictDialog:loadMap()
    self.generation=(self.generation or 0)+1
    self.clock=0;self.states={}
    for _,kind in ipairs(self.targets) do
        self.states[kind]={nextAt=self.initialDelayMs,queued=false,shown=0}
    end
end

function WaterModsConflictDialog:deleteMap()
    self.generation=(self.generation or 0)+1
    self.states=nil;self.clock=0
end

function WaterModsConflictDialog:queueNotice(kind)
    local state=self.states[kind]
    local generation=self.generation
    local id="mudSystemWaterConflict_"..kind
    local accepted=MudSystemDialogQueue:enqueue(id,94,function(onComplete)
        if generation~=self.generation or self.states==nil then return false end
        local names=self:detect()[kind]
        state.queued=false
        if #names==0 then state.nextAt=self.clock+60000;return false end
        state.queued=true
        local template
        if kind=="RealTireWear" then
            template=text("mudsys_rtw_conflict_text",
                "%s detected (loaded as: %s). Use with Mud System Physics is unsupported and not recommended. We recommend disabling and removing RealTireWear and using Reifenverschleiss (Real Physics - Tire Wear) by duestereLegende instead. Reload the savegame after changing the mod list. Select OK to see this warning again in 4 minutes.")
        else
            template=text("mudsys_water_conflict_text",
                "%s detected (loaded as: %s). This mod is incompatible with Mud System Physics; using them together is not recommended. Disable the detected mod in this savegame's mod list and reload the savegame to avoid water, moisture and vehicle behavior conflicts. Select OK to see this warning again in 4 minutes.")
        end
        local message=string.format(template,kind,table.concat(names,", "))
        if state.shown>0 then
            message=text("mudsys_water_conflict_reminder","Reminder: the detected mod is still active.").."\n\n"..message
        end
        local completed=false
        local shown = MudSystemDialogQueue:showNotice(id, message, function(hidden)
            if completed or generation~=self.generation then return end
            completed=true
            state.shown=state.shown+1;state.queued=false
            state.nextAt=hidden and math.huge or self.clock+self.repeatMs
            onComplete()
        end)
        if not shown then state.queued=false;state.nextAt=self.clock+1000 end
        return shown
    end)
    if accepted then state.queued=true;state.nextAt=math.huge
    else state.nextAt=self.clock+1000 end
end

function WaterModsConflictDialog:update(dt)
    if self.states==nil or not self:isClient() or g_currentMission.isRunning~=true
        or MudSystemDialogQueue==nil then return end
    -- dt is engine elapsed time, never multiplied by the game time scale.
    self.clock=self.clock+math.max(0,dt or 0)
    local due=false
    for _,kind in ipairs(self.targets) do
        local state=self.states[kind]
        if not state.queued and self.clock>=state.nextAt then due=true;break end
    end
    if not due then return end
    local found=self:detect()
    for _,kind in ipairs(self.targets) do
        local state=self.states[kind]
        if not state.queued and self.clock>=state.nextAt then
            if #found[kind]>0 then self:queueNotice(kind)
            else state.nextAt=self.clock+60000 end
        end
    end
end

addModEventListener(WaterModsConflictDialog)
