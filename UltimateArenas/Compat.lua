--[[
    UltimateArenas - Compat.lua
    Capa de compatibilidad para el cliente 5.4.8 (Mists of Pandaria).

    El cliente 5.4.8 no tiene muchas funciones modernas (C_Timer, C_Spell, máscaras,
    SetColorTexture, SetAtlas, texturas por número, opciones del barrido del enfriamiento...).
    En lugar de modificar los métodos globales del juego (eso podría "contaminar" (taint)
    el código seguro de Blizzard), aquí se añaden los métodos que faltan SOLO a los objetos
    que crea este addon (marcos, texturas, textos y enfriamientos propios).
]]

local ADDON_NAME, ns = ...
local C = {}
ns.Compat = C

C.MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
C.QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local _G = _G
local type, select, pairs, ipairs, tonumber, tostring = type, select, pairs, ipairs, tonumber, tostring
local floor, format = math.floor, string.format
local GetTime = GetTime

local function noop() end
C.noop = noop

------------------------------------------------------------------------
-- Temporizadores (sustituye a C_Timer.After)
------------------------------------------------------------------------
local timerFrame = CreateFrame("Frame")
local timers = {}
timerFrame:Hide()
timerFrame:SetScript("OnUpdate", function(self)
    local now = GetTime()
    local i = 1
    while i <= #timers do
        local t = timers[i]
        if now >= t.at then
            table.remove(timers, i)
            local ok, err = pcall(t.fn)
            if not ok then geterrorhandler()(err) end
        else
            i = i + 1
        end
    end
    if #timers == 0 then self:Hide() end
end)

