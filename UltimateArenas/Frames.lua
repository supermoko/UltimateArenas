--[[
    UltimateArenas - Frames.lua
    Construcción de los marcos en Lua (en 5.4.8 el XML no admite mixins ni métodos).

    Capas de cada marco enemigo (nivel L = nivel del marco):
      L     : icono de clase y fondos
      L + 1 : barras de vida y poder, enfriamiento del icono de clase
      L + 3 : "Art": predicción de sanación, escudos, marco decorativo, textos, calavera
]]

local ADDON_NAME, ns = ...
local C = ns.Compat
local MEDIA = C.MEDIA

local GetTime = GetTime
local UnitCastingInfo, UnitChannelInfo = UnitCastingInfo, UnitChannelInfo

------------------------------------------------------------------------
-- Barra de lanzamiento propia (sustituye a CastingBarMixin)
------------------------------------------------------------------------
local CastBar = {}
ns.CastBarMixin = CastBar

local COLOR_CAST    = { 1.0, 0.7, 0.0 }
local COLOR_CHANNEL = { 0.0, 1.0, 0.0 }
local COLOR_NONINT  = { 0.7, 0.7, 0.7 }
local COLOR_FAIL    = { 1.0, 0.0, 0.0 }
ns.CastColors = { cast = COLOR_CAST, channel = COLOR_CHANNEL, nonint = COLOR_NONINT, fail = COLOR_FAIL }

local CAST_EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}

function CastBar:SetUnit(unit)
    self.unit = unit
    self:UnregisterAllEvents()
    if unit then
        for _, e in ipairs(CAST_EVENTS) do C.SafeRegisterUnitEvent(self, e, unit) end
    end
end

-- Color y textura según el tipo de lanzamiento (el estilo moderno cambia la textura).
function CastBar:ApplyType(kind)
    self.castKind = kind
    local col = (kind == "fail" and COLOR_FAIL) or (kind == "nonint" and COLOR_NONINT)
        or (kind == "channel" and COLOR_CHANNEL) or COLOR_CAST
    if self.typeTextures and self.typeTextures[kind] then
        self:SetStatusBarTexture(self.typeTextures[kind])
        self:SetStatusBarColor(1, 1, 1, 1)
    else
        if self.customTexture then self:SetStatusBarTexture(self.customTexture) end
        self:SetStatusBarColor(col[1], col[2], col[3], 1)
    end
    if self.BorderShield then
        if kind == "nonint" and not self.hideShield then self.BorderShield:Show() else self.BorderShield:Hide() end
    end
end

function CastBar:StartCast(channel)
    local unit = self.unit
    local name, _, text, texture, startTime, endTime, _, notInterruptible
    if channel then
        name, _, text, texture, startTime, endTime, _, notInterruptible = UnitChannelInfo(unit)
    else
        local castID
        name, _, text, texture, startTime, endTime, _, castID, notInterruptible = UnitCastingInfo(unit)
    end
    if not name then
        self:Hide()
        return
    end
    self.interruptedBy = nil
    self.casting = not channel
    self.channeling = channel and true or false
    self.notInterruptible = notInterruptible and true or false
    self.startTime = startTime / 1000
    self.endTime = endTime / 1000
    self.maxValue = self.endTime - self.startTime
    self:SetMinMaxValues(0, self.maxValue)
    self.value = channel and (self.endTime - GetTime()) or (GetTime() - self.startTime)
    self:SetValue(self.value)
    if self.Icon then self.Icon:SetTexture(texture) end
    self.Text:SetText(text ~= "" and text or name)
    self:ApplyType(self.notInterruptible and "nonint" or (channel and "channel" or "cast"))
    if self.Spark then self.Spark:Show() end
    self.holdTime = nil
    self.fadeOut = nil
    self:SetAlpha(1)
    self:Show()
end

