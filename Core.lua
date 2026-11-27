local _, HB = ...
local S = HB.Safe
local public, number, integer = S.Public, S.Number, S.Integer
local POLL, GLOBAL_INTERVAL, LOW_INTERVAL, QUEUE_LIMIT = 0.5, 3, 30, 16
local RETRY_SECONDS = 60
local HOME_GROUP = 1
local DEFAULT_PREFIX = "Healer Helper:"
local DEFAULT_PROFILE = "Default"
local MESSAGE_LIMIT, PREFIX_LIMIT, PROFILE_NAME_LIMIT = 200, 24, 32
local SETTINGS_VERSION = 3
local OPTIONS = {lowMana = true, lowMana2 = true, lowMana3 = true, drinking = true,
    lowHealth = true, dead = true, resurrection = true, enemyTargeting = true}
local DEFAULT_MESSAGES = {
    enemyTargeting = "I have aggro!",
    lowMana = "Mana at {pct}%.",
    lowMana2 = "Mana at {pct}%.",
    lowMana3 = "Mana at {pct}%.",
    drinking = "Drinking, please wait.",
    lowHealth = "Health at {pct}%!",
    dead = "I am dead.",
    resurrection = "Resurrecting {name}.",
}
-- Chat channel used in each situation. The first entry is the default.
local CHANNEL_CHOICES = {
    party = {{value = "PARTY", label = "Party  /p"}, {value = "SAY", label = "Say  /s"},
        {value = "YELL", label = "Yell  /y"}},
    raid = {{value = "RAID", label = "Raid  /ra"}, {value = "PARTY", label = "Party  /p"},
        {value = "SAY", label = "Say  /s"}, {value = "YELL", label = "Yell  /y"}},
    solo = {{value = "OFF", label = "Off"}, {value = "SAY", label = "Say  /s"},
        {value = "YELL", label = "Yell  /y"}},
}
local CHANNEL_FIELDS = {party = "partyChannel", raid = "raidChannel", solo = "soloChannel"}
local PREVIEW_VALUES = {pct = 25, name = "Thrall"}
local LEGACY_KEYS = {"manaRecovered", "recoveryThreshold", "cooldownUsed", "cooldownReady",
    "lossOfControl", "cooldownSpellEnabled", "manaThresholdsVersion"}
local CHARACTER_KEYS = {profile = true, minimapAngle = true}
local SIGNAL_MODULES = {"Signals", "Targeting"}

HB.DEFAULT_MESSAGES = DEFAULT_MESSAGES
HB.DEFAULT_PREFIX = DEFAULT_PREFIX
HB.DEFAULT_PROFILE = DEFAULT_PROFILE
HB.CHANNEL_CHOICES = CHANNEL_CHOICES

local initialized, elapsed, serial = false, 0, 0
local queue, uncertain = {}, {}
local lastAttemptAt, sampleTime, dispatchTime, eventDead = nil, nil, nil, false
local blockedReason, blockedAt, status = nil, nil, "Waiting for login."
local MANA = {
    {key = "lowMana", field = "threshold", default = 50, active = false, used = false},
    {key = "lowMana2", field = "threshold2", default = 25, active = false, used = false},
    {key = "lowMana3", field = "threshold3", default = 5, active = false, used = false},
}
local manaByKey = {}
for _, episode in ipairs(MANA) do manaByKey[episode.key] = episode end
local health = {active = false, used = false}

local function needsMana()
    return HB.settings.lowMana or HB.settings.lowMana2 or HB.settings.lowMana3
end
local function text(value, fallback) return S.Text(value, 180) or fallback end
local function refresh()
    if public(HB.RefreshUI) and type(HB.RefreshUI) == "function" then pcall(HB.RefreshUI, HB) end
end
local function setStatus(value) status = value end
local function now()
    local ok, value = S.Call(GetTime)
    if ok and number(value) and value >= 0 then return value end
end
local function booleanCall(fn, ...)
    local ok, value = S.Call(fn, ...)
    if ok and public(value) and type(value) == "boolean" then return value end
end
local function signals(method, ...)
    for _, name in ipairs(SIGNAL_MODULES) do
        local module = HB[name]
        if public(module) and type(module) == "table" and public(module[method])
            and type(module[method]) == "function" then
            local ok, reason = pcall(module[method], module, ...)
            if not ok then HB.signalReason = text(reason, "Announcement signal is unavailable.") end
        end
    end
