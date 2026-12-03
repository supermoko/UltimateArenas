--[[
    UltimateArenas - Core.lua
    Marcos de arena mejorados para World of Warcraft 5.4.8 (Mists of Pandaria).
    Contenedor (UAMixin) y lógica de cada marco enemigo (UAFrameMixin).
]]

local ADDON_NAME, ns = ...
local Compat = ns.Compat
local L = ns.L

UAMixin = {}
UAFrameMixin = {}

local isRetail = false
UAMixin.isRetail = false

UAMixin.layouts = {}
UAMixin.defaultSettings = {
    profile = {
        currentLayout = "Gladiuish",
        classColors = true,
        showNames = true,
        hidePowerText = true,
        showDecimalsDR = true,
        showDecimalsClassIcon = true,
        decimalThreshold = 6,
        forceShowTrinketOnHuman = true,
        darkModeValue = 0.2,
        desaturateTrinketCD = true,
        desaturateDispelCD = true,
        darkModeDesaturate = true,
        statusText = {
            alwaysShow = true,
            formatNumbers = true,
        },
        layoutSettings = {},
        invertClassIconCooldown = true,
        nameFont = {
            mode = "auto",          -- "auto", "layout" o "custom"
            font = "UA Narrow (DejaVu)",
        },
        timers = {
            enabled = true,
            colors = true,
            soonScale = true,
            mmss = true,
            pulse = true,
        },
    }
}

UAMixin.playerClass = select(2, UnitClass("player"))
UAMixin.maxArenaOpponents = 5
UAMixin.noTrinketTexture = "Interface\\Icons\\INV_Pet_ExitBattle"
UAMixin.trinketTexture = "Interface\\Icons\\INV_Jewelry_TrinketPVP_02"
UAMixin.trinketID = 42292
UAMixin.pFont = "Interface\\AddOns\\UltimateArenas\\Media\\Prototype.ttf"
local LSM = LibStub("LibSharedMedia-3.0")
local decimalThreshold = 6
LSM:Register("statusbar", "Blizzard RetailBar", [[Interface\AddOns\UltimateArenas\Media\BlizzardRetailBar]])
LSM:Register("statusbar", "UA Default", [[Interface\AddOns\UltimateArenas\Media\UA_Default]])
LSM:Register("statusbar", "UA Stripes", [[Interface\AddOns\UltimateArenas\Media\UA_Stripes]])
LSM:Register("statusbar", "UA Stripes 2", [[Interface\AddOns\UltimateArenas\Media\UA_Stripes2]])
LSM:Register("font", "Prototype", "Interface\\AddOns\\UltimateArenas\\Media\\Prototype.ttf", LSM.LOCALE_BIT_western + LSM.LOCALE_BIT_ruRU)
LSM:Register("font", "PT Sans Narrow Bold", "Interface\\AddOns\\UltimateArenas\\Media\\PTSansNarrow-Bold.ttf", LSM.LOCALE_BIT_western + LSM.LOCALE_BIT_ruRU)
LSM:Register("font", "UA Narrow (DejaVu)", "Interface\\AddOns\\UltimateArenas\\Media\\UA_Narrow.ttf", LSM.LOCALE_BIT_western + LSM.LOCALE_BIT_ruRU)
-- v1.0.0.13: el nombre antiguo se conserva para los perfiles guardados; ahora usa la fuente propia del juego.
LSM:Register("font", "Arial Narrow (UA)", [[Fonts\ARIALN.TTF]], LSM.LOCALE_BIT_western + LSM.LOCALE_BIT_ruRU)
local GetSpellTexture = Compat.GetSpellTexture
local stealthAlpha = 0.4

-- Nombres de especialización sanadora usados por el modo de prueba (internos, en inglés)
local healerSpecNames = {
    ["Discipline"] = true,
    ["Restoration"] = true,
    ["Mistweaver"] = true,
    ["Holy"] = true,
}

local classPowerType = {
    WARRIOR = "RAGE",
    ROGUE = "ENERGY",
    DRUID = "MANA",
    PALADIN = "MANA",
    HUNTER = "FOCUS",
    DEATHKNIGHT = "RUNIC_POWER",
    SHAMAN = "MANA",
    MAGE = "MANA",
    WARLOCK = "MANA",
    PRIEST = "MANA",
    MONK = "ENERGY",
}

function UAMixin:Print(fmt, ...)
    local prefix = "|cff66ccffUltimateArenas|r:"
    if select("#", ...) > 0 then
        print(prefix, string.format(fmt, ...))
    else
        print(prefix, fmt)
    end
end

function UAMixin:FontValues()
    local t, keys = {}, {}
    for k in pairs(LSM:HashTable(LSM.MediaType.FONT)) do keys[#keys+1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do t[k] = k end
    return t
end

function UAMixin:FontOutlineValues()
    return {
        [""] = L["OUTLINE_NONE"],
        ["OUTLINE"] = L["OUTLINE_NORMAL"],
        ["THICKOUTLINE"] = L["OUTLINE_THICK"],
    }
end

-- Iconos de clase (texturas "virtuales" que resuelve Compat.lua)
UAMixin.classIcons = {
    ["DRUID"] = "class:DRUID",
    ["HUNTER"] = "class:HUNTER",
    ["MAGE"] = "class:MAGE",
    ["MONK"] = "class:MONK",
    ["PALADIN"] = "class:PALADIN",
    ["PRIEST"] = "class:PRIEST",
    ["ROGUE"] = "class:ROGUE",
    ["SHAMAN"] = "class:SHAMAN",
    ["WARLOCK"] = "class:WARLOCK",
    ["WARRIOR"] = "class:WARRIOR",
    ["DEATHKNIGHT"] = "class:DEATHKNIGHT",
}

UAMixin.healerSpecIDs = {
    [65] = true,    -- Paladín Sagrado
    [105] = true,   -- Druida Restauración
    [256] = true,   -- Sacerdote Disciplina
    [257] = true,   -- Sacerdote Sagrado
    [264] = true,   -- Chamán Restauración
    [270] = true,   -- Monje Tejedor de niebla
}

-- Hechizos cuyo efecto no informa de su duración en 5.4.8: lanzamiento -> aura
local castToAuraMap = {
    [76577] = 88611, -- Bomba de humo
    [62618] = 81782, -- Palabra de poder: Barrera
    [8177]  = 8178,  -- Tótem de derribo
}
UAMixin.nonDurationAuras = {
    [88611] = { duration = 5,  helpful = false }, -- Bomba de humo
    [81782] = { duration = 10, helpful = true },  -- Palabra de poder: Barrera
    [8178]  = { duration = 15, helpful = true },  -- Tótem de derribo
}

UAMixin.activeNonDurationAuras = {}

local UnitGUID = UnitGUID
local GetTime = GetTime
local UnitHealthMax = UnitHealthMax
local UnitHealth = UnitHealth
local UnitPowerMax = UnitPowerMax
local UnitPower = UnitPower
local UnitPowerType = UnitPowerType
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local GetSpellName = Compat.GetSpellName
local testActive
local masqueOn
local TestTitle
local feignDeathID = 5384
local FEIGN_DEATH = GetSpellName(feignDeathID) -- Nombre localizado de Fingir muerte

local db
local blizzFrame
local changedParent

-- Oculta los marcos de arena de Blizzard mientras estás en arena.
local function UpdateBlizzVisibility(instanceType)
    if InCombatLockdown() then return end
    if not instanceType then
        instanceType = select(2, IsInInstance())
    end
    local prepFrame = _G["ArenaPrepFrames"]
    local enemyFrame = _G["ArenaEnemyFrames"]

    if (not blizzFrame) then
        blizzFrame = CreateFrame("Frame")
        blizzFrame:Hide()
    end

    if instanceType == "arena" and not (db and db.profile.keepBlizzardFrames) and ns:IsEnabled() then
        if prepFrame then
            prepFrame:SetParent(blizzFrame)
            changedParent = true
        end
        if enemyFrame then
            enemyFrame:SetParent(blizzFrame)
            changedParent = true
        end
    else
        if changedParent then
            if prepFrame then
                prepFrame:SetParent(UIParent)
            end
            if enemyFrame then
                enemyFrame:SetParent(UIParent)
            end
            changedParent = nil
        end
    end
end
UAMixin.UpdateBlizzVisibility = function() UpdateBlizzVisibility() end


function UAMixin:CheckClassStacking()
    local classCount = {}
    local classHasHealer = {}

    -- Count all players by class and track which classes have healers
    for i = 1, self.maxArenaOpponents do
        local frame = _G["UltimateArenasFrame"..i]
        if frame.class then
            classCount[frame.class] = (classCount[frame.class] or 0) + 1
            if frame.isHealer then
                classHasHealer[frame.class] = true
            end
        end
    end

    -- Check if any class has multiple players AND at least one healer
    for class, count in pairs(classCount) do
        if count > 1 and classHasHealer[class] then
            return true
        end
    end

    return false
end


local function captureFont(fs)
    if not fs or not fs.GetFont then return nil end
    local path, size, flags = fs:GetFont()
    if not path then return nil end
    return { path, size, flags }
end
local function applyFont(fs, fontTbl)
    if fs and fontTbl and fontTbl[1] then
        fs:SetFont(fontTbl[1], fontTbl[2], fontTbl[3])
    end
end

function UAMixin:UpdateFonts()
    local fontCfg  = db.profile.layoutSettings[db.profile.currentLayout]
    if not fontCfg.changeFont then
        local og = UAMixin.ogFonts
        if og then
            for i = 1, UAMixin.maxArenaOpponents do
                local f = _G["UltimateArenasFrame"..i]
                if f then
                    applyFont(f.Name,        og.Name)
                    applyFont(f.HealthText,  og.HealthText)
                    applyFont(f.SpecNameText, og.SpecNameText)
                    applyFont(f.PowerText,   og.PowerText)
                    applyFont(f.CastBar and f.CastBar.Text, og.CastBarText)
                    local fontName, s, o = f.CastBar.Text:GetFont()
                    f.CastBar.Text:SetFont(fontName, s, "OUTLINE")
                end
            end
            UAMixin.ogFonts = nil
        else
            for i = 1, UAMixin.maxArenaOpponents do
                local f = _G["UltimateArenasFrame"..i]
                if f then
                    local fontName, s, o = f.CastBar.Text:GetFont()
                    f.CastBar.Text:SetFont(fontName, s, "OUTLINE")
                end
            end
        end
        return
    end
    local frameKey = fontCfg.frameFont
    local cdKey    = fontCfg.cdFont

    local frameFontPath = frameKey and LSM:Fetch(LSM.MediaType.FONT, frameKey) or nil
    --local cdFontPath    = cdKey   and LSM:Fetch(LSM.MediaType.FONT, cdKey)   or nil

    local size    = fontCfg.size or 10
    local outline = fontCfg.fontOutline
    if outline == nil then
        outline = "OUTLINE"
    end

    local function setFont(fs, path)
        if fs and path and fs.SetFont then
            local _, s = fs:GetFont()
            fs:SetFont(path, size, outline)
            if outline ~= "OUTLINE" and outline ~= "THICKOUTLINE" then
                fs:SetShadowOffset(1, -1)
            else
                fs:SetShadowOffset(0, 0)
            end
        end
    end

    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena"..i]
        if not frame or not frame.HealthBar then return end

        if frameFontPath then
            if not UAMixin.ogFonts then
                UAMixin.ogFonts = {
                    Name        = captureFont(frame.Name),
                    HealthText  = captureFont(frame.HealthText),
                    SpecNameText = captureFont(frame.SpecNameText),
                    PowerText   = captureFont(frame.PowerText),
                    CastBarText = captureFont(frame.CastBar and frame.CastBar.Text),
                }
            end
            setFont(frame.Name, frameFontPath)
            setFont(frame.HealthText, frameFontPath)
            setFont(frame.SpecNameText, frameFontPath)
            setFont(frame.PowerText,  frameFontPath)
            setFont(frame.CastBar.Text,   frameFontPath)
        end
    end
end

function UAMixin:UpdateTextures()
    if not db then return end

    local layout = db.profile.layoutSettings[db.profile.currentLayout]
    local texKeys = layout.textures or {
        generalStatusBarTexture   = "UA Default",
        healStatusBarTexture      = "UA Stripes",
        castbarStatusBarTexture   = "UA Default",
    }

    local castTexture = LSM:Fetch(LSM.MediaType.STATUSBAR, texKeys.castbarStatusBarTexture)
    local dpsTexture     = LSM:Fetch(LSM.MediaType.STATUSBAR, texKeys.generalStatusBarTexture)
    local healerTexture = LSM:Fetch(LSM.MediaType.STATUSBAR, texKeys.healStatusBarTexture)
    local modernCastbars            = layout.castBar.useModernCastbars
    local keepDefaultModernTextures = layout.castBar.keepDefaultModernTextures
    local classStacking = self:CheckClassStacking()

    -- Store castTexture and keepDefaultTextures for use in ModernCastbar hooks
    self.castTexture = castTexture
    self.keepDefaultModernTextures = keepDefaultModernTextures

    for i = 1, self.maxArenaOpponents do
        local frame = _G["UltimateArenasFrame" .. i]
        local textureToUse = dpsTexture

        if frame.isHealer then
            if layout.retextureHealerClassStackOnly then
                if classStacking then
                    textureToUse = healerTexture
                end
            else
                textureToUse = healerTexture
            end
        end

        frame.HealthBar:SetStatusBarTexture(textureToUse)
        frame.PowerBar:SetStatusBarTexture(dpsTexture)

        frame.CastBar.customTexture = castTexture
        if modernCastbars and keepDefaultModernTextures then
            frame.CastBar.typeTextures = UAMixin.modernCastTextures
        else
            frame.CastBar.typeTextures = nil
        end
        frame.CastBar:ApplyType(frame.CastBar.castKind or "cast")

        if db.profile.currentLayout == "BlizzRetail" then
            frame.PowerBar:GetStatusBarTexture():SetDrawLayer("BACKGROUND", 2)
        end
    end
end

function UAFrameMixin:UpdateCombatStatus(unit)
    local widgetSettings = db and db.profile.layoutSettings[db.profile.currentLayout].widgets
    if not widgetSettings or not widgetSettings.combatIndicator or not widgetSettings.combatIndicator.enabled then
        self.WidgetOverlay.combatIndicator:Hide()
        return
    end
    self.WidgetOverlay.combatIndicator:SetShown((unit and not UnitAffectingCombat(unit) and not self.DeathIcon:IsShown()))
end

function UAFrameMixin:UpdateTarget(unit)
    local widgetSettings = db and db.profile.layoutSettings[db.profile.currentLayout].widgets
    if not widgetSettings or not widgetSettings.targetIndicator or not widgetSettings.targetIndicator.enabled then
        self.WidgetOverlay.targetIndicator:Hide()
        return
    end
    self.WidgetOverlay.targetIndicator:SetShown((unit and UnitIsUnit(unit, "target")))
end

function UAFrameMixin:UpdateFocus(unit)
    local widgetSettings = db and db.profile.layoutSettings[db.profile.currentLayout].widgets
    if not widgetSettings or not widgetSettings.focusIndicator or not widgetSettings.focusIndicator.enabled then
        self.WidgetOverlay.focusIndicator:Hide()
        return
    end
    self.WidgetOverlay.focusIndicator:SetShown((unit and UnitIsUnit(unit, "focus")))
end

function UAFrameMixin:UpdatePartyTargets(unit)
    local wo = self.WidgetOverlay
    wo.partyTarget2:Hide()
    local widgetSettings = db and db.profile.layoutSettings[db.profile.currentLayout].widgets
    if not ns.WidgetIcons or not widgetSettings or not widgetSettings.partyTargetIndicators or not widgetSettings.partyTargetIndicators.enabled then
        wo.partyTarget1:Hide()
        return
    end
    if self.testMode then return end
    if not unit or not UnitExists(unit) then
        wo.partyTarget1:Hide()
        return
    end
    -- Contador: cuántos de tu equipo tienen a este rival de objetivo
    ns.WidgetIcons:ShowCounter(self, ns.WidgetIcons:CountTargeting(unit))
end

-- Predicción de sanación y escudos (versión propia: 5.4.8 no tiene las plantillas modernas).
local function PlaceFill(tex, bar, anchorX, width, height)
    if width <= 0 then
        tex:Hide()
        return anchorX
    end
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", bar, "TOPLEFT", anchorX, 0)
    tex:SetSize(width, height)
    tex:Show()
    return anchorX + width
end

function UAFrameMixin:UpdateHealPrediction()
    local bar = self.healthbar or self.HealthBar
    if not bar or not self.unit then return end
    local _, maxHealth = bar:GetMinMaxValues()
    local health = bar:GetValue()
    local w, h = bar:GetWidth(), bar:GetHeight()
    if not maxHealth or maxHealth <= 0 or not w or w <= 0 or self.testMode then
        self.myHealPredictionBar:Hide()
        self.otherHealPredictionBar:Hide()
        self.healAbsorbBar:Hide()
        self.overHealAbsorbGlow:Hide()
        return
    end

    local myIncoming = UnitGetIncomingHeals(self.unit, "player") or 0
    local allIncoming = UnitGetIncomingHeals(self.unit) or 0
    local healAbsorb = (UnitGetTotalHealAbsorbs and UnitGetTotalHealAbsorbs(self.unit)) or 0
    if health < healAbsorb then
        self.overHealAbsorbGlow:ClearAllPoints()
        self.overHealAbsorbGlow:SetPoint("BOTTOMRIGHT", bar, "BOTTOMLEFT", 7, 0)
        self.overHealAbsorbGlow:SetPoint("TOPRIGHT", bar, "TOPLEFT", 7, 0)
        self.overHealAbsorbGlow:Show()
        healAbsorb = health
    else
        self.overHealAbsorbGlow:Hide()
    end

    if health + allIncoming > maxHealth then allIncoming = maxHealth - health end
    if allIncoming < 0 then allIncoming = 0 end
    if myIncoming > allIncoming then myIncoming = allIncoming end
    local otherIncoming = allIncoming - myIncoming

    local px = w / maxHealth
    local healthEnd = health * px

    -- Absorción de sanación: se dibuja sobre el final de la vida actual
    if healAbsorb > 0 then
        self.healAbsorbBar:ClearAllPoints()
        self.healAbsorbBar:SetPoint("TOPRIGHT", bar, "TOPLEFT", healthEnd, 0)
        self.healAbsorbBar:SetSize(healAbsorb * px, h)
        self.healAbsorbBar:Show()
    else
        self.healAbsorbBar:Hide()
    end

    local x = healthEnd
    x = PlaceFill(self.myHealPredictionBar, bar, x, myIncoming * px, h)
    PlaceFill(self.otherHealPredictionBar, bar, x, otherIncoming * px, h)
end

local ABSORB_GLOW_ALPHA = 0.6
local ABSORB_GLOW_OFFSET = -5
function UAFrameMixin:UpdateAbsorb()
    local healthBar = self.healthbar or self.HealthBar
    if not healthBar then return end

    local absorbBar = self.totalAbsorbBar
    local absorbOverlay = self.totalAbsorbBarOverlay
    local glow = self.overAbsorbGlow
    if not absorbBar or not absorbOverlay then return end

    local _, maxHealth = healthBar:GetMinMaxValues()
    local currentHealth = healthBar:GetValue()
    if not maxHealth or maxHealth <= 0 or not self.unit or self.testMode then
        absorbBar:Hide(); absorbOverlay:Hide(); glow:Hide()
        return
    end

    local totalAbsorb = (UnitGetTotalAbsorbs and UnitGetTotalAbsorbs(self.unit)) or 0
    if totalAbsorb > maxHealth then totalAbsorb = maxHealth end

    local isOverAbsorb = currentHealth + totalAbsorb > maxHealth

    local healthWidth = healthBar:GetWidth()
    local healthHeight = healthBar:GetHeight()

    local absorbWidth = totalAbsorb / maxHealth * healthWidth
    local missingHealthWidth = (maxHealth - currentHealth) / maxHealth * healthWidth
    local absorbBarWidth = math.min(absorbWidth, missingHealthWidth)

    -- La barra de escudo solo ocupa la vida que falta
    if absorbBarWidth > 0 then
        absorbBar:ClearAllPoints()
        absorbBar:SetPoint("TOPLEFT", healthBar, "TOPLEFT", currentHealth / maxHealth * healthWidth, 0)
        absorbBar:SetWidth(absorbBarWidth)
        absorbBar:SetHeight(healthHeight)
        absorbBar:Show()
    else
        absorbBar:Hide()
    end

    -- Rayado sobre todo el escudo (si sobra, se pinta encima de la vida)
    if absorbWidth > 0 then
        absorbOverlay:ClearAllPoints()
        if isOverAbsorb then
            absorbOverlay:SetPoint("TOPRIGHT", healthBar, "TOPRIGHT", 0, 0)
            absorbOverlay:SetPoint("BOTTOMRIGHT", healthBar, "BOTTOMRIGHT", 0, 0)
        else
            absorbOverlay:SetPoint("TOPRIGHT", absorbBar, "TOPRIGHT", 0, 0)
            absorbOverlay:SetPoint("BOTTOMRIGHT", absorbBar, "BOTTOMRIGHT", 0, 0)
        end
        absorbOverlay:SetWidth(absorbWidth)
        absorbOverlay:SetHeight(healthHeight)

        if absorbOverlay.tileSize then
            absorbOverlay:SetTexCoord(1 - (absorbWidth / absorbOverlay.tileSize), 1, 0, healthHeight / absorbOverlay.tileSize)
        end

        absorbOverlay:Show()
    else
        absorbOverlay:Hide()
    end

    glow:ClearAllPoints()
    if isOverAbsorb and absorbWidth > 0 then
        glow:SetPoint("TOPLEFT", absorbOverlay, "TOPLEFT", ABSORB_GLOW_OFFSET, 0)
        glow:SetPoint("BOTTOMLEFT", absorbOverlay, "BOTTOMLEFT", ABSORB_GLOW_OFFSET, 0)
        glow:SetAlpha(ABSORB_GLOW_ALPHA)
        glow:Show()
    else
        glow:Hide()
    end
end

function UAMixin:HandleArenaStart()
    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]
        if frame:IsShown() then break end
        if UnitExists("arena"..i) then
            frame:UpdateVisible()
            frame:UpdatePlayer("seen")
        end
    end
    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]
        if not UnitIsVisible("arena"..i) then
            frame:SetAlpha(stealthAlpha)
        end
    end