function CastBar:StopCast(interrupted, failed)
    if interrupted or failed then
        self.casting, self.channeling = nil, nil
        self:ApplyType("fail")
        self:SetValue(self.maxValue or 1)
        if self.Spark then self.Spark:Hide() end
        if not self.interruptedBy then
            self.Text:SetText(interrupted and (INTERRUPTED or "Interrumpido") or (FAILED or "Fallido"))
        end
        self.holdTime = GetTime() + 1
        self.fadeOut = true
        self:Show()
        return
    end
    self.casting, self.channeling = nil, nil
    -- Se oculta al momento para que se vea claro que ya no hay nada que cortar,
    -- salvo que un corte reciente esté mostrando quién lo hizo.
    if self.interruptedBy then
        self:Show()
    elseif not UnitCastingInfo(self.unit) and not UnitChannelInfo(self.unit) then
        self:Hide()
    end
end

function CastBar:OnEvent(event, unit)
    if unit ~= self.unit then return end
    if self.testMode then return end
    if event == "UNIT_SPELLCAST_START" then
        self:StartCast(false)
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        self:StartCast(true)
    elseif event == "UNIT_SPELLCAST_STOP" then
        if self.casting then self:StopCast() end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if self.channeling then self:StopCast() end
    elseif event == "UNIT_SPELLCAST_FAILED" then
        if self.casting then self:StopCast(false, true) end
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
        if self.casting or self.channeling then self:StopCast(true) end
    elseif event == "UNIT_SPELLCAST_DELAYED" then
        if self.casting then
            local name, _, _, _, startTime, endTime = UnitCastingInfo(unit)
            if name then
                self.startTime, self.endTime = startTime / 1000, endTime / 1000
                self.maxValue = self.endTime - self.startTime
                self:SetMinMaxValues(0, self.maxValue)
            end
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        if self.channeling then
            local name, _, _, _, startTime, endTime = UnitChannelInfo(unit)
            if name then
                self.startTime, self.endTime = startTime / 1000, endTime / 1000
                self.maxValue = self.endTime - self.startTime
                self:SetMinMaxValues(0, self.maxValue)
            end
        end
    elseif event == "UNIT_SPELLCAST_INTERRUPTIBLE" then
        self.notInterruptible = false
        if self.casting or self.channeling then self:ApplyType(self.channeling and "channel" or "cast") end
    elseif event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then
        self.notInterruptible = true
        if self.casting or self.channeling then self:ApplyType("nonint") end
    end
end

function CastBar:OnUpdate(elapsed)
    if self.testMode then return end
    local now = GetTime()
    if self.casting then
        self.value = now - self.startTime
        if self.value >= self.maxValue then
            self.value = self.maxValue
            self:StopCast()
        end
        self:SetValue(self.value)
    elseif self.channeling then
        self.value = self.endTime - now
        if self.value <= 0 then
            self.value = 0
            self:StopCast()
        end
        self:SetValue(self.value)
    elseif self.fadeOut then
        if self.holdTime and now < self.holdTime then return end
        local a = self:GetAlpha() - elapsed * 3
        if a <= 0 then
            self.fadeOut = nil
            self.interruptedBy = nil
            self:SetAlpha(1)
            self:Hide()
        else
            self:SetAlpha(a)
        end
        return
    end
    if self.Spark and self.maxValue and self.maxValue > 0 then
        local pct = self.value / self.maxValue
        self.Spark:ClearAllPoints()
        self.Spark:SetPoint("CENTER", self, "LEFT", self:GetWidth() * pct, 0)
    end
end

-- Muestra una barra fija para el modo de prueba.
function CastBar:ShowTest(name, icon, kind)
    self.testMode = true
    self.casting, self.channeling, self.fadeOut, self.holdTime = nil, nil, nil, nil
    self:SetMinMaxValues(0, 1)
    self:SetValue(0.6)
    if self.Icon then self.Icon:SetTexture(icon) end
    self.Text:SetText(name)
    self:ApplyType(kind)
    if self.Spark then
        self.Spark:ClearAllPoints()
        self.Spark:SetPoint("CENTER", self, "LEFT", self:GetWidth() * 0.6, 0)
        self.Spark:Show()
    end
    self:SetAlpha(1)
    self:Show()
end

function CastBar:ClearTest()
    self.testMode = nil
    self:Hide()
end

