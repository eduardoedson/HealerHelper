local _, HB = ...

-- These announcements use observed auras and player cast events. None sends
-- chat directly, changes targets, or treats a requested cast as a successful one.
local Signals = {}
HB.Signals = Signals
local drinkStatus, castStatus
local drinkEpisode, deathEpisode = false, false
local sentRez, activeRez
local queued = {}
local drinkIDs, drinkNames, resurrectionNames = {}, {}, {}
local DRINK_BASES = {430, 431, 432, 1133, 1135, 1137, 10250, 22734}
local REZ_BASES = {2006, 7328, 2008, 20484, 50769}
local REZ_NAMES = {"Resurrection", "Redemption", "Ancestral Spirit", "Rebirth", "Revive"}

local function public(value)
    if type(issecretvalue) == "function" then
        local ok, hidden = pcall(issecretvalue, value)
        if not ok or type(hidden) ~= "boolean" or hidden then return false end
    end
    if type(canaccessvalue) == "function" then
        local ok, accessible = pcall(canaccessvalue, value)
        if not ok or type(accessible) ~= "boolean" or not accessible then return false end
    end
    return true
end
local function number(value)
    return public(value) and type(value) == "number" and value == value and value > -math.huge and value < math.huge
end
local function integer(value, low, high)
    return number(value) and value >= low and value <= high and value % 1 == 0
end
local function text(value, maximum)
    if not public(value) or type(value) ~= "string" or #value == 0 or #value > (maximum or 200) then return nil end
    if value:find("[%c|]") or not value:find("%S") then return nil end
    return value
end
local function field(object, key)
    if not public(object) or type(object) ~= "table" then return nil, false end
    if type(canaccesstable) == "function" then
        local ok, allowed = pcall(canaccesstable, object)
        if not ok or not public(allowed) or allowed ~= true then return nil, false end
    end
    local ok, value = pcall(function() return object[key] end)
    if not ok or not public(value) then return nil, false end
    return value, true
end
local function api(object, key)
    local fn = field(object, key)
    if type(fn) == "function" then return fn end
end
local function call(fn, ...)
    if not public(fn) or type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end
local function boolean(fn, ...)
    local ok, value = call(fn, ...)
    if ok and public(value) and type(value) == "boolean" then return value end
end
local function clock()
    local ok, value = call(GetTime)
    if ok and number(value) then return value end
end
local function enabled(feature)
    return HB.settings and HB.settings.enabled == true and HB.settings[feature] == true
end
local function dead()
    -- Revalidate the native state, including when the death event was authoritative.
    return boolean(UnitIsDeadOrGhost, "player")
end
local function outside()
    return boolean(InCombatLockdown) == false and boolean(UnitAffectingCombat, "player") == false
end
local function message(key, values)
    if type(HB.Message) ~= "function" then return nil end
    local ok, body = pcall(HB.Message, HB, key, values)
    if ok and type(body) == "string" then return body end
end
local function cancel(key)
    queued[key] = nil
    if type(HB.CancelNotice) == "function" then HB:CancelNotice(key) end
end
local function queue(key, body, priority, ttl, valid)
    if type(HB.QueueNotice) ~= "function" or not body then return false end
    local accepted = HB:QueueNotice(key, body, priority, ttl, valid, function()
        queued[key] = nil
    end)
    if accepted == true then
        local now, count, oldestKey, oldestTime = clock(), 0
        for candidate, expires in pairs(queued) do
            count = count + 1
            if not oldestTime or expires < oldestTime then oldestKey, oldestTime = candidate, expires end
        end
        if count >= 128 and oldestKey then cancel(oldestKey) end
        queued[key] = (now or 0) + ttl
        return true
    end
    return false
end
local function spellName(id)
    if not integer(id, 1, 2147483647) then return nil end
    local ok, name = call(api(C_Spell, "GetSpellName"), id)
    if ok and text(name) then return name end
    local infoOK, info = call(api(C_Spell, "GetSpellInfo"), id)
    if infoOK then name = field(info, "name"); if text(name) then return name end end
    ok, name = call(GetSpellInfo, id)
    if ok then return text(name) end
end
local function bootstrapNames()
    drinkIDs, drinkNames, resurrectionNames = {}, {}, {}
    local drink = spellName(430)
    if drink then drinkNames[drink] = true end
    for _, id in ipairs(DRINK_BASES) do
        local name = spellName(id)
        -- The native name validates each bootstrap ID against the known Drink aura.
        if name and drink and name == drink then drinkIDs[id] = true end
    end
    for _, id in ipairs(REZ_BASES) do
        local name = spellName(id)
        if name then resurrectionNames[name] = true end
    end
    for _, name in ipairs(REZ_NAMES) do resurrectionNames[name] = true end
end

local function drinking()
    if not outside() or dead() ~= false then return nil end
    if not next(drinkIDs) then return nil end
    local direct = api(C_UnitAuras, "GetPlayerAuraBySpellID")
    local allDirect = direct ~= nil
    if direct then
        for id in pairs(drinkIDs) do
            local ok, aura = call(direct, id)
            if not ok or not public(aura) then allDirect = false
            elseif aura ~= nil then
                local auraID, name = field(aura, "spellId"), field(aura, "name")
                if integer(auraID, 1, 2147483647) and auraID == id and text(name) and drinkNames[name] then return true end
                allDirect = false
            end
        end
    end
    local indexAPI = api(C_UnitAuras, "GetAuraDataByIndex")
    if indexAPI then
        -- The name catches a native Drink rank not in the conservative bootstrap list.
        for index = 1, 80 do
            local ok, aura = call(indexAPI, "player", index, "HELPFUL")
            if not ok or not public(aura) then return nil end
            if aura == nil then return false end
            local id, idOK = field(aura, "spellId")
            local name, nameOK = field(aura, "name")
            if not idOK or not nameOK then return nil end
            if integer(id, 1, 2147483647) and text(name) and drinkNames[name] then return true end
        end
        return nil -- A bounded scan that never reaches the end cannot prove absence.
    end
    if allDirect then return false end
