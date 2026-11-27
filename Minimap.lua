local _, HB = ...
local S = HB.Safe
local M = {}
HB.Minimap = M
local DEFAULT_ANGLE, EDGE_OFFSET = 225, 10

local function method(object, name, ...)
    if not S.Public(object) or object == nil then return false end
    local ok, fn = pcall(function() return object[name] end)
    if not ok then return false end
    return S.Call(fn, object, ...)
end
local function shiftDown()
    local ok, value = S.Call(IsShiftKeyDown)
    return ok and S.Public(value) and value == true
end
local function angle()
    local settings = HB.charSettings
    if not S.Public(settings) or type(settings) ~= "table" then return nil end
    local value = settings.minimapAngle
    if not S.Number(value) then value = DEFAULT_ANGLE end
    value = value % 360
    settings.minimapAngle = value
    return value
end
local function hideTooltip()
    method(GameTooltip, "Hide")
end

-- Which quadrants are rounded for each minimap shape (same convention as LibDBIcon).
local SHAPES = {
    ["ROUND"] = {true, true, true, true},
    ["SQUARE"] = {false, false, false, false},
    ["CORNER-TOPLEFT"] = {false, false, false, true},
    ["CORNER-TOPRIGHT"] = {false, false, true, false},
    ["CORNER-BOTTOMLEFT"] = {false, true, false, false},
    ["CORNER-BOTTOMRIGHT"] = {true, false, false, false},
    ["SIDE-LEFT"] = {false, true, false, true},
    ["SIDE-RIGHT"] = {true, false, true, false},
    ["SIDE-TOP"] = {false, false, true, true},
    ["SIDE-BOTTOM"] = {true, true, false, false},
    ["TRICORNER-TOPLEFT"] = {false, true, true, true},
    ["TRICORNER-TOPRIGHT"] = {true, false, true, true},
    ["TRICORNER-BOTTOMLEFT"] = {true, true, false, true},
    ["TRICORNER-BOTTOMRIGHT"] = {true, true, true, false},
}
local function minimapShape()
    if type(GetMinimapShape) ~= "function" then return SHAPES.ROUND end
    local ok, shape = S.Call(GetMinimapShape)
    if ok and S.Public(shape) and type(shape) == "string" and SHAPES[shape] then return SHAPES[shape] end
    return SHAPES.ROUND
end

function M:UpdatePosition()
    if not self.button then return false end
    local degrees = angle()
    if degrees == nil then return false end
    local parent = self.parent
    local widthOK, width = method(parent, "GetWidth")
    local heightOK, height = method(parent, "GetHeight")
    if not widthOK or not S.Number(width) or width <= 0 then width = 140 end
    if not heightOK or not S.Number(height) or height <= 0 then height = 140 end
    local radians = math.rad(degrees)
    local x, y = math.cos(radians), math.sin(radians)
    local halfWidth, halfHeight = width / 2 + EDGE_OFFSET, height / 2 + EDGE_OFFSET
    local quadrant = 1
    if x < 0 then quadrant = quadrant + 1 end
    if y > 0 then quadrant = quadrant + 2 end
    if minimapShape()[quadrant] then
        x, y = x * halfWidth, y * halfHeight
    else
        -- Square corners: slide along the edge instead of following a circle.
        local diagonalWidth = math.sqrt(2 * halfWidth * halfWidth) - 10
        local diagonalHeight = math.sqrt(2 * halfHeight * halfHeight) - 10
        x = math.max(-halfWidth, math.min(x * diagonalWidth, halfWidth))
        y = math.max(-halfHeight, math.min(y * diagonalHeight, halfHeight))
    end
    self.button:ClearAllPoints()
    self.button:SetPoint("CENTER", parent, "CENTER", x, y)
    return true
end