local function CreateCastBar(parent)
    local bar = C.CreateFrame("StatusBar", nil, parent)
    C.Mixin(bar, CastBar)
    bar:Hide()
    bar:EnableMouse(true)
    bar:SetMovable(true)
    bar:SetSize(100, 16)

    -- Primera región = fondo (otras partes del código la buscan con GetRegions)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    bg:SetColorTexture(0, 0, 0, 0.5)
    bar.Background0 = bg

    bar.BorderShield = bar:CreateTexture(nil, "ARTWORK")
    bar.BorderShield:SetTexture("Interface\\CastingBar\\UI-CastingBar-Arena-Shield")
    bar.BorderShield:SetSize(42, 42)
    bar.BorderShield:SetPoint("LEFT", bar, "LEFT", -25, 0)
    bar.BorderShield:Hide()

    bar.Text = bar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    bar.Text:SetAllPoints(bar)

    bar.Icon = bar:CreateTexture(nil, "ARTWORK")
    bar.Icon:SetSize(16, 16)
    bar.Icon:SetPoint("RIGHT", bar, "LEFT", -5, 0)

    bar.Spark = bar:CreateTexture(nil, "OVERLAY")
    bar.Spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    bar.Spark:SetBlendMode("ADD")
    bar.Spark:SetSize(16, 30)
    bar.Spark:SetPoint("CENTER")

    bar.Flash = bar:CreateTexture(nil, "OVERLAY")
    bar.Flash:Hide()

    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(COLOR_CAST[1], COLOR_CAST[2], COLOR_CAST[3])

    bar:SetScript("OnEvent", function(self, event, ...) self:OnEvent(event, ...) end)
    bar:SetScript("OnUpdate", function(self, elapsed) self:OnUpdate(elapsed) end)
    return bar
end

------------------------------------------------------------------------
-- Piezas pequeñas
------------------------------------------------------------------------
local function CreateCooldown(parent, reverse)
    local cd = C.CreateFrame("Cooldown", nil, parent, "CooldownFrameTemplate")
    cd:SetAllPoints(parent)
    if reverse then cd:SetReverse(true) end
    cd:Hide()
    return cd
end

local function CreateIconFrame(parent)
    local f = C.CreateFrame("Frame", nil, parent)
    f:EnableMouse(true)
    f:SetMovable(true)
    f.Texture = f:CreateTexture(nil, "OVERLAY", nil, 1)
    f.Texture:SetAllPoints(f)
    f.Cooldown = CreateCooldown(f)
    f.Cooldown.__uaPulseOn = true
    return f
end

local function CreateWidget(parent, texture, desaturated)
    local f = C.CreateFrame("Frame", nil, parent)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:Hide()
    f.Texture = f:CreateTexture(nil, "OVERLAY")
    f.Texture:SetAllPoints(f)
    if texture then f.Texture:SetTexture(texture) end
    if desaturated then f.Texture:SetDesaturated(true) end
    return f
end

local function CreateDRFrame(unitFrame)
    local f = C.CreateFrame("Frame", nil, unitFrame)
    f:SetSize(40, 40)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:Hide()
    f.severity = 1

    f.Icon = f:CreateTexture(nil, "ARTWORK")
    f.Icon:SetAllPoints(f)
    f.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    -- El borde va en un marco propio, por encima del icono y del barrido.
    f.Boverlay = C.CreateFrame("Frame", nil, f)
    f.Boverlay:SetAllPoints(f)
    f.Border = f.Boverlay:CreateTexture(nil, "OVERLAY")
    f.Border:SetTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    f.Border:SetAllPoints(f)

    f.Cooldown = CreateCooldown(f, true)
    f.Cooldown.parent = f
    f.Cooldown:HookScript("OnShow", function() unitFrame:UpdateDRPositions() end)
    f.Cooldown:HookScript("OnHide", function()
        f:Hide()
        f.severity = 1
        unitFrame:UpdateDRPositions()
    end)
    f.Boverlay:SetFrameLevel(f.Cooldown:GetFrameLevel() + 1)

    f.DRTextFrame = C.CreateFrame("Frame", nil, f)
    f.DRTextFrame:SetAllPoints(f)
    f.DRTextFrame:SetFrameStrata("HIGH")
    f.DRTextFrame.DRText = f.DRTextFrame:CreateFontString(nil, "OVERLAY")
    f.DRTextFrame.DRText:SetFont(MEDIA .. "UA_Narrow.ttf", 14, "OUTLINE")
    f.DRTextFrame.DRText:SetJustifyH("RIGHT")
    f.DRTextFrame.DRText:SetJustifyV("BOTTOM")
    f.DRTextFrame.DRText:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 4, -4)
    return f