end

local matchStartedMessages = {
    ["The Arena battle has begun!"] = true, -- inglés
    ["¡La batalla en arena ha comenzado!"] = true, -- esES / esMX
    ["¡La batalla en la arena ha comenzado!"] = true, -- esES / esMX (variante)
    ["¡La batalla de arena ha comenzado!"] = true, -- esES / esMX (variante)
    ["A batalha na Arena começou!"] = true, -- ptBR
    ["Der Arenakampf hat begonnen!"] = true, -- deDE
    ["Le combat d'arène commence\194\160!"] = true, -- frFR
    ["Бой начался!"] = true, -- ruRU
    ["투기장 전투가 시작되었습니다!"] = true, -- koKR
    ["竞技场战斗开始了！"] = true, -- zhCN
    ["竞技场的战斗开始了！"] = true, -- zhCN
    ["競技場戰鬥開始了！"] = true, -- zhTW
}

local function IsMatchStartedMessage(msg)
    return matchStartedMessages[msg]
end

-- Contenedor
function UAMixin:OnLoad()
    self:RegisterEvent("PLAYER_LOGIN")
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    self:RegisterEvent("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
    self:RegisterEvent("ADDON_LOADED")
end

local combatEvents = {
    ["SPELL_CAST_SUCCESS"] = true,
    ["SPELL_AURA_APPLIED"] = true,
    ["SPELL_INTERRUPT"] = true,
    ["SPELL_AURA_REMOVED"] = true,
    ["SPELL_AURA_BROKEN"] = true,
    ["SPELL_AURA_BROKEN_SPELL"] = true,
    ["SPELL_AURA_REFRESH"] = true,
    ["SPELL_DISPEL"] = true,
}

local COMBATLOG_PLAYER = COMBATLOG_OBJECT_TYPE_PLAYER or 0x00000400

function UAMixin:OnCombatLog(...)
    -- 5.4.8: los datos del registro de combate llegan como argumentos del evento
    local _, combatEvent, _, sourceGUID, sourceName, sourceFlags, _, destGUID, _, _, _, spellID, _, _, auraType = ...
    if not combatEvents[combatEvent] then return end
    if combatEvent == "SPELL_AURA_BROKEN_SPELL" then combatEvent = "SPELL_AURA_BROKEN" end

    if combatEvent == "SPELL_CAST_SUCCESS" or combatEvent == "SPELL_AURA_APPLIED" then

        -- Auras sin duración
        if castToAuraMap[spellID] and combatEvent == "SPELL_CAST_SUCCESS" then
            local auraID = castToAuraMap[spellID]
            UAMixin.activeNonDurationAuras[auraID] = GetTime()

            for i = 1, UAMixin.maxArenaOpponents do
                self["arena" .. i]:FindAura()
            end

            Compat.After(UAMixin.nonDurationAuras[auraID].duration, function()
                UAMixin.activeNonDurationAuras[auraID] = nil
            end)
        end

        -- Raciales y abalorio (respaldo por si el evento de la unidad no llegó)
        if combatEvent == "SPELL_CAST_SUCCESS" and (UAMixin.racialSpells[spellID] or UAMixin.trinketSpells[spellID]) then
            for i = 1, UAMixin.maxArenaOpponents do
                if (sourceGUID == UnitGUID("arena" .. i)) then
                    self["arena" .. i]:OnSpellUsed(spellID)
                end
            end
        end
    end

    -- Disipaciones
    if combatEvent == "SPELL_DISPEL" then
        if UAMixin.dispelData[spellID] and db.profile.showDispels then
            for i = 1, UAMixin.maxArenaOpponents do
                local ArenaFrame = self["arena" .. i]
                local arenaGUID = UnitGUID("arena" .. i)
                local petGUID = UnitGUID("arena" .. i .. "pet")
                -- Lanzada por el jugador de arena o por su mascota (Singe Magic)
                if sourceGUID == arenaGUID or (sourceGUID == petGUID and UAMixin.dispelData[spellID].pet) then
                    ArenaFrame:FindDispel(spellID)
                    break
                end
            end
        end
    end

    -- Rendimientos decrecientes
    if UAMixin.drList[spellID] then
        for i = 1, UAMixin.maxArenaOpponents do
            if (destGUID == UnitGUID("arena" .. i) and (auraType == "DEBUFF")) then
                self["arena" .. i]:FindDR(combatEvent, spellID)
                break
            end
        end
    end

    -- Cortes
    if UAMixin.interruptList[spellID] and combatEvent == "SPELL_INTERRUPT" then
        for i = 1, UAMixin.maxArenaOpponents do
            if (destGUID == UnitGUID("arena" .. i)) then
                local ArenaFrame = self["arena" .. i]
                ArenaFrame:FindInterrupt(combatEvent, spellID)
                local castBar = ArenaFrame.CastBar

                if sourceName then
                    local name = strsplit("-", sourceName)
                    local colorStr = "ffFFFFFF"

                    if sourceFlags and bit.band(sourceFlags, COMBATLOG_PLAYER) > 0 then
                        local _, englishClass = GetPlayerInfoByGUID(sourceGUID)
                        if englishClass then
                            colorStr = Compat.ClassColorStr(englishClass)
                        end
                    end

                    local interruptedByName = string.format("|c%s[%s]|r", colorStr, name)
                    castBar.interruptedBy = interruptedByName
                    castBar.Text:SetText(interruptedByName)
                    castBar:ApplyType("fail")
                    castBar.holdTime = GetTime() + 1
                    castBar.fadeOut = true
                    castBar:SetAlpha(1)
                    castBar:Show()
                    Compat.After(1, function()
                        castBar.interruptedBy = nil
                    end)
                end
                break
            end
        end
    end
end

function UAMixin:OnEvent(event, ...)
    if (event == "COMBAT_LOG_EVENT_UNFILTERED") then
        self:OnCombatLog(...)
    elseif (event == "PLAYER_LOGIN") then
        self:Initialize()
        self:UpdatePlayerSpec()
        self:SetupGrayTrinket()
        self:AddMasqueSupport()
        self:SetupCustomCD()
        ns:BuildOptions()
        self:UnregisterEvent("PLAYER_LOGIN")
    elseif (event == "ADDON_LOADED") then
        local name = ...
        if name == "Blizzard_ArenaUI" then
            UpdateBlizzVisibility()
        end
    elseif (event == "PLAYER_ENTERING_WORLD") then
        local _, instanceType = IsInInstance()
        UpdateBlizzVisibility(instanceType)
        self:SetMouseState(true)

        if (instanceType == "arena") then
            self:UpdatePlayerSpec()
            self:ResetDetectedDispels()
            self:ClearTestMode()
            self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
            self:RegisterEvent("CHAT_MSG_BG_SYSTEM_NEUTRAL")
        else
            self:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
            self:UnregisterEvent("CHAT_MSG_BG_SYSTEM_NEUTRAL")
        end
    elseif event == "CHAT_MSG_BG_SYSTEM_NEUTRAL" then
        local msg = ...
        if IsMatchStartedMessage(msg) then
            Compat.After(0.5, function()
                self:HandleArenaStart()
            end)
        end
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
        self:UpdatePlayerSpec()
    elseif event == "ARENA_PREP_OPPONENT_SPECIALIZATIONS" then
        self:ResetDetectedDispels()
    end
end

-- Quita el modo de prueba (al entrar en arena o al pulsar "Ocultar").
function UAMixin:ClearTestMode()
    if TestTitle then TestTitle:Hide() end
    if ns.Alerts and ns.Alerts:IsMoving() then ns.Alerts:SetMoving(false) end
    if ns.TargetInfo then ns.TargetInfo:Clear() end
    testActive = nil
    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]
        frame.tempName = nil
        frame.tempSpecName = nil
        frame.tempClass = nil
        frame.tempSpecIcon = nil
        frame.isHealer = nil
        frame.testMode = nil
        frame:HideEnemyCC()
        frame.CastBar:ClearTest()
    end