function C.After(delay, fn)
    timers[#timers + 1] = { at = GetTime() + (tonumber(delay) or 0), fn = fn }
    timerFrame:Show()
end

------------------------------------------------------------------------
-- Hechizos, auras y addons
------------------------------------------------------------------------
function C.GetSpellTexture(spellID)
    if not spellID then return nil end
    local tex = GetSpellTexture(spellID)
    if not tex then
        local _, _, icon = GetSpellInfo(spellID)
        tex = icon
    end
    return tex
end

function C.GetSpellName(spellID)
    if not spellID then return nil end
    return (GetSpellInfo(spellID))
end

-- Devuelve una tabla al estilo moderno a partir de UnitAura (5.4.8).
function C.GetAuraDataByIndex(unit, index, filter)
    local name, _, icon, count, dispelType, duration, expirationTime, source, isStealable, _, spellId =
        UnitAura(unit, index, filter)
    if not name then return nil end
    return {
        name = name,
        icon = icon,
        applications = count or 0,
        dispelName = dispelType,
        duration = duration or 0,
        expirationTime = expirationTime or 0,
        sourceUnit = source,
        isStealable = isStealable,
        spellId = spellId,
    }
end

function C.FindAuraByName(auraName, unit, filter)
    if not auraName or not unit then return nil end
    for i = 1, 40 do
        local name = UnitAura(unit, i, filter)
        if not name then return nil end
        if name == auraName then return C.GetAuraDataByIndex(unit, i, filter) end
    end
end

function C.IsAddOnLoaded(name)
    return IsAddOnLoaded and IsAddOnLoaded(name) or false
end

------------------------------------------------------------------------
-- Clases y especializaciones (tabla fija de 5.4.8)
------------------------------------------------------------------------
C.SPEC_CLASS = {
    [62] = "MAGE", [63] = "MAGE", [64] = "MAGE",
    [65] = "PALADIN", [66] = "PALADIN", [70] = "PALADIN",
    [71] = "WARRIOR", [72] = "WARRIOR", [73] = "WARRIOR",
    [102] = "DRUID", [103] = "DRUID", [104] = "DRUID", [105] = "DRUID",
    [250] = "DEATHKNIGHT", [251] = "DEATHKNIGHT", [252] = "DEATHKNIGHT",
    [253] = "HUNTER", [254] = "HUNTER", [255] = "HUNTER",
    [256] = "PRIEST", [257] = "PRIEST", [258] = "PRIEST",
    [259] = "ROGUE", [260] = "ROGUE", [261] = "ROGUE",
    [262] = "SHAMAN", [263] = "SHAMAN", [264] = "SHAMAN",
    [265] = "WARLOCK", [266] = "WARLOCK", [267] = "WARLOCK",
    [268] = "MONK", [269] = "MONK", [270] = "MONK",
}

-- Nombre localizado, icono y clase de una especialización.
function C.GetSpecInfo(specID)
    if not specID or specID == 0 then return nil end
    local _, name, _, icon = GetSpecializationInfoByID(specID)
    return name, icon, C.SPEC_CLASS[specID]
end

function C.ClassColorStr(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not c then return "ffffffff" end
    if c.colorStr then return c.colorStr end
    return format("ff%02x%02x%02x", floor(c.r * 255 + 0.5), floor(c.g * 255 + 0.5), floor(c.b * 255 + 0.5))
end

function C.CopyTable(src)
    if type(src) ~= "table" then return src end
    local t = {}
    for k, v in pairs(src) do t[k] = C.CopyTable(v) end
    return t
end

function C.AbbreviateLargeNumbers(value)
    value = tonumber(value) or 0
    if AbbreviateLargeNumbers then return AbbreviateLargeNumbers(value) end
    if value >= 10000000 then return format("%.0fM", value / 1000000)
    elseif value >= 1000000 then return format("%.1fM", value / 1000000)
    elseif value >= 10000 then return format("%.0fK", value / 1000)
    end
    return tostring(floor(value))
end

------------------------------------------------------------------------
-- Texturas por número (ID de archivo moderno) -> ruta de 5.4.8
------------------------------------------------------------------------
C.FILE = {
    [133452] = "Interface\\Icons\\INV_Jewelry_TrinketPVP_01",   -- abalorio JcJ (Alianza)
    [133453] = "Interface\\Icons\\INV_Jewelry_TrinketPVP_02",   -- abalorio JcJ (Horda)
    [638661] = "Interface\\Icons\\INV_Pet_ExitBattle",          -- bandera de rendición (sin abalorio)
    [134400] = C.QUESTION,
    [330124] = "Interface\\CastingBar\\UI-CastingBar-Arena-Shield",
    [137017] = "Interface\\Buttons\\WHITE8X8",
    [132961] = "Interface\\Icons\\Ability_Rogue_Sprint",
}

-- Iconos de clase: "class:WARRIOR" usa el atlas de clases del juego.
local CLASS_COORDS = {
    WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 },
    ROGUE = { 0.49609375, 0.7421875, 0, 0.25 }, DRUID = { 0.7421875, 0.98828125, 0, 0.25 },
    HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
    PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 },
    PALADIN = { 0, 0.25, 0.5, 0.75 }, DEATHKNIGHT = { 0.25, 0.49609375, 0.5, 0.75 },
    MONK = { 0.49609375, 0.7421875, 0.5, 0.75 },
}
local function ClassCoords(class)
    local t = (CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]) or CLASS_COORDS[class]
    return t
end