function M:MoveToCursor()
    if not self.button or not self.button.dragging or not shiftDown() then return false end
    local centerOK, centerX, centerY = method(self.parent, "GetCenter")
    local scaleOK, scale = method(self.parent, "GetEffectiveScale")
    local cursorOK, cursorX, cursorY = S.Call(GetCursorPosition)
    if not centerOK or not scaleOK or not cursorOK or not S.Number(centerX) or not S.Number(centerY)
        or not S.Number(scale) or scale <= 0 or not S.Number(cursorX) or not S.Number(cursorY) then return false end
    local x, y = cursorX / scale - centerX, cursorY / scale - centerY
    if not S.Number(x) or not S.Number(y) or (x == 0 and y == 0) then return false end
    local radians
    if type(math.atan2) == "function" then radians = math.atan2(y, x)
    elseif x == 0 then radians = y > 0 and math.pi / 2 or -math.pi / 2
    else
        radians = math.atan(y / x)
        if x < 0 then radians = radians + math.pi end
    end
    if not S.Number(radians) then return false end
    HB.charSettings.minimapAngle = math.deg(radians) % 360
    return self:UpdatePosition()
end

function M:StopDrag(finish)
    local button = self.button
    if not button or not button.dragging then return end
    if finish then self:MoveToCursor() end
    button.dragging, button.suppressClick = false, true
    button:SetScript("OnUpdate", nil)
end

function M:Initialize()
    if angle() == nil then return false, "Settings are not ready." end
    if self.button then return self:UpdatePosition() end
    if not S.Public(Minimap) or Minimap == nil then return false, "Minimap is unavailable." end
    local ok, button = S.Call(CreateFrame, "Button", "HealerHelperMinimapButton", Minimap)
    if not ok or not S.Public(button) or button == nil then return false, "Minimap button could not be created." end
    self.button, self.parent = button, Minimap
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    local levelOK, level = method(Minimap, "GetFrameLevel")
    if levelOK and S.Integer(level, 0, 10000) then button:SetFrameLevel(level + 8) end
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    -- Match Stand and Hit's full badge silhouette; the artwork has its own rim.
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(button)
    icon:SetTexture("Interface\\AddOns\\HealerHelper\\Media\\MinimapIcon")
    button.Icon = icon

    button:SetScript("OnMouseDown", function(self, mouseButton)
        if S.Public(mouseButton) and mouseButton == "LeftButton" then self.suppressClick = shiftDown() end
    end)
    button:SetScript("OnDragStart", function(self, mouseButton)
        if not S.Public(mouseButton) or mouseButton ~= "LeftButton" or not shiftDown() then return end
        self.dragging, self.suppressClick = true, true
        hideTooltip()
        M:MoveToCursor()
        self:SetScript("OnUpdate", function()
            if not shiftDown() then M:StopDrag(false); return end
            if type(IsMouseButtonDown) == "function" then
                local downOK, down = S.Call(IsMouseButtonDown, "LeftButton")
                if not downOK or not S.Public(down) or down ~= true then M:StopDrag(false); return end
            end
            M:MoveToCursor()
        end)
    end)
    button:SetScript("OnDragStop", function() M:StopDrag(true) end)
    button:SetScript("OnMouseUp", function(_, mouseButton)
        if S.Public(mouseButton) and mouseButton == "LeftButton" then M:StopDrag(true) end
    end)
    button:SetScript("OnClick", function(self, mouseButton)
        if not S.Public(mouseButton) or mouseButton ~= "LeftButton" then return end
        if self.dragging or self.suppressClick or shiftDown() then self.suppressClick = false; return end
        S.Call(HB.ToggleUI, HB)
    end)
    button:SetScript("OnEnter", function(self)
        if self.dragging then return end
        method(GameTooltip, "SetOwner", self, "ANCHOR_LEFT")
        method(GameTooltip, "SetText", "HealerHelper")
        method(GameTooltip, "AddLine", "Click to open settings.", 0.85, 0.85, 0.85)
        method(GameTooltip, "AddLine", "Shift-drag to move.", 0.65, 0.85, 0.95)
        method(GameTooltip, "Show")
    end)
    button:SetScript("OnLeave", hideTooltip)
    button:SetScript("OnHide", function() M:StopDrag(false); hideTooltip() end)
    for _, event in ipairs({"UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "PLAYER_ENTERING_WORLD"}) do
        pcall(button.RegisterEvent, button, event)
    end
    button:SetScript("OnEvent", function() M:StopDrag(false); M:UpdatePosition() end)
    if type(Minimap.HookScript) == "function" then
        pcall(Minimap.HookScript, Minimap, "OnSizeChanged", function()
            if not button.dragging then M:UpdatePosition() end
        end)
    end
    self:UpdatePosition()
    button:Show()
    return true
end
