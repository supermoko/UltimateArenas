--[[
    UltimateArenas - TargetInfo.lua
    1) Objetivo de cada rival: barra de vida pequeña con el nombre de a quién tiene seleccionado.
       - Si es un compañero suyo (lo está curando o ayudando): barra amarilla.
       - Si es alguien de tu equipo: barra con el color de su clase.
    2) Sobre la barra de poder: nombres de tu equipo que tienen seleccionado a ese rival.
]]

local ADDON_NAME, ns = ...
local Compat = ns.Compat
local L = ns.L
local LSM = LibStub("LibSharedMedia-3.0")

UAMixin.defaultSettings.profile.targetInfo = {
    enemyTarget = true,     -- barra con el objetivo del rival
    width = 100,
    height = 14,
    posX = -150,
    posY = -27,
    fontSize = 10,
    targetedBy = true,      -- nombres de tu equipo sobre la barra de poder
}

local TargetInfo = {}
ns.TargetInfo = TargetInfo

local function P() return ns.db and ns.db.profile end
local function Cfg() return P().targetInfo end
local MY_TEAM = { "player", "party1", "party2", "party3", "party4" }
local YELLOW = { 1, 0.82, 0 }

local function ClassColored(name, class)
    if not name then return "" end
    return "|c" .. Compat.ClassColorStr(class) .. name .. "|r"
end

------------------------------------------------------------------------
-- Barra del objetivo del rival
------------------------------------------------------------------------
local function SavePosition(bar)
    local frame = bar.owner
    local bx, by = bar:GetCenter()
    local fx, fy = frame:GetCenter()
    if bx and fx then
        local c = Cfg()
        c.posX = math.floor((bx - fx) * 10 + 0.5) / 10
        c.posY = math.floor((by - fy) * 10 + 0.5) / 10
    end
    TargetInfo:ApplyLayout()
    if ns.RefreshOptions then ns:RefreshOptions() end
end

local function CreateBar(frame)
    local bar = Compat.CreateFrame("StatusBar", nil, frame)
    bar.owner = frame
    bar:SetFrameLevel(frame:GetFrameLevel() + 4)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    bar:SetMovable(true)
    bar:EnableMouse(false)
    bar:Hide()

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    bg:SetColorTexture(0, 0, 0, 0.65)

    local border = Compat.CreateFrame("Frame", nil, bar)
    border:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
    border:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    border:SetBackdropBorderColor(0, 0, 0, 1)

    local text = bar:CreateFontString(nil, "OVERLAY")
    text:SetFont(Compat.WIDE_FONT, 10, "OUTLINE")
    text:SetPoint("LEFT", bar, "LEFT", 3, 0)
    text:SetPoint("RIGHT", bar, "RIGHT", -3, 0)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    ns.WatchNameFont(text, true)
    bar.text = text

    -- Se mueve como el resto: Ctrl+Mayús y arrastrar (solo con la prueba a la vista)
    bar:SetScript("OnMouseDown", function(self)
        if IsShiftKeyDown() and IsControlKeyDown() and not InCombatLockdown() then
            self.dragging = true
            self:StartMoving()
        end
    end)
    bar:SetScript("OnMouseUp", function(self)
        if not self.dragging then return end
        self.dragging = nil
        self:StopMovingOrSizing()
        SavePosition(self)
    end)
    frame.TargetBar = bar
    return bar
end

-- Tamaño, posición, textura y fuente de las barras de los 5 marcos.
function TargetInfo:ApplyLayout()
    local ua = UltimateArenas
    if not ua or not P() then return end
    local c = Cfg()
    local layout = P().layoutSettings[P().currentLayout]
    local texKey = layout and layout.textures and layout.textures.generalStatusBarTexture or "UA Default"
    local tex = LSM:Fetch("statusbar", texKey) or "Interface\\TargetingFrame\\UI-StatusBar"
    for i = 1, UAMixin.maxArenaOpponents do
        local frame = ua["arena" .. i]
        local bar = frame.TargetBar or CreateBar(frame)
        bar:SetSize(c.width or 100, c.height or 14)
        bar:ClearAllPoints()
        bar:SetPoint("CENTER", frame, "CENTER", c.posX or 0, c.posY or 0)
        bar:SetStatusBarTexture(tex)
        bar.text:SetFont(Compat.WIDE_FONT, c.fontSize or 10, "OUTLINE")
        bar:EnableMouse(ua:IsTestShown() and true or false)
        if not c.enemyTarget then bar:Hide() end
        if not c.targetedBy then frame.SpecNameText:Hide() end
    end
end

