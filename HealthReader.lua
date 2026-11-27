local _, HB = ...

-- The self-health reader used by Stand and Hit, scoped to this addon. Native
-- curves keep combat health opaque; calibrated tooltip widths carry predicates.
local R = {ready = false, reason = "Health has not been checked yet.",
    widths = {data = {}, commit = {}}, sentinelWidths = {}, curves = {}}
HB.HealthReader = R
local ENCODED, SENTINEL, TOLERANCE = {[0] = 1111, [1] = 111111}, 1111111, 0.5
local FORMAT = string.rep("0", 24) .. "%.0f"

local function secret(value)
    if type(issecretvalue) ~= "function" then return false end
    local ok, result = pcall(issecretvalue, value)
    return not ok or type(result) ~= "boolean" or result
end
local function number(value)
    return not secret(value) and type(value) == "number" and value == value
        and value > -math.huge and value < math.huge
end
local function integer(value, low, high)
    return number(value) and value >= low and value <= high and value % 1 == 0
end
local function message(value)
    if secret(value) or type(value) ~= "string" then return "Health signal is unavailable" end
    return value:gsub("[\r\n\t]", " "):sub(1, 300)
end
local function combat()
    if type(InCombatLockdown) ~= "function" then error("Combat state is unavailable", 0) end
    local value = InCombatLockdown()
    if secret(value) or type(value) ~= "boolean" then error("Combat state is unreadable", 0) end
    return value
end
local function outside()
    if combat() then error("Health setup will finish after combat", 0) end
end
local function nativeCall(name, fn, ...)
    if secret(fn) or type(fn) ~= "function" then error(name .. " is unavailable", 0) end
    return fn(...)
end
local function required(object, name, ...)
    if secret(object) or object == nil then error(name .. " is unavailable", 0) end
    local result = nativeCall("Frame:" .. name, object[name], object, ...)
    if secret(result) then error(name .. " returned an unreadable result", 0) end
    return result
end
local function near(a, b)
    return number(a) and number(b) and math.abs(a - b) <= TOLERANCE
end
local function readWidth(frame)
    if required(frame, "IsShown") ~= true then error("Health signal is hidden", 0) end
    local value = required(frame, "GetWidth")
    if not number(value) or value <= 0 then error("Health width is unreadable", 0) end
    return value
end
local function decode(value, widths)
    if not number(value) then return -1 end
    local result = -1
    for code = 0, 3 do
        if near(value, widths[code]) then
            if result ~= -1 then return -1 end
            result = code
        end
    end
    return result
end
local function setData(encoded, phase)
    -- encoded may be secret; only the native formatter consumes it.
    required(R.dataLeft, "SetFormattedText", FORMAT, encoded)
    required(R.dataFrame, "SetPadding", 16 + phase * 192, 0, 0, 0)
end
local function setCode(kind, code)
    if kind == "data" then setData(ENCODED[code % 2], math.floor(code / 2))
    else required(R.commitFrame, "SetPadding", 16 + code * 32, 0, 0, 0) end
end
local function restoreTooltip(frame)
    outside()
    -- Restore content as well as visibility after native tooltip cleanup.
    -- Calibration below still checks the saved signal widths.
    required(frame, "SetAlpha", 0)
    required(frame, "SetOwner", UIParent, "ANCHOR_NONE")
    -- Match SharedTooltip_OnHide's reset, which these bare frames lack.
    required(frame, "SetPadding", 0, 0, 0, 0)
    required(frame, "SetClampedToScreen", false)
    required(frame, "ClearAllPoints")
    required(frame, "SetPoint", "TOPRIGHT", UIParent, "BOTTOMLEFT", -256, -256)
    required(frame, "SetText", "0", 1, 1, 1, 0, false)
    required(frame, "Show")
    required(frame, "SetAlpha", 0)
end
local function createTooltip(kind)
    outside()
    local name = "HealerHelperHealth" .. (kind == "data" and "Data" or "Commit")
    local frame = nativeCall("CreateFrame", CreateFrame, "GameTooltip", name, UIParent, "SecureFrameTemplate")
    R[kind .. "Frame"], R[kind .. "Initialized"] = frame, false
    local left = required(frame, "CreateFontString", name .. "TextLeft1", "ARTWORK", "GameTooltipText")
    local right = required(frame, "CreateFontString", name .. "TextRight1", "ARTWORK", "GameTooltipText")
    required(left, "SetAlpha", 0)
    required(right, "SetAlpha", 0)
    R[kind .. "Left"] = left
    required(frame, "AddFontStrings", left, right)
    restoreTooltip(frame)
    if required(frame, "IsProtected") ~= true then error("Health signal is not protected", 0) end
    R[kind .. "Initialized"] = true
