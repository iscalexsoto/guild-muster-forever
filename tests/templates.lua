-- templates.lua: the game's templates that Guild Muster Forever uses, close enough to see the layout in a
-- picture: same sizes, anchors and child keys as Blizzard_SharedXML (Forever 440c243e), with
-- simple art drawn by render.py. Loaded after mgame.lua.
local FONT = STANDARD_TEXT_FONT
local function tex(f, path, layer, sub)
    local t = f:CreateTexture(nil, layer or "ARTWORK", nil, sub)
    if path then t:SetTexture(path) end
    return t
end
local function edges(f, path, size, layer, color)
    local out = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = tex(f, color and path or (path .. "-" .. side), layer or "BORDER")
        if color then t:SetVertexColor(unpack(color)) end
        if side == "TOP" or side == "BOTTOM" then
            t:SetPoint(side .. "LEFT", f, side .. "LEFT", 0, 0)
            t:SetPoint(side .. "RIGHT", f, side .. "RIGHT", 0, 0)
            t:SetHeight(size)
        else
            t:SetPoint("TOP" .. side, f, "TOP" .. side, 0, 0)
            t:SetPoint("BOTTOM" .. side, f, "BOTTOM" .. side, 0, 0)
            t:SetWidth(size)
        end
        out[side] = t
    end
    return out
end
local function font(fs, size, r, g, b, flags)
    fs:SetFont(FONT, size, flags or "")
    fs:SetTextColor(r, g, b, 1)
end

local T = {}
SIM.templates = T

function T.InsetFrameTemplate(f)
    f.Bg = tex(f, "Interface\\FrameGeneral\\UI-Background-Marble", "BACKGROUND", -5)
    f.Bg:SetAllPoints(f)
    f.NineSlice = CreateFrame("Frame", nil, f)
    f.NineSlice:SetAllPoints(f)
    edges(f.NineSlice, "atlas:InsetFrame-Edge", 2, "BORDER")
end

function T.ButtonFrameTemplate(f)
    f.Bg = tex(f, "Interface\\FrameGeneral\\UI-Background-Rock", "BACKGROUND", -6)
    f.Bg:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -21)
    f.Bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    f.NineSlice = CreateFrame("Frame", nil, f)
    f.NineSlice:SetAllPoints(f)
    f.NineSlice:SetFrameLevel(f:GetFrameLevel() + 30)
    edges(f.NineSlice, "atlas:UI-Frame-Metal-Edge", 5, "BORDER")
    local head = tex(f.NineSlice, "atlas:UI-Frame-Metal-Header", "BORDER", 1)
    head:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    head:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    head:SetHeight(23)
    f.PortraitContainer = CreateFrame("Frame", nil, f)
    f.PortraitContainer:SetSize(1, 1)
    f.PortraitContainer:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    f.PortraitContainer:SetFrameLevel(f:GetFrameLevel() + 40)
    f.PortraitContainer.portrait = tex(f.PortraitContainer, nil, "OVERLAY")
    f.PortraitContainer.portrait:SetSize(62, 62)
    f.PortraitContainer.portrait:SetPoint("TOPLEFT", f.PortraitContainer, "TOPLEFT", -5, 7)
    local ring = tex(f.PortraitContainer, "atlas:UI-Frame-PortraitMetal-Ring", "OVERLAY", 2)
    ring:SetSize(78, 78)
    ring:SetPoint("CENTER", f.PortraitContainer.portrait, "CENTER", 0, 0)
    f.TitleContainer = CreateFrame("Frame", nil, f)
    f.TitleContainer:SetPoint("TOPLEFT", f, "TOPLEFT", 58, -1)
    f.TitleContainer:SetPoint("TOPRIGHT", f, "TOPRIGHT", -24, -1)
    f.TitleContainer:SetHeight(20)
    f.TitleContainer:SetFrameLevel(f:GetFrameLevel() + 50)
    local title = f.TitleContainer:CreateFontString(nil, "OVERLAY")
    font(title, 12, 1, 0.82, 0)
    title:SetPoint("TOPLEFT", f.TitleContainer, "TOPLEFT", 0, -4)
    title:SetPoint("TOPRIGHT", f.TitleContainer, "TOPRIGHT", 0, -4)
    title:SetHeight(14)
    f.TitleContainer.TitleText = title
    rawset(f, "SetTitle", function(self, t) title:SetText(t) end)
    rawset(f, "SetPortraitToAsset", function(self, p) self.PortraitContainer.portrait:SetTexture(p) end)
    local close = CreateFrame("Button", nil, f)
    close:SetSize(28, 28)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 3)
    close:SetFrameLevel(f:GetFrameLevel() + 60)
    close:SetNormalTexture("atlas:RedButton-Exit")
    close:SetScript("OnClick", function(self)
        local parent = self:GetParent()
        local go = true
        if parent.onCloseCallback then go = parent.onCloseCallback(self) end
        if go then parent:Hide() end
    end)
    f.CloseButton = close
    f.Inset = CreateFrame("Frame", nil, f, "InsetFrameTemplate")
    f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -60)
    f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 26)
end