end

function UAMixin:HideTest()
    if InCombatLockdown() then return end
    local _, instanceType = IsInInstance()
    if instanceType == "arena" then return end
    self:ClearTestMode()
    for i = 1, UAMixin.maxArenaOpponents do
        self["arena" .. i]:Hide()
    end
    if ns.RefreshOptions then ns:RefreshOptions() end
end

function UAMixin:IsTestShown()
    return self.arena1 and self.arena1:IsShown() and select(2, IsInInstance()) ~= "arena"
end

function UAMixin:UpdatePlayerSpec()
    local currentSpec = GetSpecialization and GetSpecialization()
    if currentSpec and currentSpec > 0 then
        local specID, specName = GetSpecializationInfo(currentSpec)
        if specID and specID > 0 and specName then
            UAMixin.playerSpecID = specID
            UAMixin.playerSpecName = specName
            if ns.RefreshOptions then ns:RefreshOptions() end
        end
    end
end

function UAMixin:Initialize()
    if (db) then return end
    self.db = ns:InitDB(self.defaultSettings)
    db = self.db
    ns.db = db
    self:UpdateCleanups(db)
    self:UpdateDRTimeSetting()
    self:UpdateDecimalThreshold()
    self:SetLayout(nil, db.profile.currentLayout)
end

-- Tras cambiar de perfil: la tabla del perfil activo es otra.
function UAMixin:OnProfileChanged()
    db = self.db
    ns.db = db
    self:UpdateCleanups(db)
    self:UpdateDRTimeSetting()
    self:UpdateDecimalThreshold()
    self:SetupCustomCD()
    self:RefreshConfig()
end

function UAMixin:RefreshConfig()
    self:SetLayout(nil, db.profile.currentLayout)
end

function UAMixin:UpdateCleanups(db)
    if not db then return end
    -- 1.0.0.5: el icono de función de sanador ya no existe (se ve el de la especialización)
    db.profile.replaceHealerIcon = nil
    -- Migrate old swapHumanTrinket setting to new swapRacialTrinket
    if db.profile.swapHumanTrinket ~= nil and db.profile.swapRacialTrinket == nil then
        db.profile.swapRacialTrinket = db.profile.swapHumanTrinket
        db.profile.swapHumanTrinket = nil
    end

    -- Migrate old global DR settings
    if db.profile.drSwipeOff ~= nil then
        -- Migrate drSwipeOff to disableDRSwipe
        if db.profile.disableDRSwipe == nil then
            db.profile.disableDRSwipe = db.profile.drSwipeOff
        end
        db.profile.drSwipeOff = nil
    end

    if db.profile.drTextOn ~= nil then
        local drTextOn = db.profile.drTextOn

        -- Apply drTextOn to all layouts as showDRText
        if db.profile.layoutSettings then
            for layoutName, layoutSettings in pairs(db.profile.layoutSettings) do
                if layoutSettings.dr then
                    -- Only set if the old setting was true (enabled)
                    if drTextOn == true and layoutSettings.dr.showDRText == nil then
                        layoutSettings.dr.showDRText = true
                    end
                end
            end
        end

        -- Remove old global setting
        db.profile.drTextOn = nil
    end

    -- Migrate old global disableDRBorder setting
    if db.profile.disableDRBorder ~= nil then
        local disableDRBorder = db.profile.disableDRBorder

        -- Apply disableDRBorder to all layouts as disableDRBorder
        if db.profile.layoutSettings then
            for layoutName, layoutSettings in pairs(db.profile.layoutSettings) do
                if layoutSettings.dr then
                    -- Only set if the old setting was true (enabled) and new setting doesn't exist
                    if disableDRBorder == true and layoutSettings.dr.disableDRBorder == nil then
                        layoutSettings.dr.disableDRBorder = true
                    end
                end
            end
        end

        -- Remove old global setting
        db.profile.disableDRBorder = nil
    end

    -- Migrate Pixelated layout to use thickPixelBorder setting
    if db.profile.layoutSettings and db.profile.layoutSettings.Pixelated then
        local pixelatedDR = db.profile.layoutSettings.Pixelated.dr
        if pixelatedDR and pixelatedDR.thickPixelBorder == nil then
            -- Enable thickPixelBorder for existing Pixelated layout users
            pixelatedDR.thickPixelBorder = true
        end
    end
end

function UAMixin:ApplyPrototypeFont(frame)
    local layout = db.profile.currentLayout
    local isProtoLayout = (layout == "Gladiuish" or layout == "Pixelated")
    local enable = isProtoLayout and not db.profile.layoutSettings[layout].changeFont

    if not enable and (not frame.changedFonts or next(frame.changedFonts) == nil) then
        return
    end

    if not frame.changedFonts then
        frame.changedFonts = {}
    end

    local function updateFont(obj, newSize, newFlags)
        if not obj then return end

        local currentFont, currentSize, currentFlags = obj:GetFont()

        if enable then
            -- Save original font only once
            if not frame.changedFonts[obj] then
                frame.changedFonts[obj] = { currentFont, currentSize, currentFlags }
            end

            obj:SetFont(UAMixin.pFont, newSize or currentSize, newFlags or currentFlags)
        else
            local original = frame.changedFonts[obj]
            if original then
                obj:SetFont(unpack(original))
                frame.changedFonts[obj] = nil
            end
        end
    end

    updateFont(frame.Name)
    updateFont(frame.SpecNameText, 9)
    updateFont(frame.HealthText)
    updateFont(frame.PowerText)
    updateFont(frame.CastBar and frame.CastBar.Text)
end

function UAFrameMixin:SetTextureCrop(texture, crop, type)
    if not texture then return end
    if type == "aura" then
        texture:SetTexCoord(0.03, 0.97, 0.03, 0.93)
    elseif type == "healer" then
        texture:SetTexCoord(0, 1, 0, 1)
    else
        if crop then
            texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        else
            if type == "class" and db and ((db.profile.currentLayout == "BlizzRetail") or (db.profile.currentLayout == "BlizzArena")) then
                texture:SetTexCoord(0.05, 0.95, 0.1, 0.9)
            else
                texture:SetTexCoord(0, 1, 0, 1)
            end
        end
    end
end

function UAMixin:SetupGrayTrinket()
    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]
        local cooldown = frame.Trinket.Cooldown
        cooldown:HookScript("OnCooldownDone", function()
            frame.Trinket.Texture:SetDesaturated(false)
            if db.profile.colorTrinket and frame.Trinket.spellID then
                frame.Trinket.Texture:SetColorTexture(0, 1, 0)
            end
        end)
        local dispelCooldown = frame.Dispel.Cooldown
        dispelCooldown:HookScript("OnCooldownDone", function()
            if (frame.Dispel.spellID or 1) ~= 527 then
                frame.Dispel.Texture:SetDesaturated(false)
            end
        end)
    end
end

function UAMixin:UpdateDecimalThreshold()
    decimalThreshold = self.db.profile.decimalThreshold or 6
    Compat.decimalThreshold = decimalThreshold
end

-- Texto de tiempo restante propio (5.4.8 no muestra números en los enfriamientos).
function UAMixin:SetupCustomCD()
    local t = self.db.profile.timers
    if t then
        for k in pairs(Compat.timerSettings) do
            if t[k] ~= nil then Compat.timerSettings[k] = t[k] and true or false end
        end
    end
    Compat.RefreshTimers()
    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]
        frame.ClassIconCooldown.__uaDecimals = self.db.profile.showDecimalsClassIcon and true or nil
        for _, category in ipairs(self.drCategories) do
            local drFrame = frame[category]
            if drFrame and drFrame.Cooldown then
                drFrame.Cooldown.__uaDecimals = self.db.profile.showDecimalsDR and true or nil
            end
        end
    end
end

function UAMixin:DarkMode()
    return db.profile.darkMode
end

function UAMixin:DarkModeColor()
    return db.profile.darkModeValue or 0.2
end

function UAFrameMixin:DarkModeFrame()
    if not UAMixin:DarkMode() then return end

    local darkModeColor = UAMixin:DarkModeColor()
    local lighter = darkModeColor + 0.1
    local shouldDesaturate = db.profile.darkModeDesaturate

    local frameTexture = self.frameTexture
    local specBorder = self.SpecIcon.Border
    local trinketBorder = self.Trinket.Border
    local trinketCircleBorder = self.Trinket.CircleBorder
    local racialBorder = self.Racial.Border
    local dispelBorder = self.Dispel.Border
    local castBorder = self.CastBar.Border
    local classIconBorder = self.ClassIcon.Border

    if frameTexture then
        frameTexture:SetDesaturated(shouldDesaturate)
        frameTexture:SetVertexColor(darkModeColor, darkModeColor, darkModeColor)
    end
    if specBorder then
        specBorder:SetDesaturated(shouldDesaturate)
        specBorder:SetVertexColor(darkModeColor, darkModeColor, darkModeColor)
        if db.profile.currentLayout == "BlizzCompact" then
            local darkerCol = darkModeColor - 0.25
            specBorder:SetVertexColor(darkerCol, darkerCol, darkerCol)
        else
            specBorder:SetVertexColor(darkModeColor, darkModeColor, darkModeColor)
        end
    end
    if classIconBorder then
        classIconBorder:SetDesaturated(shouldDesaturate)
        classIconBorder:SetVertexColor(darkModeColor, darkModeColor, darkModeColor)
    end
    if castBorder then
        castBorder:SetDesaturated(shouldDesaturate)
        castBorder:SetVertexColor(darkModeColor, darkModeColor, darkModeColor)
    end
    if trinketBorder then
        trinketBorder:SetDesaturated(shouldDesaturate)
        trinketBorder:SetVertexColor(lighter, lighter, lighter)
    end
    if trinketCircleBorder then
        trinketCircleBorder:SetDesaturated(shouldDesaturate)
        trinketCircleBorder:SetVertexColor(darkModeColor, darkModeColor, darkModeColor)
    end
    if racialBorder then
        racialBorder:SetDesaturated(shouldDesaturate)
        racialBorder:SetVertexColor(lighter, lighter, lighter)
    end
    if dispelBorder then
        dispelBorder:SetDesaturated(shouldDesaturate)
        dispelBorder:SetVertexColor(lighter, lighter, lighter)
    end

end