end
local function stopRez()
    if activeRez then cancel(activeRez.key) end
    activeRez = nil
end
local function castingMatches(record)
    if not enabled("resurrection") or dead() ~= false then return false end
    local ok, _, _, _, _, _, _, castID, _, id, barID = call(UnitCastingInfo, "player")
    if not ok then return false end
    local sameGUID = text(castID, 256) and castID == record.guid
    local sameBar = record.barID ~= nil and public(barID) and barID == record.barID
    if not sameGUID and not sameBar then return false end
    if public(id) and id ~= nil and (not integer(id, 1, 2147483647) or id ~= record.spellID) then return false end
    return activeRez == record
end
local function playerUnit(unit)
    return public(unit) and type(unit) == "string" and unit == "player"
end
local function recognizedRez(id)
    local name = spellName(id)
    return name and resurrectionNames[name] == true
end

function Signals:Configure()
    bootstrapNames()
    if not enabled("drinking") then cancel("drinking") end
    if not enabled("dead") then cancel("dead") end
    if not enabled("resurrection") then sentRez = nil; stopRez() end
end
function Signals:DiscardPending()
    for key in pairs(queued) do cancel(key) end
    sentRez = nil
    stopRez()
    -- Keep edge state: changing options/channel must not replay the same episode.
end
function Signals:Poll(now)
    if not number(now) then return end
    for key, expires in pairs(queued) do if now >= expires then cancel(key) end end
    if dead() == false then deathEpisode = false; cancel("dead") end
    if sentRez and now - sentRez.at > 10 then sentRez = nil end
    if activeRez and not castingMatches(activeRez) then stopRez() end
    if not enabled("drinking") then return end
    if not outside() or dead() ~= false then cancel("drinking"); return end
    local active = drinking()
    if active == nil then drinkStatus = "Drinking aura is unavailable; waiting for a readable observation."; cancel("drinking"); return end
    drinkStatus = nil
    if active == false then drinkEpisode = false; cancel("drinking")
    elseif not drinkEpisode then
        drinkEpisode = true
        queue("drinking", message("drinking"), 30, 8, function()
            return enabled("drinking") and drinking() == true
        end)
    end
end
function Signals:OnEvent(event, ...)
    if not public(event) or type(event) ~= "string" then return end
    if event == "SPELLS_CHANGED" then bootstrapNames(); return end
    if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_ENTERING_WORLD" then
        self:Configure()
        return
    end
    if event == "PLAYER_DEAD" then
        sentRez = nil; stopRez(); cancel("drinking")
        if not deathEpisode then
            deathEpisode = true
            if enabled("dead") then
                queue("dead", message("dead"), 100, 12, function() return enabled("dead") and dead() == true end)
            end
        end
        return
    end
    if event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        if dead() == false then deathEpisode = false; cancel("dead") end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then cancel("drinking"); return end
    if event == "UNIT_SPELLCAST_SENT" then
        local unit, recipient, guid, id = ...
        if not playerUnit(unit) then return end
        sentRez = nil
        if not enabled("resurrection") or dead() ~= false then return end
        if not text(recipient, 100) or not text(guid, 256) or not integer(id, 1, 2147483647) then
            castStatus = "A cast recipient or identifier is restricted; resurrection notices need a verified recipient."
            return
        end
        local now = clock()
        if now and recognizedRez(id) then sentRez = {recipient = recipient, guid = guid, spellID = id, at = now} end
        return
    end
    local unit, guid, id, barID, interruptedBarID = ...
    if event == "UNIT_SPELLCAST_INTERRUPTED" then barID = interruptedBarID end
    if not playerUnit(unit) then return end
    if event == "UNIT_SPELLCAST_START" then
        stopRez()
        if not enabled("resurrection") or not sentRez then return end
        local pending, now = sentRez, clock()
        sentRez = nil
        if not now or now - pending.at > 10 or not text(guid, 256) or guid ~= pending.guid
            or not integer(id, 1, 2147483647) or id ~= pending.spellID then return end
        local record = {recipient = pending.recipient, guid = guid, spellID = id, key = "resurrection:" .. guid}
        if integer(barID, 0, 2147483647) or text(barID, 256) then record.barID = barID end
        activeRez = record
        if not castingMatches(record) then castStatus = "Resurrection cast identity is unavailable."; stopRez(); return end
        castStatus = nil
        queue(record.key, message("resurrection", {name = record.recipient}), 80, 8,
            function() return castingMatches(record) end)
    elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED"
        or event == "UNIT_SPELLCAST_FAILED_QUIET" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        -- Any uncertain interruption invalidates our pending recipient; never reuse it.
        sentRez = nil
        if activeRez then
            if not text(guid, 256) or guid == activeRez.guid or (public(barID) and activeRez.barID ~= nil and barID == activeRez.barID) then stopRez() end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if activeRez and (not text(guid, 256) or guid == activeRez.guid) then stopRez() end
    end
end
function Signals:GetStatus()
    if enabled("drinking") and drinkStatus then return drinkStatus end
    if enabled("resurrection") and castStatus then return castStatus end
end
