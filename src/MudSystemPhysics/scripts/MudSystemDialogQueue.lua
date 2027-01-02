-- Serializes startup dialogs so Mud System notices never overlap each other.

MudSystemDialogQueue = {}
MudSystemDialogQueue.initialDelayMs = 3000
MudSystemDialogQueue.retryDelayMs = 250
MudSystemDialogQueue._queue = {}
MudSystemDialogQueue._queuedIds = {}
MudSystemDialogQueue._active = false
MudSystemDialogQueue._sequence = 0

function MudSystemDialogQueue:loadMap()
    self._hidden = nil
    self._generation = (self._generation or 0) + 1
    self._queue = {}
    self._queuedIds = {}
    self._active = false
    self._sequence = 0
    self._delay = self.initialDelayMs or 3000
end

function MudSystemDialogQueue:deleteMap()
    self._generation = (self._generation or 0) + 1
    self._hidden = nil
    self._queue = {}
    self._queuedIds = {}
    self._active = false
end

-- A host owns the save directory. A joining client only writes to its own
-- profile, keyed by the server, map and save name received from the host.
local function preferenceLocation()
    local m = g_currentMission
    local info = m and m.missionInfo
    if not info then return nil end
    if m.getIsServer and not m:getIsServer() then
        local server = (m.missionDynamicInfo or {}).serverName
        if not server or not info.savegameName or not info.mapId then return nil end
        MudSystemSettings:ensureSettingsDirectory()
        return Utils.getFilename(MudSystemSettings.settingsDirectory .. "clientDialogs.xml", getUserProfileAppPath()),
            table.concat({server, info.mapId, info.savegameName}, "|")
    end
    local dir = info.savegameDirectory
    if dir and dir ~= "" then return dir .. "/mudSystemDialogs.xml", "local" end
end

local function readPreferences(path)
    local entries = {}
    if not fileExists(path) then return entries end
    local xml = loadXMLFile("mudDialogs", path)
    if not xml or xml == 0 then return nil end
    local index = 0
    while true do
        local key = "mudDialogs.hidden(" .. index .. ")"
        local id = getXMLString(xml, key .. "#id")
        if not id then break end
        local scope = getXMLString(xml, key .. "#scope")
        if scope then
            entries[scope] = entries[scope] or {}
            entries[scope][id] = true
        end
        index = index + 1
    end
    delete(xml)
    return entries
end

function MudSystemDialogQueue:isHidden(id)
    if not self._hidden then
        local path, scope = preferenceLocation()
        if not path then return false end
        local entries = readPreferences(path)
        self._hidden = entries and entries[scope] or {}
    end
    return self._hidden[id] == true
end

function MudSystemDialogQueue:saveHidden()
    if not self._hidden or not next(self._hidden) then return end
    local path, scope = preferenceLocation()
    if not path then return end
    local entries = scope == "local" and {} or readPreferences(path)
    if not entries then return end
    entries[scope] = self._hidden
    local xml = createXMLFile("mudDialogs", path, "mudDialogs")
    if not xml or xml == 0 then
        Logging.warning("[MudSystemPhysics] Cannot save dialog preferences to %s", path)
        return
    end
    local index = 0
    for name, ids in pairs(entries) do
        for id in pairs(ids) do
            local key = "mudDialogs.hidden(" .. index .. ")"
            setXMLString(xml, key .. "#scope", name)
            setXMLString(xml, key .. "#id", id)
            index = index + 1
        end
    end
    saveXMLFile(xml)
    delete(xml)
end

-- SavegameController assigns the staging directory immediately before this call.
if FSCareerMissionInfo and FSCareerMissionInfo.saveToXMLFile then
    FSCareerMissionInfo.saveToXMLFile = Utils.appendedFunction(FSCareerMissionInfo.saveToXMLFile, function(info)
        if g_currentMission and info == g_currentMission.missionInfo then MudSystemDialogQueue:saveHidden() end
    end)
end

function MudSystemDialogQueue:showNotice(id, message, done, informational)
    if self:isHidden(id) then done(true); return true end
    local generation = self._generation
    local closed = false
    local function answer(hide)
        if closed or generation ~= self._generation then return end
        closed = true
        if hide == true then
            self._hidden = self._hidden or {}
            self._hidden[id] = true
            self:saveHidden()
        end
        done(hide == true)
    end
    local kind = DialogElement and (informational and DialogElement.TYPE_INFO or DialogElement.TYPE_WARNING)
    local okKey = "mudsys_vmt_conflict_ok"
    local okText = g_i18n and g_i18n:hasText(okKey) and g_i18n:getText(okKey) or "OK"
    if YesNoDialog and YesNoDialog.INSTANCE and YesNoDialog.show then
        local key = "mudsys_dialog_hide"
        local label = g_i18n and g_i18n:hasText(key) and g_i18n:getText(key) or "Don't show again"
        -- GIANTS maps cancel/back to No. Only an explicit Yes opts out.
        YesNoDialog.show(answer, nil, message, "Mud System Physics", label, okText, kind)
        return true
    end
    if not YesNoDialog and InfoDialog and InfoDialog.INSTANCE and InfoDialog.show then
        InfoDialog.show(message, function() answer(false) end, nil, kind, okText)
        return true
    end
    return false
end

function MudSystemDialogQueue:isClient()
    if g_dedicatedServer ~= nil then return false end
    local mission = g_currentMission
    if mission ~= nil and mission.getIsClient ~= nil then
        return mission:getIsClient()
    end

    return g_gui ~= nil
end

function MudSystemDialogQueue:enqueue(id, priority, showFunction)
    if id == nil or type(showFunction) ~= "function" then
        return false
    end

    if self._queuedIds[id] == true then
        return false
    end

    self._sequence = (self._sequence or 0) + 1
    self._queuedIds[id] = true
    self._queue[#self._queue + 1] = {
        id = id,
        priority = tonumber(priority) or 0,
        sequence = self._sequence,
        showFunction = showFunction
    }

    table.sort(self._queue, function(a, b)
        if a.priority == b.priority then
            return a.sequence < b.sequence
        end
        return a.priority > b.priority
    end)

    return true
end

function MudSystemDialogQueue:complete(id)
    if id ~= nil then
        self._queuedIds[id] = nil
    end
    self._active = false
    self._delay = self.retryDelayMs or 250
end

function MudSystemDialogQueue:update(dt)
    if not self:isClient() or g_gui == nil or (g_currentMission and g_currentMission.isRunning == false) then
        return
    end

    self._delay = (self._delay or 0) - (dt or 0)
    if self._delay > 0 or self._active == true or #self._queue == 0 then
        return
    end

    if (g_gui.getIsMenuVisible and g_gui:getIsMenuVisible())
        or (g_gui.getIsDialogVisible ~= nil and g_gui:getIsDialogVisible())
        or (YesNoDialog ~= nil and not YesNoDialog.INSTANCE) then
        self._delay = self.retryDelayMs or 250
        return
    end

    local entry = table.remove(self._queue, 1)
    if entry == nil then
        return
    end

    self._active = true
    local generation = self._generation
    local completed = false
    local function onComplete()
        if completed or generation ~= self._generation then
            return
        end
        completed = true
        MudSystemDialogQueue:complete(entry.id)
    end

    local ok, shown = pcall(entry.showFunction, onComplete)
    if not ok then
        Logging.warning(
            "[MudSystemPhysics] Startup dialog '%s' failed: %s",
            tostring(entry.id),
            tostring(shown)
        )
        onComplete()
    elseif shown == false then
        onComplete()
    end
end

addModEventListener(MudSystemDialogQueue)
