local _, HB = ...
local ICON = "Interface\\AddOns\\HealerHelper\\Media\\MinimapIcon"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ACCENT = {0.31, 0.82, 0.77}
local MUTED = {0.55, 0.6, 0.64}
local WINDOW_WIDTH, WINDOW_HEIGHT = 600, 740
local BAR_TOP, BAR_HEIGHT = -68, 136
local CARD_WIDTH, CARD_HEIGHT, CARD_GAP = 536, 104, 8
local window

local CARDS = {
    {key = "enemyTargeting", title = "Healer has aggro",
        description = "Posts when an enemy is attacking you. Your target and nameplates do not matter.",
        tokens = "No tokens for this message."},
    {key = "lowMana", title = "Mana alert 1",
        description = "Posts your mana once when it drops to this value.",
        threshold = {field = "threshold", setter = "SetThreshold"},
        tokens = "{pct} is replaced by your current mana percentage."},
    {key = "lowMana2", title = "Mana alert 2",
        description = "Posts your mana once when it drops to this value.",
        threshold = {field = "threshold2", setter = "SetThreshold2"},
        tokens = "{pct} is replaced by your current mana percentage."},
    {key = "lowMana3", title = "Mana alert 3",
        description = "Posts your mana once when it drops to this value.",
        threshold = {field = "threshold3", setter = "SetThreshold3"},
        tokens = "{pct} is replaced by your current mana percentage."},
    {key = "lowHealth", title = "Low health",
        description = "Posts your health once when it drops to this value.",
        threshold = {field = "healthThreshold", setter = "SetHealthThreshold"},
        tokens = "{pct} is replaced by your current health percentage."},
    {key = "drinking", title = "Drinking",
        description = "Posts when you start drinking out of combat.",
        tokens = "No tokens for this message."},
    {key = "dead", title = "Healer died",
        description = "Posts once when you die, until you are alive again.",
        tokens = "No tokens for this message."},
    {key = "resurrection", title = "Resurrecting",
        description = "Posts the name of the player you start resurrecting.",
        tokens = "{name} is replaced by the player you are resurrecting."},
}