end

------------------------------------------------------------------------
-- Marco de un enemigo
------------------------------------------------------------------------
local function CreateUnitFrame(container, id)
    local name = "UltimateArenasFrame" .. id
    local f = C.CreateFrame("Button", name, container, "SecureActionButtonTemplate")
    f:SetID(id)
    f:SetFrameStrata("MEDIUM")
    f:SetFrameLevel(3)
    f:Hide()
    f:SetSize(150, 40)
    local L = f:GetFrameLevel()

    -- Nivel L: icono de clase
    f.ClassIcon = f:CreateTexture(nil, "BORDER", nil, 1)
    f.ClassIconMask = C.NewMask(true)

    -- Barras (L + 1)
    f.HealthBar = C.CreateFrame("StatusBar", nil, f)
    f.HealthBar:SetFrameLevel(L + 1)
    f.HealthBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    f.PowerBar = C.CreateFrame("StatusBar", nil, f)
    f.PowerBar:SetFrameLevel(L + 1)
    f.PowerBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")

    f.ClassIconCooldown = CreateCooldown(f, true)
    f.ClassIconCooldown:ClearAllPoints()
    f.ClassIconCooldown:SetAllPoints(f.ClassIcon)
    f.ClassIconCooldown:SetFrameLevel(L + 1)

    -- Capa "Art" (L + 3): predicción, escudos, marco decorativo y textos
    local art = C.CreateFrame("Frame", nil, f)
    art:SetAllPoints(f)
    art:SetFrameLevel(L + 3)
    f.Art = art

    f.myHealPredictionBar = art:CreateTexture(nil, "BORDER", nil, 1)
    f.myHealPredictionBar:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    f.myHealPredictionBar:SetVertexColor(0, 0.827, 0.765, 0.6)
    f.otherHealPredictionBar = art:CreateTexture(nil, "BORDER", nil, 1)
    f.otherHealPredictionBar:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    f.otherHealPredictionBar:SetVertexColor(0, 0.631, 0.557, 0.6)
    f.totalAbsorbBar = art:CreateTexture(nil, "BORDER", nil, 1)
    f.totalAbsorbBar.fillTexture = "Interface\\RaidFrame\\Shield-Fill"
    f.healAbsorbBar = art:CreateTexture(nil, "ARTWORK", nil, 1)
    f.healAbsorbBar:SetTexture("Interface\\RaidFrame\\Shield-Fill")
    f.healAbsorbBar:SetVertexColor(0.8, 0.1, 0.1, 0.7)

    f.frameTexture = art:CreateTexture(nil, "ARTWORK", nil, 2)
    f.frameTexture:Hide()

    f.Name = art:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    -- Texto sobre la barra de poder: quién de tu equipo tiene seleccionado a este rival
    -- (lo rellena Modules/TargetInfo.lua; los diseños lo colocan como "SpecNameText").
    f.SpecNameText = art:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    f.SpecNameText:Hide()
    f.HealthText = art:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    f.PowerText = art:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    f.overAbsorbGlow = art:CreateTexture(nil, "ARTWORK", nil, 3)
    f.overAbsorbGlow:SetTexture("Interface\\RaidFrame\\Shield-Overshield")
    f.overAbsorbGlow:SetBlendMode("ADD")
    f.overAbsorbGlow:SetWidth(16)
    f.overHealAbsorbGlow = art:CreateTexture(nil, "ARTWORK", nil, 3)
    f.overHealAbsorbGlow:SetTexture("Interface\\RaidFrame\\Shield-Overshield")
    f.overHealAbsorbGlow:SetVertexColor(1, 0.2, 0.2)
    f.overHealAbsorbGlow:SetBlendMode("ADD")
    f.overHealAbsorbGlow:SetWidth(16)
    f.totalAbsorbBarOverlay = art:CreateTexture(nil, "ARTWORK", nil, 3)
    f.totalAbsorbBarOverlay:SetTexture("Interface\\RaidFrame\\Shield-Overlay", true, true)
    f.totalAbsorbBarOverlay.tileSize = 32

    f.DeathIcon = art:CreateTexture(nil, "OVERLAY", nil, 7)
    f.DeathIcon:SetAtlas("DeathIcon")
    f.DeathIcon:Hide()
    f.AuraStacks = art:CreateFontString(nil, "OVERLAY", "SystemFont_Shadow_Small2")
    f.DispelStacks = art:CreateFontString(nil, "OVERLAY", "SystemFont_Shadow_Small2")

    -- Barra de lanzamiento
    f.CastBar = CreateCastBar(f)

    -- Nombres en otros alfabetos: el texto revisa su fuente al cambiar
    ns.WatchNameFont(f.Name, true)
    ns.WatchNameFont(f.SpecNameText, true)
    ns.WatchNameFont(f.CastBar.Text, false)

    -- Icono de especialización
    f.SpecIcon = C.CreateFrame("Frame", nil, f)
    f.SpecIcon:SetFrameLevel(8)
    f.SpecIcon:EnableMouse(true)
    f.SpecIcon:SetMovable(true)
    f.SpecIcon.Texture = f.SpecIcon:CreateTexture(nil, "ARTWORK", nil, 2)
    f.SpecIcon.Texture:SetAllPoints(f.SpecIcon)
    f.SpecIcon.Mask = C.NewMask(true)

    -- Indicadores
    local wo = C.CreateFrame("Frame", nil, f)
    wo:SetAllPoints(f)
    wo:SetFrameLevel(10)
    f.WidgetOverlay = wo
    wo.targetIndicator = CreateWidget(wo)
    wo.targetIndicator.Texture:SetAtlas("TargetCrosshairs")
    wo.focusIndicator = CreateWidget(wo, MEDIA .. "Waypoint-MapPin-Untracked")
    wo.combatIndicator = CreateWidget(wo)
    wo.combatIndicator.Texture:SetAtlas("Food")
    wo.partyTarget1 = CreateWidget(wo, MEDIA .. "GM-icon-headCount", true)
    wo.partyTarget2 = CreateWidget(wo, MEDIA .. "GM-icon-headCount", true)

    -- Abalorio, racial y disipación
    f.Trinket = CreateIconFrame(f)
    f.Racial = CreateIconFrame(f)
    f.Dispel = CreateIconFrame(f)

    -- Rendimientos decrecientes
    for _, category in ipairs(UAMixin.drCategories) do
        f[category] = CreateDRFrame(f)
    end

    C.Mixin(f, UAFrameMixin)
    f:SetScript("OnEvent", function(self, event, ...) self:OnEvent(event, ...) end)
    f:SetScript("OnEnter", function(self) self:OnEnter() end)
    f:SetScript("OnLeave", function(self) self:OnLeave() end)
    return f
end

------------------------------------------------------------------------
-- Contenedor
------------------------------------------------------------------------
function ns:CreateFrames()
    local container = C.CreateFrame("Frame", "UltimateArenas", UIParent)
    container:SetSize(1, 1)
    container:SetMovable(true)
    container:SetPoint("CENTER")
    C.Mixin(container, UAMixin)

    for i = 1, UAMixin.maxArenaOpponents do
        local f = CreateUnitFrame(container, i)
        container["arena" .. i] = f
        if i == 1 then f:SetPoint("CENTER", container, "CENTER") end
    end

    container:SetScript("OnEvent", function(self, event, ...) self:OnEvent(event, ...) end)
    for i = 1, UAMixin.maxArenaOpponents do
        container["arena" .. i]:OnLoad()
    end
    container:OnLoad()
    return container
end