function UAFrameMixin:ClassColorFrameTexture()
    if not db.profile.classColorFrameTexture then return end

    -- Check for real class first, then fallback to tempClass
    local class = self.class or self.tempClass
    local color = RAID_CLASS_COLORS[class]

    if not color then return end

    local frameTexture = self.frameTexture
    local specBorder = self.SpecIcon.Border
    local trinketBorder = self.Trinket.Border
    local racialBorder = self.Racial.Border
    local dispelBorder = self.Dispel.Border
    local castBorder = self.CastBar.Border
    local classIconBorder = self.ClassIcon.Border

    if frameTexture then
        frameTexture:SetDesaturated(true)
        frameTexture:SetVertexColor(color.r, color.g, color.b)
    end
    if specBorder then
        specBorder:SetDesaturated(true)
        specBorder:SetVertexColor(color.r, color.g, color.b)
    end
    if classIconBorder then
        classIconBorder:SetDesaturated(true)
        classIconBorder:SetVertexColor(color.r, color.g, color.b)
    end
    if castBorder then
        castBorder:SetDesaturated(true)
        castBorder:SetVertexColor(color.r, color.g, color.b)
    end
    if trinketBorder then
        trinketBorder:SetDesaturated(true)
        local lighter_r = math.min(1, color.r + 0.2)
        local lighter_g = math.min(1, color.g + 0.2)
        local lighter_b = math.min(1, color.b + 0.2)
        trinketBorder:SetVertexColor(lighter_r, lighter_g, lighter_b)
    end
    if racialBorder then
        racialBorder:SetDesaturated(true)
        local lighter_r = math.min(1, color.r + 0.2)
        local lighter_g = math.min(1, color.g + 0.2)
        local lighter_b = math.min(1, color.b + 0.2)
        racialBorder:SetVertexColor(lighter_r, lighter_g, lighter_b)
    end
    if dispelBorder then
        dispelBorder:SetDesaturated(true)
        local lighter_r = math.min(1, color.r + 0.2)
        local lighter_g = math.min(1, color.g + 0.2)
        local lighter_b = math.min(1, color.b + 0.2)
        dispelBorder:SetVertexColor(lighter_r, lighter_g, lighter_b)
    end
end

function UAFrameMixin:UpdateFrameColors()
    if db.profile.classColorFrameTexture then
        self:ClassColorFrameTexture()
    elseif UAMixin:DarkMode() then
        self:DarkModeFrame()
    else
        if self.frameTexture then
            self.frameTexture:SetDesaturated(false)
            self.frameTexture:SetVertexColor(1, 1, 1)
        end
        if self.SpecIcon.Border then
            if db.profile.currentLayout == "BlizzCompact" then
                self.SpecIcon.Border:SetDesaturated(true)
                self.SpecIcon.Border:SetVertexColor(0, 0, 0)
            else
                self.SpecIcon.Border:SetDesaturated(false)
                self.SpecIcon.Border:SetVertexColor(1, 1, 1)
            end
        end
        if self.ClassIcon.Border then
            self.ClassIcon.Border:SetDesaturated(false)
            self.ClassIcon.Border:SetVertexColor(1, 1, 1)
        end
        if self.CastBar.Border then
            self.CastBar.Border:SetDesaturated(false)
            self.CastBar.Border:SetVertexColor(1, 1, 1)
        end
        if self.Trinket.Border then
            self.Trinket.Border:SetDesaturated(false)
            self.Trinket.Border:SetVertexColor(1, 1, 1)
        end
        if self.Racial.Border then
            self.Racial.Border:SetDesaturated(false)
            self.Racial.Border:SetVertexColor(1, 1, 1)
        end
    end
end

function UAMixin:SetLayout(_, layout)
    if (InCombatLockdown()) then return end

    if not self.db then
        self.db = db
    end
    if not self.arena1 then
        for i = 1, UAMixin.maxArenaOpponents do
            local globalName = "UltimateArenasFrame" .. i
            self["arena" .. i] = _G[globalName]
        end
    end

    layout = UAMixin.layouts[layout] and layout or "Gladiuish"
    if not self.db.profile.layoutSettings[layout] then
        self.db.profile.layoutSettings[layout] = Compat.CopyTable(self.layouts[layout].defaultSettings)
    end

    db.profile.currentLayout = layout
    self.layoutdb = self.db.profile.layoutSettings[layout]

    self:RemovePixelBorders()

    self:UpdateTextures()

    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]
        frame:ResetLayout()
        self.layouts[layout]:Initialize(frame)
        frame:UpdatePlayer()
        UAMixin:ApplyPrototypeFont(frame)
        frame:UpdateDRCooldownReverse()
        frame:UpdateClassIconCooldownReverse()
        frame:UpdateTrinketRacialCooldownReverse()
        frame:UpdateClassIconSwipeSettings()
        frame:UpdateTrinketRacialSwipeSettings()
        frame:UpdateFrameColors()
        frame:UpdateNameColor()
    end

    self:ModernOrClassicCastbar()
    self:UpdateFonts()
    self:UpdateCastBarSettings(self.layoutdb.castBar)

    if ns.TargetInfo then ns.TargetInfo:ApplyLayout() end
    if ns.WidgetIcons then ns.WidgetIcons:Apply() end
    if ns.RefreshOptions then ns:RefreshOptions() end

    local _, instanceType = IsInInstance()
    if (instanceType ~= "arena" and self.arena1:IsShown()) then
        self:Test()
    end
end

function UAMixin:SetupDrag(frameToClick, frameToMove, settingsTable, updateMethod, isWidget)
    if frameToClick.dragSetup then return end
    frameToClick:HookScript("OnMouseDown", function()
        if (InCombatLockdown()) then return end

        if (IsShiftKeyDown() and IsControlKeyDown() and not frameToMove.isMoving) then
            if isWidget then
                frameToMove.dragStartX, frameToMove.dragStartY = frameToMove:GetCenter()
            end
            frameToMove:StartMoving()
            frameToMove.isMoving = true
        end
    end)

    frameToClick:HookScript("OnMouseUp", function()
        if (InCombatLockdown()) then return end

        if (frameToMove.isMoving) then
            frameToMove:StopMovingOrSizing()
            frameToMove.isMoving = false

            local settings

            if isWidget then
                settings = db.profile.layoutSettings[db.profile.currentLayout].widgets
                if not settings then return end
                if not settings[settingsTable] then
                    settings[settingsTable] = {}
                end
                settings = settings[settingsTable]
            else
                settings = db.profile.layoutSettings[db.profile.currentLayout]
                if (settingsTable) then
                    settings = settings[settingsTable]
                end
            end

            if isWidget then
                local newX, newY = frameToMove:GetCenter()
                local scale = frameToMove:GetScale()
                local deltaX = ((newX - frameToMove.dragStartX) * scale) / scale
                local deltaY = ((newY - frameToMove.dragStartY) * scale) / scale

                local currentX = settings.posX or 0
                local currentY = settings.posY or 0

                settings.posX = floor((currentX + deltaX) * 10 + 0.5) / 10
                settings.posY = floor((currentY + deltaY) * 10 + 0.5) / 10

                frameToMove.dragStartX = nil
                frameToMove.dragStartY = nil

                local widgetsSettings = db.profile.layoutSettings[db.profile.currentLayout].widgets
                self:UpdateWidgetSettings(widgetsSettings)
            else
                local frameX, frameY = frameToMove:GetCenter()
                local parentX, parentY = frameToMove:GetParent():GetCenter()
                local scale = frameToMove:GetScale()

                frameX = ((frameX * scale) - parentX) / scale
                frameY = ((frameY * scale) - parentY) / scale

                frameX = floor(frameX * 10 + 0.5) / 10
                frameY = floor(frameY * 10 + 0.5) / 10

                settings.posX, settings.posY = frameX, frameY
                self[updateMethod](self, settings)
            end

            if ns.RefreshOptions then ns:RefreshOptions() end
        end
    end)
    frameToClick.dragSetup = true
end

function UAMixin:SetMouseState(state)
    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]
        frame.CastBar:EnableMouse(state)
        for i = 1, #self.drCategories do
            frame[self.drCategories[i]]:EnableMouse(state)
        end
        frame.SpecIcon:EnableMouse(state)
        frame.Trinket:EnableMouse(state)
        frame.Racial:EnableMouse(state)
        frame.Dispel:EnableMouse(state)

        for _, child in pairs({frame.WidgetOverlay:GetChildren()}) do
            child:EnableMouse(state)
        end
    end
end

-- Arena Frames

local function ResetTexture(texturePool, t)
    t:SetTexture(nil)
    t:SetColorTexture(0, 0, 0, 0)
    t:SetVertexColor(1, 1, 1, 1)
    t:SetDesaturated(false)
    t:SetTexCoord(0, 1, 0, 1)
    t:ClearAllPoints()
    t:SetSize(1, 1)
    t:Hide()
end

function UAFrameMixin:RegisterWidgetEvents()
    local unit = self.unit
    local widgetSettings = db and db.profile.layoutSettings[db.profile.currentLayout].widgets

    if widgetSettings then
        if widgetSettings.targetIndicator and widgetSettings.targetIndicator.enabled then
            self:RegisterEvent("PLAYER_TARGET_CHANGED")
        end

        if widgetSettings.focusIndicator and widgetSettings.focusIndicator.enabled then
            self:RegisterEvent("PLAYER_FOCUS_CHANGED")
        end

        if widgetSettings.partyTargetIndicators and widgetSettings.partyTargetIndicators.enabled then
            self:RegisterEvent("UNIT_TARGET")
        end

        if widgetSettings.combatIndicator and widgetSettings.combatIndicator.enabled then
            self:RegisterUnitEvent("UNIT_FLAGS", unit)
        end
    end
end

function UAFrameMixin:UnregisterWidgetEvents()
    self:UnregisterEvent("PLAYER_TARGET_CHANGED")
    self:UnregisterEvent("PLAYER_FOCUS_CHANGED")
    self:UnregisterEvent("UNIT_TARGET")
    self:UnregisterEvent("UNIT_FLAGS")
end

