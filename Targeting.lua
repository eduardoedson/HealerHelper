local _, HB = ...

-- Keep the module/setting names for saved-settings compatibility. This reads
-- player threat directly; it does not depend on enemy targets, names, or GUIDs.
local Targeting = {}
HB.Targeting = Targeting
local KEY, TTL, RETRY_SECONDS, REPEAT_SECONDS = "enemyTargeting:player", 5, 1, 30
local active, announced, generation = false, false, 0
local pending, lastQueueAt, lastSentAt, status

local function public(value)
    if type(issecretvalue) == "function" then
        local ok, hidden = pcall(issecretvalue, value)
        if not ok or type(hidden) ~= "boolean" or hidden then return false end
    end
    if type(canaccessvalue) == "function" then
        local ok, allowed = pcall(canaccessvalue, value)
        if not ok or type(allowed) ~= "boolean" or not allowed then return false end
    end
    return true
end
local function number(value)
    return public(value) and type(value) == "number" and value == value and value >= 0 and value < math.huge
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
local function enabled()
    return HB.settings and HB.settings.enabled == true and HB.settings.enemyTargeting == true
end
local function playerDead()
    if public(HB.IsPlayerDead) and type(HB.IsPlayerDead) == "function" then
        local value = boolean(HB.IsPlayerDead, HB)
        if value ~= false then return value end
    end
    return boolean(UnitIsDeadOrGhost, "player")
end
local function outsideCombat()
    return boolean(UnitAffectingCombat, "player") == false and boolean(InCombatLockdown) == false
end
local function readThreat()
    local ok, value = call(UnitThreatSituation, "player")
    local reason
    if not ok then reason = 'UnitThreatSituation("player") is unavailable or failed.'
    elseif not public(value) then reason = 'UnitThreatSituation("player") returned a restricted state.'
    elseif value == nil then reason = 'UnitThreatSituation("player") returned no state.'
    elseif not number(value) or value % 1 ~= 0 or value > 3 then
        reason = 'UnitThreatSituation("player") returned an invalid state.'
    else
        -- 0/1: not tanking. 2/3: tanking at least one enemy.
        return value >= 2, value >= 2 and "You have aggro." or "You do not have aggro."
    end
    -- Unknown is not false. Two independent public out-of-combat checks can
    -- nevertheless confirm the encounter ended.
    if outsideCombat() then return false, "You are out of combat; no aggro announcement is pending." end
    return nil, reason .. " Waiting for a readable threat state."
end
local function cancelPending()
    if type(HB.CancelNotice) == "function" then HB:CancelNotice(KEY) end
    pending = nil
end
local function endEpisode()
    cancelPending()
    if active then generation = generation + 1 end
    active, announced = false, false
end
local function valid(record)
    if not enabled() or playerDead() ~= false or pending ~= record
        or not active or announced or generation ~= record.generation then return false end
    local now = clock()
    if not now or now >= record.expires or (lastSentAt and now - lastSentAt < REPEAT_SECONDS) then
        record.invalid = true
        return false
    end
    local hasAggro = readThreat()
    if hasAggro ~= true then record.invalid = true; return false end
    return true
end
local function offer(now)
    if announced or (lastSentAt and now - lastSentAt < REPEAT_SECONDS) then return end
    if lastQueueAt and now - lastQueueAt < RETRY_SECONDS then return end
    if type(HB.QueueNotice) ~= "function" then return end
    lastQueueAt = now
    local record = {generation = generation, expires = now + TTL}
    pending = record
    local function finishAttempt()
        -- Core calls this after an accepted request OR an unreadable acceptance
        -- result. Either may have reached chat, so suppress another attempt in
        -- this episode without claiming that delivery was confirmed.
        lastSentAt = clock() or now
        if generation == record.generation and active then announced = true end
        if pending == record then pending = nil end
    end
    local accepted = HB:QueueNotice(KEY, HB:Message("enemyTargeting") or "I have aggro!", 85, TTL,
        function() return valid(record) end,
        finishAttempt, finishAttempt)
    -- Merely queueing, expiring, or rejecting the notice consumes nothing.
    if accepted ~= true and pending == record then pending = nil end
end

function Targeting:DiscardPending()
    cancelPending()
    -- Preserve the actual announced state and global spacing across settings.
end
function Targeting:Configure()
    if not enabled() then self:DiscardPending(); status = nil end
end
function Targeting:Poll(now)
    if not number(now) then return end
    if pending and (now >= pending.expires or pending.invalid) then cancelPending() end
    if not enabled() then self:DiscardPending(); status = nil; return end
    local dead = playerDead()
    if dead == true then
        endEpisode()
        status = "Aggro announcements are paused while you are dead."
        return
    elseif dead ~= false then
        cancelPending()
        status = "Aggro announcements are waiting for a readable player state."
        return
    end
    local hasAggro, reason = readThreat()
    status = reason
    if hasAggro == false then endEpisode(); return end
    if hasAggro == nil then cancelPending(); return end
    if not active then active, announced, generation = true, false, generation + 1 end
    offer(now)
end
function Targeting:OnEvent(event, ...)
    if not public(event) or type(event) ~= "string" then return end
    if event == "PLAYER_DEAD" then
        endEpisode()
        status = enabled() and "Aggro announcements are paused while you are dead." or nil
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        endEpisode() -- New context resets the episode, not the 30s spacing.
    elseif event == "UNIT_THREAT_SITUATION_UPDATE" or event == "UNIT_THREAT_LIST_UPDATE" then
        local unit = ...
        if not public(unit) or type(unit) ~= "string" or unit ~= "player" then return end
    elseif event ~= "PLAYER_ALIVE" and event ~= "PLAYER_UNGHOST"
        and event ~= "PLAYER_REGEN_ENABLED" and event ~= "PLAYER_REGEN_DISABLED" then return end
    local now = clock()
    if now then self:Poll(now) end
end
function Targeting:GetStatus()
    if enabled() then return status end
end