local function ShowTarget(frame, name, class, hp, hpMax, friendlyToThem)
    local bar = frame.TargetBar
    if not bar then return end
    if not name then bar:Hide(); return end
    local col
    if friendlyToThem then
        col = YELLOW
    else
        local c = RAID_CLASS_COLORS[class]
        col = c and { c.r, c.g, c.b } or { 0.6, 0.6, 0.6 }
    end
    bar:SetStatusBarColor(col[1], col[2], col[3], 1)
    bar:SetMinMaxValues(0, (hpMax and hpMax > 0) and hpMax or 1)
    bar:SetValue(hp or 0)
    bar.text:SetText(name)
    bar:Show()
end

local function ShowTargetedBy(frame, list)
    local fs = frame.SpecNameText
    if not list or #list == 0 then
        fs:SetText("")
        fs:Hide()
        return
    end
    fs:SetText(table.concat(list, ", "))
    fs:Show()
end

------------------------------------------------------------------------
-- Datos reales (en arena)
------------------------------------------------------------------------
local function UpdateFrame(frame)
    local c = Cfg()
    local unit = frame.unit
    if not unit or not UnitExists(unit) then
        if frame.TargetBar then frame.TargetBar:Hide() end
        ShowTargetedBy(frame, nil)
        return
    end

    if c.enemyTarget then
        local t = unit .. "target"
        if UnitExists(t) then
            local _, class = UnitClass(t)
            -- amigo para ellos = no es amigo tuyo (es de su equipo)
            local friendlyToThem = not UnitIsFriend("player", t)
            ShowTarget(frame, UnitName(t), class, UnitHealth(t), UnitHealthMax(t), friendlyToThem)
        else
            ShowTarget(frame, nil)
        end
    end

    if c.targetedBy then
        local list = {}
        for _, u in ipairs(MY_TEAM) do
            if UnitExists(u) and not UnitIsDeadOrGhost(u) then
                local tgt = (u == "player") and "target" or (u .. "target")
                if UnitExists(tgt) and UnitIsUnit(tgt, unit) then
                    local _, class = UnitClass(u)
                    list[#list + 1] = ClassColored(UnitName(u), class)
                end
            end
        end
        ShowTargetedBy(frame, list)
    end
end

------------------------------------------------------------------------
-- Modo de prueba
------------------------------------------------------------------------
function TargetInfo:Test()
    local ua = UltimateArenas
    if not ua or not P() then return end
    self:ApplyLayout()
    local c = Cfg()
    local myName = UnitName("player") or "?"
    local _, myClass = UnitClass("player")
    local mate = { L["TI_TEST_MATE"], "PRIEST" }
    for i = 1, UAMixin.maxArenaOpponents do
        local frame = ua["arena" .. i]
        if frame:IsShown() then
            if c.enemyTarget then
                if i % 3 == 1 then
                    ShowTarget(frame, myName, myClass, 70, 100, false)
                elseif i % 3 == 2 then
                    ShowTarget(frame, mate[1], mate[2], 45, 100, false)
                else
                    local nextFrame = ua["arena" .. ((i % UAMixin.maxArenaOpponents) + 1)]
                    ShowTarget(frame, nextFrame.tempName or "?", nextFrame.tempClass, 90, 100, true)
                end
            end
            if c.targetedBy then
                if i == 1 then
                    ShowTargetedBy(frame, { ClassColored(myName, myClass), ClassColored(mate[1], mate[2]) })
                elseif i == 2 then
                    ShowTargetedBy(frame, { ClassColored(mate[1], mate[2]) })
                else
                    ShowTargetedBy(frame, nil)
                end
            end
        end
    end
end

function TargetInfo:Clear()
    local ua = UltimateArenas
    if not ua then return end
    for i = 1, UAMixin.maxArenaOpponents do
        local frame = ua["arena" .. i]
        if frame.TargetBar then frame.TargetBar:Hide(); frame.TargetBar:EnableMouse(false) end
        ShowTargetedBy(frame, nil)
    end
end

------------------------------------------------------------------------
-- Actualización (cada 0.2 s mientras estás en arena)
------------------------------------------------------------------------
local ticker = CreateFrame("Frame")
local acc = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.2 then return end
    acc = 0
    local ua = UltimateArenas
    if not ua or not P() or select(2, IsInInstance()) ~= "arena" then return end
    for i = 1, UAMixin.maxArenaOpponents do
        local frame = ua["arena" .. i]
        if frame:IsShown() and not frame.testMode then UpdateFrame(frame) end
    end
end)

