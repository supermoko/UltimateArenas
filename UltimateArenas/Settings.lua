--[[
    UltimateArenas - Settings.lua
    Aplica los ajustes de posición, tamaño y aspecto de cada pieza de los marcos.
]]

local ADDON_NAME, ns = ...
local Compat = ns.Compat
local LSM = LibStub("LibSharedMedia-3.0")

function UAMixin:UpdateFrameSettings(db, info, val)
    if (val) then
        db[info[#info]] = val
    end

    self:ClearAllPoints()
    self:SetPoint("CENTER", UIParent, "CENTER", db.posX, db.posY)
    self:SetScale(db.scale)

    local growthDirection = db.growthDirection
    local spacing = db.spacing

    for i = 1, UAMixin.maxArenaOpponents do
        local text = self["arena" .. i].ClassIconCooldown.Text
        local layoutCF = (self.layoutdb and self.layoutdb.changeFont)
        local fontToUse = text.fontFile
        if layoutCF then
            fontToUse = LSM:Fetch(LSM.MediaType.FONT, self.layoutdb.cdFont)
        end
        text:SetFont(fontToUse, db.classIconFontSize, "OUTLINE")
        local uaText = self["arena" .. i].ClassIconCooldown.uaText
        if uaText then
            uaText:SetFont(fontToUse, db.classIconFontSize, "OUTLINE")
        end
    end

    for i = 2, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]
        local prevFrame = self["arena" .. i - 1]

        frame:ClearAllPoints()
        if (growthDirection == 1) then
            frame:SetPoint("TOP", prevFrame, "BOTTOM", 0, -spacing)
        elseif (growthDirection == 2) then
            frame:SetPoint("BOTTOM", prevFrame, "TOP", 0, spacing)
        elseif (growthDirection == 3) then
            frame:SetPoint("LEFT", prevFrame, "RIGHT", spacing, 0)
        elseif (growthDirection == 4) then
            frame:SetPoint("RIGHT", prevFrame, "LEFT", -spacing, 0)
        end
    end
end

function UAMixin:UpdateCastBarSettings(db, info, val)
    if (val) then
        db[info[#info]] = val
    end

    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]

        frame.CastBar:ClearAllPoints()
        frame.CastBar:SetPoint("CENTER", frame, "CENTER", db.posX, db.posY)

        frame.CastBar.Icon:ClearAllPoints()
        frame.CastBar.Icon:SetPoint("RIGHT", frame.CastBar, "LEFT", -5 + (db.iconPosX or 0), (db.iconPosY or 0) + (db.useModernCastbars and -5.5 or 0))

        frame.CastBar:SetScale(db.scale)
        frame.CastBar:SetWidth(db.width)
        -- Nombres de hechizo largos: se recortan con "..." en vez de salirse por encima del icono
        frame.CastBar.Text:SetWidth(math.max(10, (db.width or 100) - 4))
        frame.CastBar.Text:SetWordWrap(false)
        frame.CastBar.BorderShield:ClearAllPoints()
        if db.useModernCastbars then
            frame.CastBar.BorderShield:SetTexture("Interface\\AddOns\\UltimateArenas\\Media\\UI-CastingBar-Shield.tga")
            frame.CastBar.BorderShield:SetPoint("CENTER", frame.CastBar.Icon, "CENTER", 0, -3)
            frame.CastBar.BorderShield:SetSize(49, 47)
        else
            frame.CastBar.BorderShield:SetTexture("Interface\\CastingBar\\UI-CastingBar-Arena-Shield")
            frame.CastBar.BorderShield:SetSize(48, 48)
            frame.CastBar.BorderShield:SetPoint("CENTER", frame.CastBar.Icon, "CENTER", 9, -1)
        end
        frame.CastBar.hideShield = db.hideBorderShield and true or nil

        if db.hideBorderShield then
            frame.CastBar.BorderShield:SetTexture(nil)
            frame.CastBar.BorderShield:Hide()
        end

        if db.hideCastbarSpark then
            frame.CastBar.Spark:SetAlpha(0)
        else
            frame.CastBar.Spark:SetAlpha(1)
        end

        if db.hideCastbarIcon then
            frame.CastBar.Icon:SetAlpha(0)
            frame.CastBar.BorderShield:SetAlpha(0)
        else
            frame.CastBar.Icon:SetAlpha(1)
            frame.CastBar.BorderShield:SetAlpha(1)
        end

        frame.CastBar.Icon:SetDrawLayer("OVERLAY", 7)
        frame.CastBar.BorderShield:SetDrawLayer("OVERLAY", 6)

        frame.CastBar.BorderShield:SetScale(db.iconScale or 1)
        frame.CastBar.Icon:SetScale(db.iconScale or 1)
    end

    self:UpdateCastBarPixelBorders()
end

function UAMixin:UpdateCastBarPixelBorders()
    local currentLayout = self.db and self.db.profile and self.db.profile.currentLayout
    local isPixelatedLayout = (currentLayout == "Pixelated")
    local layoutSettings = self.db and self.db.profile and self.db.profile.layoutSettings and self.db.profile.layoutSettings[currentLayout]
    local cropIcons = layoutSettings and layoutSettings.cropIcons or false

    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]

        if frame.CastBar.castBar then
            if isPixelatedLayout then
                frame.CastBar.castBar:Show()
            else
                frame.CastBar.castBar:Hide()
            end
        end

        if frame.CastBar.castBarIcon then
            if isPixelatedLayout then
                frame.CastBar.castBarIcon:Show()
            else
                frame.CastBar.castBarIcon:Hide()
            end
        end

        local shouldCrop = isPixelatedLayout or cropIcons
        frame:SetTextureCrop(frame.CastBar.Icon, shouldCrop)
    end
end

local function CreatePixelTextureBorder(parent, target, key, size, offset)
    offset = offset or 0
    size = size or 1

    if not parent[key] then
        local holder = Compat.CreateFrame("Frame", nil, parent)
        holder:SetIgnoreParentScale(true)
        parent[key] = holder

        local edges = {}
        for i = 1, 4 do
            local tex = holder:CreateTexture(nil, "BORDER", nil, 7)
            tex:SetColorTexture(0,0,0,1)
            tex:SetIgnoreParentScale(true)
            edges[i] = tex
        end
        holder.edges = edges

        function holder:SetVertexColor(r, g, b, a)
            for _, tex in ipairs(self.edges) do
                tex:SetColorTexture(r, g, b, a or 1)
            end
        end
    end

    local holder = parent[key]
    local edges = holder.edges

    local spacing = offset

    holder:ClearAllPoints()
    holder:SetPoint("TOPLEFT", target, "TOPLEFT", -spacing - size, spacing + size)
    holder:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", spacing + size, -spacing - size)

    -- Top
    edges[1]:ClearAllPoints()
    edges[1]:SetPoint("TOPLEFT", holder, "TOPLEFT")
    edges[1]:SetPoint("TOPRIGHT", holder, "TOPRIGHT")
    edges[1]:SetHeight(size)

    -- Right
    edges[2]:ClearAllPoints()
    edges[2]:SetPoint("TOPRIGHT", holder, "TOPRIGHT")
    edges[2]:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT")
    edges[2]:SetWidth(size)

    -- Bottom
    edges[3]:ClearAllPoints()
    edges[3]:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT")
    edges[3]:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT")
    edges[3]:SetHeight(size)

    -- Left
    edges[4]:ClearAllPoints()
    edges[4]:SetPoint("TOPLEFT", holder, "TOPLEFT")
    edges[4]:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT")
    edges[4]:SetWidth(size)

    holder:Show()
end

function UAMixin:UpdateDRSettings(db, info, val)
    local categories = UAMixin.drCategories

    if (val) then
        db[info[#info]] = val
    end

    local categorySizeOffsets = db.drCategorySizeOffsets or {}

    UAMixin.drBaseSize = db.size

    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]
        frame:UpdateDRPositions()

        for n = 1, #categories do
            local category = categories[n]
            local dr = frame[category]

            local offset = categorySizeOffsets[category] or 0
            local borderSize = (db.drBorderGlowOff and 1.5) or (db.brightDRBorder and 1) or db.borderSize or 1
            local size = db.size + offset

            dr:SetSize(size, size)
            dr.Border:SetPoint("TOPLEFT", dr, "TOPLEFT", -borderSize, borderSize)
            dr.Border:SetPoint("BOTTOMRIGHT", dr, "BOTTOMRIGHT", borderSize, -borderSize)

            local text = dr.Cooldown.Text
            local layoutCF = (self.layoutdb and self.layoutdb.changeFont)
            local fontToUse = text.fontFile
            if layoutCF then
                fontToUse = LSM:Fetch(LSM.MediaType.FONT, self.layoutdb.cdFont)
            end
            text:SetFont(fontToUse, db.fontSize, "OUTLINE")
            local uaText = dr.Cooldown.uaText
            if uaText then
                uaText:SetFont(fontToUse, db.fontSize, "OUTLINE")
            end

            -- Handle DR swipe settings (global setting)
            local disableSwipeEdge = self.db.profile.disableSwipeEdge
            local disableDRSwipe = self.db.profile.disableDRSwipe
            if disableDRSwipe then
                dr.Cooldown:SetDrawSwipe(false)
                dr.Cooldown:SetDrawEdge(false)
            else
                dr.Cooldown:SetDrawSwipe(true)
                dr.Cooldown:SetDrawEdge(not disableSwipeEdge)
            end

            if db.showDRText then
                dr.DRTextFrame:Show()
            else
                dr.DRTextFrame:Hide()
            end

            dr.Icon:SetDrawLayer("ARTWORK", 0)

            if dr.Mask then
                dr.Icon:RemoveMaskTexture(dr.Mask)
            end
            if dr.PixelBorder then
                dr.PixelBorder:Hide()
            end

            dr.Border:SetTexture("Interface\\Buttons\\UI-Quickslot-Depress")
            dr.Border:Show()
            dr.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            dr.Cooldown:SetSwipeTexture(1)
            dr.Border:ClearAllPoints()
            dr.Border:SetPoint("TOPLEFT", dr, "TOPLEFT", -borderSize, borderSize)
            dr.Border:SetPoint("BOTTOMRIGHT", dr, "BOTTOMRIGHT", borderSize, -borderSize)

            if db.disableDRBorder then
                dr.Border:Hide()
                if dr.PixelBorder then
                    dr.PixelBorder:Hide()
                end
            elseif db.thinPixelBorder then
                -- Borde fino de 1 píxel (en 5.4.8 no existe el atlas moderno)
                dr.Border:Hide()
                CreatePixelTextureBorder(dr.Boverlay, dr, "PixelBorderHolder", 1, 0)
                dr.PixelBorder = dr.Boverlay.PixelBorderHolder
                dr.PixelBorder:Show()
                if db.blackDRBorder then
                    dr.PixelBorder:SetVertexColor(0, 0, 0, 1)
                else
                    dr.PixelBorder:SetVertexColor(0, 1, 0, 1)
                end
                dr.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            elseif db.thickPixelBorder then
                dr.Border:Hide()
                local drSize = 2
                CreatePixelTextureBorder(dr.Boverlay, dr, "PixelBorderHolder", drSize, 0)
                dr.PixelBorder = dr.Boverlay.PixelBorderHolder
                dr.PixelBorder:Show()

                if db.blackDRBorder then
                    dr.PixelBorder:SetVertexColor(0, 0, 0, 1)
                else
                    if frame:GetID() == 1 then
                        dr.PixelBorder:SetVertexColor(1, 0, 0, 1)
                    else
                        dr.PixelBorder:SetVertexColor(0, 1, 0, 1)
                    end
                end
            elseif db.drBorderGlowOff then
                dr.Border:Show()
                if dr.PixelBorder then
                    dr.PixelBorder:Hide()
                end
                dr.Border:SetTexture("Interface\\Buttons\\UI-Quickslot-Depress")
                dr.Icon:SetTexCoord(0.05, 0.95, 0.05, 0.9)
            elseif db.brightDRBorder then
                dr.Border:Show()
                if dr.PixelBorder then
                    dr.PixelBorder:Hide()
                end
                dr.Border:SetTexture("Interface\\AddOns\\UltimateArenas\\Media\\UI-HUD-ActionBar-PetAutoCast-Mask.tga")
                dr.Icon:SetTexCoord(0.05, 0.95, 0.05, 0.9)
            end
        end
    end
end

function UAMixin:UpdateSpecIconSettings(db, info, val)
    if (val) then
        db[info[#info]] = val
    end

    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]

        frame.SpecIcon:ClearAllPoints()
        frame.SpecIcon:SetPoint("CENTER", frame, "CENTER", db.posX, db.posY)
        frame.SpecIcon:SetScale(db.scale)
    end
end

function UAMixin:UpdateTrinketSettings(db, info, val)
    if (val) then
        db[info[#info]] = val
    end

    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]

        frame.Trinket:ClearAllPoints()
        frame.Trinket:SetPoint("CENTER", frame, "CENTER", db.posX, db.posY)
        frame.Trinket:SetScale(db.scale)

        local text = self["arena" .. i].Trinket.Cooldown.Text
        local layoutCF = (self.layoutdb and self.layoutdb.changeFont)
        local fontToUse = text.fontFile
        if layoutCF then
            fontToUse = LSM:Fetch(LSM.MediaType.FONT, self.layoutdb.cdFont)
        end
        text:SetFont(fontToUse, db.fontSize, "OUTLINE")
    end
end

function UAMixin:UpdateRacialSettings(db, info, val)
    if (val) then
        db[info[#info]] = val
    end

    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]

        frame.Racial:ClearAllPoints()
        frame.Racial:SetPoint("CENTER", frame, "CENTER", db.posX, db.posY)
        frame.Racial:SetScale(db.scale)

        local text = self["arena" .. i].Racial.Cooldown.Text
        local layoutCF = (self.layoutdb and self.layoutdb.changeFont)
        local fontToUse = text.fontFile
        if layoutCF then
            fontToUse = LSM:Fetch(LSM.MediaType.FONT, self.layoutdb.cdFont)
        end
        text:SetFont(fontToUse, db.fontSize, "OUTLINE")
    end
end

function UAMixin:UpdateDispelSettings(db, info, val)
    if (val ~= nil) then
        db[info[#info]] = val
    end

    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]

        frame.Dispel:ClearAllPoints()
        frame.Dispel:SetPoint("CENTER", frame, "CENTER", db.posX, db.posY)
        frame.Dispel:SetScale(db.scale)

        local text = self["arena" .. i].Dispel.Cooldown.Text
        local layoutCF = (self.layoutdb and self.layoutdb.changeFont)
        local fontToUse = text.fontFile
        if layoutCF then
            fontToUse = LSM:Fetch(LSM.MediaType.FONT, self.layoutdb.cdFont)
        end
        text:SetFont(fontToUse, db.fontSize, "OUTLINE")

        frame.Dispel:SetShown(self.db.profile.showDispels)
    end
end

function UAMixin:UpdateTextPositions(db, info, val)
    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]
        local layout = self.layouts[self.db.profile.currentLayout]

        if frame and layout and layout.UpdateOrientation then
            layout:UpdateOrientation(frame)
        end
    end
end

function UAMixin:UpdateWidgetSettings(db, info, val)
    if info and val ~= nil then
        db[info[#info]] = val
    end

    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]

        frame:UnregisterWidgetEvents()
        frame:RegisterWidgetEvents()

        frame.WidgetOverlay.combatIndicator:SetScale(db.combatIndicator.scale or 1)
        frame.WidgetOverlay.targetIndicator:SetScale(db.targetIndicator.scale or 1)
        frame.WidgetOverlay.focusIndicator:SetScale(db.focusIndicator.scale or 1)
        frame.WidgetOverlay.partyTarget1:SetScale(db.partyTargetIndicators.scale or 1)
        frame.WidgetOverlay.partyTarget2:SetScale(db.partyTargetIndicators.scale or 1)

        -- Only try to update orientation if called from config (with info parameter)
        do
            -- Called from layout Initialize, get current layout directly
            local currentLayout = self.db.profile.currentLayout
            local layout = self.layouts[currentLayout]
            if frame and layout and layout.UpdateOrientation then
                layout:UpdateOrientation(frame)
            end
        end
    end
    if ns.WidgetIcons then ns.WidgetIcons:Apply() end
end

function UAFrameMixin:UpdateClassIconCooldownReverse()
    local reverse = self.parent.db.profile.invertClassIconCooldown

    self.ClassIconCooldown:SetReverse(reverse)
end

function UAFrameMixin:UpdateTrinketRacialCooldownReverse()
    local reverse = self.parent.db.profile.invertTrinketRacialCooldown

    self.Trinket.Cooldown:SetReverse(reverse)
    self.Racial.Cooldown:SetReverse(reverse)
end

function UAFrameMixin:UpdateClassIconSwipeSettings()
    local disableSwipe = self.parent.db.profile.disableClassIconSwipe
    local disableSwipeEdge = self.parent.db.profile.disableSwipeEdge

    if self.ClassIconCooldown then
        if disableSwipe then
            self.ClassIconCooldown:SetDrawSwipe(false)
            self.ClassIconCooldown:SetDrawEdge(false)
        else
            self.ClassIconCooldown:SetDrawSwipe(true)
            self.ClassIconCooldown:SetDrawEdge(not disableSwipeEdge)
        end
    end
end

function UAFrameMixin:UpdateTrinketRacialSwipeSettings()
    local disableSwipe = self.parent.db.profile.disableTrinketRacialSwipe
    local disableSwipeEdge = self.parent.db.profile.disableSwipeEdge

    if self.Trinket and self.Trinket.Cooldown then
        if disableSwipe then
            self.Trinket.Cooldown:SetDrawSwipe(false)
            self.Trinket.Cooldown:SetDrawEdge(false)
        else
            self.Trinket.Cooldown:SetDrawSwipe(true)
            self.Trinket.Cooldown:SetDrawEdge(not disableSwipeEdge)
        end
    end

    if self.Racial and self.Racial.Cooldown then
        if disableSwipe then
            self.Racial.Cooldown:SetDrawSwipe(false)
            self.Racial.Cooldown:SetDrawEdge(false)
        else
            self.Racial.Cooldown:SetDrawSwipe(true)
            self.Racial.Cooldown:SetDrawEdge(not disableSwipeEdge)
        end
    end
end

function UAFrameMixin:UpdateSwipeEdgeSettings()
    local disableEdge = self.parent.db.profile.disableSwipeEdge

    self.ClassIconCooldown:SetDrawEdge(not disableEdge)
    self.Trinket.Cooldown:SetDrawEdge(not disableEdge)
    self.Racial.Cooldown:SetDrawEdge(not disableEdge)
end