end
local function calibrate(kind)
    local frame, widths = R[kind .. "Frame"], R.widths[kind]
    for code = 0, 3 do
        outside()
        setCode(kind, code)
        local value = readWidth(frame)
        if R.calibrated then
            if not near(value, widths[code]) then
                error(string.format("Health layout changed (%s %d: expected %.2f, got %.2f). Reload before preparing again.",
                    kind, code, widths[code], value), 0)
            end
        else widths[code] = value end
        for earlier = 0, code - 1 do
            if math.abs(widths[earlier] - value) <= 2 * TOLERANCE then
                error("Health signal cannot distinguish the conditions", 0)
            end
        end
    end
    for code = 2, 0, -1 do
        outside()
        setCode(kind, code)
        if not near(readWidth(frame), widths[code]) then error("Health signal did not return to its earlier value", 0) end
    end
end
local function calibrateSentinels()
    for phase = 0, 1 do
        setData(SENTINEL, phase)
        local value = readWidth(R.dataFrame)
        if R.calibrated and not near(value, R.sentinelWidths[phase]) then
            error("Health reset layout changed. Reload before preparing again.", 0)
        end
        for code = 0, 3 do
            if math.abs(value - R.widths.data[code]) <= 2 * TOLERANCE then
                error("Health reset cannot be distinguished from a condition", 0)
            end
        end
        R.sentinelWidths[phase] = value
    end
    setCode("data", 0)
    if not near(readWidth(R.dataFrame), R.widths.data[0]) then error("Health reset did not return to its earlier value", 0) end