function T.UIPanelButtonTemplate(b)
    local art = tex(b, "Interface\\Buttons\\UI-Panel-Button-Up", "BACKGROUND")
    art:SetAllPoints(b)
    local hl = tex(b, "atlas:UI-Panel-Button-Highlight", "ARTWORK")
    hl:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3)
    hl:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
    hl:Hide()
    local text = b:CreateFontString(nil, "OVERLAY")
    font(text, 12, 1, 0.82, 0)
    text:SetPoint("TOPLEFT", b, "TOPLEFT", 4, 0)
    text:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 0)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    b.Text = text
    local function paint(self)
        local s = self._
        art:SetTexture(s.disabled and "Interface\\Buttons\\UI-Panel-Button-Disabled" or "Interface\\Buttons\\UI-Panel-Button-Up")
        if s.disabled then text:SetTextColor(0.5, 0.5, 0.5, 1)
        elseif s.lockedHL then text:SetTextColor(1, 1, 1, 1)
        else text:SetTextColor(1, 0.82, 0, 1) end
        if s.lockedHL and not s.disabled then hl:Show() else hl:Hide() end
    end
    rawset(b, "SetText", function(self, t) text:SetText(t) end)
    rawset(b, "GetText", function() return text:GetText() end)
    rawset(b, "GetFontString", function() return text end)
    rawset(b, "Enable", function(self) self._.disabled = nil paint(self) end)
    rawset(b, "Disable", function(self) self._.disabled = true paint(self) end)
    rawset(b, "LockHighlight", function(self) self._.lockedHL = true paint(self) end)
    rawset(b, "UnlockHighlight", function(self) self._.lockedHL = nil paint(self) end)
    b:SetScript("OnEnter", function() end)
    b:SetScript("OnLeave", function() end)
end

function T.UICheckButtonTemplate(b)
    b:SetSize(32, 32)
    b:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    b:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
    b:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    local text = b:CreateFontString(nil, "ARTWORK")
    font(text, 10, 1, 0.82, 0)
    text:SetPoint("LEFT", b, "RIGHT", -2, 0)
    b.Text, b.text = text, text
end

function T.InputBoxTemplate(e)
    local art = tex(e, "Interface\\Common\\Common-Input-Border", "BACKGROUND")
    art:SetPoint("TOPLEFT", e, "TOPLEFT", -5, 0)
    art:SetPoint("BOTTOMRIGHT", e, "BOTTOMRIGHT", 0, 0)
    e:SetFont(FONT, 13, "")
    e:SetTextColor(1, 1, 1, 1)
end

function T.DialogBorderDarkTemplate(f)
    local bg = tex(f, "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", "BACKGROUND", -5)
    bg:SetPoint("TOPLEFT", f, "TOPLEFT", 7, -7)
    bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -7, 7)
    f.Bg = bg
    edges(f, "atlas:Dialog-Edge", 8, "BORDER")
end

function T.TooltipBackdropTemplate(f)
    local bg = tex(f, "Interface\\Buttons\\WHITE8X8", "BACKGROUND")
    bg:SetVertexColor(0.03, 0.03, 0.05, 0.94)
    bg:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
    bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    edges(f, "Interface\\Buttons\\WHITE8X8", 2, "BORDER", { 0.55, 0.55, 0.6, 1 })
end

function T.LargeSideTabButtonTemplate(f)
    f:SetSize(48, 47)
    f.Background = tex(f, "atlas:common-sidetab", "BACKGROUND")
    f.Background:SetSize(48, 52)
    f.Background:SetPoint("CENTER", f, "CENTER", 0, 0)
    f.Icon = tex(f, nil, "ARTWORK")
    f.Icon:SetPoint("CENTER", f, "CENTER", -4, 0)
    f.SelectedTexture = tex(f, "atlas:common-sidetab-selected", "OVERLAY")
    f.SelectedTexture:SetSize(48, 52)
    f.SelectedTexture:SetPoint("CENTER", f, "CENTER", 0, 0)
    f.SelectedTexture:Hide()
    f:EnableMouse(true)
    rawset(f, "SetChecked", function(self, on) if on then self.SelectedTexture:Show() else self.SelectedTexture:Hide() end end)
    rawset(f, "SetCustomOnMouseUpHandler", function(self, fn) self.customMouseUpHandler = fn end)
    f:SetScript("OnMouseUp", function(self, button, upInside)
        if self.customMouseUpHandler then self.customMouseUpHandler(self, button, upInside) end
    end)
    f:SetScript("OnEnter", function(self)
        if not self.tooltipText then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tooltipText)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function SIM.applyTemplate(f, name)
    for t in tostring(name):gmatch("[^,%s]+") do
        local fn = T[t]
        if not fn then error("CreateFrame: template " .. t .. " not emulated") end
        fn(f)
    end
end

local ATLAS = {}
for _, a in ipairs({ "UI-LFG-RoleIcon-Tank", "UI-LFG-RoleIcon-Healer", "UI-LFG-RoleIcon-DPS", "UI-LFG-RoleIcon-Leader",
    "groupfinder-icon-role-large-tank", "groupfinder-icon-role-large-heal", "groupfinder-icon-role-large-dps" }) do
    ATLAS[a] = { width = 64, height = 64 }
end
C_Texture = { GetAtlasInfo = function(a) if SIM.noTemplates then return nil end return ATLAS[a] end }
