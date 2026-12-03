--[[
    UltimateArenas - Init.lua
    Arranque: crea los marcos, activar/desactivar, utilidades y comandos.
]]

local ADDON_NAME, ns = ...
local L = ns.L
local Compat = ns.Compat

ns.version = (GetAddOnMetadata and GetAddOnMetadata(ADDON_NAME, "Version")) or "1.0.0.14"

-- Número = ID de hechizo; texto = ruta de textura.
function ns.ResolveIcon(v)
    if v == nil or v == "" then return nil end
    if type(v) == "number" then return Compat.GetSpellTexture(v) end
    local n = tonumber(v)
    if n then return Compat.GetSpellTexture(n) end
    return v
end

------------------------------------------------------------------------
-- Fuente de los nombres (jugadores de otros países)
------------------------------------------------------------------------
-- Devuelve la fuente que hay que forzar para ese texto, o nil para dejar la del diseño.
function ns.NameFontFor(text, isName)
    local nf = ns.db and ns.db.profile.nameFont
    local mode = nf and nf.mode or "auto"
    if mode == "custom" and isName then
        local LSM = LibStub("LibSharedMedia-3.0")
        return LSM:Fetch("font", nf.font, true) or Compat.WIDE_FONT
    end
    if mode ~= "layout" and Compat.NeedsWideFont(text) then return Compat.WIDE_FONT end
    return nil
end

function ns.ApplyNameFont(fs, text, isName)
    if fs and fs.SetFontOverride then
        fs:SetFontOverride(ns.NameFontFor(text or fs:GetText(), isName))
    end
end

-- Hace que un texto revise su fuente cada vez que cambia.
function ns.WatchNameFont(fs, isName)
    if not fs or fs.__uaWatched then return end
    fs.__uaWatched = true
    local nativeSetText = fs.SetText
    fs.SetText = function(self, text)
        nativeSetText(self, text)
        ns.ApplyNameFont(self, text, isName)
    end
end

-- Vuelve a aplicar la fuente de los nombres en todo (tras cambiar la opción).
function ns.RefreshNameFonts()
    local ua = UltimateArenas
    if not ua then return end
    for i = 1, UAMixin.maxArenaOpponents do
        local f = ua["arena" .. i]
        ns.ApplyNameFont(f.Name, nil, true)
        ns.ApplyNameFont(f.CastBar.Text)
    end
    if UltimateArenasHealerCCAlert then ns.ApplyNameFont(UltimateArenasHealerCCAlert.timer) end
end

------------------------------------------------------------------------
-- Activar / desactivar (común a todos los personajes)
------------------------------------------------------------------------
function ns:IsEnabled()
    return not (UltimateArenasDB and UltimateArenasDB.disabled)
end

function ns:SetEnabled(state, silent)
    if InCombatLockdown() then
        UltimateArenas:Print(L["ERR_COMBAT"])
        return
    end
    UltimateArenasDB = UltimateArenasDB or {}
    UltimateArenasDB.disabled = not state or nil
    local ua = UltimateArenas
    if not state then ua:HideTest() end
    for i = 1, UAMixin.maxArenaOpponents do
        ua["arena" .. i]:UpdateVisible()
    end
    UAMixin.UpdateBlizzVisibility()
    if not silent then ua:Print(state and L["ENABLED"] or L["DISABLED"]) end
    if ns.RefreshMinimapButton then ns.RefreshMinimapButton() end
    if ns.RefreshOptions then ns:RefreshOptions() end
end

-- Respetar el interruptor general al decidir si se ven los marcos.
local baseUpdateVisible = UAFrameMixin.UpdateVisible
function UAFrameMixin:UpdateVisible()
    if not ns:IsEnabled() then
        if InCombatLockdown() then
            self:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
        self:Hide()
        return
    end
    return baseUpdateVisible(self)
end

------------------------------------------------------------------------
-- Comandos
------------------------------------------------------------------------
local function Slash(msg)
    local cmd, rest = strtrim(msg or ""):lower():match("^(%S*)%s*(.-)$")
    local ua = UltimateArenas
    if cmd == "" or cmd == "ui" or cmd == "config" or cmd == "opciones" then
        ns:ToggleWindow()
    elseif cmd == "probar" or cmd == "test" then
        local n = tonumber(rest)
        if n and n >= 1 and n <= 5 then UAMixin.testUnits = math.floor(n) end
        local _, instanceType = IsInInstance()
        if InCombatLockdown() or instanceType == "arena" then
            ua:Print(L["CMD_NOT_IN_ARENA"])
            return
        end
        ua:Test(true)
    elseif cmd == "ocultar" or cmd == "hide" then
        ua:HideTest()
    elseif cmd == "on" or cmd == "activar" then
        ns:SetEnabled(true)
    elseif cmd == "off" or cmd == "desactivar" then
        ns:SetEnabled(false)
    elseif cmd == "minimap" or cmd == "minimapa" then
        local mm = ns.minimapDB
        if rest == "on" then mm.hide = false
        elseif rest == "off" then mm.hide = true
        elseif rest == "reset" then
            mm.free, mm.x, mm.y, mm.angle, mm.hide, mm.locked = false, nil, nil, 200, false, false
            ua:Print(L["CMD_MINIMAP_RESET"])
        else
            mm.hide = not mm.hide
        end
        if ns.RefreshMinimapButton then ns.RefreshMinimapButton() end
        if ns.RefreshOptions then ns:RefreshOptions() end
    elseif cmd == "version" or cmd == "ver" or cmd == "versión" then
        ua:Print(L["CMD_VERSION"]:format(ns.version))
    else
        ua:Print(L["CMD_HELP"])
    end
end

SLASH_ULTIMATEARENAS1 = "/uarena"
SLASH_ULTIMATEARENAS2 = "/uarenas"
SLASH_ULTIMATEARENAS3 = "/ultimatearenas"
SlashCmdList["ULTIMATEARENAS"] = Slash

------------------------------------------------------------------------
-- Crear los marcos (los eventos de inicio los gestiona el contenedor)
------------------------------------------------------------------------
ns:CreateFrames()