-- Reads the version from HealerHelper.toc so it only lives in one place.
local function addonVersion()
    local getter = (type(C_AddOns) == "table" and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if type(getter) == "function" then
        local ok, value = pcall(getter, "HealerHelper", "Version")
        if ok and type(value) == "string" and value ~= "" then return value end
    end
end

local function label(parent, text, font, rgb)
    local value = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    value:SetJustifyH("LEFT")
    value:SetText(text or "")
    if rgb then value:SetTextColor(rgb[1], rgb[2], rgb[3]) end
    return value
end

local function flat(frame, background, border)
    frame:SetBackdrop({bgFile = WHITE, edgeFile = WHITE, edgeSize = 1,
        insets = {left = 1, right = 1, top = 1, bottom = 1}})
    frame:SetBackdropColor(background[1], background[2], background[3], background[4] or 1)
    frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end

local function gradient(texture, r1, g1, b1, a1, r2, g2, b2, a2)
    texture:SetTexture(WHITE)
    local ok = false
    if type(CreateColor) == "function" then
        ok = pcall(texture.SetGradient, texture, "HORIZONTAL", CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
    end
    if not ok and type(texture.SetGradientAlpha) == "function" then
        ok = pcall(texture.SetGradientAlpha, texture, "HORIZONTAL", r1, g1, b1, a1, r2, g2, b2, a2)
    end
    if not ok then texture:SetVertexColor(r1, g1, b1, a1) end
end

local function moduleText(module, method)
    if type(module) == "table" and type(module[method]) == "function" then
        local ok, text = pcall(module[method], module)
        if ok and type(text) == "string" and text ~= "" then return text end
    end
end

local function choiceLabel(context, value)
    for _, row in ipairs(HB.CHANNEL_CHOICES[context] or {}) do
        if row.value == value then return row.label end
    end
    return ""
end

local function updateEditor(editor, value)
    -- Polling and unrelated controls must not discard an unfinished edit.
    if not editor:HasFocus() and not editor.dirty then editor:SetText(tostring(value or "")) end
end

local function setError(message)
    if window then window.inputError = message end
end

-- Forgets unsaved edits, used when the whole profile changes.
local function resetEditors()
    if not window then return end
    local boxes = {window.prefix}
    for _, card in ipairs(window.cards) do
        boxes[#boxes + 1] = card.message
        if card.threshold then boxes[#boxes + 1] = card.threshold end
    end
    for _, box in ipairs(boxes) do
        box.dirty = false
        box:ClearFocus()
    end
end

-- Creates an input box that saves on Enter or when it loses focus.
local function editor(parent, width, maxLetters, numeric, save)
    local edit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    edit:SetSize(width, 22)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(maxLetters)
    if numeric then edit:SetNumeric(true) end
    edit:SetScript("OnTextChanged", function(self, userInput)
        if userInput then self.dirty = true end
    end)
    edit:SetScript("OnEnterPressed", function(self) save(self) end)
    edit:SetScript("OnEditFocusLost", function(self)
        if self.dirty then save(self) end
    end)
    edit:SetScript("OnEscapePressed", function(self)
        self.dirty = false
        self:ClearFocus()
        setError(nil)
        HB:RefreshUI()
    end)
    return edit
end

local function tooltip(frame, text)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(text, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function button(parent, text, width, onClick, tip)
    local value = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    value:SetSize(width, 22)
    value:SetText(text)
    value:SetScript("OnClick", onClick)
    if tip then tooltip(value, tip) end
    return value
end

local function statusBar(parent, r, g, b)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(276, 18)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(r, g, b)
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(0)
    local background = bar:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(bar)
    background:SetColorTexture(0.04, 0.05, 0.06, 0.9)
    local border = CreateFrame("Frame", nil, bar, "BackdropTemplate")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetBackdrop({edgeFile = WHITE, edgeSize = 1})
    border:SetBackdropBorderColor(0.2, 0.25, 0.29, 1)
    bar.text = label(bar, "", "GameFontHighlightSmall")
    bar.text:SetPoint("CENTER")
    bar.text:SetJustifyH("CENTER")
    return bar
end

local function channelDropdown(parent, name, context, x, y)
    local dropdown = CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
    dropdown:SetPoint("TOPLEFT", x, y)
    dropdown.context = context
    UIDropDownMenu_SetWidth(dropdown, 84)
    UIDropDownMenu_Initialize(dropdown, function()
        for _, row in ipairs(HB.CHANNEL_CHOICES[context]) do
            local value = row.value
            local info = UIDropDownMenu_CreateInfo()
            info.text, info.value = row.label, value
            info.checked = HB:GetChannel(context) == value
            info.func = function()
                local ok, reason = HB:SetChannel(context, value)
                setError(ok == false and reason or nil)
                HB:RefreshUI()
            end
            UIDropDownMenu_AddButton(info)
        end
    end)
    return dropdown
end

local function createProfile(name)
    local ok, reason = HB:CreateProfile(name)
    if ok then resetEditors() end
    setError(ok == false and reason or nil)
    HB:RefreshUI()
end

StaticPopupDialogs = StaticPopupDialogs or {}
StaticPopupDialogs["HEALERHELPER_NEW_PROFILE"] = {
    text = "Name for the new profile.\nIt starts as a copy of the current profile.",
    button1 = ACCEPT or "Accept",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    maxLetters = 32,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
    OnShow = function(self)
        local box = self.editBox or self.EditBox
        if box then box:SetText(""); box:SetFocus() end
    end,
    OnAccept = function(self)
        local box = self.editBox or self.EditBox
        createProfile(box and box:GetText() or "")
    end,
    EditBoxOnEnterPressed = function(self)
        createProfile(self:GetText())
        self:GetParent():Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
}
StaticPopupDialogs["HEALERHELPER_DELETE_PROFILE"] = {
    text = "Delete the profile \"%s\"?\nCharacters using it will switch to Default.",
    button1 = DELETE or "Delete",
    button2 = CANCEL or "Cancel",
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
    OnAccept = function(_, data)
        local ok, reason = HB:DeleteProfile(data)
        if ok then resetEditors() end
        setError(ok == false and reason or nil)
        HB:RefreshUI()
    end,
}

local function buildCard(content, spec, index)
    local card = CreateFrame("Frame", nil, content, "BackdropTemplate")
    card:SetSize(CARD_WIDTH, CARD_HEIGHT)
    card:SetPoint("TOPLEFT", 0, -(index - 1) * (CARD_HEIGHT + CARD_GAP))
    flat(card, {0.075, 0.09, 0.11, 0.95}, {0.17, 0.21, 0.25, 1})
    card.spec = spec

    card.stripe = card:CreateTexture(nil, "ARTWORK")
    card.stripe:SetPoint("TOPLEFT", 1, -1)
    card.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    card.stripe:SetWidth(3)
    card.stripe:SetTexture(WHITE)

    local checkbox = CreateFrame("CheckButton", nil, card, "UICheckButtonTemplate")
    card.checkbox = checkbox
    checkbox:SetSize(26, 26)
    checkbox:SetPoint("TOPLEFT", 9, -6)
    checkbox:SetScript("OnClick", function(self)
        local ok, reason = HB:SetOption(spec.key, self:GetChecked() == true)
        setError(ok == false and reason or nil)
        HB:RefreshUI()
    end)

    card.title = label(card, spec.title, "GameFontNormal")
    card.title:SetPoint("TOPLEFT", 40, -10)
    card.description = label(card, spec.description, "GameFontHighlightSmall", MUTED)
    card.description:SetPoint("TOPLEFT", 40, -27)
    card.description:SetWidth(spec.threshold and 330 or 480)

    if spec.threshold then
        local caption = label(card, "at or below", "GameFontHighlightSmall", MUTED)
        caption:SetPoint("TOPLEFT", 392, -14)
        card.threshold = editor(card, 34, 2, true, function(self)
            local value = tonumber(self:GetText())
            if not value or value < 1 or value > 99 or value % 1 ~= 0 then
                setError("Enter a whole number from 1 to 99.")
            else
                local ok, reason = HB[spec.threshold.setter](HB, value)
                setError(ok == false and (reason or "That threshold could not be saved.") or nil)
            end
            self.dirty = false
            self:ClearFocus()
            HB:RefreshUI()
        end)
        card.threshold:SetPoint("TOPLEFT", 468, -9)
        card.threshold:SetJustifyH("CENTER")
        local percent = label(card, "%", "GameFontHighlight")
        percent:SetPoint("TOPLEFT", 506, -13)
    end

    local messageCaption = label(card, "Message", "GameFontNormalSmall", ACCENT)
    messageCaption:SetPoint("TOPLEFT", 40, -60)
    local function saveMessage(self)
        local ok, reason = HB:SetMessage(spec.key, self:GetText())
        if ok then
            self.dirty = false
            self:ClearFocus()
            setError(nil)
        else
            setError(reason or "That message could not be saved.")
        end
        HB:RefreshUI()
    end
    card.message = editor(card, 236, 200, false, saveMessage)
    card.message:SetPoint("TOPLEFT", 104, -55)

    card.save = button(card, "Save", 52, function() saveMessage(card.message) end,
        "Saves this message. Pressing Enter in the box also saves it.")
    card.save:SetPoint("TOPLEFT", 350, -55)
    card.reset = button(card, "Reset", 56, function()
        card.message.dirty = false
        card.message:ClearFocus()
        HB:ResetMessage(spec.key)
        setError(nil)
        HB:RefreshUI()
    end, "Restores the default message.")
    card.reset:SetPoint("TOPLEFT", 405, -55)
    card.test = button(card, "Test", 52, function()
        HB:PreviewMessage(spec.key, card.message:GetText())
    end, "Shows a preview in your own chat window. Nothing is sent to the group.")
    card.test:SetPoint("TOPLEFT", 464, -55)

    card.tokens = label(card, spec.tokens, "GameFontDisableSmall")
    card.tokens:SetPoint("TOPLEFT", 40, -84)
    card.tokens:SetWidth(480)
    return card
end

function HB:RefreshUI()
    if not window or not self.settings then return end
    local settings = self.settings
    window.enable:SetChecked(settings.enabled)
    if settings.enabled then
        window.enableText:SetText("Announcements ON")
        window.enableText:SetTextColor(0.4, 0.9, 0.5)
    else
        window.enableText:SetText("Announcements OFF")
        window.enableText:SetTextColor(0.9, 0.4, 0.4)
    end
    window.instancesOnly:SetChecked(settings.instancesOnly == true)
    for _, dropdown in ipairs(window.channels) do
        local value = self:GetChannel(dropdown.context)
        -- Only set the text: SetSelectedValue redraws whichever menu list is open
        -- and would clear its check marks on every refresh.
        UIDropDownMenu_SetText(dropdown, choiceLabel(dropdown.context, value))
    end
    local profile = self:GetProfile()
    UIDropDownMenu_SetText(window.profile, profile)
    if profile == self.DEFAULT_PROFILE then window.deleteProfile:Disable() else window.deleteProfile:Enable() end
    updateEditor(window.prefix, self:GetPrefix())

    for _, card in ipairs(window.cards) do
        local key = card.spec.key
        local on = settings[key] == true
        card.checkbox:SetChecked(on)
        if on then
            card.stripe:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], 1)
            card.title:SetTextColor(1, 1, 1)
        else
            card.stripe:SetVertexColor(0.25, 0.28, 0.31, 1)
            card.title:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
        end
        if card.threshold then updateEditor(card.threshold, settings[card.spec.threshold.field]) end
        updateEditor(card.message, self:GetMessageTemplate(key))
        if self:IsMessageCustom(key) then card.reset:Enable() else card.reset:Disable() end
    end

    local mana, healthValue = self.lastPercent, self.lastHealthPercent
    if type(mana) == "number" then
        window.manaBar:SetValue(mana)
        window.manaBar.text:SetText(string.format("Mana %d%%", mana))
    else
        window.manaBar:SetValue(0)
        window.manaBar.text:SetText("Mana: waiting")
    end
    if type(healthValue) == "number" then
        window.healthBar:SetValue(healthValue)
        window.healthBar.text:SetText(string.format("Health %d%%", healthValue))
    else
        window.healthBar:SetValue(0)
        window.healthBar.text:SetText("Health: waiting")
    end

    if window.inputError then
        window.status:SetText(window.inputError)
        window.status:SetTextColor(1, 0.45, 0.45)
    else
        window.status:SetText(self:GetStatus())
        window.status:SetTextColor(0.9, 0.9, 0.9)
    end
    local targetingStatus = settings.enemyTargeting and moduleText(HB.Targeting, "GetStatus")
    window.signalStatus:SetText(targetingStatus or moduleText(HB.Signals, "GetStatus") or "")
end

local function build()
    local f = CreateFrame("Frame", "HealerHelperOptions", UIParent, "BackdropTemplate")
    window = f
    f.cards, f.channels = {}, {}
    f:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    flat(f, {0.035, 0.045, 0.055, 0.97}, {0.2, 0.42, 0.44, 1})
    f:Hide()
    UISpecialFrames = UISpecialFrames or {}
    UISpecialFrames[#UISpecialFrames + 1] = "HealerHelperOptions"

    -- Header
    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(56)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() f:StartMoving() end)
    header:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    local headerBackground = header:CreateTexture(nil, "BACKGROUND")
    headerBackground:SetAllPoints(header)
    gradient(headerBackground, 0.07, 0.27, 0.29, 1, 0.035, 0.045, 0.055, 1)
    local divider = header:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("BOTTOMLEFT")
    divider:SetPoint("BOTTOMRIGHT")
    divider:SetHeight(1)
    divider:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.6)
    local icon = header:CreateTexture(nil, "ARTWORK")
    icon:SetSize(38, 38)
    icon:SetPoint("TOPLEFT", 12, -9)
    icon:SetTexture(ICON)
    local title = label(header, "HealerHelper", "GameFontNormalLarge", ACCENT)
    title:SetPoint("TOPLEFT", 58, -13)
    local subtitle = label(header, "Healer announcements for your group", "GameFontHighlightSmall", MUTED)
    subtitle:SetPoint("TOPLEFT", 58, -33)
    local version = addonVersion()
    local versionText = label(header, version and ("v" .. version) or "", "GameFontDisableSmall")
    versionText:SetPoint("TOPRIGHT", -42, -22)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    -- The template closes through HideUIPanel, which is blocked in combat.
    close:SetScript("OnClick", function() f:Hide() end)

    -- General settings
    local bar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    bar:SetPoint("TOPLEFT", 16, BAR_TOP)
    bar:SetSize(WINDOW_WIDTH - 32, BAR_HEIGHT)
    flat(bar, {0.06, 0.075, 0.09, 0.95}, {0.17, 0.21, 0.25, 1})

    -- Row 1: master switch, instances only, prefix
    local enable = CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate")
    f.enable = enable
    enable:SetSize(26, 26)
    enable:SetPoint("TOPLEFT", 8, -7)
    enable:SetScript("OnClick", function(self)
        setError(nil)
        HB:SetEnabled(self:GetChecked() == true)
        HB:RefreshUI()
    end)
    f.enableText = label(bar, "", "GameFontNormal")
    f.enableText:SetPoint("TOPLEFT", 38, -13)

    local instances = CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate")
    f.instancesOnly = instances
    instances:SetSize(26, 26)
    instances:SetPoint("TOPLEFT", 190, -7)
    instances:SetScript("OnClick", function(self)
        local ok, reason = HB:SetInstancesOnly(self:GetChecked() == true)
        setError(ok == false and reason or nil)
        HB:RefreshUI()
    end)
    tooltip(instances, "When checked, nothing is posted in the open world.")
    local instancesText = label(bar, "Only in dungeons and raids", "GameFontHighlightSmall")
    instancesText:SetPoint("TOPLEFT", 220, -14)

    local prefixCaption = label(bar, "Prefix", "GameFontNormalSmall", ACCENT)
    prefixCaption:SetPoint("TOPLEFT", 404, -14)
    f.prefix = editor(bar, 100, 24, false, function(self)
        local ok, reason = HB:SetPrefix(self:GetText())
        setError(ok == false and reason or nil)
        self.dirty = false
        self:ClearFocus()
        HB:RefreshUI()
    end)
    f.prefix:SetPoint("TOPLEFT", 448, -9)

    -- Row 2: channel for each situation
    local partyCaption = label(bar, "In a party", "GameFontNormalSmall", ACCENT)
    partyCaption:SetPoint("TOPLEFT", 12, -50)
    f.channels[1] = channelDropdown(bar, "HealerHelperPartyChannel", "party", 56, -41)
    local raidCaption = label(bar, "In a raid", "GameFontNormalSmall", ACCENT)
    raidCaption:SetPoint("TOPLEFT", 200, -50)
    f.channels[2] = channelDropdown(bar, "HealerHelperRaidChannel", "raid", 238, -41)
    local soloCaption = label(bar, "Solo", "GameFontNormalSmall", ACCENT)
    soloCaption:SetPoint("TOPLEFT", 384, -50)
    f.channels[3] = channelDropdown(bar, "HealerHelperSoloChannel", "solo", 404, -41)

    -- Row 3: profiles
    local profileCaption = label(bar, "Profile", "GameFontNormalSmall", ACCENT)
    profileCaption:SetPoint("TOPLEFT", 12, -84)
    local profile = CreateFrame("Frame", "HealerHelperProfileDropdown", bar, "UIDropDownMenuTemplate")
    f.profile = profile
    profile:SetPoint("TOPLEFT", 42, -75)
    UIDropDownMenu_SetWidth(profile, 150)
    UIDropDownMenu_Initialize(profile, function()
        for _, name in ipairs(HB:GetProfileNames()) do
            local info = UIDropDownMenu_CreateInfo()
            info.text, info.value = name, name
            info.checked = HB:GetProfile() == name
            info.func = function()
                resetEditors()
                local ok, reason = HB:SetProfile(name)
                setError(ok == false and reason or nil)
                HB:RefreshUI()
            end
            UIDropDownMenu_AddButton(info)
        end
    end)
    local newProfile = button(bar, "New", 64, function()
        StaticPopup_Show("HEALERHELPER_NEW_PROFILE")
    end, "Creates a new profile as a copy of the current one.")
    newProfile:SetPoint("TOPLEFT", 250, -77)
    f.deleteProfile = button(bar, "Delete", 64, function()
        local name = HB:GetProfile()
        StaticPopup_Show("HEALERHELPER_DELETE_PROFILE", name, nil, name)
    end, "Deletes the current profile. The Default profile cannot be deleted.")
    f.deleteProfile:SetPoint("TOPLEFT", 320, -77)
    local profileNote = label(bar, "Shared by all your characters.", "GameFontDisableSmall")
    profileNote:SetPoint("TOPLEFT", 394, -83)

    local hint = label(bar, "Messages go to the channel for your current situation. Say and Yell only post inside dungeons and raids. Leave the prefix empty to remove it.",
        "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", 12, -108)
    hint:SetWidth(WINDOW_WIDTH - 56)

    -- Announcement cards
    local listTop = BAR_TOP - BAR_HEIGHT - 10
    local listTitle = label(f, "ANNOUNCEMENTS", "GameFontNormalSmall", MUTED)
    listTitle:SetPoint("TOPLEFT", 18, listTop)
    local scrollTop = listTop - 18
    local scroll = CreateFrame("ScrollFrame", "HealerHelperOptionsScroll", f, "UIPanelScrollFrameTemplate")
    f.scroll = scroll
    scroll:SetPoint("TOPLEFT", 16, scrollTop)
    scroll:SetSize(CARD_WIDTH + 10, WINDOW_HEIGHT + scrollTop - 96)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(CARD_WIDTH, #CARDS * (CARD_HEIGHT + CARD_GAP))
    scroll:SetScrollChild(content)
    for index, spec in ipairs(CARDS) do f.cards[index] = buildCard(content, spec, index) end

    -- Footer
    local footerLine = f:CreateTexture(nil, "ARTWORK")
    footerLine:SetPoint("BOTTOMLEFT", 16, 86)
    footerLine:SetPoint("BOTTOMRIGHT", -16, 86)
    footerLine:SetHeight(1)
    footerLine:SetColorTexture(0.17, 0.21, 0.25, 1)
    f.healthBar = statusBar(f, 0.2, 0.8, 0.35)
    f.healthBar:SetPoint("BOTTOMLEFT", 17, 56)
    f.manaBar = statusBar(f, 0.2, 0.45, 0.95)
    f.manaBar:SetPoint("BOTTOMRIGHT", -17, 56)
    f.status = label(f, "", "GameFontHighlightSmall")
    f.status:SetPoint("BOTTOMLEFT", 18, 32)
    f.status:SetWidth(WINDOW_WIDTH - 36)
    f.signalStatus = label(f, "", "GameFontDisableSmall")
    f.signalStatus:SetPoint("BOTTOMLEFT", 18, 14)
    f.signalStatus:SetWidth(WINDOW_WIDTH - 36)

    f:SetScript("OnShow", function()
        local height = UIParent:GetHeight()
        if type(height) == "number" and height > 50 then f:SetScale(math.min(1, (height - 30) / WINDOW_HEIGHT)) end
        HB:RefreshUI()
    end)
    f:SetScript("OnHide", function()
        f.prefix:ClearFocus()
        for _, card in ipairs(f.cards) do
            card.message:ClearFocus()
            if card.threshold then card.threshold:ClearFocus() end
        end
    end)
    return f
end

function HB:ToggleUI()
    if not self.settings then self:Initialize() end
    local f = window or build()
    if f:IsShown() then f:Hide() else f:Show() end
end

SLASH_HEALERHELPER1 = "/hh"
SLASH_HEALERHELPER2 = "/healerhelper"
SlashCmdList.HEALERHELPER = function() HB:ToggleUI() end