function UAFrameMixin:OnLoad()
    local unit = "arena" .. self:GetID()
    self.parent = self:GetParent()

    self:RegisterEvent("PLAYER_LOGIN")
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("UNIT_NAME_UPDATE")
    self:RegisterEvent("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
    self:RegisterEvent("ARENA_OPPONENT_UPDATE")
    Compat.SafeRegisterUnitEvent(self, "UNIT_HEALTH", unit)
    Compat.SafeRegisterUnitEvent(self, "UNIT_HEALTH_FREQUENT", unit)
    Compat.SafeRegisterUnitEvent(self, "UNIT_MAXHEALTH", unit)
    Compat.SafeRegisterUnitEvent(self, "UNIT_POWER_FREQUENT", unit)
    Compat.SafeRegisterUnitEvent(self, "UNIT_MAXPOWER", unit)
    Compat.SafeRegisterUnitEvent(self, "UNIT_DISPLAYPOWER", unit)
    Compat.SafeRegisterUnitEvent(self, "UNIT_AURA", unit)
    Compat.SafeRegisterUnitEvent(self, "UNIT_HEAL_PREDICTION", unit)
    Compat.SafeRegisterUnitEvent(self, "UNIT_ABSORB_AMOUNT_CHANGED", unit)
    Compat.SafeRegisterUnitEvent(self, "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", unit)
    Compat.SafeRegisterUnitEvent(self, "UNIT_SPELLCAST_SUCCEEDED", unit)

    self:RegisterForClicks("AnyUp")
    self:SetAttribute("*type1", "target")
    self:SetAttribute("*type2", "focus")
    self:SetAttribute("unit", unit)
    self.unit = unit

    self.CastBar:SetUnit(unit)

    self.healthbar = self.HealthBar

    self.myHealPredictionBar:ClearAllPoints()
    self.otherHealPredictionBar:ClearAllPoints()
    self.totalAbsorbBar:ClearAllPoints()
    self.overAbsorbGlow:ClearAllPoints()
    self.overHealAbsorbGlow:ClearAllPoints()
    self.myHealPredictionBar:Hide()
    self.otherHealPredictionBar:Hide()
    self.healAbsorbBar:Hide()
    self.overAbsorbGlow:Hide()
    self.overHealAbsorbGlow:Hide()
    self.totalAbsorbBarOverlay:Hide()

    self.totalAbsorbBar:SetTexture(self.totalAbsorbBar.fillTexture)
    self.totalAbsorbBar:SetVertexColor(1, 1, 1)
    self.totalAbsorbBar:SetHeight(1)
    self.totalAbsorbBar:Hide()

    self.AuraStacks:SetTextColor(1,1,1,1)
    self.AuraStacks:SetJustifyH("LEFT")
    self.AuraStacks:SetJustifyV("BOTTOM")

    self.DispelStacks:SetTextColor(1,1,1,1)
    self.DispelStacks:SetJustifyH("LEFT")
    self.DispelStacks:SetJustifyV("BOTTOM")

    if not self.Dispel.Overlay then
        self.Dispel.Overlay = Compat.CreateFrame("Frame", nil, self.Dispel)
        self.Dispel.Overlay:SetAllPoints(self.Dispel)
        self.Dispel.Overlay:SetFrameStrata("MEDIUM")
        self.Dispel.Overlay:SetFrameLevel(10)
        -- El contador de cargas tiene que estar encima del barrido
        local f = self.DispelStacks
        self.DispelStacks = self.Dispel.Overlay:CreateFontString(nil, "OVERLAY", "SystemFont_Shadow_Small2")
        self.DispelStacks:SetTextColor(1, 1, 1, 1)
        self.DispelStacks:SetJustifyH("LEFT")
        self.DispelStacks:SetJustifyV("BOTTOM")
        f:Hide()
    end

    self.WidgetOverlay.targetIndicator:SetFrameLevel(15)
    self.Trinket:SetFrameLevel(7)

    self.TexturePool = Compat.CreateTexturePool(self, "ARTWORK")
end

function UAFrameMixin:OnEvent(event, eventUnit, arg1, arg2, arg3, arg4)
    local unit = self.unit
    if not db then
        if event == "PLAYER_LOGIN" then
            self:UnregisterEvent("PLAYER_LOGIN")
            self.parent:Initialize()
            self:Initialize()
        end
        return
    end

    if (eventUnit and eventUnit == unit) then
        if (event == "UNIT_NAME_UPDATE") then
            if (db.profile.showArenaNumber) then
                self.Name:SetText(unit)
            elseif (db.profile.showNames) then
                self.Name:SetText(UnitName(unit))
            end
        elseif (event == "ARENA_OPPONENT_UPDATE") then
            self:UpdatePlayer(arg1)
        elseif (event == "UNIT_SPELLCAST_SUCCEEDED") then
            -- 5.4.8: unidad, nombre, rango, línea, ID del hechizo
            local spellID = arg4
            if spellID then self:OnSpellUsed(spellID) end
        elseif (event == "UNIT_AURA") then
            self:FindAura()
            self:UpdateEnemyCC()
        elseif (event == "UNIT_HEALTH" or event == "UNIT_HEALTH_FREQUENT") then
            local currentHealth = UnitHealth(unit)
            if currentHealth ~= 0 then
                self:SetStatusText()
                self.HealthBar:SetValue(currentHealth)
                self:UpdateHealPrediction()
                self:UpdateAbsorb()
                self.DeathIcon:SetShown(false)
                self.hideStatusText = false
                self.currentHealth = currentHealth
                if self.isFeigningDeath then
                    self.HealthBar:SetAlpha(1)
                    self.isFeigningDeath = nil
                end
            else
                self:SetLifeState()
            end
        elseif (event == "UNIT_MAXHEALTH") then
            self.HealthBar:SetMinMaxValues(0, UnitHealthMax(unit))
            self.HealthBar:SetValue(UnitHealth(unit))
            self:UpdateHealPrediction()
            self:UpdateAbsorb()
        elseif (event == "UNIT_POWER_FREQUENT") then
            self:SetStatusText()
            self.PowerBar:SetValue(UnitPower(unit))
        elseif (event == "UNIT_MAXPOWER") then
            self.PowerBar:SetMinMaxValues(0, UnitPowerMax(unit))
            self.PowerBar:SetValue(UnitPower(unit))
        elseif (event == "UNIT_DISPLAYPOWER") then
            local _, powerType = UnitPowerType(unit)
            self:SetPowerType(powerType)
            self.PowerBar:SetMinMaxValues(0, UnitPowerMax(unit))
            self.PowerBar:SetValue(UnitPower(unit))
        elseif (event == "UNIT_HEAL_PREDICTION" or event == "UNIT_ABSORB_AMOUNT_CHANGED" or event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED") then
            self:UpdateHealPrediction()
            self:UpdateAbsorb()
        elseif (event == "UNIT_FLAGS") then
            self:UpdateCombatStatus(unit)
        end
    elseif (event == "UNIT_TARGET") then
        self:UpdatePartyTargets(unit)
    elseif (event == "PLAYER_TARGET_CHANGED") then
        self:UpdateTarget(unit)
    elseif (event == "PLAYER_FOCUS_CHANGED") then
        self:UpdateFocus(unit)
    elseif (event == "PLAYER_LOGIN") then
        self:UnregisterEvent("PLAYER_LOGIN")
        self:Initialize()
    elseif (event == "PLAYER_ENTERING_WORLD") or (event == "ARENA_PREP_OPPONENT_SPECIALIZATIONS") then
        self.Name:SetText("")
        self:HideEnemyCC()
        self.CastBar:Hide()
        self.specTexture = nil
        self.class = nil
        self.currentClassIconTexture = nil
        self.currentClassIconStartTime = 0
        self.updateRacialOnTrinketSlot = nil
        self:UpdateVisible()
        self:ResetTrinket()
        self:ResetRacial()
        self:ResetDispel()
        self:ResetDR()
        self:UpdateHealPrediction()
        self:UpdateAbsorb()
        if UnitExists(self.unit) then
            self:UpdatePlayer("seen")
        else
            self:UpdatePlayer()
        end
        self:SetAlpha(1)
        self.HealthBar:SetAlpha(1)
        if TestTitle and select(2, IsInInstance()) == "arena" then
            TestTitle:Hide()
        end
    elseif (event == "PLAYER_REGEN_ENABLED") then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        self:UpdateVisible()
    end
end

function UAFrameMixin:Initialize()
    self:SetMysteryPlayer()
    self.parent:SetupDrag(self, self.parent, nil, "UpdateFrameSettings")
    self.parent:SetupDrag(self.CastBar, self.CastBar, "castBar", "UpdateCastBarSettings")
    self.parent:SetupDrag(self[UAMixin.drCategories[1]], self[UAMixin.drCategories[1]], "dr", "UpdateDRSettings")
    self.parent:SetupDrag(self.SpecIcon, self.SpecIcon, "specIcon", "UpdateSpecIconSettings")
    self.parent:SetupDrag(self.Trinket, self.Trinket, "trinket", "UpdateTrinketSettings")
    self.parent:SetupDrag(self.Racial, self.Racial, "racial", "UpdateRacialSettings")
    self.parent:SetupDrag(self.Dispel, self.Dispel, "dispel", "UpdateDispelSettings")

    self.parent:SetupDrag(self.WidgetOverlay.combatIndicator, self.WidgetOverlay.combatIndicator, "combatIndicator", nil, true)
    self.parent:SetupDrag(self.WidgetOverlay.targetIndicator, self.WidgetOverlay.targetIndicator, "targetIndicator", nil, true)
    self.parent:SetupDrag(self.WidgetOverlay.focusIndicator, self.WidgetOverlay.focusIndicator, "focusIndicator", nil, true)
    self.parent:SetupDrag(self.WidgetOverlay.partyTarget1, self.WidgetOverlay.partyTarget1, "partyTargetIndicators", nil, true)
    self.parent:SetupDrag(self.WidgetOverlay.partyTarget2, self.WidgetOverlay.partyTarget1, "partyTargetIndicators", nil, true)
end

function UAFrameMixin:OnEnter()
    UnitFrame_OnEnter(self)

    self.HealthText:Show()
    self.PowerText:Show()
end

function UAFrameMixin:OnLeave()
    UnitFrame_OnLeave(self)

    self:UpdateStatusTextVisible()
end

local function GetNumArenaOpponentsFallback()
    local count = 0
    for i = 1, UAMixin.maxArenaOpponents do
        if UnitExists("arena" .. i) then
            count = count + 1
        end
    end
    return count
end

function UAFrameMixin:UpdateVisible()
    if InCombatLockdown() then
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end

    local _, instanceType = IsInInstance()
    if instanceType ~= "arena" then
        self:Hide()
        return
    end

    local id = self:GetID()
    local numSpecs = GetNumArenaOpponentSpecs()
    local numOpponents = (numSpecs == 0) and GetNumArenaOpponentsFallback() or numSpecs

    if numOpponents >= id then
        self:Show()
    else
        self:Hide()
    end
end

local function addToMasque(frame, masqueGroup)
    masqueGroup:AddButton(frame)
end

function UAMixin:AddMasqueSupport()
    if not self.db.profile.enableMasque or masqueOn or not Compat.IsAddOnLoaded("Masque") then return end
    local Masque = LibStub("Masque", true)
    if not Masque then return end
    masqueOn = true

    local msqClass = Masque:Group("UltimateArenas", "Class/Aura")
    local msqTrinket = Masque:Group("UltimateArenas", "Trinket")
    local msqSpecIcon = Masque:Group("UltimateArenas", "SpecIcon")
    local msqRacial = Masque:Group("UltimateArenas", "Racial")
    local msqDispel = Masque:Group("UltimateArenas", "Dispel")
    local msqDRs = Masque:Group("UltimateArenas", "DRs")
    local msqFrame = Masque:Group("UltimateArenas", "Frame")
    local msqCastbar = Masque:Group("UltimateArenas", "Castbar")
    local msqCastbarIcon = Masque:Group("UltimateArenas", "Castbar Icon")

    function UAMixin:RefreshMasque()
        msqClass:ReSkin(true)
        msqTrinket:ReSkin(true)
        msqSpecIcon:ReSkin(true)
        msqRacial:ReSkin(true)
        msqDispel:ReSkin(true)
        msqDRs:ReSkin(true)
        msqFrame:ReSkin(true)
        msqCastbarIcon:ReSkin(true)
    end

    local function MsqSkinIcon_(frame, group)
        local skinWrapper = Compat.CreateFrame("Frame")
        skinWrapper:SetParent(frame)
        skinWrapper:SetSize(30, 30)
        skinWrapper:SetAllPoints(frame.Icon)
        frame.MSQ = skinWrapper
        frame.Icon:Hide()
        frame.SkinnedIcon = skinWrapper:CreateTexture(nil, "BACKGROUND")
        frame.SkinnedIcon:SetSize(30, 30)
        frame.SkinnedIcon:SetPoint("CENTER")
        frame.SkinnedIcon:SetTexture(frame.Icon:GetTexture())
        hooksecurefunc(frame.Icon, "SetTexture", function(_, tex)
            skinWrapper:SetScale(frame.Icon:GetScale())
            frame.SkinnedIcon:SetTexture(tex)
        end)
        group:AddButton(skinWrapper, {
            Icon = frame.SkinnedIcon,
        })
    end

    for i = 1, UAMixin.maxArenaOpponents do
        local frame = self["arena" .. i]
        frame.FrameMsq = Compat.CreateFrame("Frame", nil, frame)
        frame.FrameMsq:SetFrameStrata("HIGH")
        frame.FrameMsq:SetPoint("TOPLEFT", frame.HealthBar, "TOPLEFT", 0, 0)
        frame.FrameMsq:SetPoint("BOTTOMRIGHT", frame.PowerBar, "BOTTOMRIGHT", 0, 0)

        frame.ClassIconMsq = Compat.CreateFrame("Frame", nil, frame)
        frame.ClassIconMsq:SetFrameStrata("DIALOG")
        frame.ClassIconMsq:SetAllPoints(frame.ClassIcon)

        frame.SpecIconMsq = Compat.CreateFrame("Frame", nil, frame)
        frame.SpecIconMsq:SetFrameStrata("DIALOG")
        frame.SpecIconMsq:SetAllPoints(frame.SpecIcon)

        frame.TrinketMsq = Compat.CreateFrame("Frame", nil, frame)
        frame.TrinketMsq:SetFrameStrata("DIALOG")
        frame.TrinketMsq:SetAllPoints(frame.Trinket)

        frame.RacialMsq = Compat.CreateFrame("Frame", nil, frame)
        frame.RacialMsq:SetFrameStrata("DIALOG")
        frame.RacialMsq:SetAllPoints(frame.Racial)

        frame.DispelMsq = Compat.CreateFrame("Frame", nil, frame)
        frame.DispelMsq:SetFrameStrata("DIALOG")
        frame.DispelMsq:SetAllPoints(frame.Dispel)

        frame.CastBarMsq = Compat.CreateFrame("Frame", nil, frame.CastBar)
        frame.CastBarMsq:SetFrameStrata("HIGH")
        frame.CastBarMsq:SetAllPoints(frame.CastBar)

        addToMasque(frame.FrameMsq, msqFrame)
        addToMasque(frame.ClassIconMsq, msqClass)
        addToMasque(frame.SpecIconMsq, msqSpecIcon)
        addToMasque(frame.TrinketMsq, msqTrinket)
        addToMasque(frame.RacialMsq, msqRacial)
        addToMasque(frame.DispelMsq, msqDispel)
        addToMasque(frame.CastBarMsq, msqCastbar)
        MsqSkinIcon_(frame.CastBar, msqCastbarIcon)

        frame.CastBar.MSQ:SetFrameStrata("DIALOG")

        -- Add MasqueBorderHook for Trinket
        if not frame.Trinket.MasqueBorderHook then
            hooksecurefunc(frame.Trinket.Texture, "SetTexture", function(self, t)
                if t == nil or t == "" or t == 0 or t == "nil" then
                    if frame.TrinketMsq then
                        frame.TrinketMsq:Hide()
                    end
                else
                    if frame.TrinketMsq and frame.parent.db.profile.enableMasque then
                        frame.TrinketMsq:Hide()
                        frame.TrinketMsq:Show()
                    end
                end
            end)
            frame.Trinket.MasqueBorderHook = true
        end

        -- Add MasqueBorderHook for Racial
        if not frame.Racial.MasqueBorderHook then
            hooksecurefunc(frame.Racial.Texture, "SetTexture", function(self, t)
                if t == nil or t == "" or t == 0 or t == "nil" then
                    if frame.RacialMsq then
                        frame.RacialMsq:Hide()
                    end
                else
                    if frame.RacialMsq and frame.parent.db.profile.enableMasque then
                        frame.RacialMsq:Hide()
                        frame.RacialMsq:Show()
                    end
                end
            end)
            frame.Racial.MasqueBorderHook = true
        end

        -- Add MasqueBorderHook for Dispel
        if not frame.Dispel.MasqueBorderHook then
            hooksecurefunc(frame.Dispel.Texture, "SetTexture", function(self, t)
                if t == nil or t == "" or t == 0 or t == "nil" then
                    if frame.DispelMsq then
                        frame.DispelMsq:Hide()
                    end
                else
                    if frame.DispelMsq and frame.parent.db.profile.enableMasque then
                        frame.DispelMsq:Hide()
                        frame.DispelMsq:Show()
                    end
                end
            end)
            frame.Dispel.MasqueBorderHook = true
        end

        -- DR frames
        for _, category in ipairs(self.drCategories) do
            local drFrame = frame[category]
            if drFrame then
                addToMasque(drFrame, msqDRs)
            end
        end
    end
end

function UAFrameMixin:UpdateNameColor()
    if not self.Name:IsShown() then return end

    local class = (self.unit and select(2, UnitClass(self.unit))) or self.tempClass
    if not class then return end

    local color = RAID_CLASS_COLORS[class]
    if self.parent.db.profile.classColorNames and color then
        if not self.oldNameColor then
            local r, g, b, a = self.Name:GetTextColor()
            self.oldNameColor = {r, g, b, a}
        end
        self.Name:SetTextColor(color.r, color.g, color.b, 1)
    else
        if self.oldNameColor then
            self.Name:SetTextColor(unpack(self.oldNameColor))
            self.oldNameColor = nil
        end
    end
end

function UAFrameMixin:UpdatePlayer(unitEvent)
    local unit = self.unit

    self:GetClass()
    self:FindAura()
    self:UpdateEnemyCC()

    if (unitEvent and unitEvent ~= "seen") or (UnitGUID(self.unit) == nil) then
        self:SetMysteryPlayer()
        return
    end

    self:UpdateTrinket()

    self:UpdateRacial()
    self:UpdateDispel()
    self.WidgetOverlay:Show()
    self:UpdateCombatStatus(unit)
    self:UpdatePartyTargets(unit)
    self:UpdateTarget(unit)
    self:UpdateFocus(unit)

    -- Prevent castbar and other frames from intercepting mouse clicks during a match
    if (unitEvent == "seen") then
        self.parent:SetMouseState(false)
    end

    self.hideStatusText = false

    if (db.profile.showNames) then
        self.Name:SetText(UnitName(unit))
        self:UpdateNameColor()
        self.Name:SetShown(true)
    elseif (db.profile.showArenaNumber) then
        self.Name:SetText(self.unit)
        self:UpdateNameColor()
        self.Name:SetShown(true)
    end

    self:UpdateStatusTextVisible()
    self:SetStatusText()

    self:OnEvent("UNIT_MAXHEALTH", unit)
    self:OnEvent("UNIT_HEALTH", unit)
    self:OnEvent("UNIT_MAXPOWER", unit)
    self:OnEvent("UNIT_POWER_UPDATE", unit)
    self:OnEvent("UNIT_DISPLAYPOWER", unit)
    self:OnEvent("UNIT_ABSORB_AMOUNT_CHANGED", unit)

    local color = RAID_CLASS_COLORS[select(2, UnitClass(unit))]

    if (color and db.profile.classColors) then
        self.HealthBar:SetStatusBarColor(color.r, color.g, color.b, 1.0)
    else
        self.HealthBar:SetStatusBarColor(0, 1.0, 0, 1.0)
    end

    self:SetAlpha(1)
end

function UAFrameMixin:SetMysteryPlayer()
    local hp = self.HealthBar
    hp:SetMinMaxValues(0, 100)
    hp:SetValue(100)

    local pp = self.PowerBar
    pp:SetMinMaxValues(0, 100)
    pp:SetValue(100)

    if self.parent.db and self.parent.db.profile.colorMysteryGray then -- TODO: Figure out cleaner fix, why db is nil here.
        hp:SetStatusBarColor(0.5, 0.5, 0.5)
        pp:SetStatusBarColor(0.5, 0.5, 0.5)
    else
        local class = self.class or self.tempClass
        local color = class and RAID_CLASS_COLORS[class]

        if color and self.parent.db and self.parent.db.profile.classColors then
            hp:SetStatusBarColor(color.r, color.g, color.b)
        else
            hp:SetStatusBarColor(0, 1.0, 0)
        end

        local powerType
        if class == "DRUID" then
            local specName = self.specName
            if specName == "Feral" then
                powerType = "ENERGY"
            elseif specName == "Guardian" then
                powerType = "RAGE"
            else
                powerType = "MANA"
            end
        elseif class == "MONK" then
            local specName = self.specName
            if specName == "Mistweaver" then
                powerType = "MANA"
            else
                powerType = "ENERGY"
            end
        else
            powerType = class and classPowerType[class] or "MANA"
        end

        local powerColor = PowerBarColor[powerType]
        if powerColor then
            pp:SetStatusBarColor(powerColor.r, powerColor.g, powerColor.b)
        else
            pp:SetStatusBarColor(0, 0, 1.0)
        end

        self:SetAlpha(stealthAlpha)
    end

    self.hideStatusText = true
    self:SetStatusText()
    self.WidgetOverlay:Hide()

    self.DeathIcon:Hide()
end

function UAFrameMixin:GetClass()
    local _, instanceType = IsInInstance()

    if (instanceType ~= "arena") then
        self.specTexture = nil
        self.class = nil
        self.classLocal = nil
        self.specName = nil
        self.specID = nil
        self.isHealer = nil
        self.SpecIcon:Hide()
        self.SpecNameText:SetText("")
    elseif (not self.class) then
        local id = self:GetID()
        if (GetNumArenaOpponentSpecs() >= id) then
            local specID = GetArenaOpponentSpec(id) or 0
            if (specID > 0) then
                local specName, specTexture, class = Compat.GetSpecInfo(specID)
                local classLocal = class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class
                self.class = class
                self.classLocal = classLocal
                self.specID = specID
                self.specName = specName
                self.isHealer = UAMixin.healerSpecIDs[specID] or false
                self.specTexture = specTexture
                self.class = class
                self:UpdateSpecIcon()
                self:UpdateFrameColors()
                UAMixin:UpdateTextures()
            end
        end

        if (not self.class and UnitExists(self.unit)) then
            self.classLocal, self.class = UnitClass(self.unit)
        end
    end
end


function UAFrameMixin:UpdateClassIcon()
	if (self.currentAuraSpellID and self.currentAuraDuration > 0 and self.currentClassIconStartTime ~= self.currentAuraStartTime) then
		self.ClassIconCooldown:SetCooldown(self.currentAuraStartTime, self.currentAuraDuration)
		self.currentClassIconStartTime = self.currentAuraStartTime
	elseif (self.currentAuraDuration == 0) then
		self.ClassIconCooldown:Clear()
		self.currentClassIconStartTime = 0
	end

	local texture = self.currentAuraSpellID and self.currentAuraTexture or self.class and "class" or Compat.QUESTION

	if (self.currentClassIconTexture == texture) then return end

	self.currentClassIconTexture = texture

    if (texture == "class") then

        if db.profile.hideClassIcon then
            texture = nil
            if self.ClassIconMsq then
                self.ClassIconMsq:Hide()
            end
            if self.PixelBorders and self.PixelBorders.classIcon then
                self.PixelBorders.classIcon:Hide()
            end
        elseif db.profile.layoutSettings[db.profile.currentLayout].replaceClassIcon and self.specTexture then
            texture = self.specTexture
            if self.ClassIconMsq then
                self.ClassIconMsq:Show()
            end
            if self.PixelBorders and self.PixelBorders.classIcon then
                self.PixelBorders.classIcon:Show()
            end
        else
            texture = UAMixin.classIcons[self.class]
            if self.ClassIconMsq then
                self.ClassIconMsq:Show()
            end
            if self.PixelBorders and self.PixelBorders.classIcon then
                self.PixelBorders.classIcon:Show()
            end
        end

        self.ClassIcon:SetTexture(texture)
        self:SetTextureCrop(self.ClassIcon, db.profile.layoutSettings[db.profile.currentLayout].cropIcons, "class")

		return
	end
	self:SetTextureCrop(self.ClassIcon, db and db.profile.layoutSettings[db.profile.currentLayout].cropIcons, "class")
	self.ClassIcon:SetTexture(texture)
    if self.ClassIconMsq then
        self.ClassIconMsq:Show()
    end
    if self.PixelBorders and self.PixelBorders.classIcon then
        self.PixelBorders.classIcon:Show()
    end
end

-- Returns the spec icon texture based on arena unit ID (1-5)
function UAFrameMixin:UpdateSpecIcon()
    if not db.profile.layoutSettings[db.profile.currentLayout].replaceClassIcon then
        self.SpecIcon.Texture:SetTexture(self.specTexture)
        self.SpecIcon:Show()
        if self.SpecIconMsq then
            self.SpecIconMsq:Show()
        end
        if self.PixelBorders and self.PixelBorders.classIcon then
            self.PixelBorders.classIcon:Show()
        end
    else
        self.SpecIcon:Hide()
        if self.SpecIconMsq then
            self.SpecIconMsq:Hide()
        end
        if self.PixelBorders and self.PixelBorders.specIcon then
            self.PixelBorders.specIcon:Hide()
        end
    end
end

local function ResetStatusBar(f)
    f:ClearAllPoints()
    f:SetSize(0, 0)
    f:SetScale(1)
end

local function ResetFontString(f)
    f:SetDrawLayer("OVERLAY", 1)
    f:SetJustifyH("CENTER")
    f:SetJustifyV("MIDDLE")
    f:SetTextColor(1, 0.82, 0, 1)
    f:SetShadowColor(0, 0, 0, 1)
    f:SetShadowOffset(1, -1)
    f:ClearAllPoints()
    f:Hide()
end

function UAFrameMixin:ResetLayout()
    self.currentClassIconTexture = nil
    self.currentClassIconStartTime = 0
    self.oldNameColor = nil

    ResetTexture(nil, self.ClassIcon)
    ResetStatusBar(self.HealthBar)
    ResetStatusBar(self.PowerBar)
    ResetStatusBar(self.CastBar)
    self.CastBar:SetHeight(16)

    local ogBg = select(1, self.CastBar:GetRegions())
    if ogBg then
        ogBg:Show()
    end

    if self.CastBar.BorderShield then
        self.CastBar.BorderShield:SetTexture(330124)
    end

    self.ClassIconCooldown:SetUseCircularEdge(false)
    self.ClassIconCooldown:SetSwipeTexture(1)
    self.AuraStacks:SetPoint("BOTTOMLEFT", self.ClassIcon, "BOTTOMLEFT", 2, 0)
    self.AuraStacks:SetFont("Interface\\AddOns\\UltimateArenas\\Media\\UA_Narrow.ttf", 13, "THICKOUTLINE")
    self.DispelStacks:SetPoint("BOTTOMLEFT", self.Dispel.Texture, "BOTTOMLEFT", 2, 0)
    self.DispelStacks:SetFont("Interface\\AddOns\\UltimateArenas\\Media\\UA_Narrow.ttf", 15, "THICKOUTLINE")

    self.ClassIconMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    self.ClassIcon:RemoveMaskTexture(self.ClassIconMask)
    self.ClassIcon:SetDrawLayer("BORDER", 1)
    if self.frameTexture then
        self.frameTexture:SetDrawLayer("ARTWORK", 2)
        self.frameTexture:SetDesaturated(false)
        self.frameTexture:SetVertexColor(1, 1, 1)
        self.frameTexture:Hide()
    end

    if self.ppUnderlay then
        self.hpUnderlay:SetColorTexture(0, 0, 0, 0.65)
        self.ppUnderlay:SetColorTexture(0, 0, 0, 0.65)
    end

    if self.CastBar.Border then
        self.CastBar.Border:SetDesaturated(false)
        self.CastBar.Border:SetVertexColor(1, 1, 1)
    end

    if self.Trinket.Border then
        self.Trinket.Border:SetDesaturated(false)
        self.Trinket.Border:SetVertexColor(1, 1, 1)
        self.Racial.Border:SetDesaturated(false)
        self.Racial.Border:SetVertexColor(1, 1, 1)
        self.Dispel.Border:SetDesaturated(false)
        self.Dispel.Border:SetVertexColor(1, 1, 1)
    end

    self.ClassIcon.useModernBorder = nil
    self.Trinket.useModernBorder = nil
    self.Racial.useModernBorder = nil
    self.Dispel.useModernBorder = nil
    for _, obj in ipairs({ self.ClassIcon, self.Trinket, self.Racial, self.Dispel }) do
        if obj.Border then obj.Border:Hide() end
        if obj.CircleBorder then obj.CircleBorder:Hide() end
    end

    if self.SpecIcon.Border then
        self.SpecIcon.Border:SetDesaturated(false)
        self.SpecIcon.Border:SetVertexColor(1, 1, 1)
        self.SpecIcon.Border:SetTexture(nil)
    end

    if self.SpecIcon.Mask then
        self.SpecIcon.Texture:RemoveMaskTexture(self.SpecIcon.Mask)
    end
    self.SpecIcon.Texture:SetTexCoord(0, 1, 0, 1)

    if self.NameBackground then
        self.NameBackground:Hide()
    end

    local cropIcons = db.profile.layoutSettings[db.profile.currentLayout].cropIcons

    local f = self.Trinket
    f:ClearAllPoints()
    f:SetSize(0, 0)
    if f.Mask then
        f.Texture:RemoveMaskTexture(f.Mask)
        f.Cooldown:SetSwipeTexture(1)
    end
    self:SetTextureCrop(f.Texture, cropIcons)

    local f = self.Dispel
    f:ClearAllPoints()
    f:SetSize(0, 0)
    if f.Mask then
        f.Texture:RemoveMaskTexture(f.Mask)
        f.Cooldown:SetSwipeTexture(1)
    end
    self:SetTextureCrop(f.Texture, cropIcons)

    f = self.ClassIcon
    self:SetTextureCrop(f, cropIcons)

    f = self.Racial
    f:ClearAllPoints()
    f:SetSize(0, 0)
    if f.Mask then
        f.Texture:RemoveMaskTexture(f.Mask)
        f.Cooldown:SetSwipeTexture(1)
    end
    self:SetTextureCrop(f.Texture, cropIcons)

    f = self.SpecIcon
    f:ClearAllPoints()
    f:SetSize(0, 0)
    f:SetScale(1)
    f.Texture:RemoveMaskTexture(f.Mask)
    self:SetTextureCrop(f.Texture, cropIcons)

    f = self.Name
    ResetFontString(f)
    f:SetDrawLayer("ARTWORK", 2)
    f:SetFontObject("SystemFont_Shadow_Small2")
    f:SetShadowColor(0, 0, 0, 1)
    f:SetShadowOffset(1, -1)

    f = self.SpecNameText
    ResetFontString(f)
    f:SetDrawLayer("OVERLAY", 6)
    f:SetFontObject("SystemFont_Shadow_Small2")
    f:SetScale(1)
    f:SetShadowColor(0, 0, 0, 1)
    f:SetShadowOffset(1, -1)

    f = self.HealthText
    ResetFontString(f)
    f:SetDrawLayer("ARTWORK", 2)
    f:SetFontObject("SystemFont_Shadow_Small2")
    f:SetTextColor(1, 1, 1, 1)
    f:SetShadowColor(0, 0, 0, 1)
    f:SetShadowOffset(1, -1)

    f = self.PowerText
    ResetFontString(f)
    f:SetDrawLayer("ARTWORK", 2)
    f:SetFontObject("SystemFont_Shadow_Small2")
    f:SetTextColor(1, 1, 1, 1)
    f:SetShadowColor(0, 0, 0, 1)
    f:SetShadowOffset(1, -1)

    f = self.CastBar
    f.Icon:SetTexCoord(0, 1, 0, 1)
    local fontName,s,o = f.Text:GetFont()
    f.Text:SetFont(fontName, s, "OUTLINE")

    self.TexturePool:ReleaseAll()
end

function UAFrameMixin:SetPowerType(powerType)
    local color = PowerBarColor[powerType]
    if color then
        self.PowerBar:SetStatusBarColor(color.r, color.g, color.b)
    end
end

function UAFrameMixin:SetLifeState()
    local unit = self.unit
    local isFeigningDeath = self.class == "HUNTER" and Compat.FindAuraByName(FEIGN_DEATH, unit, "HELPFUL")
    local isDead = UnitIsDeadOrGhost(unit) and not isFeigningDeath

    self.DeathIcon:SetShown(isDead)
    self.hideStatusText = isDead
    if (isDead) then
        self:SetStatusText()
        self.HealthBar:SetValue(0)
        self:UpdateHealPrediction()
        self:UpdateAbsorb()
        self.currentHealth = 0
        self.SpecNameText:SetText("")
        self:ResetDR()
        self.WidgetOverlay:Hide()
    elseif isFeigningDeath then
        self.HealthBar:SetAlpha(0.55)
        self.isFeigningDeath = true
    end
end

local function FormatLargeNumbers(value)
    if value >= 1000000 then
        -- For millions, show 2 decimal places (e.g., 1.80M)
        return string.format("%.2f M", value / 1000000)
    elseif value >= 1000 then
        -- For thousands, show no decimals (e.g., 392K)
        return string.format("%d K", value / 1000)
    else
        return tostring(value)
    end
end

function UAFrameMixin:SetStatusText(unit)
    if (self.hideStatusText) then
        self.HealthText:SetFontObject("SystemFont_Shadow_Small2")
        self.HealthText:SetText("")
        self.PowerText:SetFontObject("SystemFont_Shadow_Small2")
        self.PowerText:SetText("")
        return
    end

    if self.isFeigningDeath then return end

    if (not unit) then
        unit = self.unit
    end

    local hp = UnitHealth(unit)
    local hpMax = UnitHealthMax(unit)
    local pp = UnitPower(unit)
    local ppMax = UnitPowerMax(unit)

    if (db.profile.statusText.usePercentage) then
        local hpPercent = (hpMax > 0) and ceil((hp / hpMax) * 100) or 0
        local ppPercent = (ppMax > 0) and ceil((pp / ppMax) * 100) or 0

        self.HealthText:SetText(hpPercent .. "%")
        self.PowerText:SetText(ppPercent .. "%")
    else
        if db.profile.statusText.formatNumbers then
            self.HealthText:SetText(FormatLargeNumbers(hp))
            self.PowerText:SetText(FormatLargeNumbers(pp))
        else
            self.HealthText:SetText(Compat.AbbreviateLargeNumbers(hp))
            self.PowerText:SetText(Compat.AbbreviateLargeNumbers(pp))
        end
    end
end

function UAFrameMixin:UpdateStatusTextVisible()
    self.HealthText:SetShown(db.profile.statusText.alwaysShow)
    self.PowerText:SetShown(db.profile.statusText.alwaysShow)
    self.PowerText:SetAlpha(db.profile.hidePowerText and 0 or 1)
end


------------------------------------------------------------------------
-- Modo de prueba
-- Los nombres de hechizos y especializaciones salen del propio juego (en tu idioma).
------------------------------------------------------------------------
local specTemplates = {
    BM_HUNTER      = { spec = 253, cast = 77767,  race = "Orc",      unint = true },
    MM_HUNTER      = { spec = 254, cast = 19434,  race = "NightElf", unint = true },
    SURV_HUNTER    = { spec = 255, cast = 120360, race = "NightElf", channel = true },
    ELE_SHAMAN     = { spec = 262, cast = 403,    race = "Orc" },
    ENH_SHAMAN     = { spec = 263, cast = 51514,  race = "Draenei" },
    RESTO_SHAMAN   = { spec = 264, cast = 331,    race = "Troll" },
    RESTO_DRUID    = { spec = 105, cast = 8936,   race = "NightElf" },
    FERAL_DRUID    = { spec = 103, cast = 33786,  race = "Tauren" },
    AFF_WARLOCK    = { spec = 265, cast = 5782,   race = "Scourge" },
    DESTRO_WARLOCK = { spec = 267, cast = 116858, race = "Scourge" },
    ARMS_WARRIOR   = { spec = 71,  cast = 1464,   race = "Human",    unint = true },
    DISC_PRIEST    = { spec = 256, cast = 47540,  race = "Human",    channel = true },
    HOLY_PRIEST    = { spec = 257, cast = 14914,  race = "Dwarf" },
    FROST_MAGE     = { spec = 64,  cast = 116,    race = "Gnome" },
    FIRE_MAGE      = { spec = 63,  cast = 11366,  race = "Gnome" },
    ARCANE_MAGE    = { spec = 62,  cast = 30451,  race = "BloodElf" },
    RET_PALADIN    = { spec = 70,  cast = 20066,  race = "BloodElf" },
    HOLY_PALADIN   = { spec = 65,  cast = 82326,  race = "Draenei" },
    UNHOLY_DK      = { spec = 252, cast = 42650,  race = "Scourge",  channel = true },
    SUB_ROGUE      = { spec = 261, cast = 3408,   race = "Orc",      unint = true },
    WW_MONK        = { spec = 269, cast = 113656, race = "Pandaren", channel = true },
    MW_MONK        = { spec = 270, cast = 115175, race = "Pandaren", channel = true },
}

local testPlayers = {
    { template = "BM_HUNTER", name = "Flechazo" },
    { template = "MM_HUNTER", name = "Ojodehalcón" },
    { template = "SURV_HUNTER", name = "Trampero" },
    { template = "ELE_SHAMAN", name = "Relampago" },
    { template = "ENH_SHAMAN", name = "Tormentoso" },
    { template = "RESTO_SHAMAN", name = "Mareaviva" },
    { template = "RESTO_SHAMAN", name = "Brisasanta" },
    { template = "RESTO_DRUID", name = "Raizbuena" },
    { template = "RESTO_DRUID", name = "Hojaverde" },
    { template = "FERAL_DRUID", name = "Zarpazo" },
    { template = "FERAL_DRUID", name = "Garrafiera" },
    { template = "AFF_WARLOCK", name = "Malaria" },
    { template = "DESTRO_WARLOCK", name = "Caoscaido" },
    { template = "DESTRO_WARLOCK", name = "Azufre" },
    { template = "ARMS_WARRIOR", name = "Rompehuesos" },
    { template = "ARMS_WARRIOR", name = "Hachazo" },
    { template = "DISC_PRIEST", name = "Penitente" },
    { template = "HOLY_PRIEST", name = "Luzclara" },
    { template = "FROST_MAGE", name = "Escarcha" },
    { template = "FROST_MAGE", name = "Ventisca" },
    { template = "FIRE_MAGE", name = "Piroclasto" },
    { template = "ARCANE_MAGE", name = "Arcanista" },
    { template = "RET_PALADIN", name = "Juicioso" },
    { template = "HOLY_PALADIN", name = "Albamano" },
    { template = "UNHOLY_DK", name = "Necrosis" },
    { template = "SUB_ROGUE", name = "Sombrío" },
    { template = "SUB_ROGUE", name = "Navajazo", race = "Human" },
    { template = "WW_MONK", name = "Puñovendaval" },
    { template = "MW_MONK", name = "Nieblasuave" },
}

local function ExpandTemplates()
    for _, player in ipairs(testPlayers) do
        local template = player.template and specTemplates[player.template]
        if template then
            for k, v in pairs(template) do
                if player[k] == nil then player[k] = v end
            end
            player.template = nil
        end
        if not player.class then
            local specName, specIcon, class = Compat.GetSpecInfo(player.spec)
            player.class = class
            player.specName = specName or "?"
            player.specIcon = specIcon or Compat.QUESTION
        end
        if not player.castName then
            player.castName = Compat.GetSpellName(player.cast) or "?"
            player.castIcon = Compat.GetSpellTexture(player.cast) or Compat.QUESTION
        end
        if not player.racial then
            local rd = UAMixin.racialData[player.race]
            player.racial = rd and rd.texture or nil
        end
    end
    testActive = true
end

local function Shuffle()
    local MAX = UAMixin.maxArenaOpponents
    local function isHealer(p) return UAMixin.healerSpecIDs[p.spec] == true end

    local nonHealerByClass, healerList, classes = {}, {}, {}
    for _, p in ipairs(testPlayers) do
        local cls = p.class
        if not nonHealerByClass[cls] then
            nonHealerByClass[cls] = {}
            table.insert(classes, cls)
        end
        if isHealer(p) then
            table.insert(healerList, p)
        else
            table.insert(nonHealerByClass[cls], p)
        end
    end

    local chosen, usedClass = {}, {}
    -- 1) Exactamente un sanador
    if #healerList > 0 then
        table.insert(chosen, healerList[math.random(#healerList)])
    end
    -- 2) El resto, DPS de clases distintas
    local candidateClasses = {}
    for _, cls in ipairs(classes) do
        if #nonHealerByClass[cls] > 0 then table.insert(candidateClasses, cls) end
    end
    for i = #candidateClasses, 2, -1 do
        local j = math.random(i)
        candidateClasses[i], candidateClasses[j] = candidateClasses[j], candidateClasses[i]
    end
    for _, cls in ipairs(candidateClasses) do
        if #chosen >= MAX then break end
        local pool = nonHealerByClass[cls]
        table.insert(chosen, pool[math.random(#pool)])
        usedClass[cls] = true
    end
    -- 3) Mezcla final para que el sanador no salga siempre primero
    for i = #chosen, 2, -1 do
        local j = math.random(i)
        chosen[i], chosen[j] = chosen[j], chosen[i]
    end
    while #chosen > MAX do table.remove(chosen) end
    return chosen
end

local function FormatLargeNumbersTest(value)
    if value >= 1000000 then
        return string.format("%.2f M", value / 1000000)
    elseif value >= 1000 then
        return string.format("%d K", value / 1000)
    end
    return tostring(value)
end

-- Iconos de ejemplo para los rendimientos decrecientes (por ID de hechizo de 5.4.8)
local drTestOrder = { "Incapacitate", "Stun", "Root", "Fear", "Silence" }
local drTestSpells = { 118, 408, 122, 8122, 15487 }

function UAMixin:Test(reshuffle)
    local _, instanceType = IsInInstance()
    if (InCombatLockdown() or instanceType == "arena") then return end

    local currTime = GetTime()
    if not testActive then
        ExpandTemplates()
    end
    local shuffledPlayers = (not reshuffle and self.lastShuffle) or Shuffle()
    self.lastShuffle = shuffledPlayers
    local layout = db.profile.layoutSettings[db.profile.currentLayout]
    local cropIcons = layout.cropIcons
    local replaceClassIcon = layout.replaceClassIcon
    local hideClassIcon = db.profile.hideClassIcon
    local colorTrinket = db.profile.colorTrinket
    local modernCastbars = layout.castBar.useModernCastbars
    local widgetSettings = layout.widgets
    local partyTargetIndicatorsOn = widgetSettings.partyTargetIndicators.enabled
    local targetIndicatorOn = widgetSettings.targetIndicator.enabled
    local focusIndicatorOn = widgetSettings.focusIndicator.enabled
    local combatIndicatorOn = widgetSettings.combatIndicator.enabled

    local topFrame
    local numUnits = math.min(UAMixin.testUnits or UAMixin.maxArenaOpponents, UAMixin.maxArenaOpponents)

    for i = 1, numUnits do
        local frame = self["arena" .. i]
        local data = shuffledPlayers[i] or shuffledPlayers[1]

        if i == 1 then
            topFrame = frame
        end

        if masqueOn and frame.masqueHidden then
            frame.FrameMsq:Show()
            frame.ClassIconMsq:Show()
            frame.SpecIconMsq:Show()
            frame.CastBarMsq:Show()
            if frame.CastBar.MSQ then
                frame.CastBar.MSQ:Show()
                frame.CastBar.Icon:Hide()
            end
            frame.TrinketMsq:Show()
            frame.RacialMsq:Show()
            frame.DispelMsq:Show()
            frame.masqueHidden = false
        end

        frame.testMode = true
        frame.tempName = data.name
        frame.tempSpecName = data.specName
        frame.tempClass = data.class
        frame.class = data.class
        frame.tempSpecIcon = data.specIcon
        frame.replaceClassIcon = replaceClassIcon
        frame.isHealer = UAMixin.healerSpecIDs[data.spec] or false
        frame.specID = data.spec

        frame:Show()
        frame:SetAlpha(1)
        frame.HealthBar:SetAlpha(1)
        frame.WidgetOverlay:Show()
        frame.DeathIcon:Hide()

        frame.HealthBar:SetMinMaxValues(0, 100)
        frame.HealthBar:SetValue(100)

        frame.WidgetOverlay.focusIndicator:Hide()
        frame.WidgetOverlay.targetIndicator:Hide()
        frame.WidgetOverlay.partyTarget1:Hide()
        frame.WidgetOverlay.partyTarget2:Hide()

        if i == 1 then
            frame.WidgetOverlay.focusIndicator:SetShown(focusIndicatorOn)
        elseif i == 2 then
            frame.HealthBar:SetValue(75)
            frame.WidgetOverlay.targetIndicator:SetShown(targetIndicatorOn)
        elseif i == 3 then
            frame.HealthBar:SetValue(45)

            -- Ejemplo: tus dos compañeros le pegan a este rival
            if ns.WidgetIcons and partyTargetIndicatorsOn then ns.WidgetIcons:ShowCounter(frame, 2) end
        end
        if i == 1 and ns.WidgetIcons and partyTargetIndicatorsOn then ns.WidgetIcons:ShowCounter(frame, 1) end

        frame.WidgetOverlay.combatIndicator:SetShown(combatIndicatorOn)

        frame.PowerBar:SetMinMaxValues(0, 100)
        frame.PowerBar:SetValue(100)

        -- Icono de clase, de especialización y nombre de la especialización
        if hideClassIcon then
            frame.ClassIcon:SetTexture(nil)
            if frame.ClassIconMsq then frame.ClassIconMsq:Hide() end
            if frame.SpecIconMsq then frame.SpecIconMsq:Hide() end
        else
            if replaceClassIcon then
                frame.SpecIcon:Hide()
                frame.SpecIcon.Texture:SetTexture(nil)
                if frame.SpecIconMsq then frame.SpecIconMsq:Hide() end
                frame.ClassIcon:SetTexture(data.specIcon)
            else
                frame.SpecIcon:Show()
                frame.SpecIcon.Texture:SetTexture(data.specIcon)
                if frame.SpecIconMsq then frame.SpecIconMsq:Show() end
                frame.ClassIcon:SetTexture(self.classIcons[data.class])
            end
            if frame.ClassIconMsq then frame.ClassIconMsq:Show() end
        end

        frame:SetTextureCrop(frame.ClassIcon, cropIcons, "class")
        frame.currentClassIconTexture = nil


        frame.ClassIconCooldown:SetCooldown(currTime, math.random(5, 35))

        frame.Name:SetText((db.profile.showArenaNumber and "arena" .. i) or data.name)
        frame.Name:SetShown(db.profile.showNames or db.profile.showArenaNumber)
        frame:UpdateNameColor()

        frame.race = data.race
        frame.unit = "arena" .. i

        local isHuman = data.race == "Human"
        local shouldForceHumanTrinket = isHuman and db.profile.forceShowTrinketOnHuman
        local shouldReplaceHumanRacial = isHuman and db.profile.replaceHumanRacialWithTrinket
        local shouldSwapRacialToTrinket = isHuman and db.profile.swapRacialTrinket and not db.profile.forceShowTrinketOnHuman
        local trinketIcon = isHuman and "Interface\\Icons\\INV_Jewelry_TrinketPVP_01" or UAMixin.trinketTexture

        frame.Trinket.spellID = UAMixin.trinketID
        frame.Trinket.Cooldown:SetCooldown(currTime, math.random(5, 35))
        if colorTrinket then
            if i <= 2 then
                frame.Trinket.Texture:SetColorTexture(0, 1, 0)
                frame.Trinket.Cooldown:Clear()
            else
                frame.Trinket.Texture:SetColorTexture(1, 0, 0)
            end
        else
            if shouldSwapRacialToTrinket then
                frame.Trinket.Texture:SetTexture(data.racial or Compat.QUESTION)
            elseif isHuman and not shouldForceHumanTrinket and not shouldReplaceHumanRacial then
                frame.Trinket.Texture:SetTexture(UAMixin.noTrinketTexture)
            else
                frame.Trinket.Texture:SetTexture(trinketIcon)
            end
            frame.Trinket.Texture:SetDesaturated(false)
        end

        frame.updateRacialOnTrinketSlot = shouldSwapRacialToTrinket
        local shouldShowRacial = data.race and db.profile.racialCategories and db.profile.racialCategories[data.race]

        if shouldReplaceHumanRacial then
            frame.Racial.Texture:SetTexture("Interface\\Icons\\INV_Jewelry_TrinketPVP_01")
            frame.Racial.Cooldown:SetCooldown(currTime, math.random(5, 35))
            if frame.RacialMsq then frame.RacialMsq:Show() end
        elseif shouldShowRacial and not shouldSwapRacialToTrinket then
            frame.Racial.Texture:SetTexture(data.racial or Compat.QUESTION)
            frame.Racial.Cooldown:SetCooldown(currTime, math.random(5, 35))
            if frame.RacialMsq then frame.RacialMsq:Show() end
        else
            frame.Racial.Texture:SetTexture(nil)
            frame.Racial.Cooldown:Clear()
            if frame.RacialMsq then frame.RacialMsq:Hide() end
        end

        if db.profile.showDispels then
            local dispelInfo = frame:GetTestModeDispelData()
            if dispelInfo then
                frame.Dispel.Texture:SetTexture(dispelInfo.texture)
                frame.Dispel:Show()
                frame.Dispel.Cooldown:SetCooldown(currTime, math.random(5, 35))
            else
                frame.Dispel.Texture:SetTexture(nil)
                frame.Dispel:Hide()
            end
        else
            frame.Dispel.Texture:SetTexture(nil)
            frame.Dispel:Hide()
        end

        -- Colores
        local color = RAID_CLASS_COLORS[data.class]
        if (db.profile.classColors and color) then
            frame.HealthBar:SetStatusBarColor(color.r, color.g, color.b, 1)
        else
            frame.HealthBar:SetStatusBarColor(0, 1, 0, 1)
        end

        local powerType
        if data.class == "DRUID" then
            powerType = (data.spec == 103 or data.spec == 104) and "ENERGY" or "MANA"
        elseif data.class == "MONK" then
            powerType = (data.spec == 270) and "MANA" or "ENERGY"
        else
            powerType = classPowerType[data.class] or "MANA"
        end
        local powerColor = PowerBarColor[powerType] or { r = 0, g = 0, b = 1 }
        frame.PowerBar:SetStatusBarColor(powerColor.r, powerColor.g, powerColor.b)

        frame:UpdateFrameColors()

        -- Rendimientos decrecientes
        local drLayout = layout.dr or {}
        local blackDRBorder = drLayout.blackDRBorder
        for n = 1, 4 do
            local drFrame = frame[drTestOrder[n]]
            if drFrame then
                drFrame.Icon:SetTexture(Compat.GetSpellTexture(drTestSpells[n]) or Compat.QUESTION)
                drFrame:Show()
                drFrame.Cooldown:SetCooldown(currTime, math.random(12, 25))

                if drLayout.disableDRBorder then
                    drFrame.Border:Hide()
                    if drFrame.PixelBorder then drFrame.PixelBorder:Hide() end
                elseif drLayout.thickPixelBorder or drLayout.thinPixelBorder then
                    drFrame.Border:Hide()
                    if drFrame.PixelBorder then drFrame.PixelBorder:Show() end
                else
                    drFrame.Border:Show()
                    if drFrame.PixelBorder then drFrame.PixelBorder:Hide() end
                end

                local col
                if n == 1 then
                    col = blackDRBorder and { 0, 0, 0, 1 } or { 1, 0, 0, 1 }
                    drFrame.DRTextFrame.DRText:SetText("%")
                    drFrame.DRTextFrame.DRText:SetTextColor(1, 0, 0)
                else
                    col = blackDRBorder and { 0, 0, 0, 1 } or { 0, 1, 0, 1 }
                    drFrame.DRTextFrame.DRText:SetText("½")
                    drFrame.DRTextFrame.DRText:SetTextColor(0, 1, 0)
                end
                drFrame.Border:SetVertexColor(unpack(col))
                if drFrame.PixelBorder then drFrame.PixelBorder:SetVertexColor(unpack(col)) end
                if drFrame.__MSQ_New_Normal then
                    drFrame.__MSQ_New_Normal:SetDesaturated(true)
                    drFrame.__MSQ_New_Normal:SetVertexColor(col[1], col[2], col[3], 1)
                end
            end
        end

        -- Barra de lanzamiento
        local castBar = frame.CastBar
        if data.castName then
            local kind = data.unint and "nonint" or (data.channel and "channel" or "cast")
            castBar:ShowTest(data.castName, data.castIcon, kind)
        else
            castBar:ClearTest()
        end

        frame.hideStatusText = false

        local playerHpMax = UnitHealthMax("player")
        local playerPpMax = UnitPowerMax("player")

        local hpPercent = 100
        if i == 2 then
            hpPercent = 75
        elseif i == 3 then
            hpPercent = 45
        end

        local testHp = math.floor((playerHpMax * hpPercent) / 100)

        if (db.profile.statusText.usePercentage) then
            frame.HealthText:SetText(hpPercent .. "%")
            frame.PowerText:SetText("100%")
        else
            if db.profile.statusText.formatNumbers then
                frame.HealthText:SetText(FormatLargeNumbersTest(testHp))
                frame.PowerText:SetText(FormatLargeNumbersTest(playerPpMax))
            else
                frame.HealthText:SetText(Compat.AbbreviateLargeNumbers(testHp))
                frame.PowerText:SetText(Compat.AbbreviateLargeNumbers(playerPpMax))
            end
        end

        frame:UpdateStatusTextVisible()
        frame:UpdateHealPrediction()
        frame:UpdateAbsorb()

        if masqueOn and not db.profile.enableMasque and frame.FrameMsq then
            frame.FrameMsq:Hide()
            frame.ClassIconMsq:Hide()
            frame.SpecIconMsq:Hide()
            frame.CastBarMsq:Hide()
            if frame.CastBar.MSQ then
                frame.CastBar.MSQ:Hide()
                frame.CastBar.Icon:Show()
            end
            frame.TrinketMsq:Hide()
            frame.RacialMsq:Hide()
            frame.DispelMsq:Hide()
            frame.masqueHidden = true
        end
    end

    if not TestTitle then
        local f = Compat.CreateFrame("Frame", nil, UIParent)
        TestTitle = f
        TestTitle:EnableMouse(true)

        local t = f:CreateFontString(nil, "OVERLAY")
        t:SetFont(self.pFont, 12, "OUTLINE")
        t:SetText(L["TEST_DRAG"])
        t:SetPoint("BOTTOM", topFrame, "TOP", 17, 17)
        f.hint = t

        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetPoint("TOPLEFT", t, "TOPLEFT", -6, 4)
        bg:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 6, -3)
        bg:SetColorTexture(0.07, 0.08, 0.10, 0.85)

        local t2 = f:CreateFontString(nil, "OVERLAY")
        t2:SetFont(self.pFont, 21, "OUTLINE")
        t2:SetText("|cff66ccffUltimate|rArenas")
        t2:SetPoint("BOTTOM", t, "TOP", 3, 5)

        TestTitle:SetPoint("TOPLEFT", t, "TOPLEFT", -5, 45)
        TestTitle:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 5, -5)

        self:SetupDrag(TestTitle, self, nil, "UpdateFrameSettings")
    end
    TestTitle.hint:ClearAllPoints()
    TestTitle.hint:SetPoint("BOTTOM", topFrame, "TOP", 17, 17)

    TestTitle:Show()
    if ns.Alerts then ns.Alerts:SetMoving(true) end
    if ns.Alerts then ns.Alerts:TestEnemyCC(self, numUnits) end
    if ns.TargetInfo then ns.TargetInfo:Test() end

    self:UpdateTextures()

    if masqueOn then
        UAMixin:RefreshMasque()
    end

    local testCount = UAMixin.testUnits or UAMixin.maxArenaOpponents
    if testCount < UAMixin.maxArenaOpponents then
        for i = testCount + 1, UAMixin.maxArenaOpponents do
            local frame = self["arena" .. i]
            if frame then
                frame:Hide()
            end
        end
    end
    if ns.RefreshOptions then ns:RefreshOptions() end
end

function UAMixin:ModernOrClassicCastbar()
    local layoutSettings = db.profile.layoutSettings[db.profile.currentLayout]
    local useModern = layoutSettings.castBar.useModernCastbars
    local simpleCastbar = layoutSettings.castBar.simpleCastbar
    local castbarSettings = layoutSettings.castBar

    for i = 1, UAMixin.maxArenaOpponents do
        local frame = _G["UltimateArenasFrame" .. i]
        if (frame and useModern) or frame.CastBar.__modernHooked then
            local unit = "arena"..i
            self:ApplyCastbarStyle(frame, unit, useModern, simpleCastbar)
            if i == UAMixin.maxArenaOpponents then
                frame.parent:UpdateCastBarSettings(castbarSettings)
                UAMixin:UpdateFonts()
            end
            local fontName, s = frame.CastBar.Text:GetFont()
            frame.CastBar.Text:SetFont(fontName, s, "OUTLINE")
            self:SetupDrag(frame.CastBar, frame.CastBar, "castBar", "UpdateCastBarSettings")
            frame.CastBar:SetFrameLevel(7)
        end
    end

    -- Update text positioning after castbar changes
    local currentLayout = self.layouts[db.profile.currentLayout]
    if currentLayout and currentLayout.UpdateOrientation then
        for i = 1, UAMixin.maxArenaOpponents do
            local frame = _G["UltimateArenasFrame" .. i]
            if frame then
                currentLayout:UpdateOrientation(frame)
            end
        end
    end


end