end
local function makeCurve(percent)
    outside()
    local key = percent
    if R.curves[key] then return R.curves[key] end
    if type(C_CurveUtil) ~= "table" or type(C_CurveUtil.CreateCurve) ~= "function" or
        type(Enum) ~= "table" or type(Enum.LuaCurveType) ~= "table" or not number(Enum.LuaCurveType.Step) then
        error("Native health percentage curves are unavailable", 0)
    end
    local curve = nativeCall("C_CurveUtil.CreateCurve", C_CurveUtil.CreateCurve)
    required(curve, "SetType", Enum.LuaCurveType.Step)
    local threshold = percent / 100
    local low = ENCODED[0]
    local high = ENCODED[1]
    required(curve, "AddPoint", -1, SENTINEL)
    required(curve, "AddPoint", 0, threshold == 0 and high or low)
    if threshold > 0 then required(curve, "AddPoint", threshold, high) end
    if threshold < 1 then required(curve, "AddPoint", 1, high) end
    required(curve, "AddPoint", 1.001, SENTINEL)
    -- Use the stored native coordinate for equality. A decimal Lua value can
    -- differ slightly from the curve's single-precision threshold coordinate.
    local point = required(curve, "GetPoint", threshold == 0 and 2 or 3)
    if secret(point) or not point then error("Native health threshold is unavailable", 0) end
    local coordinates = nativeCall("Curve:GetPointXY", function()
        local x, y = point:GetXY()
        return {x, y}
    end)
    if secret(coordinates) or type(coordinates) ~= "table" then error("Native health threshold is invalid", 0) end
    local nativeThreshold, nativeValue = coordinates[1], coordinates[2]
    if not number(nativeThreshold) or math.abs(nativeThreshold - threshold) > 0.000001 or
        not number(nativeValue) or nativeValue ~= high then error("Native health threshold is invalid", 0) end
    local checks = {{-1, SENTINEL}, {-0.01, SENTINEL}, {0, threshold == 0 and high or low},
        {nativeThreshold, high}, {1, high}, {1.01, SENTINEL}}
    if threshold > 0 then checks[#checks + 1] = {threshold - 0.0001, low} end
    if threshold < 1 then checks[#checks + 1] = {threshold + 0.0001, high} end
    for _, check in ipairs(checks) do
        local value = required(curve, "Evaluate", check[1])
        if not number(value) or value ~= check[2] then
            error("Native health curve did not match its percentage boundary", 0)
        end
    end
    -- One fixed curve per whole health percentage; nothing is allocated per sample.
    R.curves[key] = curve
    return curve
end

function R:Prepare()
    local ok, err = pcall(function()
        outside()
        self.ready = false
        if type(issecretvalue) ~= "function" or type(UnitExists) ~= "function" or type(UnitIsDeadOrGhost) ~= "function" or
            type(UnitHealthPercent) ~= "function" then
            error("This client does not expose the health reader HealerHelper needs", 0)
        end
        for percent = 0, 100 do makeCurve(percent) end
        for _, kind in ipairs({"data", "commit"}) do
            local frame = self[kind .. "Frame"]
            if frame and not self[kind .. "Initialized"] then
                error("Health setup was interrupted. Reload and try again", 0)
            end
            if not frame then createTooltip(kind)
            elseif required(frame, "IsShown") ~= true then restoreTooltip(frame)
            else required(frame, "SetAlpha", 0) end
            calibrate(kind)
        end
        calibrateSentinels()
        self.calibrated = true
    end)
    if not ok then self.reason = message(err); return false, self.reason end
    self.ready, self.reason = true, nil
    return true
end

function R:ReadAtLeast(percent)
    local ok, result = pcall(function()
        if not self.ready then error(self.reason or "Health is not ready", 0) end
        if not integer(percent, 0, 100) then error("Invalid health percentage", 0) end
        local exists = nativeCall("UnitExists", UnitExists, "player")
        local dead = nativeCall("UnitIsDeadOrGhost", UnitIsDeadOrGhost, "player")
        if secret(exists) or secret(dead) or exists ~= true or dead ~= false then
            error("Self health needs a living player", 0)
        end
        local oldCode = decode(readWidth(self.commitFrame), self.widths.commit)
        if oldCode < 0 then error("Health acknowledgment is unreadable", 0) end
        local phase = oldCode < 2 and 1 or 0
        local encoded = nativeCall("UnitHealthPercent", UnitHealthPercent, "player", false, self.curves[percent])
        if not secret(encoded) and encoded ~= ENCODED[0] and encoded ~= ENCODED[1] then
            error("Health check returned no valid percentage", 0)
        end
        local stillAlive = nativeCall("UnitIsDeadOrGhost", UnitIsDeadOrGhost, "player")
        if secret(stillAlive) or stillAlive ~= false then error("Self health needs a living player", 0) end
        setData(SENTINEL, phase)
        if not near(readWidth(self.dataFrame), self.sentinelWidths[phase]) then
            error("Health did not reset before its update", 0)
        end
        setData(encoded, phase)
        local code = decode(readWidth(self.dataFrame), self.widths.data)
        if code < 0 or math.floor(code / 2) ~= phase then
            error("Health reading was stale or unreadable", 0)
        end
        setCode("commit", code)
        local confirmed = decode(readWidth(self.commitFrame), self.widths.commit)
        local dataCode = decode(readWidth(self.dataFrame), self.widths.data)
        if confirmed ~= code or dataCode ~= code or confirmed == oldCode then
            error("Health acknowledgment did not match this reading", 0)
        end
        return code % 2 == 1
    end)
    if not ok then self.reason = message(result); return nil, self.reason end
    self.reason = nil
    return result
end

function R:ReadPercent()
    -- Each check is a fresh sample. Verify the final bounds so regeneration or
    -- damage during the search cannot produce a contradictory result.
    local low, high = 0, 100
    while low < high do
        local middle = math.floor((low + high + 1) / 2)
        local atLeast, reason = self:ReadAtLeast(middle)
        if atLeast == nil then return nil, reason end
        if atLeast then low = middle else high = middle - 1 end
    end
    local floorMatches, reason = self:ReadAtLeast(low)
    if floorMatches == nil then return nil, reason end
    if not floorMatches then return nil, "Health changed during the check; waiting for another reading" end
    if low < 100 then
        local nextMatches
        nextMatches, reason = self:ReadAtLeast(low + 1)
        if nextMatches == nil then return nil, reason end
        if nextMatches then return nil, "Health changed during the check; waiting for another reading" end
    end
    return low
end
