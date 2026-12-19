-- Guild Muster Forever: round button on the minimap edge (drag to move it, can be hidden) and the entry in
-- the game's AddOns menu.
local _, NS = ...
local L, UI, Groups = NS.L, NS.UI, NS.Groups
local Main = UI.Main

local Mini = {}
UI.Minimap = Mini
local button

local function Place()
    local angle = math.rad(NS.db.minimap.angle or 200)
    local radius = (Minimap:GetWidth() / 2) + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function Tooltip(owner, anchor)
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_LEFT")
    GameTooltip:AddLine("Guild Muster Forever", 1, 0.82, 0.3)
    local pending = Groups.PendingRequests()
    local notes = #Groups.UpdateRequests()
    if pending > 0 then GameTooltip:AddLine(L.UI_TIP_REQUESTS:format(pending), 1, 0.6, 0.2) end
    if notes > 0 then GameTooltip:AddLine(L.UI_TIP_UPDATE, 1, 0.6, 0.2) end
    GameTooltip:AddLine(L.UI_TIP_CLICK, 0.8, 0.8, 0.8)
    if owner == button then GameTooltip:AddLine(L.UI_TIP_DRAG, 0.8, 0.8, 0.8) end
    GameTooltip:Show()
end
Mini.Tooltip = Tooltip

local function Build()
    button = CreateFrame("Button", "GuildMusterMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -5)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\AddOns\\GuildMusterForever\\Media\\Icon")
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -6)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    -- little orange dot when something waits (requests or an update request)
    local dot = button:CreateTexture(nil, "OVERLAY", nil, 2)
    dot:SetTexture("Interface\\Buttons\\WHITE8X8")
    dot:SetVertexColor(1, 0.55, 0.1, 1)
    dot:SetSize(7, 7)
    dot:SetPoint("TOPRIGHT", button, "TOPRIGHT", -5, -5)
    dot:Hide()
    button.dot = dot

    button:SetScript("OnClick", function()
        NS.Trace("click minimap button")
        Main.Toggle()
    end)
    button:SetScript("OnEnter", function(self) Tooltip(self) end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local x, y = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            x, y = x / scale, y / scale
            NS.db.minimap.angle = math.deg(math.atan2(y - my, x - mx)) % 360
            Place()
        end)
    end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
end

function Mini.Update()
    if not Minimap or not NS.db then return end
    if NS.db.minimap.hide then
        if button then button:Hide() end
        return
    end
    if not button then Build() end
    Place()
    button:Show()
    button.dot:SetShown(Groups.PendingRequests() > 0 or #Groups.UpdateRequests() > 0)
end

NS.On("PLAYER_LOGIN", function() Mini.Update() end)
Groups.OnChange(function() if button and button:IsShown() then Mini.Update() end end)

-- The game's AddOns menu (the TOC names these functions).
function GuildMuster_OnAddonCompartmentClick()
    NS.Trace("click AddOns menu entry")
    Main.Toggle()
end
function GuildMuster_OnAddonCompartmentEnter(_, frame) Tooltip(frame, "ANCHOR_LEFT") end
function GuildMuster_OnAddonCompartmentLeave() GameTooltip:Hide() end
