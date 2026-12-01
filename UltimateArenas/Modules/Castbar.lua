--[[
    UltimateArenas - Castbar.lua
    Estilo clásico o moderno de la barra de lanzamiento.
    El estilo moderno usa las texturas incluidas en el addon (en 5.4.8 no hay máscaras,
    así que el relleno se ve recto en vez de redondeado).
]]

local ADDON_NAME, ns = ...
local Compat = ns.Compat
local MEDIA = Compat.MEDIA

UAMixin.modernCastTextures = {
    cast    = MEDIA .. "UI-CastingBar-Filling-Standard",
    channel = MEDIA .. "UI-CastingBar-Filling-Channel",
    nonint  = MEDIA .. "UI-CastingBar-Uninterruptable",
    fail    = MEDIA .. "UI-CastingBar-Interrupted",
}

local MOD_BG_TEX      = MEDIA .. "UI-CastingBar-Background"
local MOD_FRAME_TEX   = MEDIA .. "UI-CastingBar-Frame"
local MOD_TEXTBOX_TEX = MEDIA .. "UI-CastingBar-TextBox"
local MOD_SHIELD_TEX  = MEDIA .. "UI-CastingBar-Shield"

local function EnsureModernPieces(bar)
    if bar.TextBorder then return end
    bar.TextBorder = bar:CreateTexture(nil, "BACKGROUND", nil, 2)
    bar.Background = bar:CreateTexture(nil, "BACKGROUND", nil, 2)
    bar.Border     = bar:CreateTexture(nil, "OVERLAY", nil, 7)
end

local function ApplyModern(bar, simpleCastbar)
    EnsureModernPieces(bar)

    bar.TextBorder:SetTexture(MOD_TEXTBOX_TEX)
    bar.Background:SetTexture(MOD_BG_TEX)
    bar.Border:SetTexture(MOD_FRAME_TEX)
    bar.BorderShield:SetTexture(MOD_SHIELD_TEX)
    bar.BorderShield:SetDrawLayer("BACKGROUND", 0)

    bar.Background:ClearAllPoints()
    bar.Background:SetAllPoints(bar)
    bar.Background:Show()
    bar.Border:ClearAllPoints()
    bar.Border:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1.5)
    bar.Border:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1.5)
    bar.Border:Show()

    if simpleCastbar then
        bar.TextBorder:Hide()
        bar.Text:ClearAllPoints()
        bar.Text:SetPoint("CENTER", bar, "CENTER", 0, 0)
    else
        bar.TextBorder:ClearAllPoints()
        bar.TextBorder:SetPoint("TOPLEFT", bar, "TOPLEFT", 1, 1)
        bar.TextBorder:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -1, -13.5)
        bar.TextBorder:Show()
        bar.Text:ClearAllPoints()
        bar.Text:SetPoint("BOTTOM", bar, 0, -10.5)
    end

    if bar.Background0 then bar.Background0:Hide() end

    bar:SetHeight(12)
    if bar.Icon then
        bar.Icon:SetSize(21, 21)
        bar.Icon:SetDrawLayer("OVERLAY", 7)
    end

    bar.typeTextures = UAMixin.keepDefaultModernTextures and UAMixin.modernCastTextures or nil
    bar.customTexture = UAMixin.castTexture
    bar.__modernActive = true
    bar.__modernHooked = true
    bar:ApplyType(bar.castKind or "cast")
end

local function RestoreClassic(bar)
    bar.Text:ClearAllPoints()
    bar.Text:SetPoint("CENTER", bar, "CENTER", 0, 0)
    bar:SetHeight(16)
    if bar.Icon then bar.Icon:SetSize(16, 16) end

    if bar.TextBorder then bar.TextBorder:Hide() end
    if bar.Background then bar.Background:Hide() end
    if bar.Border then bar.Border:Hide() end
    if bar.Background0 then bar.Background0:Show() end

    if bar.BorderShield then
        bar.BorderShield:SetTexture("Interface\\CastingBar\\UI-CastingBar-Arena-Shield")
    end

    bar.typeTextures = nil
    bar.customTexture = UAMixin.castTexture
    bar.__modernActive = false
    bar:ApplyType(bar.castKind or "cast")
end

function UAMixin:ApplyCastbarStyle(frame, unit, modern, simpleCastbar)
    if InCombatLockdown and InCombatLockdown() then
        frame.__pendingCastbarStyle = modern and "modern" or "classic"
        frame.__pendingSimpleCastbar = simpleCastbar
        return
    end
    if modern then
        ApplyModern(frame.CastBar, simpleCastbar)
    else
        RestoreClassic(frame.CastBar)
    end
    frame.__pendingCastbarStyle = nil
    frame.__pendingSimpleCastbar = nil
end