--[[
    Marcas sobre cada rival (van en este archivo a propósito: WoW guarda la lista de
    archivos del .toc hasta que reinicias el juego, y un archivo nuevo no se cargaría).
    - Tu objetivo / tu foco: icono elegible, color, escala y posición.
    - Contador de compañeros: un recuadro (rojo por defecto) con el número de compañeros
      que tienen a ese rival de objetivo (en 3v3, si tus dos compañeros le pegan, sale un 2).
]]
local MEDIA = Compat.MEDIA
local WHITE = "Interface\\Buttons\\WHITE8X8"

UAMixin.widgetIconList = {
    { key = "crosshair", tex = MEDIA .. "TargetCrosshairs" },
    { key = "arrow",     tex = MEDIA .. "Icon_Arrow",   tint = true },
    { key = "chevron",   tex = MEDIA .. "Icon_Chevron", tint = true },
    { key = "dot",       tex = MEDIA .. "Icon_Dot",     tint = true },
    { key = "ring",      tex = MEDIA .. "Icon_Ring",    tint = true },
    { key = "diamond",   tex = MEDIA .. "Icon_Diamond", tint = true },
    { key = "star",      tex = MEDIA .. "Icon_Star",    tint = true },
    { key = "head",      tex = MEDIA .. "GM-icon-headCount", tint = true, desaturate = true },
    { key = "pin",       tex = MEDIA .. "Waypoint-MapPin-Untracked" },
    { key = "mark8", tex = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" },
    { key = "mark7", tex = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7" },
    { key = "mark1", tex = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1" },
    { key = "mark2", tex = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_2" },
    { key = "mark3", tex = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_3" },
    { key = "mark4", tex = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_4" },
    { key = "mark5", tex = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_5" },
    { key = "mark6", tex = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_6" },
}
local BY_KEY = {}
for _, d in ipairs(UAMixin.widgetIconList) do BY_KEY[d.key] = d end
UAMixin.widgetIconByKey = BY_KEY

-- Colores para elegir ("original" = el icono tal cual, "class" = color de tu clase)
UAMixin.markColorList = { "original", "class", "red", "green", "yellow", "orange", "blue", "purple", "white", "black" }
UAMixin.boxColorList = { "red", "green", "yellow", "orange", "blue", "purple", "white", "black", "class" }
UAMixin.textColorList = { "white", "yellow", "black", "red", "green" }
local COLORS = {
    red = { 0.9, 0.1, 0.1 }, green = { 0.15, 0.8, 0.2 }, yellow = { 1, 0.82, 0 },
    orange = { 1, 0.5, 0 }, blue = { 0.2, 0.5, 1 }, purple = { 0.65, 0.3, 0.95 },
    white = { 1, 1, 1 }, black = { 0.05, 0.05, 0.05 },
}

UAMixin.defaultSettings.profile.widgetIcons = {
    targetIndicator = { icon = "crosshair", color = "original", alpha = 1 },
    focusIndicator = { icon = "pin", color = "original", alpha = 1 },
    partyCounter = {
        boxColor = "red", boxAlpha = 0.85, border = true,
        size = 18, fontSize = 13, textColor = "white",
        includeMe = false,
    },
}

local WI = {}
ns.WidgetIcons = WI

-- WoW solo ve los archivos que existían al abrir el juego: si un icono es nuevo y no
-- has reiniciado, SetTexture falla y se vería un cuadrado de color. Lo comprobamos.
local probe, found = nil, {}
function WI:ResetFileCache() wipe(found) end
function WI:HasFile(path)
    if found[path] == nil then
        probe = probe or CreateFrame("Frame"):CreateTexture()
        found[path] = probe:SetTexture(path) and true or false
        probe:SetTexture(nil)
    end
    return found[path]
end

local function Cfg(widget)
    local p = P()
    return p and p.widgetIcons and p.widgetIcons[widget]
end

local function ColorOf(key, class)
    if key == "class" then
        local c = class and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b end
        return 1, 1, 1
    end
    local c = COLORS[key]
    if c then return c[1], c[2], c[3] end
end

-- Pinta el icono elegido de "tu objetivo" o "tu foco" en una textura.
function WI:Paint(texture, widget, class, iconKey, colorKey)
    local c = Cfg(widget) or {}
    local d = BY_KEY[iconKey or c.icon or ""] or BY_KEY.crosshair
    if not self:HasFile(d.tex) then d = BY_KEY.crosshair end
    local color = colorKey or c.color or "original"
    if c.classColor and not c.color and not colorKey then color = "class" end  -- ajuste antiguo
    texture:SetTexture(d.tex)
    texture:SetTexCoord(0, 1, 0, 1)
    local r, g, b = ColorOf(color, class)
    if r then
        -- desatura los iconos de color (mira roja, marcas) para que el tinte se vea limpio
        texture:SetDesaturated(d.desaturate or not d.tint)
        texture:SetVertexColor(r, g, b, 1)
    else
        texture:SetDesaturated(d.desaturate and true or false)
        if d.desaturate then texture:SetVertexColor(0.9, 0.9, 0.9, 1) else texture:SetVertexColor(1, 1, 1, 1) end
    end
end

-- Prepara el recuadro del contador sobre partyTarget1 (que ya tiene posición, escala y arrastre).
local function BuildCounter(f)
    if f.uaCounter then return end
    f.uaCounter = true
    f.Back = f:CreateTexture(nil, "ARTWORK")
    f.Back:SetTexture(WHITE)
    f.Back:SetPoint("TOPLEFT", f, "TOPLEFT", -1, 1)
    f.Back:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 1, -1)
    f.Back:SetVertexColor(0, 0, 0, 1)
    f.CountFrame = CreateFrame("Frame", nil, f)
    f.CountFrame:SetAllPoints(f)
    f.CountFrame:SetFrameLevel(f:GetFrameLevel() + 3)
    f.Count = f.CountFrame:CreateFontString(nil, "OVERLAY")
    f.Count:SetPoint("CENTER", f.CountFrame, "CENTER", 1, 0)
end

local function StyleCounter(f, myClass)
    local c = Cfg("partyCounter")
    BuildCounter(f)
    f.uaStyled = true
    f:SetSize(c.size or 18, c.size or 18)
    f.Texture:SetTexture(WHITE)
    f.Texture:SetTexCoord(0, 1, 0, 1)
    f.Texture:SetDesaturated(false)
    local r, g, b = ColorOf(c.boxColor or "red", myClass)
    f.Texture:SetVertexColor(r or 0.9, g or 0.1, b or 0.1, c.boxAlpha or 0.85)
    if c.border then f.Back:Show() else f.Back:Hide() end
    f.Count:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", c.fontSize or 13, "OUTLINE")
    local tr, tg, tb = ColorOf(c.textColor or "white", myClass)
    f.Count:SetTextColor(tr or 1, tg or 1, tb or 1, 1)
end

-- Número de tu equipo que tiene a "unit" de objetivo.
function WI:CountTargeting(unit)
    local c = Cfg("partyCounter") or {}
    local n = 0
    for _, u in ipairs(MY_TEAM) do
        if (u ~= "player" or c.includeMe) and UnitExists(u) and not UnitIsDeadOrGhost(u) then
            local tgt = (u == "player") and "target" or (u .. "target")
            if UnitExists(tgt) and UnitIsUnit(tgt, unit) then n = n + 1 end
        end
    end
    return n
end

function WI:ShowCounter(frame, n)
    local f = frame.WidgetOverlay.partyTarget1
    frame.WidgetOverlay.partyTarget2:Hide()
    if not n or n <= 0 then f:Hide(); return end
    if not f.uaStyled then StyleCounter(f, select(2, UnitClass("player"))) end
    f.Count:SetText(tostring(n))
    f:Show()
end

-- Aplica iconos, colores y el estilo del contador a los cinco marcos.
function WI:Apply()
    local ua = UltimateArenas
    if not ua or not P() then return end
    local _, myClass = UnitClass("player")
    for i = 1, UAMixin.maxArenaOpponents do
        local wo = ua["arena" .. i].WidgetOverlay
        self:Paint(wo.targetIndicator.Texture, "targetIndicator", myClass)
        wo.targetIndicator:SetAlpha(Cfg("targetIndicator").alpha or 1)
        self:Paint(wo.focusIndicator.Texture, "focusIndicator", myClass)
        wo.focusIndicator:SetAlpha(Cfg("focusIndicator").alpha or 1)
        StyleCounter(wo.partyTarget1, myClass)
        wo.partyTarget2:Hide()
    end
end

-- El contador también se repasa con el temporizador de arriba (por si un compañero cambia de objetivo).
local ticker2 = CreateFrame("Frame")
local acc2 = 0
ticker2:SetScript("OnUpdate", function(_, elapsed)
    acc2 = acc2 + elapsed
    if acc2 < 0.25 then return end
    acc2 = 0
    local ua = UltimateArenas
    if not ua or not P() or select(2, IsInInstance()) ~= "arena" then return end
    for i = 1, UAMixin.maxArenaOpponents do
        local frame = ua["arena" .. i]
        if frame:IsShown() and not frame.testMode then frame:UpdatePartyTargets(frame.unit) end
    end
end)