end
local function optionFor(key)
    if not public(key) or type(key) ~= "string" or #key > 300
        or not key:match("^[%w_:%-]+$") then return nil end
    local option = key:match("^([^:]+)")
    if OPTIONS[option] ~= nil then return option end
end
local function removeOption(option)
    for key, notice in pairs(queue) do
        if notice.option == option then queue[key] = nil end
    end
end
local function clearQueue() queue = {} end
local function cancelNormal()
    for key, notice in pairs(queue) do
        if notice.option ~= "dead" then queue[key] = nil end
    end
end
local function deepCopy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, inner in pairs(value) do copy[key] = deepCopy(inner) end
    return copy
end
local function isChoice(context, value)
    for _, row in ipairs(CHANNEL_CHOICES[context]) do
        if row.value == value then return true end
    end
    return false
end

-- Removes characters that chat cannot send safely and trims the result.
local function cleanText(value, maximum)
    if not public(value) or type(value) ~= "string" then return nil end
    local cleaned = value:gsub("[%c|]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if #cleaned > maximum then cleaned = cleaned:sub(1, maximum):gsub("%s+$", "") end
    return cleaned
end

-- Fills missing values and upgrades settings saved by older versions.
local function normalize(settings)
    for _, key in ipairs(LEGACY_KEYS) do settings[key] = nil end
    local version = integer(settings.settingsVersion, 1, 1000) and settings.settingsVersion or 0
    if version < 2 then
        -- Version 2 turns everything on once.
        settings.enabled = true
        for option in pairs(OPTIONS) do settings[option] = true end
    end
    if version < 3 then
        -- Version 3 replaces the single channel with one channel per situation.
        local old = settings.channel
        if old == "SAY" or old == "YELL" then
            settings.partyChannel, settings.raidChannel, settings.soloChannel = old, old, old
        end
        settings.channel = nil
    end
    settings.settingsVersion = SETTINGS_VERSION
    if type(settings.enabled) ~= "boolean" then settings.enabled = true end
    if type(settings.instancesOnly) ~= "boolean" then settings.instancesOnly = false end
    for context, field in pairs(CHANNEL_FIELDS) do
        if not isChoice(context, settings[field]) then settings[field] = CHANNEL_CHOICES[context][1].value end
    end
    for _, episode in ipairs(MANA) do
        if not integer(settings[episode.field], 1, 99) then settings[episode.field] = episode.default end
    end
    for option, default in pairs(OPTIONS) do
        if type(settings[option]) ~= "boolean" then settings[option] = default end
    end
    if not integer(settings.healthThreshold, 1, 99) then settings.healthThreshold = 25 end
    if type(settings.messages) ~= "table" then settings.messages = {} end
    for key, value in pairs(settings.messages) do
        local cleaned = DEFAULT_MESSAGES[key] and cleanText(value, MESSAGE_LIMIT)
        settings.messages[key] = (cleaned and cleaned ~= "") and cleaned or nil
    end
    local prefix = cleanText(settings.prefix, PREFIX_LIMIT)
    -- Replace older default prefixes once; later choices, including those texts, are kept.
    if settings.prefixVersion ~= 3 then
        if prefix == nil or prefix == "HH:" or prefix == "HealerHelper:" or prefix == "Helper Healer:" then
            prefix = DEFAULT_PREFIX
        end
        settings.prefixVersion = 3
    end
    settings.prefix = prefix or DEFAULT_PREFIX
    return settings
end

function HB:GetMessageTemplate(key)
    local default = DEFAULT_MESSAGES[key]
    if not default then return nil end
    local messages = self.settings and self.settings.messages
    local custom = type(messages) == "table" and messages[key]
    if public(custom) and type(custom) == "string" and custom:match("%S") then return custom end
    return default
end
function HB:IsMessageCustom(key)
    local messages = self.settings and self.settings.messages
    return type(messages) == "table" and type(messages[key]) == "string"
end
function HB:Message(key, values)
    local template = self:GetMessageTemplate(key)
    if not template then return nil end
    local body = template:gsub("{(%a+)}", function(token)
        local value = type(values) == "table" and values[token]
        if value ~= nil and value ~= false then return tostring(value) end
    end)
    return body
end
function HB:SetMessage(key, value)
    if not DEFAULT_MESSAGES[key] then return false, "Unknown message." end
    if not initialized then self:Initialize() end
    local cleaned = cleanText(value, MESSAGE_LIMIT)
    if cleaned == nil then return false, "The message must be text." end
    if cleaned == "" or cleaned == DEFAULT_MESSAGES[key] then
        self.settings.messages[key] = nil
    else
        self.settings.messages[key] = cleaned
    end
    refresh()
    return true
end
function HB:ResetMessage(key)
    if not DEFAULT_MESSAGES[key] then return false, "Unknown message." end
    if not initialized then self:Initialize() end
    self.settings.messages[key] = nil
    refresh()
    return true
end
function HB:GetPrefix()
    local prefix = self.settings and self.settings.prefix
    if public(prefix) and type(prefix) == "string" then return prefix end
    return DEFAULT_PREFIX
end
function HB:SetPrefix(value)
    if not initialized then self:Initialize() end
    local cleaned = cleanText(value, PREFIX_LIMIT)
    if cleaned == nil then return false, "The prefix must be text." end
    self.settings.prefix = cleaned
    refresh()
    return true
end
function HB:WithPrefix(body)
    local prefix = self:GetPrefix()
    if prefix == "" then return body end
    return prefix .. " " .. body
end
function HB:PreviewMessage(key, template)
    local body
    if public(template) and type(template) == "string" and template:match("%S") then
        -- Preview unsaved text exactly as it would be sent.
        body = template:gsub("[%c|]", " "):gsub("{(%a+)}", function(token)
            local value = PREVIEW_VALUES[token]
            if value ~= nil then return tostring(value) end
        end)
    else
        body = self:Message(key, PREVIEW_VALUES)
    end
    if not body then return end
    local line = "|cff4fd1c5HealerHelper preview:|r " .. self:WithPrefix(body):gsub("|", "||")
    if DEFAULT_CHAT_FRAME and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
        pcall(DEFAULT_CHAT_FRAME.AddMessage, DEFAULT_CHAT_FRAME, line)
    end
end

function HB:IsPlayerDead()
    if eventDead then return true end
    return booleanCall(UnitIsDeadOrGhost, "player")
end
function HB:QueueNotice(key, body, priority, ttl, validFn, sentFn, uncertainFn)
    if not initialized or not self.settings.enabled or blockedReason then return false end
    local option = optionFor(key)
    if not option or not self.settings[option] or uncertain[key] then return false end
    local uncertainCount = 0
    for _ in pairs(uncertain) do uncertainCount = uncertainCount + 1 end
    if uncertainCount >= QUEUE_LIMIT then return false end
    if not public(body) or type(body) ~= "string" or #body > 230 or not body:match("%S")
        or not integer(priority, 0, 100) or not number(ttl) or ttl <= 0 or ttl > 600
        or not public(validFn) or type(validFn) ~= "function" then return false end
    if not public(sentFn) or (sentFn ~= nil and type(sentFn) ~= "function") then return false end
    if not public(uncertainFn) or (uncertainFn ~= nil and type(uncertainFn) ~= "function") then return false end
    local dead = self:IsPlayerDead()
    if (option == "dead" and dead ~= true) or (option ~= "dead" and dead ~= false) then return false end
    local timestamp = now()
    if not timestamp then return false end
    local previous = queue[key]
    if not previous then
        local count, victim = 0, nil
        for candidate, notice in pairs(queue) do
            count = count + 1
            if not victim or notice.priority < queue[victim].priority
                or (notice.priority == queue[victim].priority and notice.order < queue[victim].order) then victim = candidate end
        end
        if count >= QUEUE_LIMIT then
            if priority <= queue[victim].priority then return false end
            queue[victim] = nil
        end
        serial = serial + 1
    end
    queue[key] = {key = key, option = option, body = S.Text(body, 230), priority = priority,
        expires = timestamp + ttl, valid = validFn, sent = sentFn, uncertain = uncertainFn,
        order = previous and previous.order or serial}
    return true
end
function HB:CancelNotice(key)
    if public(key) and type(key) == "string" then queue[key] = nil end
end

local function prepareReader(reader, force)
    if not public(reader) or type(reader) ~= "table" then return false, "Reader is unavailable." end
    local ready = public(reader.ready) and reader.ready == true
    if ready and not force then return true end
    local combat = booleanCall(InCombatLockdown)
    if combat ~= false then
        if ready then return true end
        return false, "Setup will retry after combat."
    end
    local ok, result, reason = S.Call(reader.Prepare, reader)
    if not ok then reason = result end
    if not ok or not public(result) or result ~= true
        or not public(reader.ready) or reader.ready ~= true then return false, text(reason, "Reader setup failed.") end
    return true
end
local function prepareAll(force)
    if needsMana() then
        local ok, reason = prepareReader(HB.ManaReader, force)
        HB.manaReason = reason
        if not ok then HB.lastPercent = nil end
    end
    if HB.settings.lowHealth and not blockedReason then
        local ok, reason = prepareReader(HB.HealthReader, force)
        HB.healthReason = reason
        if not ok then HB.lastHealthPercent = nil end
    end
end
local function read(reader)
    if not public(reader) or type(reader) ~= "table"
        or not public(reader.ready) or reader.ready ~= true then return nil, "Setup is waiting for an out-of-combat retry." end
    local ok, percent, reason = S.Call(reader.ReadPercent, reader)
    if not ok then reason = percent end
    if not ok or not integer(percent, 0, 100) then return nil, text(reason, "No readable whole-percent signal.") end
    return percent
end
-- Pauses chat after WoW rejects a message; tick() retries after RETRY_SECONDS.
local function latch(reason)
    blockedReason, blockedAt = reason, now()
    setStatus(blockedReason)
end
local function inInstance()
    local ok, inside = S.Call(IsInInstance)
    if ok and public(inside) and type(inside) == "boolean" then return inside end
end
-- Picks the chat type for the current situation, or explains why nothing can be sent now.
local function resolveChannel(settings)
    local inside = inInstance()
    if settings.instancesOnly then
        if inside == nil then return nil, "Instance state is unavailable." end
        if not inside then return nil, "Waiting for a dungeon or raid; Only in dungeons and raids is on." end
    end
    local raid = booleanCall(IsInRaid, HOME_GROUP)
    if raid == nil then return nil, "Raid membership is unavailable." end
    local group = raid or booleanCall(IsInGroup, HOME_GROUP)
    if group == nil then return nil, "Party membership is unavailable." end
    local channel
    if raid then channel = settings.raidChannel
    elseif group then channel = settings.partyChannel
    else channel = settings.soloChannel end
    if channel == "OFF" then return nil, "You are not in a group; solo announcements are off." end
    if channel == "SAY" or channel == "YELL" then
        if inside == nil then return nil, "Instance state is unavailable." end
        if not inside then return nil, "Say and Yell only work from addons inside dungeons and raids." end
    end
    return channel
end

local function updateEpisode(episode, percent, threshold)
    if episode.active and percent >= episode.rearmAt then episode.active, episode.used = false, false end
    if percent <= threshold and not episode.active then
        episode.active, episode.used = true, false
        episode.rearmAt = math.min(100, threshold + 5)
    end
end
local function lowestCrossed(percent)
    if not integer(percent, 0, 100) then return nil end
    local choice, limit
    for _, episode in ipairs(MANA) do
        local threshold = HB.settings[episode.field]
        if HB.settings[episode.key] and percent <= threshold and (not choice or threshold < limit) then
            choice, limit = episode, threshold
        end
    end
    return choice
end
local function consumeCrossed(percent, timestamp)
    if not integer(percent, 0, 100) then return end
    for _, episode in ipairs(MANA) do
        local threshold = HB.settings[episode.field]
        if HB.settings[episode.key] and percent <= threshold then
            updateEpisode(episode, percent, threshold)
            episode.used = true
            if timestamp then episode.lastAttempt = timestamp end
            HB:CancelNotice(episode.key)
        end
    end
end
local function manaNotices(timestamp)
    local percent = HB.lastPercent
    if not integer(percent, 0, 100) then return end -- Unknown never rearms.
    for _, episode in ipairs(MANA) do
        if HB.settings[episode.key] then updateEpisode(episode, percent, HB.settings[episode.field]) end
    end
    -- Select the lowest crossed threshold even if it is already consumed or
    -- waiting for its own timer. Never fall back to a less urgent warning.
    local choice = lowestCrossed(percent)
    for _, episode in ipairs(MANA) do
        if episode ~= choice then HB:CancelNotice(episode.key) end
    end
    if not choice then return end
    if choice.used or (choice.lastAttempt and timestamp - choice.lastAttempt < LOW_INTERVAL) then
        HB:CancelNotice(choice.key)
        return
    end
    HB:QueueNotice(choice.key, HB:Message(choice.key, {pct = percent}), 50, 1.5,
        function()
            return sampleTime == dispatchTime and lowestCrossed(HB.lastPercent) == choice
                and choice.active and not choice.used and HB:IsPlayerDead() == false
        end,
        function() consumeCrossed(percent, timestamp) end,
        function() consumeCrossed(percent, timestamp) end)
end
local function healthNotice(timestamp)
    local percent, threshold = HB.lastHealthPercent, HB.settings.healthThreshold
    if percent == nil then return end -- Unknown readings never end an episode.
    updateEpisode(health, percent, threshold)
    if percent > threshold then HB:CancelNotice("lowHealth"); return end
    if health.used then HB:CancelNotice("lowHealth"); return end
    if health.lastAttempt and timestamp - health.lastAttempt < LOW_INTERVAL then return end
    HB:QueueNotice("lowHealth", HB:Message("lowHealth", {pct = percent}), 90, 1.5,
        function()
            local value, limit = HB.lastHealthPercent, HB.settings.healthThreshold
            return sampleTime == dispatchTime and integer(value, 0, 100) and value <= limit
                and health.active and not health.used and HB:IsPlayerDead() == false
        end,
        function() health.used = true end)
end
local function resourceNotices(timestamp, dead)
    if dead ~= false then return end
    manaNotices(timestamp)
    if HB.settings.lowHealth then healthNotice(timestamp) end
end
local function isValid(fn)
    local ok, value = S.Call(fn)
    if ok and public(value) and type(value) == "boolean" then return value end
end
local function markAttempt(notice, timestamp)
    local episode = manaByKey[notice.key]
    if episode then episode.used, episode.lastAttempt = true, timestamp
    elseif notice.key == "lowHealth" then health.used, health.lastAttempt = true, timestamp end
end
local function failedAttempt(notice)
    local episode = manaByKey[notice.key]
    if episode then episode.used = false
    elseif notice.key == "lowHealth" then health.used = false end
end
local function dispatch(timestamp)
    dispatchTime = timestamp
    local choice
    for key, receipt in pairs(uncertain) do
        if isValid(receipt.valid) == false then uncertain[key] = nil end
    end
    for key, notice in pairs(queue) do
        if timestamp >= notice.expires or not HB.settings[notice.option] then queue[key] = nil
        else
            local valid = isValid(notice.valid)
            if valid == false then queue[key] = nil
            elseif valid == true and (not choice or notice.priority > choice.priority
                or (notice.priority == choice.priority and notice.order < choice.order)) then choice = notice end
        end
    end
    if blockedReason then return end
    if not choice then return end
    local dead = HB:IsPlayerDead()
    if (choice.option == "dead" and dead ~= true) or (choice.option ~= "dead" and dead ~= false) then return end
    if lastAttemptAt and timestamp - lastAttemptAt < GLOBAL_INTERVAL then
        setStatus("Announcement waiting for the 3-second chat interval."); return
    end
    local channel, reason = resolveChannel(HB.settings)
    if not channel then setStatus(reason); return end
    local chat = C_ChatInfo
    if not public(chat) or type(chat) ~= "table" then
        setStatus("Chat is unavailable: the messaging-lockdown check is missing."); return
    end
    local lockdown = booleanCall(chat.InChatMessagingLockdown)
    if lockdown ~= false then
        setStatus(lockdown == true and "Announcement waiting for chat messaging lockdown to end."
            or "Chat is unavailable: messaging lockdown must explicitly report false.")
        return
    end
    local send = chat.SendChatMessage
    if not public(send) or type(send) ~= "function" then send = SendChatMessage end
    if not public(send) or type(send) ~= "function" then setStatus("Chat is unavailable: SendChatMessage is missing."); return end
    if blockedReason then return end
    if isValid(choice.valid) ~= true or blockedReason then return end
    queue[choice.key], lastAttemptAt = nil, timestamp
    markAttempt(choice, timestamp)
    local ok, result = pcall(send, HB:WithPrefix(choice.body), channel)
    if blockedReason then failedAttempt(choice); return end
    if not ok or (public(result) and result == false) then
        failedAttempt(choice); latch("WoW blocked or rejected the chat request."); return
    end
    if not public(result) or (result ~= nil and result ~= true) then
        -- Unknown acceptance consumes the current episode; never guess delivery.
        if not manaByKey[choice.key] and choice.key ~= "lowHealth" then
            uncertain[choice.key] = {valid = choice.valid}
        end
        if choice.uncertain then pcall(choice.uncertain) end
        latch("Chat returned an unreadable request result."); return
    end
    HB.lastRequest = {key = choice.key, body = choice.body, channel = channel,
        time = timestamp, percent = HB.lastPercent, healthPercent = HB.lastHealthPercent}
    if choice.sent then
        local called = pcall(choice.sent)
        if not called then HB.signalReason = "The announcement confirmation callback failed." end
    end
    setStatus("Announcement sent to " .. channel:lower() .. ".")
end
local function tick()
    local timestamp = now()
    if blockedReason then
        if not timestamp or not blockedAt or timestamp - blockedAt < RETRY_SECONDS then refresh(); return end
        blockedReason, blockedAt = nil, nil
        prepareAll(true)
        signals("Configure")
    end
    if not timestamp then setStatus("Announcements are waiting for a readable request timer."); refresh(); return end
    local dead = HB:IsPlayerDead()
    if dead == true then cancelNormal() end
    HB.lastPercent, HB.lastHealthPercent = nil, nil
    if dead == false then
        if needsMana() then HB.lastPercent, HB.manaReason = read(HB.ManaReader) end
        if HB.settings.lowHealth and not blockedReason then HB.lastHealthPercent, HB.healthReason = read(HB.HealthReader) end
    end
    sampleTime = timestamp
    if blockedReason then refresh(); return end
    setStatus(dead == true and "Player is dead; other announcements are paused."
        or dead == nil and "Waiting for a readable player life state." or "Monitoring enabled announcements.")
    resourceNotices(timestamp, dead)
    signals("Poll", timestamp)
    if not blockedReason then dispatch(timestamp) end
    if not blockedReason and status == "Monitoring enabled announcements." then
        local _, channelReason = resolveChannel(HB.settings)
        if needsMana() and HB.lastPercent == nil then
            setStatus("Monitoring announcements. Mana unavailable: " .. text(HB.manaReason, "unknown signal."))
        elseif HB.settings.lowHealth and HB.lastHealthPercent == nil then
            setStatus("Monitoring announcements. Health unavailable: " .. text(HB.healthReason, "unknown signal."))
        elseif channelReason then
            setStatus("Monitoring announcements. " .. channelReason)
        end
    end
    refresh()
end
function HB:GetStatus()
    if not initialized then return "Waiting for login." end
    if not self.settings.enabled then return "Announcements are turned off." end
    if blockedReason then
        local timestamp = now()
        if timestamp and blockedAt then
            local remaining = math.max(1, math.ceil(RETRY_SECONDS - (timestamp - blockedAt)))
            return string.format("%s Retrying in %d seconds.", blockedReason, remaining)
        end
        return blockedReason .. " Turn announcements off and on to retry."
    end
    return status
end

-- Profiles are account-wide; each character remembers which one it uses.
local function characterName()
    local nameOK, name = S.Call(UnitName, "player")
    local realmOK, realm = S.Call(GetRealmName)
    name = nameOK and S.Text(name, 40) or "Character"
    realm = realmOK and S.Text(realm, 40)
    return realm and (name .. " - " .. realm) or name
end
local function uniqueProfileName(base)
    local profiles = HealerHelperProfiles.profiles
    if not profiles[base] then return base end
    local index = 2
    while profiles[base .. " " .. index] do index = index + 1 end
    return base .. " " .. index
end
local function activateProfile(name)
    local profiles = HealerHelperProfiles.profiles
    if type(profiles[name]) ~= "table" then name = DEFAULT_PROFILE end
    if type(profiles[name]) ~= "table" then profiles[name] = {} end
    HB.settings = normalize(profiles[name])
    HB.charSettings.profile = name
end
local function switchProfile(name)
    clearQueue()
    signals("DiscardPending")
    activateProfile(name)
    if HB.settings.enabled and not blockedReason then prepareAll(true) end
    signals("Configure")
    if type(HB.Minimap) == "table" and type(HB.Minimap.UpdatePosition) == "function" then
        pcall(HB.Minimap.UpdatePosition, HB.Minimap)
    end
    setStatus("Waiting for the next announcement check.")
    refresh()
end
function HB:GetProfile()
    return self.charSettings and self.charSettings.profile or DEFAULT_PROFILE
end
function HB:GetProfileNames()
    local names = {}
    if type(HealerHelperProfiles) == "table" and type(HealerHelperProfiles.profiles) == "table" then
        for name in pairs(HealerHelperProfiles.profiles) do names[#names + 1] = name end
    end
    table.sort(names, function(a, b)
        if a == DEFAULT_PROFILE then return b ~= DEFAULT_PROFILE end
        if b == DEFAULT_PROFILE then return false end
        return a:lower() < b:lower()
    end)
    return names
end
function HB:SetProfile(name)
    if not initialized then self:Initialize() end
    if type(name) ~= "string" or type(HealerHelperProfiles.profiles[name]) ~= "table" then
        return false, "That profile does not exist."
    end
    if name ~= self:GetProfile() then switchProfile(name) end
    return true
end
function HB:CreateProfile(name)
    if not initialized then self:Initialize() end
    local cleaned = cleanText(name, PROFILE_NAME_LIMIT)
    if not cleaned or cleaned == "" then return false, "Type a name for the new profile." end
    if HealerHelperProfiles.profiles[cleaned] then return false, "A profile with that name already exists." end
    -- The new profile starts as a copy of the current one.
    HealerHelperProfiles.profiles[cleaned] = deepCopy(self.settings)
    switchProfile(cleaned)
    return true
end
function HB:DeleteProfile(name)
    if not initialized then self:Initialize() end
    if name == DEFAULT_PROFILE then return false, "The Default profile cannot be deleted." end
    if type(name) ~= "string" or type(HealerHelperProfiles.profiles[name]) ~= "table" then
        return false, "That profile does not exist."
    end
    HealerHelperProfiles.profiles[name] = nil
    if self:GetProfile() == name then switchProfile(DEFAULT_PROFILE) else refresh() end
    return true
end

function HB:Initialize()
    if initialized then return end
    if type(HealerHelperProfiles) ~= "table" then HealerHelperProfiles = {} end
    if type(HealerHelperProfiles.profiles) ~= "table" then HealerHelperProfiles.profiles = {} end
    if type(HealerHelperDB) ~= "table" then HealerHelperDB = {} end
    local character, profiles = HealerHelperDB, HealerHelperProfiles.profiles
    self.charSettings = character
    if character.profile == nil then
        -- Older versions saved settings per character: move them into a profile.
        local old, found = {}, false
        for key, value in pairs(character) do
            if not CHARACTER_KEYS[key] then old[key], found = value, true end
        end
        if found then
            for key in pairs(old) do character[key] = nil end
            local name = profiles[DEFAULT_PROFILE] and uniqueProfileName(characterName()) or DEFAULT_PROFILE
            profiles[name] = old
            character.profile = name
        end
    end
    if type(profiles[DEFAULT_PROFILE]) ~= "table" then profiles[DEFAULT_PROFILE] = {} end
    activateProfile(character.profile or DEFAULT_PROFILE)
    initialized = true
    if type(self.Minimap) == "table" and type(self.Minimap.Initialize) == "function" then
        pcall(self.Minimap.Initialize, self.Minimap)
    end
    prepareAll(false)
    signals("Configure")
    setStatus("Waiting for the next announcement check.")
    refresh()
end
function HB:SetEnabled(value)
    if not public(value) or type(value) ~= "boolean" then return false, "Enabled must be true or false." end
    if not initialized then self:Initialize() end
    self.settings.enabled = value
    if value then
        blockedReason, blockedAt = nil, nil
        prepareAll(true)
        signals("Configure")
        setStatus("Waiting for the next announcement check.")
    else clearQueue(); signals("DiscardPending") end
    refresh()
    return true
end
function HB:SetOption(key, value)
    if not public(key) or type(key) ~= "string" or OPTIONS[key] == nil
        or not public(value) or type(value) ~= "boolean" then return false, "Choose an announcement and turn it on or off." end
    if not initialized then self:Initialize() end
    self.settings[key] = value
    if not value then removeOption(key) end
    if value and self.settings.enabled and not blockedReason
        and (manaByKey[key] or key == "lowHealth") then prepareAll(true) end
    signals("Configure")
    refresh()
    return true
end
function HB:SetInstancesOnly(value)
    if type(value) ~= "boolean" then return false, "Only in dungeons and raids must be on or off." end
    if not initialized then self:Initialize() end
    self.settings.instancesOnly = value
    refresh()
    return true
end
function HB:GetChannel(context)
    local field = CHANNEL_FIELDS[context]
    return field and self.settings and self.settings[field]
end
function HB:SetChannel(context, value)
    local field = CHANNEL_FIELDS[context]
    if not field or not isChoice(context, value) then return false, "Choose a valid chat channel." end
    if not initialized then self:Initialize() end
    if self.settings[field] ~= value then
        for _, episode in ipairs(MANA) do
            if queue[episode.key] then consumeCrossed(HB.lastPercent); break end
        end
        if queue.lowHealth then health.used = true end
        clearQueue()
        signals("DiscardPending")
        self.settings[field] = value
    end
    refresh()
    return true
end
local function setManaThreshold(self, key, value)
    if not integer(value, 1, 99) then return false, "Mana alerts must be a whole percentage from 1 to 99." end
    if not initialized then self:Initialize() end
    local episode = manaByKey[key]
    self.settings[episode.field] = value
    if episode.active then episode.rearmAt = math.max(episode.rearmAt, math.min(100, value + 5)) end
    refresh()
    return true
end
function HB:SetThreshold(value) return setManaThreshold(self, "lowMana", value) end
function HB:SetThreshold2(value) return setManaThreshold(self, "lowMana2", value) end
function HB:SetThreshold3(value) return setManaThreshold(self, "lowMana3", value) end
function HB:SetHealthThreshold(value)
    if not integer(value, 1, 99) then return false, "Low health must be a whole percentage from 1 to 99." end
    if not initialized then self:Initialize() end
    self.settings.healthThreshold = value
    if health.active then health.rearmAt = math.max(health.rearmAt, math.min(100, value + 5)) end
    refresh()
    return true
end

local frame = CreateFrame("Frame")
local events = {"PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "GROUP_ROSTER_UPDATE",
    "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
    "UNIT_AURA", "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP", "SPELLS_CHANGED", "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE"}
for _, event in ipairs(events) do pcall(frame.RegisterEvent, frame, event) end
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then HB:Initialize(); return end
    if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        local addon, blocked = ...
        if public(addon) and addon == "HealerHelper" then
            -- Report which protected function was blocked so it can be fixed.
            local name = public(blocked) and type(blocked) == "string" and blocked or "unknown"
            local combat = booleanCall(InCombatLockdown) == true and " (in combat)" or ""
            if DEFAULT_CHAT_FRAME and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
                pcall(DEFAULT_CHAT_FRAME.AddMessage, DEFAULT_CHAT_FRAME,
                    "|cff4fd1c5HealerHelper:|r WoW blocked " .. name:gsub("|", "||") .. combat .. ".")
            end
        end
        -- Only a blocked chat call pauses announcements; other blocked UI actions do not.
        local chatCall = not public(blocked) or type(blocked) ~= "string" or blocked:find("ChatMessage", 1, true) ~= nil
        if public(addon) and addon == "HealerHelper" and chatCall then latch("WoW blocked a HealerHelper chat message.") end
        return
    end
    if event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" or event == "PLAYER_ENTERING_WORLD" then eventDead = false end
    if not initialized then return end
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
        if not blockedReason then prepareAll(true) end
    end
    if event == "SPELLS_CHANGED" then signals("OnEvent", event, ...); refresh(); return end
    if not HB.settings.enabled or blockedReason then refresh(); return end
    if event == "PLAYER_DEAD" then eventDead = true; cancelNormal() end
    signals("OnEvent", event, ...)
    refresh()
end)
frame:SetScript("OnUpdate", function(_, seconds)
    if not initialized or not HB.settings.enabled or not number(seconds) or seconds < 0 then return end
    elapsed = elapsed + seconds
    if elapsed < POLL then return end
    elapsed = 0
    tick()
end)
if booleanCall(IsLoggedIn) == true then HB:Initialize() end