-- Atlas modernos -> archivo + recorte en 5.4.8
C.ATLAS = {
    ["UI-LFG-RoleIcon-Healer"] = { "Interface\\LFGFrame\\UI-LFG-ICON-ROLES", 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
    ["DeathIcon"] = { "Interface\\TargetingFrame\\UI-TargetingFrame-Skull", 0, 1, 0, 1 },
    ["TargetCrosshairs"] = { C.MEDIA .. "TargetCrosshairs", 0, 1, 0, 1 },
    ["Food"] = { "Interface\\Icons\\INV_Misc_Fork&Knife", 0.08, 0.92, 0.08, 0.92 },
    ["plunderstorm-actionbar-slot-border"] = { C.MEDIA .. "SlotBorder", 0, 1, 0, 1 },
    ["UI-CastingBar-Shield"] = { C.MEDIA .. "UI-CastingBar-Shield", 0, 1, 0, 1 },
}

-- Resuelve una textura "virtual": devuelve archivo y recorte base (o nil si es una ruta normal).
local function Resolve(tex, round)
    if type(tex) == "number" then
        return C.FILE[tex] or C.QUESTION
    end
    if type(tex) == "string" then
        local class = tex:match("^class:(%u+)$")
        if class then
            local cc = ClassCoords(class)
            if cc then
                local file = round and "Interface\\TargetingFrame\\UI-Classes-Circles"
                    or "Interface\\WorldStateFrame\\Icons-Classes"
                return file, cc
            end
            return C.QUESTION
        end
    end
    return tex
end

------------------------------------------------------------------------
-- Decoradores por instancia
------------------------------------------------------------------------
local function AddShown(obj)
    if not obj.SetShown then
        obj.SetShown = function(self, show) if show then self:Show() else self:Hide() end end
    end
end

-- Remapea un recorte dentro del recorte base (para iconos de clase y atlas).
local function MapCoords(base, l, r, t, b)
    local bl, br, bt, bb = base[1], base[2], base[3], base[4]
    local w, h = br - bl, bb - bt
    return bl + l * w, bl + r * w, bt + t * h, bt + b * h
end

function C.DecorateTexture(t)
    if not t or t.__ua then return t end
    t.__ua = true
    AddShown(t)

    local nativeSetTexture = t.SetTexture
    local nativeGetTexture = t.GetTexture
    local nativeSetTexCoord = t.SetTexCoord
    local nativeSetParent = t.SetParent

    local function Apply(self)
        local file, base = Resolve(self.__uaTex, self.__uaRound)
        self.__uaBase = base
        if file == nil then
            nativeSetTexture(self, nil)
        elseif self.__uaRound and type(file) == "string" and not base then
            SetPortraitToTexture(self, file)
        else
            nativeSetTexture(self, file, self.__uaWrap)
        end
        local c = self.__uaCoords
        if base then
            if c then
                nativeSetTexCoord(self, MapCoords(base, c[1], c[2], c[3], c[4]))
            else
                nativeSetTexCoord(self, base[1], base[2], base[3], base[4])
            end
        elseif c then
            nativeSetTexCoord(self, c[1], c[2], c[3], c[4])
        end
    end

    t.SetTexture = function(self, tex, wrap, ...)
        -- SetTexture(r, g, b[, a]) sigue funcionando como color sólido
        if type(tex) == "number" and type(wrap) == "number" then
            self.__uaTex, self.__uaBase = nil, nil
            return nativeSetTexture(self, tex, wrap, ...)
        end
        self.__uaTex = tex
        self.__uaWrap = (wrap == true) and true or nil
        Apply(self)
    end

    t.GetTexture = function(self)
        if self.__uaTex ~= nil then return self.__uaTex end
        return nativeGetTexture(self)
    end

    t.SetTexCoord = function(self, a, b, c, d, ...)
        if select("#", ...) > 0 then
            self.__uaCoords = nil
            return nativeSetTexCoord(self, a, b, c, d, ...)
        end
        self.__uaCoords = { a, b, c, d }
        if self.__uaBase then
            nativeSetTexCoord(self, MapCoords(self.__uaBase, a, b, c, d))
        else
            nativeSetTexCoord(self, a, b, c, d)
        end
    end

    t.SetColorTexture = function(self, r, g, b, a)
        self.__uaTex, self.__uaBase = nil, nil
        nativeSetTexture(self, r or 0, g or 0, b or 0, a or 1)
    end

    t.SetAtlas = function(self, name)
        local a = C.ATLAS[name]
        if not a then
            self.__uaTex, self.__uaBase = nil, nil
            nativeSetTexture(self, nil)
            return
        end
        self.__uaTex = a[1]
        self.__uaCoords = nil
        Apply(self)
        nativeSetTexCoord(self, a[2], a[3], a[4], a[5])
        self.__uaBase = { a[2], a[3], a[4], a[5] }
    end

    -- Máscaras: solo se emula la máscara circular (retrato) con SetPortraitToTexture.
    t.AddMaskTexture = function(self, mask)
        if mask and mask.__round then
            self.__uaRound = true
            Apply(self)
        end
    end
    t.RemoveMaskTexture = function(self)
        if self.__uaRound then
            self.__uaRound = nil
            Apply(self)
        end
    end

    t.SetParent = function(self, parent)
        if nativeSetParent then nativeSetParent(self, parent) end
    end

    -- 5.4.8: las texturas no tienen escala propia; se emula cambiando el tamaño.
    if not t.SetScale then
        local nativeSetSize, nativeSetWidth, nativeSetHeight = t.SetSize, t.SetWidth, t.SetHeight
        local function ApplyScale(self)
            local s = self.__uaScale or 1
            if self.__uaW then nativeSetWidth(self, self.__uaW * s) end
            if self.__uaH then nativeSetHeight(self, self.__uaH * s) end
        end
        t.SetSize = function(self, w, h) self.__uaW, self.__uaH = w, h; ApplyScale(self) end
        t.SetWidth = function(self, w) self.__uaW = w; ApplyScale(self) end
        t.SetHeight = function(self, h) self.__uaH = h; ApplyScale(self) end
        t.SetScale = function(self, scale)
            self.__uaScale = tonumber(scale) or 1
            if not self.__uaW then
                local w, h = self:GetWidth(), self:GetHeight()
                if w and w > 0 then self.__uaW = w end
                if h and h > 0 then self.__uaH = h end
            end
            ApplyScale(self)
        end
        t.GetScale = function(self) return self.__uaScale or 1 end
    end
    if not t.SetIgnoreParentScale then t.SetIgnoreParentScale = noop end
    if not t.SetSnapToPixelGrid then t.SetSnapToPixelGrid = noop end
    if not t.SetTexelSnappingBias then t.SetTexelSnappingBias = noop end
    return t
end

local FALLBACK_FONT = "GameFontNormalSmall"
function C.DecorateFontString(fs)
    if not fs or fs.__ua then return fs end
    fs.__ua = true
    AddShown(fs)
    local nativeSetFontObject = fs.SetFontObject
    local nativeSetFont = fs.SetFont
    local nativeGetFont = fs.GetFont
    local emulateScale = not fs.SetScale
    fs.__uaRawSetFont = nativeSetFont

    -- GetFont devuelve la fuente y el tamaño pedidos (sin la escala emulada ni la fuente
    -- forzada), así leer y volver a poner la fuente no acumula cambios.
    fs.GetFont = function(self)
        local file, size, flags = nativeGetFont(self)
        if self.__uaFile then return self.__uaFile, self.__uaBase or size, self.__uaFlags end
        return file, size, flags
    end

    -- Aplica la fuente pedida (o la forzada para nombres) con la escala emulada.
    local function Apply(self, file, size, flags)
        local scale = emulateScale and (self.__uaScale or 1) or 1
        local use = self.__uaFontOverride or file
        local ok = nativeSetFont(self, use, (size or 12) * scale, flags)
        if not ok and use ~= file and file then
            ok = nativeSetFont(self, file, (size or 12) * scale, flags)
        end
        return ok
    end

    fs.SetFont = function(self, file, size, flags)
        self.__uaFile, self.__uaBase, self.__uaFlags = file, size, flags
        return Apply(self, file, size, flags)
    end
    fs.SetFontObject = function(self, font)
        if type(font) == "string" and not _G[font] then font = FALLBACK_FONT end
        nativeSetFontObject(self, font)
        local file, size, flags = nativeGetFont(self)
        self.__uaFile, self.__uaBase, self.__uaFlags = file, size, flags
        if file and (self.__uaFontOverride or (emulateScale and self.__uaScale and self.__uaScale ~= 1)) then
            Apply(self, file, size, flags)
        end
    end

    -- 5.4.8: los textos no tienen escala propia; se emula con el tamaño de la fuente.
    if emulateScale then
        fs.SetScale = function(self, scale)
            scale = tonumber(scale) or 1
            if scale <= 0 then scale = 1 end
            local file, size, flags = self:GetFont()
            if not file then self.__uaScale = scale; return end
            local base = self.__uaBase or size or 12
            self.__uaBase = base
            self.__uaScale = scale
            Apply(self, self.__uaFile or file, base, self.__uaFlags or flags)
        end
        fs.GetScale = function(self) return self.__uaScale or 1 end
    end

    -- Fuerza otra fuente (por ejemplo, para nombres en otro alfabeto). nil = la normal.
    fs.SetFontOverride = function(self, path)
        if self.__uaFontOverride == path then return end
        self.__uaFontOverride = path
        local file, size, flags = self:GetFont()
        if not file then return end
        local base = self.__uaBase or size
        Apply(self, self.__uaFile or file, base, self.__uaFlags or flags)
    end
    return fs
end

-- Objeto de máscara de mentira (5.4.8 no tiene máscaras).
local maskMT = {
    __index = function(_, k)
        if type(k) == "string" and k:sub(1, 2) == "__" then return nil end
        return noop
    end,
}
function C.NewMask(round)
    local m = { __round = round and true or false }
    m.SetTexture = function(self, path)
        self.__round = type(path) == "string" and path:lower():find("portraitalphamask") and true or false
    end
    return setmetatable(m, maskMT)
end

------------------------------------------------------------------------
-- Enfriamientos: tiempo restante propio (lógica basada en OmniCC 5.4.3, licencia MIT,
-- (c) Jason Greer y João Cardoso). No hace falta tener OmniCC instalado.
------------------------------------------------------------------------
C.decimalThreshold = 6
C.timerSettings = {
    enabled = true,      -- números en los iconos
    colors = true,       -- color según el tiempo restante
    soonScale = true,    -- más grande en los últimos 5 s
    mmss = true,         -- 1:30 en lugar de 2m
    pulse = true,        -- destello al terminar (abalorio, racial, disipación)
}

local floorR = function(x) return floor(x + 0.5) end
local SOONISH, MINUTEISH, HOURISH = 5.5, 59.5, 60 * 59.5
-- r, g, b, escala (colores de OmniCC)
local STYLES = {
    soon    = { 1, 0.1, 0.1, 1.3 },
    seconds = { 1, 1, 0.1, 1 },
    minutes = { 1, 1, 1, 1 },
    hours   = { 0.7, 0.7, 0.7, 0.75 },
}

local function GetStyle(remaining)
    if remaining < SOONISH then return "soon"
    elseif remaining < MINUTEISH then return "seconds"
    elseif remaining < HOURISH then return "minutes" end
    return "hours"
end

local function FormatRemaining(cd, remaining)
    if cd.__uaDecimals and remaining < C.decimalThreshold then
        return format("%.1f", remaining)
    elseif remaining < MINUTEISH then
        local s = floorR(remaining)
        return s ~= 0 and tostring(s) or ""
    elseif remaining < HOURISH then
        if C.timerSettings.mmss then
            local s = floorR(remaining)
            return format("%d:%02d", floor(s / 60), s % 60)
        end
        return format("%dm", floorR(remaining / 60))
    end
    return format("%dh", floorR(remaining / 3600))
end

local function ApplyStyle(cd, style)
    local text = cd.Text
    if not text then return end
    local st = STYLES[style]
    local sets = C.timerSettings
    if sets.colors then text:SetTextColor(st[1], st[2], st[3], 1) else text:SetTextColor(1, 1, 1, 1) end
    text:SetScale((sets.soonScale or style ~= "soon") and st[4] or 1)
end
C.ApplyTimerStyle = ApplyStyle

-- Destello al terminar (efecto "pulse" de OmniCC, hecho con OnUpdate)
local PULSE_SCALE, PULSE_DURATION = 2.5, 0.6
local function Pulse(cd)
    local parent = cd:GetParent()
    local src = parent and parent.Texture
    if not src or type(src.__uaTex) ~= "string" then return end
    local p = cd.__uaPulse
    if not p then
        p = CreateFrame("Frame", nil, parent)
        p:SetAllPoints(parent)
        p.icon = p:CreateTexture(nil, "OVERLAY")
        p.icon:SetBlendMode("ADD")
        p.icon:SetPoint("CENTER", p, "CENTER")
        p:SetScript("OnUpdate", function(self, elapsed)
            self.t = self.t + elapsed
            local half = PULSE_DURATION / 2
            local k = self.t < half and (self.t / half) or (2 - self.t / half)
            if self.t >= PULSE_DURATION then self:Hide(); return end
            local w, h = self:GetWidth(), self:GetHeight()
            local s = 1 + (PULSE_SCALE - 1) * k
            self.icon:SetWidth(w * s); self.icon:SetHeight(h * s)
        end)
        cd.__uaPulse = p
    end
    p:SetFrameLevel((cd:GetFrameLevel() or 1) + 3)
    p.icon:SetTexture(src.__uaTex)
    p.icon:SetVertexColor(1, 1, 1, 0.7)
    p.icon:SetWidth(parent:GetWidth()); p.icon:SetHeight(parent:GetHeight())
    p.t = 0
    p:Show()
end

local function StopTimer(cd)
    local ov = cd.__uaOverlay
    if ov then ov:SetScript("OnUpdate", nil) end
    if cd.Text then cd.Text:SetText("") end
    cd.__uaStyle = nil
end

local function Finish(cd)
    local dur = cd.__uaDur or 0
    cd.__uaStart, cd.__uaDur = 0, 0
    StopTimer(cd)
    if cd:IsShown() then cd:Hide() end
    if cd.__uaPulseOn and C.timerSettings.pulse and dur >= 2 then Pulse(cd) end
    local list = cd.__uaDone
    if list then
        for _, fn in ipairs(list) do
            local ok, err = pcall(fn, cd)
            if not ok then geterrorhandler()(err) end
        end
    end
end

local function OnTimer(ov, elapsed)
    ov.acc = (ov.acc or 0) + elapsed
    if ov.acc < 0.05 then return end
    ov.acc = 0
    local cd = ov.cd
    local remaining = (cd.__uaStart + cd.__uaDur) - GetTime()
    if remaining <= 0 then
        Finish(cd)
        return
    end
    local text = cd.Text
    if not text then return end
    if not C.timerSettings.enabled or cd.__uaNoText then
        text:SetText("")
        return
    end
    local style = GetStyle(remaining)
    if style ~= cd.__uaStyle then
        cd.__uaStyle = style
        ApplyStyle(cd, style)
    end
    local str = FormatRemaining(cd, remaining)
    if str ~= ov.last then
        ov.last = str
        text:SetText(str)
    end
end

-- Repinta el estilo de todos los tiempos (tras cambiar las opciones)
C.allCooldowns = {}
function C.RefreshTimers()
    for cd in pairs(C.allCooldowns) do
        cd.__uaStyle = nil
        if cd.__uaOverlay then cd.__uaOverlay.last = nil end
        if cd.Text and not C.timerSettings.enabled then cd.Text:SetText("") end
    end
end

function C.DecorateCooldown(cd)
    if not cd or cd.__uaCD then return cd end
    cd.__uaCD = true
    C.DecorateFrame(cd)
    cd.__uaStart, cd.__uaDur = 0, 0
    cd.noCooldownCount = true   -- si OmniCC está instalado, que no ponga un segundo número
    C.allCooldowns[cd] = true

    -- El texto va en un marco aparte para que "quitar barrido" (alfa 0) no lo oculte.
    local ov = CreateFrame("Frame", nil, cd:GetParent() or UIParent)
    ov:SetAllPoints(cd)
    ov.cd = cd
    cd.__uaOverlay = ov
    local fs = ov:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    C.DecorateFontString(fs)
    fs:SetPoint("CENTER", ov, "CENTER", 0, -1)
    fs:SetJustifyH("CENTER")
    cd.Text = fs
    cd.Text.fontFile = (fs:GetFont())

    local nativeSetCooldown = cd.SetCooldown
    local nativeHookScript = cd.HookScript
    local nativeSetDrawEdge = cd.SetDrawEdge

    cd.SetCooldown = function(self, start, duration)
        start, duration = tonumber(start) or 0, tonumber(duration) or 0
        if duration <= 0 or start <= 0 then
            self:Clear()
            return
        end
        self.__uaStart, self.__uaDur = start, duration
        if not self:IsShown() then self:Show() end
        nativeSetCooldown(self, start, duration)
        ov:SetFrameLevel((self:GetFrameLevel() or 1) + 5)
        ov.acc = 1
        ov.last = nil
        self.__uaStyle = nil
        ov:SetScript("OnUpdate", OnTimer)
    end

    cd.Clear = function(self)
        self.__uaStart, self.__uaDur = 0, 0
        nativeSetCooldown(self, 0, 0)
        StopTimer(self)
        if self:IsShown() then self:Hide() end
    end

    cd.GetCooldownTimes = function(self)
        if (self.__uaDur or 0) > 0 then return self.__uaStart * 1000, self.__uaDur * 1000 end
        return 0, 0
    end
    cd.GetCooldownDuration = function(self)
        if (self.__uaDur or 0) > 0 and (self.__uaStart + self.__uaDur) > GetTime() then
            return self.__uaDur * 1000
        end
        return 0
    end

    cd.HookScript = function(self, script, fn)
        if script == "OnCooldownDone" then
            self.__uaDone = self.__uaDone or {}
            self.__uaDone[#self.__uaDone + 1] = fn
            return
        end
        return nativeHookScript(self, script, fn)
    end

    cd.SetDrawSwipe = function(self, draw)
        self.__uaNoSwipe = not draw
        self:SetAlpha(draw and 1 or 0)
    end
    cd.SetDrawEdge = function(self, draw)
        if nativeSetDrawEdge then nativeSetDrawEdge(self, draw and true or false) end
    end
    cd.SetSwipeTexture = noop
    cd.SetSwipeColor = noop
    cd.SetUseCircularEdge = noop
    cd.SetDrawBling = noop
    cd.SetEdgeTexture = noop
    cd.SetHideCountdownNumbers = function(self, hide) self.__uaNoText = hide and true or nil end
    cd.SetCountdownFont = noop

    cd:HookScript("OnHide", function(self)
        if (self.__uaDur or 0) > 0 and (self.__uaStart + self.__uaDur) > GetTime() then return end
        StopTimer(self)
    end)
    return cd
end

------------------------------------------------------------------------
-- Marcos
------------------------------------------------------------------------
function C.DecorateFrame(f)
    if not f or f.__uaFrame then return f end
    f.__uaFrame = true
    AddShown(f)
    local nativeCreateTexture = f.CreateTexture
    local nativeCreateFontString = f.CreateFontString
    f.CreateTexture = function(self, name, layer, inherits, subLevel)
        local t = nativeCreateTexture(self, name, layer, inherits)
        if subLevel and layer then pcall(t.SetDrawLayer, t, layer, subLevel) end
        return C.DecorateTexture(t)
    end
    f.CreateFontString = function(self, name, layer, inherits)
        if type(inherits) == "string" and not _G[inherits] then inherits = FALLBACK_FONT end
        return C.DecorateFontString(nativeCreateFontString(self, name, layer, inherits))
    end
    f.CreateMaskTexture = function() return C.NewMask(false) end
    if not f.SetIgnoreParentScale then f.SetIgnoreParentScale = noop end
    if not f.SetFixedFrameStrata then f.SetFixedFrameStrata = noop end
    if not f.SetFixedFrameLevel then f.SetFixedFrameLevel = noop end
    return f
end

function C.CreateFrame(frameType, name, parent, template)
    local f = CreateFrame(frameType, name, parent, template)
    C.DecorateFrame(f)
    if frameType == "Cooldown" then C.DecorateCooldown(f) end
    return f
end

-- Reserva sencilla de texturas (sustituye a CreateTexturePool).
function C.CreateTexturePool(frame, layer)
    local pool = { active = {}, free = {}, parent = frame }
    function pool:Acquire()
        local t = table.remove(self.free)
        if not t then t = frame:CreateTexture(nil, layer or "ARTWORK") end
        self.active[#self.active + 1] = t
        t:Show()
        return t
    end
    function pool:ReleaseAll()
        for i = #self.active, 1, -1 do
            local t = self.active[i]
            t:SetTexture(nil)
            t:SetVertexColor(1, 1, 1, 1)
            t:SetDesaturated(false)
            t:SetTexCoord(0, 1, 0, 1)
            t:ClearAllPoints()
            t:Hide()
            self.free[#self.free + 1] = t
            self.active[i] = nil
        end
    end
    return pool
end

-- Registra un evento solo si el cliente lo conoce (en 5.4.8 un evento desconocido da error).
function C.SafeRegisterEvent(frame, event)
    return pcall(frame.RegisterEvent, frame, event)
end
function C.SafeRegisterUnitEvent(frame, event, unit)
    if frame.RegisterUnitEvent then
        return pcall(frame.RegisterUnitEvent, frame, event, unit)
    end
    return pcall(frame.RegisterEvent, frame, event)
end

function C.Mixin(object, ...)
    for i = 1, select("#", ...) do
        local mixin = select(i, ...)
        for k, v in pairs(mixin) do object[k] = v end
    end
    return object
end

------------------------------------------------------------------------
-- Nombres en otros alfabetos
------------------------------------------------------------------------
-- Fuente con latín extendido, cirílico y griego (incluida en el addon).
-- v1.0.0.13: DejaVu Sans Condensed Bold (licencia libre, ver Media\UA_Narrow-LICENSE.txt)
-- en lugar de una copia de Arial Narrow, que no se puede redistribuir.
C.WIDE_FONT = C.MEDIA .. "UA_Narrow.ttf"

-- true si el texto tiene letras más allá de Latin-1 (ł, ş, ő, cirílico, griego...)
function C.NeedsWideFont(text)
    if type(text) ~= "string" then return false end
    for i = 1, #text do
        local b = text:byte(i)
        if b >= 0xC4 then return true end
    end
    return false
end
