--[[
    UltimateArenas - Options.lua
    Ventana de configuración propia (mismo estilo que el resto de nuestros addons):
      - Pestañas en dos filas, contenido con desplazamiento
      - Interruptores, selectores cíclicos, deslizadores con casilla numérica,
        listas desplegables de texturas y fuentes, recuadros explicativos
      - Botón del minimapa: clic izq. = ventana, clic der. = probar / ocultar, arrastrar = mover
      - Perfiles con importar / exportar
      - Pie: autor y Discord
    Sin librerías de interfaz: solo API de 5.4.8.
]]

local ADDON_NAME, ns = ...
local L = ns.L
local Compat = ns.Compat
local LSM = LibStub("LibSharedMedia-3.0")

local win, minimapBtn, footerHint
local widgets = {}
local tabRefresh = {}

local function UA() return UltimateArenas end
local function P() return ns.db and ns.db.profile end
local function LDB()
    local p = P()
    return p and p.layoutSettings[p.currentLayout]
end

------------------------------------------------------------------------
-- Estilo
------------------------------------------------------------------------
local FLAT = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}
local C = {
    bg     = { 0.07, 0.08, 0.10, 0.97 },
    panel  = { 0.11, 0.13, 0.16, 1 },
    line   = { 0.27, 0.30, 0.36, 1 },
    on     = { 0.14, 0.42, 0.26, 1 },
    off    = { 0.16, 0.17, 0.21, 1 },
    accent = { 0.40, 0.80, 1.00, 1 },
    red    = { 0.45, 0.14, 0.14, 1 },
}
local HINT = { 0.6, 0.62, 0.68 }

local WIN_W, WIN_H = 640, 660
local CONTENT_W = 586
local COL2 = 300          -- x de la segunda columna
local HALF = 286          -- ancho de un control en dos columnas
local FULL = CONTENT_W

local function Paint(frame, bg, border)
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
    frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4])
end

local function Text(parent, str, x, y, font, r, g, b, width)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetJustifyH("LEFT")
    if width then fs:SetWidth(width) end
    fs:SetText(str)
    if r then fs:SetTextColor(r, g, b) end
    return fs
end

local function Tip(frame, title, body)
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, 1, 1)
    if body then GameTooltip:AddLine(body, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
end

local function Msg(text)
    if UA() then UA():Print(text) else print(text) end
end

-- Tras un cambio: repinta la ventana.
function ns:RefreshOptions()
    if not win or not win:IsShown() or not ns.db then return end
    for _, w in ipairs(widgets) do
        if w.refresh and w:IsVisible() then w.refresh() end
    end
    for _, fn in pairs(tabRefresh) do fn() end
end

-- Aplica todo de nuevo (diseño completo). En combate no se puede.
local function Rebuild()
    if InCombatLockdown() then
        Msg(L["ERR_COMBAT"])
        return
    end
    local ua = UA()
    ua:UpdateDecimalThreshold()
    ua:UpdateDRTimeSetting()
    ua:SetupCustomCD()
    ua:RefreshConfig()
    ns:RefreshOptions()
end
ns.Rebuild = Rebuild

local function Refresh() ns:RefreshOptions() end

------------------------------------------------------------------------
-- Controles
------------------------------------------------------------------------
local function Register(w)
    widgets[#widgets + 1] = w
    return w
end

-- Interruptor tipo botón: punto verde + fondo verde cuando está activo.
local function NewToggle(parent, label, x, y, w, h, get, set, tipBody)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(w); b:SetHeight(h or 26)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetBackdrop(FLAT)

    local dot = b:CreateTexture(nil, "ARTWORK")
    dot:SetWidth(10); dot:SetHeight(10)
    dot:SetPoint("LEFT", b, "LEFT", 10, 0)
    dot:SetTexture(1, 1, 1)

    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", b, "LEFT", 28, 0)
    fs:SetPoint("RIGHT", b, "RIGHT", -6, 0)
    fs:SetJustifyH("LEFT")
    fs:SetText(label)

    local hover = false
    local function Repaint()
        local on = get() and true or false
        Paint(b, on and C.on or C.off, hover and C.accent or C.line)
        if on then dot:SetTexture(0.35, 1, 0.55) else dot:SetTexture(0.45, 0.45, 0.50) end
    end

    b:SetScript("OnClick", function() set(not get()); Refresh() end)
    b:SetScript("OnEnter", function(self)
        hover = true; Repaint()
        if tipBody then Tip(self, label, tipBody) end
    end)
    b:SetScript("OnLeave", function() hover = false; Repaint(); GameTooltip:Hide() end)
    b.refresh = Repaint
    return Register(b)
end

local function NewButton(parent, label, x, y, w, h, onclick, tipBody)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(w); b:SetHeight(h or 24)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetBackdrop(FLAT)
    Paint(b, C.off, C.line)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("CENTER")
    fs:SetText(label)
    b.label = fs
    b:SetScript("OnEnter", function(self)
        Paint(b, C.panel, C.accent)
        if tipBody then Tip(self, label, tipBody) end
    end)
    b:SetScript("OnLeave", function() Paint(b, C.off, C.line); GameTooltip:Hide() end)
    b:SetScript("OnClick", onclick)
    return b
end

-- Deslizador con casilla para escribir el valor exacto.
local sliderCount = 0
local function NewSlider(parent, text, minV, maxV, step, fmt, x, y, w, get, set, tipBody)
    sliderCount = sliderCount + 1
    local sname = "UltimateArenasSlider" .. sliderCount
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    holder:SetWidth(w); holder:SetHeight(44)

    local s = CreateFrame("Slider", sname, holder, "OptionsSliderTemplate")
    s:SetPoint("TOPLEFT", holder, "TOPLEFT", 8, -14)
    s:SetWidth(w - 80)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    _G[sname .. "Low"]:SetText(fmt:format(minV))
    _G[sname .. "High"]:SetText(fmt:format(maxV))

    local box = CreateFrame("EditBox", nil, holder)
    box:SetWidth(58); box:SetHeight(20)
    box:SetPoint("LEFT", s, "RIGHT", 12, 0)
    box:SetBackdrop(FLAT)
    Paint(box, C.off, C.line)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetJustifyH("CENTER")
    box:SetAutoFocus(false)
    box:SetTextInsets(3, 3, 0, 0)

    local function Round(v) return math.floor(v / step + 0.5) * step end
    local function UpdateText(v) _G[sname .. "Text"]:SetText(text .. ": " .. fmt:format(v)) end
    local function ShowBox() if not box:HasFocus() then box:SetText(fmt:format(get() or 0)) end end

    s:SetScript("OnValueChanged", function(self, v)
        v = Round(v)
        UpdateText(v)
        if not self.updating and v ~= self.last then
            self.last = v
            set(v)
            ShowBox()
        end
    end)
    s:SetScript("OnMouseUp", function() Refresh() end)

    local function Apply(self)
        local n = tonumber(((self:GetText() or ""):gsub(",", ".")))
        if n then
            n = math.max(minV, math.min(maxV, n))
            set(n)
            s.updating = true; s:SetValue(n); s.last = n; s.updating = false
            UpdateText(n)
        end
        self:ClearFocus()
        ShowBox()
        Refresh()
    end
    box:SetScript("OnEnterPressed", Apply)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); ShowBox() end)
    box:SetScript("OnEditFocusLost", function() ShowBox() end)
    box:SetScript("OnEnter", function(self) Tip(self, text, L["UI_BOX_TIP"]) end)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if tipBody then
        s:SetScript("OnEnter", function(self) Tip(self, text, tipBody) end)
        s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    holder.refresh = function()
        s.updating = true
        local v = get() or minV
        s.last = v
        s:SetValue(v)
        UpdateText(v)
        s.updating = false
        ShowBox()
    end
    holder.Enable = function() s:Enable(); box:EnableMouse(true) end
    holder.Disable = function() s:Disable(); box:EnableMouse(false); box:ClearFocus() end
    return Register(holder)
end

-- Lista desplegable (texturas y fuentes de LibSharedMedia).
local dropList
local function CloseDropList() if dropList then dropList:Hide() end end

local function OpenDropList(owner, items, current, onPick, kind, labelFn)
    if not dropList then
        dropList = CreateFrame("Frame", "UltimateArenasDropList", UIParent)
        dropList:SetFrameStrata("FULLSCREEN_DIALOG")
        dropList:SetBackdrop(FLAT)
        Paint(dropList, C.bg, C.accent)
        dropList:EnableMouse(true)
        dropList:EnableMouseWheel(true)
        dropList.buttons = {}
        dropList.offset = 0
        dropList:SetScript("OnMouseWheel", function(self, delta)
            self.offset = math.max(0, math.min(#self.items - #self.buttons, self.offset - delta))
            self:Fill()
        end)
        function dropList:Fill()
            for i, btn in ipairs(self.buttons) do
                local item = self.items[i + self.offset]
                if item then
                    btn.value = item
                    local text = self.labelFn and self.labelFn(item) or tostring(item)
                    btn.fs:SetText(item == self.current and ("|cff66ccff" .. text .. "|r") or text)
                    if self.kind == "statusbar" then
                        btn.preview:SetTexture(LSM:Fetch("statusbar", item))
                        btn.preview:Show()
                    else
                        btn.preview:Hide()
                    end
                    if self.kind == "font" then
                        local path = LSM:Fetch("font", item)
                        if not (path and btn.fs:SetFont(path, 12, "")) then btn.fs:SetFontObject("GameFontHighlightSmall") end
                    else
                        btn.fs:SetFontObject("GameFontHighlightSmall")
                    end
                    btn:Show()
                else
                    btn:Hide()
                end
            end
        end
        dropList:SetScript("OnHide", function(self)
            if self.owner and self.owner.refresh then self.owner.refresh() end
        end)
        tinsert(UISpecialFrames, "UltimateArenasDropList")
    end
    local MAXB = 14
    for i = #dropList.buttons + 1, MAXB do
        local btn = CreateFrame("Button", nil, dropList)
        btn:SetHeight(18)
        btn:SetPoint("TOPLEFT", dropList, "TOPLEFT", 4, -4 - (i - 1) * 18)
        btn:SetPoint("RIGHT", dropList, "RIGHT", -4, 0)
        btn.preview = btn:CreateTexture(nil, "BACKGROUND")
        btn.preview:SetAllPoints(btn)
        btn.preview:SetVertexColor(0.35, 0.45, 0.55, 0.9)
        btn.fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        btn.fs:SetPoint("LEFT", btn, "LEFT", 6, 0)
        btn:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
        btn:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
        btn:SetScript("OnClick", function(self)
            dropList:Hide()
            if dropList.onPick then dropList.onPick(self.value) end
        end)
        dropList.buttons[i] = btn
    end
    dropList.items, dropList.current, dropList.onPick, dropList.kind = items, current, onPick, kind
    dropList.labelFn = labelFn
    dropList.offset = 0
    for i, v in ipairs(items) do
        if v == current then dropList.offset = math.max(0, math.min(#items - MAXB, i - 3)) end
    end
    local shown = math.min(#items, MAXB)
    dropList:SetWidth(owner:GetWidth())
    dropList:SetHeight(shown * 18 + 8)
    dropList:ClearAllPoints()
    dropList:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    dropList:Fill()
    dropList:Show()
end

local function MediaList(kind)
    local list = {}
    for _, k in ipairs(LSM:List(kind) or {}) do list[#list + 1] = k end
    table.sort(list)
    return list
end

local function NewDropdown(parent, label, x, y, w, kind, get, set, tipBody)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(w); b:SetHeight(26)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetBackdrop(FLAT)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", b, "LEFT", 8, 0)
    fs:SetPoint("RIGHT", b, "RIGHT", -20, 0)
    fs:SetJustifyH("LEFT")
    local arrow = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    arrow:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    arrow:SetText("v")
    local hover = false
    local function Repaint()
        Paint(b, hover and C.panel or C.off, hover and C.accent or C.line)
        fs:SetText("|cffffd100" .. label .. ":|r " .. tostring(get() or "-"))
    end
    b:SetScript("OnClick", function(self)
        if dropList and dropList:IsShown() and dropList.owner == self then CloseDropList(); return end
        OpenDropList(self, MediaList(kind), get(), function(v) set(v); Refresh() end, kind)
        dropList.owner = self
    end)
    b:SetScript("OnEnter", function(self) hover = true; Repaint(); if tipBody then Tip(self, label, tipBody) end end)
    b:SetScript("OnLeave", function() hover = false; Repaint(); GameTooltip:Hide() end)
    b:SetScript("OnHide", function(self) if dropList and dropList.owner == self then CloseDropList() end end)
    b.refresh = Repaint
    return Register(b)
end

-- Selector de opciones como lista desplegable (combobox): "Etiqueta: valor  v".
local function NewCycle(parent, label, x, y, w, listFn, nameFn, get, set, tipBody)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(w); b:SetHeight(26)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetBackdrop(FLAT)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", b, "LEFT", 8, 0)
    fs:SetPoint("RIGHT", b, "RIGHT", -20, 0)
    fs:SetJustifyH("LEFT")
    local arrow = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    arrow:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    arrow:SetText("v")
    local hover = false
    local function Repaint()
        local open = dropList and dropList:IsShown() and dropList.owner == b
        Paint(b, (hover or open) and C.panel or C.off, (hover or open) and C.accent or C.line)
        local v = get()
        fs:SetText("|cffffd100" .. label .. ":|r " .. (v ~= nil and nameFn(v) or "-"))
    end
    b:SetScript("OnClick", function(self)
        if dropList and dropList:IsShown() and dropList.owner == self then CloseDropList(); return end
        local list = type(listFn) == "function" and listFn() or listFn
        if #list == 0 then return end
        local prev = dropList and dropList.owner
        OpenDropList(self, list, get(), function(v) set(v); Refresh() end, nil, nameFn)
        dropList.owner = self
        if prev and prev ~= self and prev.refresh then prev.refresh() end
        Repaint()
    end)
    b:SetScript("OnEnter", function(self) hover = true; Repaint(); if tipBody then Tip(self, label, tipBody) end end)
    b:SetScript("OnLeave", function() hover = false; Repaint(); GameTooltip:Hide() end)
    b:SetScript("OnHide", function(self) if dropList and dropList.owner == self then CloseDropList() end end)
    b.refresh = Repaint
    return Register(b)
end

-- Casilla de texto de una línea (Intro para aplicar).
local function NewEdit(parent, label, x, y, w, get, set, tipBody)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    holder:SetWidth(w); holder:SetHeight(26)
    local lbl = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lbl:SetPoint("LEFT", holder, "LEFT", 2, 0)
    lbl:SetText(label)
    local box = CreateFrame("EditBox", nil, holder)
    box:SetPoint("LEFT", lbl, "RIGHT", 8, 0)
    box:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
    box:SetHeight(22)
    box:SetBackdrop(FLAT)
    Paint(box, C.off, C.line)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetAutoFocus(false)
    box:SetTextInsets(6, 6, 0, 0)
    local function Show() if not box:HasFocus() then box:SetText(tostring(get() or "")) end end
    box:SetScript("OnEnterPressed", function(self) set(self:GetText()); self:ClearFocus(); Show(); Refresh() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); Show() end)
    box:SetScript("OnEditFocusLost", Show)
    if tipBody then
        box:SetScript("OnEnter", function(self) Tip(self, label, tipBody) end)
        box:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    holder.box = box
    holder.refresh = Show
    holder.Enable = function() box:EnableMouse(true) end
    holder.Disable = function() box:EnableMouse(false); box:ClearFocus() end
    return Register(holder)
end

-- Recuadro explicativo (alto según el texto).
local function InfoBox(parent, title, body, x, y, w)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    f:SetWidth(w)
    f:SetBackdrop(FLAT)
    Paint(f, C.panel, C.line)
    local t = Text(f, title, 10, -8, "GameFontNormal", C.accent[1], C.accent[2], C.accent[3], w - 20)
    local b = Text(f, body, 10, -26, "GameFontHighlightSmall", 0.85, 0.85, 0.85, w - 20)
    b:SetSpacing(2)
    f.body = b
    f.Resize = function()
        local h = (b:GetStringHeight() or 14) + 38
        f:SetHeight(h)
        return h
    end
    f:Resize()
    return f
end

-- Atenúa e inhabilita un control cuando su condición previa no se cumple.
local function Dependent(control, isEnabled)
    local base = control.refresh
    control.refresh = function()
        if base then base() end
        local ok = isEnabled()
        control:SetAlpha(ok and 1 or 0.4)
        if ok then control:Enable() else control:Disable() end
    end
    return control
end

------------------------------------------------------------------------
-- Colocación automática en dos columnas dentro de una pestaña
------------------------------------------------------------------------
local Flow = {}
Flow.__index = Flow

local function NewFlow(parent)
    return setmetatable({ parent = parent, rowY = -6, rowH = 0, first = true, lastCol = 0 }, Flow)
end

-- col: 0 = ancho completo, 1 = izquierda, 2 = derecha (misma fila que la última izquierda)
function Flow:Place(col, h, gap)
    if not (col == 2 and self.lastCol == 1) then
        if not self.first then self.rowY = self.rowY - self.rowH - (gap or 8) end
        self.first = false
        self.rowH = 0
    end
    if h > self.rowH then self.rowH = h end
    self.lastCol = col
    local x = (col == 2) and COL2 or 0
    local w = (col == 0) and FULL or HALF
    return x, self.rowY, w
end

function Flow:Header(text)
    local x, y = self:Place(0, 18, self.first and 0 or 14)
    local fs = Text(self.parent, text, x + 2, y - 2, "GameFontNormal", C.accent[1], C.accent[2], C.accent[3])
    local line = self.parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", self.parent, "LEFT", FULL, 0)
    line:SetTexture(C.line[1], C.line[2], C.line[3], 1)
    return fs
end

function Flow:Hint(text)
    local x, y, w = self:Place(0, 14)
    local fs = Text(self.parent, text, x + 2, y, "GameFontHighlightSmall", HINT[1], HINT[2], HINT[3], w - 4)
    self.rowH = math.max(14, fs:GetStringHeight() or 14)
    return fs
end

-- Texto de presentación de la pestaña: franja con borde a la izquierda en color de acento.
function Flow:Intro(text)
    local x, y, w = self:Place(0, 20)
    local bar = self.parent:CreateTexture(nil, "ARTWORK")
    bar:SetWidth(3)
    bar:SetTexture(C.accent[1], C.accent[2], C.accent[3], 1)
    local fs = Text(self.parent, text, x + 12, y - 2, "GameFontHighlight", 0.85, 0.85, 0.85, w - 16)
    local h = math.max(16, fs:GetStringHeight() or 16) + 4
    bar:SetPoint("TOPLEFT", self.parent, "TOPLEFT", x + 2, y)
    bar:SetHeight(h)
    self.rowH = h + 6
    return fs
end

function Flow:Info(title, body)
    local x, y, w = self:Place(0, 40)
    local box = InfoBox(self.parent, title, body, x, y, w)
    self.rowH = box:Resize()
    return box
end

function Flow:Toggle(col, label, get, set, tip)
    local x, y, w = self:Place(col, 26)
    return NewToggle(self.parent, label, x, y, w, 26, get, set, tip)
end

function Flow:Cycle(col, label, list, nameFn, get, set, tip)
    local x, y, w = self:Place(col, 26)
    return NewCycle(self.parent, label, x, y, w, list, nameFn, get, set, tip)
end

function Flow:Slider(col, label, minV, maxV, step, fmt, get, set, tip)
    local x, y, w = self:Place(col, 44, 6)
    return NewSlider(self.parent, label, minV, maxV, step, fmt, x, y, w, get, set, tip)
end

function Flow:Dropdown(col, label, kind, get, set, tip)
    local x, y, w = self:Place(col, 26)
    return NewDropdown(self.parent, label, x, y, w, kind, get, set, tip)
end

function Flow:Button(col, label, onclick, tip, width)
    local x, y, w = self:Place(col, 24)
    return NewButton(self.parent, label, x, y, width or w, 24, onclick, tip)
end

function Flow:Edit(col, label, get, set, tip)
    local x, y, w = self:Place(col, 26)
    return NewEdit(self.parent, label, x, y, w, get, set, tip)
end

function Flow:Height()
    return -(self.rowY - self.rowH) + 12
end

------------------------------------------------------------------------
-- Datos para los selectores
------------------------------------------------------------------------
local function Named(prefix) return function(v) return L[prefix .. tostring(v)] or tostring(v) end end
local function Fmt(v) return v end

local GROWTH = { 1, 2, 3, 4 }
local ANCHORS = { "LEFT", "CENTER", "RIGHT" }

local function LayoutList()
    local list = {}
    for k in pairs(UAMixin.layouts) do list[#list + 1] = k end
    table.sort(list, function(a, b) return (UAMixin.layouts[a].name or a) < (UAMixin.layouts[b].name or b) end)
    return list
end
local function LayoutName(k) return UAMixin.layouts[k] and UAMixin.layouts[k].name or k end

local ELEMENTS = { "specIcon", "trinket", "racial", "dispel" }
local ELEMENT_UPDATE = {
    specIcon = "UpdateSpecIconSettings", trinket = "UpdateTrinketSettings",
    racial = "UpdateRacialSettings", dispel = "UpdateDispelSettings",
}
local TEXTS = { "name", "health", "power", "specName", "castbar" }
local WIDGETS = { "targetIndicator", "partyTargetIndicators", "focusIndicator", "combatIndicator" }
local DR_STYLES = { "normal", "bright", "noglow", "thick", "thin", "none" }
local DR_STYLE_FLAGS = { "brightDRBorder", "drBorderGlowOff", "thickPixelBorder", "thinPixelBorder", "disableDRBorder" }

local selElement, selText, selWidget, selDRCat, selDRIcon = "trinket", "name", "targetIndicator", "Stun", "Stun"

local function CallUpdate(method, tbl)
    local ua = UA()
    if InCombatLockdown() then Msg(L["ERR_COMBAT"]); return end
    ua[method](ua, tbl)
end

------------------------------------------------------------------------
-- Botón del minimapa
------------------------------------------------------------------------
local function MM() return ns.minimapDB end

local function PlaceMinimapButton()
    local mm = MM()
    local btn = minimapBtn
    btn:ClearAllPoints()
    if mm.free and mm.x and mm.y then
        if btn:GetParent() ~= UIParent then btn:SetParent(UIParent) end
        local k = UIParent:GetEffectiveScale() / btn:GetEffectiveScale()
        btn:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", mm.x * k, mm.y * k)
    else
        if btn:GetParent() ~= Minimap then btn:SetParent(Minimap) end
        local a = math.rad(mm.angle or 200)
        btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
    end
end

local function SaveFreePosition()
    local btn = minimapBtn
    if not btn then return end
    local left, bottom = btn:GetLeft(), btn:GetBottom()
    if not left or not bottom then return end
    local k = btn:GetEffectiveScale() / UIParent:GetEffectiveScale()
    MM().x, MM().y = left * k, bottom * k
end

local function RefreshMinimapButton()
    if not minimapBtn or not MM() then return end
    if MM().hide then minimapBtn:Hide() else minimapBtn:Show() end
    PlaceMinimapButton()
    minimapBtn.icon:SetDesaturated(not ns:IsEnabled())
end
ns.RefreshMinimapButton = RefreshMinimapButton

local function ToggleTest()
    local ua = UA()
    if ua:IsTestShown() then ua:HideTest() else ua:Test(true) end
    Refresh()
end
ns.ToggleTest = ToggleTest

local function BuildMinimapButton()
    local btn = CreateFrame("Button", "UltimateArenasMinimapButton", Minimap)
    minimapBtn = btn
    btn:SetWidth(31); btn:SetHeight(31)
    btn:SetFrameStrata("MEDIUM"); btn:SetFrameLevel(8)
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetWidth(20); bg:SetHeight(20)
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 7, -5)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetWidth(18); icon:SetHeight(18)
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 7, -6)
    icon:SetTexture("Interface\\Icons\\Achievement_Arena_3v3_7")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetWidth(53); border:SetHeight(53)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetMovable(true)
    btn:SetClampedToScreen(true)

    btn:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            ToggleTest()
        else
            ns:ToggleWindow()
        end
    end)
    btn:SetScript("OnDragStart", function(self)
        if MM().locked then return end
        if MM().free then
            self.dragging = true
            self:StartMoving()
            return
        end
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            MM().angle = math.deg(math.atan2(py / s - my, px / s - mx))
            PlaceMinimapButton()
        end)
    end)
    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        if self.dragging then
            self.dragging = false
            self:StopMovingOrSizing()
            SaveFreePosition()
            PlaceMinimapButton()
        end
    end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("UltimateArenas", 0.4, 0.8, 1)
        GameTooltip:AddLine(ns:IsEnabled() and L["ENABLED"] or L["DISABLED"])
        GameTooltip:AddLine(L["UI_TIP_LEFT"], 0.8, 0.8, 0.8)
        GameTooltip:AddLine(L["UI_TIP_RIGHT"], 0.8, 0.8, 0.8)
        if not MM().locked then GameTooltip:AddLine(L["UI_TIP_DRAG"], 0.8, 0.8, 0.8) end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    RefreshMinimapButton()
end

------------------------------------------------------------------------
-- Diálogos propios (nombre de perfil y confirmaciones)
------------------------------------------------------------------------
local dialog
local function ShowDialog(title, text, withInput, defaultText, onAccept)
    if not dialog then
        dialog = CreateFrame("Frame", "UltimateArenasDialog", UIParent)
        dialog:SetWidth(360); dialog:SetHeight(150)
        dialog:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
        dialog:SetFrameStrata("FULLSCREEN_DIALOG")
        dialog:SetBackdrop(FLAT)
        Paint(dialog, C.bg, C.accent)
        dialog:EnableMouse(true)
        dialog.title = Text(dialog, "", 14, -12, "GameFontNormal", C.accent[1], C.accent[2], C.accent[3], 332)
        dialog.text = Text(dialog, "", 14, -34, "GameFontHighlightSmall", 0.85, 0.85, 0.85, 332)
        local box = CreateFrame("EditBox", nil, dialog)
        box:SetPoint("TOPLEFT", dialog, "TOPLEFT", 14, -74)
        box:SetWidth(332); box:SetHeight(24)
        box:SetBackdrop(FLAT)
        Paint(box, C.off, C.line)
        box:SetFontObject("GameFontHighlight")
        box:SetAutoFocus(false)
        box:SetTextInsets(6, 6, 0, 0)
        box:SetScript("OnEscapePressed", function() dialog:Hide() end)
        box:SetScript("OnEnterPressed", function() dialog.ok:Click() end)
        dialog.box = box
        dialog.ok = NewButton(dialog, L["UI_ACCEPT"], 14, -114, 160, 24, function()
            local fn = dialog.onAccept
            local value = dialog.box:IsShown() and dialog.box:GetText() or nil
            dialog:Hide()
            if fn then fn(value) end
        end)
        dialog.cancel = NewButton(dialog, L["UI_CANCEL"], 186, -114, 160, 24, function() dialog:Hide() end)
        tinsert(UISpecialFrames, "UltimateArenasDialog")
    end
    dialog.title:SetText(title)
    dialog.text:SetText(text or "")
    dialog.onAccept = onAccept
    if withInput then
        dialog.box:Show()
        dialog.box:SetText(defaultText or "")
        dialog.box:SetFocus()
        dialog.box:HighlightText()
    else
        dialog.box:Hide()
    end
    dialog:Show()
    dialog:Raise()
end

------------------------------------------------------------------------
-- Pestañas
------------------------------------------------------------------------
local TABS = {
    "UI_TAB_GENERAL", "UI_TAB_FRAMES", "UI_TAB_PIECES", "UI_TAB_CASTBAR", "UI_TAB_TEXT", "UI_TAB_WIDGETS",
    "UI_TAB_DR", "UI_TAB_RACIALS", "UI_TAB_DISPELS", "UI_TAB_ALERTS", "UI_TAB_LOOK", "UI_TAB_PROFILES", "UI_TAB_MINIMAP",
}

local builders = {}

-- 1. General -------------------------------------------------------------
builders[1] = function(F)
    F:Header(L["H_LAYOUT"])
    F:Cycle(1, L["OPT_LAYOUT"], LayoutList, LayoutName,
        function() return P().currentLayout end,
        function(v)
            if InCombatLockdown() then Msg(L["ERR_COMBAT"]); return end
            UA():SetLayout(nil, v)
        end, L["OPT_LAYOUT_TIP"])
    F:Cycle(2, L["OPT_TEST_UNITS"], { 2, 3, 5 }, function(v) return tostring(v) end,
        function() return UAMixin.testUnits or 3 end,
        function(v) UAMixin.testUnits = v; if UA():IsTestShown() then UA():Test() end end)

    F:Header(L["H_NAMES"])
    F:Toggle(1, L["OPT_SHOW_NAMES"], function() return P().showNames end,
        function(v) P().showNames = v; if v then P().showArenaNumber = false end; Rebuild() end)
    F:Toggle(2, L["OPT_SHOW_NUMBER"], function() return P().showArenaNumber end,
        function(v) P().showArenaNumber = v; if v then P().showNames = false end; Rebuild() end, L["OPT_SHOW_NUMBER_TIP"])
    F:Toggle(1, L["OPT_CLASS_COLORS"], function() return P().classColors end,
        function(v) P().classColors = v; Rebuild() end)
    F:Toggle(2, L["OPT_CLASS_NAMES"], function() return P().classColorNames end,
        function(v) P().classColorNames = v; Rebuild() end)
    F:Toggle(1, L["OPT_CLASS_FRAME"], function() return P().classColorFrameTexture end,
        function(v) P().classColorFrameTexture = v; if v then P().darkMode = false end; Rebuild() end, L["OPT_CLASS_FRAME_TIP"])
    F:Toggle(2, L["OPT_HIDE_CLASS_ICON"], function() return P().hideClassIcon end,
        function(v) P().hideClassIcon = v; Rebuild() end)
    F:Toggle(1, L["OPT_MYSTERY_GRAY"], function() return P().colorMysteryGray end,
        function(v) P().colorMysteryGray = v; Rebuild() end, L["OPT_MYSTERY_GRAY_TIP"])
    F:Toggle(0, L["OPT_KEEP_BLIZZ"], function() return P().keepBlizzardFrames end,
        function(v) P().keepBlizzardFrames = v; UAMixin.UpdateBlizzVisibility() end, L["OPT_KEEP_BLIZZ_TIP"])

    F:Info(L["INFO_HOWTO_T"], L["INFO_HOWTO"])
end

-- 2. Marcos (tamaño, posición y texturas del diseño) ----------------------
builders[2] = function(F, page)
    F:Header(L["H_POSITION"])
    local function FS(key) return function() return LDB()[key] end end
    local function SetF(key) return function(v) LDB()[key] = v; CallUpdate("UpdateFrameSettings", LDB()) end end
    F:Slider(1, L["OPT_POS_X"], -1000, 1000, 1, "%d", FS("posX"), SetF("posX"))
    F:Slider(2, L["OPT_POS_Y"], -1000, 1000, 1, "%d", FS("posY"), SetF("posY"))
    F:Slider(1, L["OPT_SPACING"], 0, 100, 1, "%d", FS("spacing"), SetF("spacing"), L["OPT_SPACING_TIP"])
    F:Cycle(2, L["OPT_GROWTH"], GROWTH, Named("GROWTH_"), FS("growthDirection"), SetF("growthDirection"))
    F:Slider(1, L["OPT_SCALE"], 0.3, 3, 0.01, "%.2f", FS("scale"), SetF("scale"))
    F:Slider(2, L["OPT_CLASSICON_FONT"], 2, 48, 1, "%d", FS("classIconFontSize"), SetF("classIconFontSize"), L["OPT_CDFONT_TIP"])

    F:Header(L["H_TEXTURES"])
    local function Tex(key, def)
        return function()
            local t = LDB().textures
            return (t and t[key]) or def
        end, function(v)
            local l = LDB()
            l.textures = l.textures or {
                generalStatusBarTexture = "UA Default",
                healStatusBarTexture = "UA Default",
                castbarStatusBarTexture = "UA Default",
            }
            l.textures[key] = v
            UA():UpdateTextures()
        end
    end
    local g1, s1 = Tex("generalStatusBarTexture", "UA Default")
    F:Dropdown(1, L["OPT_TEX_GENERAL"], "statusbar", g1, s1, L["OPT_TEX_GENERAL_TIP"])
    local g2, s2 = Tex("healStatusBarTexture", "UA Default")
    F:Dropdown(2, L["OPT_TEX_HEALER"], "statusbar", g2, s2, L["OPT_TEX_HEALER_TIP"])
    F:Toggle(0, L["OPT_HEALER_STACK"], function() return LDB().retextureHealerClassStackOnly end,
        function(v) LDB().retextureHealerClassStackOnly = v; UA():UpdateTextures() end, L["OPT_HEALER_STACK_TIP"])
    F:Toggle(0, L["OPT_REPLACE_CLASSICON"], function() return LDB().replaceClassIcon end,
        function(v) LDB().replaceClassIcon = v; Rebuild() end, L["OPT_REPLACE_CLASSICON_TIP"])

    -- Opciones propias de cada diseño (se reconstruyen al cambiar de diseño)
    F:Header(L["H_LAYOUT_OPTS"])
    local holder = CreateFrame("Frame", nil, page)
    local x, y = F:Place(0, 10)
    holder:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    holder:SetWidth(FULL); holder:SetHeight(10)
    local built = {}
    local flowEndY = y
    local function BuildLayoutOptions()
        local key = P().currentLayout
        for k, f in pairs(built) do f:Hide() end
        if not built[key] then
            local f = CreateFrame("Frame", nil, holder)
            f:SetPoint("TOPLEFT"); f:SetWidth(FULL)
            local LF = NewFlow(f)
            local opts = UAMixin.layouts[key] and UAMixin.layouts[key].options or {}
            if #opts == 0 then LF:Hint(L["LAYOUT_NO_OPTS"]) end
            local col = 1
            for _, o in ipairs(opts) do
                local get = function() return LDB()[o.key] end
                local set = function(v) LDB()[o.key] = v; Rebuild() end
                if o.type == "toggle" then
                    LF:Toggle(col, L[o.label] or o.label, get, set)
                else
                    local fmt = (o.step and o.step < 1) and "%.1f" or "%d"
                    LF:Slider(col, L[o.label] or o.label, o.min, o.max, o.step or 1, fmt, get,
                        function(v) LDB()[o.key] = v; Rebuild() end)
                end
                col = (col == 1) and 2 or 1
            end
            f:SetHeight(LF:Height())
            built[key] = f
        end
        built[key]:Show()
        holder:SetHeight(built[key]:GetHeight())
        page:SetHeight(-flowEndY + built[key]:GetHeight() + 20)
        for _, w in ipairs(widgets) do if w.refresh and w:IsVisible() then w.refresh() end end
    end
    tabRefresh.layoutOpts = function()
        if holder:IsVisible() and holder.layout ~= P().currentLayout then
            holder.layout = P().currentLayout
            BuildLayoutOptions()
        end
    end
    holder:SetScript("OnShow", function() holder.layout = nil; tabRefresh.layoutOpts() end)
end

-- 3. Piezas: icono de especialización, abalorio, racial y disipación --------
builders[3] = function(F)
    F:Header(L["H_PIECES"])
    F:Cycle(0, L["OPT_PIECE"], ELEMENTS, Named("PIECE_"), function() return selElement end,
        function(v) selElement = v end, L["OPT_PIECE_TIP"])
    local function T() return LDB()[selElement] end
    local function Set(key) return function(v) T()[key] = v; CallUpdate(ELEMENT_UPDATE[selElement], T()) end end
    F:Slider(1, L["OPT_POS_X"], -700, 700, 1, "%d", function() return T().posX end, Set("posX"))
    F:Slider(2, L["OPT_POS_Y"], -700, 700, 1, "%d", function() return T().posY end, Set("posY"))
    F:Slider(1, L["OPT_SCALE"], 0.1, 5, 0.01, "%.2f", function() return T().scale end, Set("scale"))
    Dependent(F:Slider(2, L["OPT_FONT_SIZE"], 2, 48, 1, "%d", function() return T().fontSize or 12 end, Set("fontSize"), L["OPT_CDFONT_TIP"]),
        function() return selElement ~= "specIcon" end)
    F:Info(L["INFO_PIECES_T"], L["INFO_PIECES"])
end

-- 4. Barra de lanzamiento ---------------------------------------------------
builders[4] = function(F)
    local function CB() return LDB().castBar end
    local function Set(key) return function(v) CB()[key] = v; CallUpdate("UpdateCastBarSettings", CB()) end end
    local function SetRebuild(key) return function(v) CB()[key] = v; Rebuild() end end

    F:Header(L["H_CAST_LOOK"])
    F:Toggle(1, L["OPT_CB_MODERN"], function() return CB().useModernCastbars end, SetRebuild("useModernCastbars"), L["OPT_CB_MODERN_TIP"])
    Dependent(F:Toggle(2, L["OPT_CB_KEEPTEX"], function() return CB().keepDefaultModernTextures end, SetRebuild("keepDefaultModernTextures"), L["OPT_CB_KEEPTEX_TIP"]),
        function() return CB().useModernCastbars end)
    Dependent(F:Toggle(1, L["OPT_CB_SIMPLE"], function() return CB().simpleCastbar end, SetRebuild("simpleCastbar"), L["OPT_CB_SIMPLE_TIP"]),
        function() return CB().useModernCastbars end)
    F:Toggle(2, L["OPT_CB_NOSHIELD"], function() return CB().hideBorderShield end, Set("hideBorderShield"), L["OPT_CB_NOSHIELD_TIP"])
    F:Toggle(1, L["OPT_CB_NOSPARK"], function() return CB().hideCastbarSpark end, Set("hideCastbarSpark"))
    F:Toggle(2, L["OPT_CB_NOICON"], function() return CB().hideCastbarIcon end, Set("hideCastbarIcon"))
    Dependent(F:Dropdown(0, L["OPT_TEX_CAST"], "statusbar",
        function() local t = LDB().textures; return (t and t.castbarStatusBarTexture) or "UA Default" end,
        function(v)
            local l = LDB()
            l.textures = l.textures or { generalStatusBarTexture = "UA Default", healStatusBarTexture = "UA Default", castbarStatusBarTexture = "UA Default" }
            l.textures.castbarStatusBarTexture = v
            UA():UpdateTextures()
        end, L["OPT_TEX_CAST_TIP"]),
        function() return not (CB().useModernCastbars and CB().keepDefaultModernTextures) end)

    F:Header(L["H_CAST_POS"])
    F:Slider(1, L["OPT_POS_X"], -700, 700, 1, "%d", function() return CB().posX end, Set("posX"))
    F:Slider(2, L["OPT_POS_Y"], -700, 700, 1, "%d", function() return CB().posY end, Set("posY"))
    F:Slider(1, L["OPT_SCALE"], 0.1, 5, 0.01, "%.2f", function() return CB().scale end, Set("scale"))
    F:Slider(2, L["OPT_WIDTH"], 10, 400, 1, "%d", function() return CB().width end, Set("width"))
    F:Header(L["H_CAST_ICON"])
    F:Slider(1, L["OPT_ICON_X"], -500, 500, 1, "%d", function() return CB().iconPosX or 0 end, Set("iconPosX"))
    F:Slider(2, L["OPT_ICON_Y"], -500, 500, 1, "%d", function() return CB().iconPosY or 0 end, Set("iconPosY"))
    F:Slider(1, L["OPT_ICON_SCALE"], 0.1, 5, 0.01, "%.2f", function() return CB().iconScale or 1 end, Set("iconScale"))
end

-- 5. Textos ----------------------------------------------------------------
local TEXT_KEYS = {
    name = { "nameAnchor", "nameSize", "nameOffsetX", "nameOffsetY", 0.2, 3 },
    health = { "healthAnchor", "healthSize", "healthOffsetX", "healthOffsetY", 0.05, 5 },
    power = { "powerAnchor", "powerSize", "powerOffsetX", "powerOffsetY", 0.05, 5 },
    specName = { "specNameAnchor", "specNameSize", "specNameOffsetX", "specNameOffsetY", 0.05, 5 },
    castbar = { "castbarAnchor", "castbarSize", "castbarOffsetX", "castbarOffsetY", 0.05, 5 },
}
builders[5] = function(F)
    F:Header(L["H_FONTS"])
    local function Set(key) return function(v) LDB()[key] = v; Rebuild() end end
    F:Toggle(0, L["OPT_CHANGE_FONT"], function() return LDB().changeFont end, Set("changeFont"), L["OPT_CHANGE_FONT_TIP"])
    local fontOn = function() return LDB().changeFont end
    Dependent(F:Dropdown(1, L["OPT_FRAME_FONT"], "font", function() return LDB().frameFont end, Set("frameFont"), L["OPT_FRAME_FONT_TIP"]), fontOn)
    Dependent(F:Dropdown(2, L["OPT_CD_FONT"], "font", function() return LDB().cdFont end, Set("cdFont"), L["OPT_CD_FONT_TIP"]), fontOn)
    Dependent(F:Cycle(1, L["OPT_OUTLINE"], { "", "OUTLINE", "THICKOUTLINE" }, Named("OUTLINE_"),
        function() local v = LDB().fontOutline; if v == nil then return "OUTLINE" end; return v end, Set("fontOutline")), fontOn)
    F:Slider(2, L["OPT_FONT_SIZE"], 6, 32, 1, "%d", function() return LDB().size or 10 end, Set("size"))

    F:Header(L["H_NAME_FONT"])
    local function NF() return P().nameFont end
    F:Cycle(1, L["OPT_NAME_FONT_MODE"], { "auto", "layout", "custom" }, Named("NAMEFONT_"),
        function() return NF().mode end, function(v) NF().mode = v; ns.RefreshNameFonts() end, L["OPT_NAME_FONT_MODE_TIP"])
    Dependent(F:Dropdown(2, L["OPT_NAME_FONT"], "font", function() return NF().font end,
        function(v) NF().font = v; ns.RefreshNameFonts() end, L["OPT_NAME_FONT_TIP"]),
        function() return NF().mode == "custom" end)
    F:Hint(L["NAME_FONT_HINT"])

    F:Header(L["H_TEXT_POS"])
    F:Cycle(0, L["OPT_TEXT"], TEXTS, Named("TEXT_"), function() return selText end, function(v) selText = v end)
    local function TS()
        local l = LDB()
        l.textSettings = l.textSettings or {}
        return l.textSettings
    end
    local function K(i) return TEXT_KEYS[selText][i] end
    local function SetT(i) return function(v) TS()[K(i)] = v; CallUpdate("UpdateTextPositions", TS()) end end
    F:Cycle(1, L["OPT_ANCHOR"], ANCHORS, Named("ANCHOR_"), function() return TS()[K(1)] or "CENTER" end, SetT(1))
    F:Slider(2, L["OPT_TEXT_SIZE"], 0.05, 5, 0.05, "%.2f", function() return TS()[K(2)] or 1 end, SetT(2))
    F:Slider(1, L["OPT_POS_X"], -200, 200, 1, "%d", function() return TS()[K(3)] or 0 end, SetT(3))
    F:Slider(2, L["OPT_POS_Y"], -200, 200, 1, "%d", function() return TS()[K(4)] or 0 end, SetT(4))
    F:Button(1, L["OPT_RESET_TEXT"], function()
        local layout = UAMixin.layouts[P().currentLayout]
        local d = layout and layout.defaultSettings and layout.defaultSettings.textSettings or {}
        for i = 1, 4 do TS()[K(i)] = d[K(i)] end
        CallUpdate("UpdateTextPositions", TS())
        Refresh()
    end)
end

-- 6. Indicadores --------------------------------------------------------------
builders[6] = function(F, page)
    F:Header(L["H_WIDGETS"])
    if not ns.WidgetIcons or not UAMixin.widgetIconList then
        -- WoW no cargó todos los archivos (pasa al instalar una versión nueva sin reiniciar el juego)
        F:Info(L["INFO_RESTART_T"], L["INFO_RESTART"])
        return
    end
    local holder
    F:Cycle(0, L["OPT_WIDGET"], WIDGETS, Named("WIDGET_"), function() return selWidget end, function(v)
        selWidget = v
        if holder then holder.show() end
    end)

    -- Un bloque de opciones por indicador; se ve solo el elegido.
    local x, y = F:Place(0, 10)
    holder = CreateFrame("Frame", nil, page)
    holder:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    holder:SetWidth(FULL); holder:SetHeight(10)
    local blocks, maxH = {}, 10

    local function Apply()
        if InCombatLockdown() then Msg(L["ERR_COMBAT"]); return end
        UA():UpdateWidgetSettings(LDB().widgets)
        ns.WidgetIcons:Apply()
        if UA():IsTestShown() then UA():Test() end
        Refresh()
    end

    for _, key in ipairs(WIDGETS) do
        local f = CreateFrame("Frame", nil, holder)
        f:SetPoint("TOPLEFT"); f:SetWidth(FULL)
        local LF = NewFlow(f)
        local function W()
            local l = LDB()
            l.widgets = l.widgets or {}
            l.widgets[key] = l.widgets[key] or {}
            return l.widgets[key]
        end
        local function Set(k) return function(v) W()[k] = v; Apply() end end
        local on = function() return W().enabled end
        local iconKey = (key == "partyTargetIndicators") and "partyCounter" or key
        local function IC()
            local wi = P().widgetIcons
            wi[iconKey] = wi[iconKey] or {}
            return wi[iconKey]
        end
        local function SetI(k) return function(v) IC()[k] = v; Apply() end end

        LF:Toggle(0, L["OPT_WIDGET_ON"], on, Set("enabled"))

        if key == "targetIndicator" or key == "focusIndicator" then
            -- Rejilla de iconos
            local gx, gy = LF:Place(0, 54)
            local grid = CreateFrame("Frame", nil, f)
            grid:SetPoint("TOPLEFT", f, "TOPLEFT", gx, gy)
            grid:SetWidth(FULL); grid:SetHeight(54)
            Text(grid, L["OPT_WIDGET_ICON"], 2, 0, "GameFontNormalSmall")
            local gbuttons = {}
            for i, d in ipairs(UAMixin.widgetIconList) do
                local b = CreateFrame("Button", nil, grid)
                b:SetWidth(29); b:SetHeight(29)
                b:SetPoint("TOPLEFT", grid, "TOPLEFT", (i - 1) * 32, -18)
                b:SetBackdrop(FLAT)
                b.icon = b:CreateTexture(nil, "ARTWORK")
                b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3)
                b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
                Compat.DecorateTexture(b.icon)
                b.key = d.key
                b:SetScript("OnClick", function() IC().icon = d.key; Apply() end)
                b:SetScript("OnEnter", function(self)
                    Tip(self, L["ICON_" .. d.key], (not ns.WidgetIcons:HasFile(d.tex)) and L["ICON_MISSING"] or nil)
                end)
                b:SetScript("OnLeave", function() GameTooltip:Hide() end)
                gbuttons[#gbuttons + 1] = b
            end
            local missing = Text(grid, "|cffff5555" .. L["ICON_MISSING_SHORT"] .. "|r", 60, 0, "GameFontNormalSmall")
            grid.refresh = function()
                grid:SetAlpha(on() and 1 or 0.4)
                local _, myClass = UnitClass("player")
                local anyMissing = false
                for _, b in ipairs(gbuttons) do
                    local d = UAMixin.widgetIconByKey[b.key]
                    if ns.WidgetIcons:HasFile(d.tex) then
                        b.icon:SetAlpha(1)
                    else
                        anyMissing = true
                        b.icon:SetAlpha(0.25)   -- se pinta la mira como reserva, apagada
                    end
                    ns.WidgetIcons:Paint(b.icon, key, myClass, b.key)
                    local sel = (IC().icon == b.key)
                    Paint(b, sel and C.panel or C.off, sel and C.accent or C.line)
                end
                if anyMissing then missing:Show() else missing:Hide() end
            end
            Register(grid)
            Dependent(LF:Cycle(1, L["OPT_MARK_COLOR"], UAMixin.markColorList, Named("MCOLOR_"),
                function() return IC().color or (IC().classColor and "class") or "original" end, SetI("color"), L["OPT_MARK_COLOR_TIP"]), on)
            Dependent(LF:Slider(2, L["OPT_ALPHA"], 0.1, 1, 0.05, "%.2f", function() return IC().alpha or 1 end, SetI("alpha")), on)
        elseif key == "partyTargetIndicators" then
            Dependent(LF:Cycle(1, L["OPT_BOX_COLOR"], UAMixin.boxColorList, Named("MCOLOR_"),
                function() return IC().boxColor or "red" end, SetI("boxColor")), on)
            Dependent(LF:Slider(2, L["OPT_ALPHA"], 0.1, 1, 0.05, "%.2f", function() return IC().boxAlpha or 0.85 end, SetI("boxAlpha")), on)
            Dependent(LF:Slider(1, L["OPT_BOX_SIZE"], 8, 48, 1, "%d", function() return IC().size or 18 end, SetI("size")), on)
            Dependent(LF:Slider(2, L["OPT_FONT_SIZE"], 6, 32, 1, "%d", function() return IC().fontSize or 13 end, SetI("fontSize")), on)
            Dependent(LF:Cycle(1, L["OPT_TEXT_COLOR"], UAMixin.textColorList, Named("MCOLOR_"),
                function() return IC().textColor or "white" end, SetI("textColor")), on)
            Dependent(LF:Toggle(2, L["OPT_BOX_BORDER"], function() return IC().border end, SetI("border")), on)
            Dependent(LF:Toggle(0, L["OPT_COUNT_ME"], function() return IC().includeMe end, SetI("includeMe"), L["OPT_COUNT_ME_TIP"]), on)
        end

        Dependent(LF:Slider(1, L["OPT_SCALE"], 0.1, 3, 0.01, "%.2f", function() return W().scale or 1 end, Set("scale")), on)
        Dependent(LF:Button(2, L["OPT_RESET_WIDGET"], function()
            local layout = UAMixin.layouts[P().currentLayout]
            local d = layout.defaultSettings.widgets and layout.defaultSettings.widgets[key] or {}
            W().scale, W().posX, W().posY = d.scale or 1, d.posX or 0, d.posY or 0
            Apply()
        end), on)
        Dependent(LF:Slider(1, L["OPT_POS_X"], -500, 500, 1, "%d", function() return W().posX or 0 end, Set("posX")), on)
        Dependent(LF:Slider(2, L["OPT_POS_Y"], -500, 500, 1, "%d", function() return W().posY or 0 end, Set("posY")), on)

        f:SetHeight(LF:Height())
        if LF:Height() > maxH then maxH = LF:Height() end
        f:Hide()
        blocks[key] = f
    end

    holder.show = function()
        for k, f in pairs(blocks) do if k == selWidget then f:Show() else f:Hide() end end
        for _, w in ipairs(widgets) do if w.refresh and w:IsVisible() then w.refresh() end end
    end
    holder:SetHeight(maxH)
    F.rowH = maxH   -- el siguiente control va debajo del bloque más alto
    holder.show()
    F:Info(L["INFO_WIDGETS_T"], L["INFO_WIDGETS"])

    -- Objetivo de cada rival y quién lo tiene seleccionado
    local function TI() return P().targetInfo end
    local function ApplyTI() ns.TargetInfo:ApplyLayout(); if UA():IsTestShown() then ns.TargetInfo:Test() end end
    local function SetTI(key) return function(v) TI()[key] = v; ApplyTI() end end
    F:Header(L["H_ENEMY_TARGET"])
    F:Toggle(0, L["OPT_ET_ON"], function() return TI().enemyTarget end, SetTI("enemyTarget"), L["OPT_ET_ON_TIP"])
    local eton = function() return TI().enemyTarget end
    Dependent(F:Slider(1, L["OPT_WIDTH"], 30, 300, 1, "%d", function() return TI().width end, SetTI("width")), eton)
    Dependent(F:Slider(2, L["OPT_HEIGHT"], 6, 40, 1, "%d", function() return TI().height end, SetTI("height")), eton)
    Dependent(F:Slider(1, L["OPT_POS_X"], -500, 500, 1, "%d", function() return TI().posX end, SetTI("posX")), eton)
    Dependent(F:Slider(2, L["OPT_POS_Y"], -500, 500, 1, "%d", function() return TI().posY end, SetTI("posY")), eton)
    Dependent(F:Slider(1, L["OPT_FONT_SIZE"], 6, 24, 1, "%d", function() return TI().fontSize end, SetTI("fontSize")), eton)
    F:Header(L["H_TARGETED_BY"])
    F:Toggle(0, L["OPT_TB_ON"], function() return TI().targetedBy end, SetTI("targetedBy"), L["OPT_TB_ON_TIP"])
end

-- 7. Rendimientos decrecientes ------------------------------------------------
local function DRCategoryTable(create)
    local p = P()
    if p.drCategoriesPerSpec then
        local key = UAMixin.playerSpecID or 0
        p.drCategoriesSpec = p.drCategoriesSpec or {}
        if create then p.drCategoriesSpec[key] = p.drCategoriesSpec[key] or {} end
        return p.drCategoriesSpec[key], p.drCategories
    elseif p.drCategoriesPerClass then
        local key = UAMixin.playerClass
        p.drCategoriesClass = p.drCategoriesClass or {}
        if create then p.drCategoriesClass[key] = p.drCategoriesClass[key] or {} end
        return p.drCategoriesClass[key], p.drCategories
    end
    return p.drCategories, p.drCategories
end

local function DRIconTable(create)
    local p = P()
    if p.drStaticIconsPerSpec then
        local key = UAMixin.playerSpecID or 0
        p.drIconsPerSpec = p.drIconsPerSpec or {}
        if create then p.drIconsPerSpec[key] = p.drIconsPerSpec[key] or {} end
        return p.drIconsPerSpec[key]
    elseif p.drStaticIconsPerClass then
        local key = UAMixin.playerClass
        p.drIconsPerClass = p.drIconsPerClass or {}
        if create then p.drIconsPerClass[key] = p.drIconsPerClass[key] or {} end
        return p.drIconsPerClass[key]
    end
    p.drIcons = p.drIcons or {}
    return p.drIcons
end

local function ScopeText(perSpec, perClass)
    if perSpec then
        local class = UAMixin.playerClass
        local spec = UAMixin.playerSpecName or "?"
        return L["SCOPE_SPEC"]:format("|c" .. Compat.ClassColorStr(class) .. spec .. "|r")
    elseif perClass then
        local name = UnitClass("player")
        return L["SCOPE_CLASS"]:format("|c" .. Compat.ClassColorStr(UAMixin.playerClass) .. (name or "?") .. "|r")
    end
    return L["SCOPE_GLOBAL"]
end

builders[7] = function(F, page)
    local function D() return LDB().dr end
    local function Set(key) return function(v) D()[key] = v; CallUpdate("UpdateDRSettings", D()) end end
    F:Header(L["H_DR_POS"])
    F:Slider(1, L["OPT_POS_X"], -700, 700, 1, "%d", function() return D().posX end, Set("posX"))
    F:Slider(2, L["OPT_POS_Y"], -700, 700, 1, "%d", function() return D().posY end, Set("posY"))
    F:Slider(1, L["OPT_SPACING"], 0, 32, 1, "%d", function() return D().spacing end, Set("spacing"))
    F:Cycle(2, L["OPT_GROWTH"], GROWTH, Named("GROWTH_"), function() return D().growthDirection end, Set("growthDirection"))
    F:Slider(1, L["OPT_SIZE"], 2, 128, 1, "%d", function() return D().size end, Set("size"))
    F:Slider(2, L["OPT_FONT_SIZE"], 2, 48, 1, "%d", function() return D().fontSize or 12 end, Set("fontSize"), L["OPT_CDFONT_TIP"])

    F:Header(L["H_DR_LOOK"])
    F:Cycle(1, L["OPT_DR_STYLE"], DR_STYLES, Named("DRSTYLE_"),
        function()
            local d = D()
            if d.disableDRBorder then return "none"
            elseif d.thinPixelBorder then return "thin"
            elseif d.thickPixelBorder then return "thick"
            elseif d.drBorderGlowOff then return "noglow"
            elseif d.brightDRBorder then return "bright" end
            return "normal"
        end,
        function(v)
            local d = D()
            for _, k in ipairs(DR_STYLE_FLAGS) do d[k] = nil end
            if v == "bright" then d.brightDRBorder = true
            elseif v == "noglow" then d.drBorderGlowOff = true
            elseif v == "thick" then d.thickPixelBorder = true
            elseif v == "thin" then d.thinPixelBorder = true
            elseif v == "none" then d.disableDRBorder = true end
            Rebuild()
        end, L["OPT_DR_STYLE_TIP"])
    Dependent(F:Slider(2, L["OPT_BORDER_SIZE"], 0, 24, 0.5, "%.1f", function() return D().borderSize or 1 end, Set("borderSize")),
        function() local d = D(); return not (d.disableDRBorder or d.thinPixelBorder or d.thickPixelBorder or d.drBorderGlowOff or d.brightDRBorder) end)
    F:Toggle(1, L["OPT_DR_BLACK"], function() return D().blackDRBorder end, function(v) D().blackDRBorder = v; Rebuild() end, L["OPT_DR_BLACK_TIP"])
    F:Toggle(2, L["OPT_DR_TEXT"], function() return D().showDRText end, Set("showDRText"), L["OPT_DR_TEXT_TIP"])

    F:Header(L["H_DR_TIME"])
    F:Slider(1, L["OPT_DR_RESET"], 15, 20, 0.1, "%.1f", function() return P().drResetTime or 20 end,
        function(v) P().drResetTime = v; UA():UpdateDRTimeSetting() end, L["OPT_DR_RESET_TIP"])
    F:Toggle(2, L["OPT_DR_DECIMALS"], function() return P().showDecimalsDR end,
        function(v) P().showDecimalsDR = v; UA():SetupCustomCD() end)

    F:Header(L["H_DR_SIZEADJ"])
    F:Cycle(1, L["OPT_DR_CAT"], UAMixin.drCategories, Named("DRCAT_"), function() return selDRCat end, function(v) selDRCat = v end)
    F:Slider(2, L["OPT_DR_CAT_SIZE"], -25, 25, 1, "%d",
        function() local o = D().drCategorySizeOffsets; return o and o[selDRCat] or 0 end,
        function(v) D().drCategorySizeOffsets = D().drCategorySizeOffsets or {}; D().drCategorySizeOffsets[selDRCat] = v; CallUpdate("UpdateDRSettings", D()) end)

    F:Header(L["H_DR_CATS"])
    F:Toggle(1, L["OPT_PER_CLASS"], function() return P().drCategoriesPerClass end,
        function(v) P().drCategoriesPerClass = v; if v then P().drCategoriesPerSpec = false end end, L["OPT_PER_CLASS_TIP"])
    F:Toggle(2, L["OPT_PER_SPEC"], function() return P().drCategoriesPerSpec end,
        function(v) P().drCategoriesPerSpec = v; if v then P().drCategoriesPerClass = false end end, L["OPT_PER_SPEC_TIP"])
    local scope = F:Hint("")
    tabRefresh.drScope = function() scope:SetText(ScopeText(P().drCategoriesPerSpec, P().drCategoriesPerClass)) end
    for i, cat in ipairs(UAMixin.drCategories) do
        local col = (i % 2 == 1) and 1 or 2
        F:Toggle(col, L["DRCAT_" .. cat] or cat,
            function()
                local t, base = DRCategoryTable(false)
                if t and t[cat] ~= nil then return t[cat] end
                return base[cat]
            end,
            function(v)
                local t = DRCategoryTable(true)
                t[cat] = v
            end)
    end

    F:Header(L["H_DR_ICONS"])
    F:Toggle(0, L["OPT_DR_STATIC"], function() return P().drStaticIcons end, function(v) P().drStaticIcons = v end, L["OPT_DR_STATIC_TIP"])
    local staticOn = function() return P().drStaticIcons end
    Dependent(F:Toggle(1, L["OPT_PER_CLASS"], function() return P().drStaticIconsPerClass end,
        function(v) P().drStaticIconsPerClass = v; if v then P().drStaticIconsPerSpec = false end end), staticOn)
    Dependent(F:Toggle(2, L["OPT_PER_SPEC"], function() return P().drStaticIconsPerSpec end,
        function(v) P().drStaticIconsPerSpec = v; if v then P().drStaticIconsPerClass = false end end), staticOn)
    local scope2 = F:Hint("")
    tabRefresh.drScope2 = function() scope2:SetText(ScopeText(P().drStaticIconsPerSpec, P().drStaticIconsPerClass)) end
    Dependent(F:Cycle(1, L["OPT_DR_CAT"], UAMixin.drCategories, Named("DRCAT_"), function() return selDRIcon end, function(v) selDRIcon = v end), staticOn)
    local edit = Dependent(F:Edit(2, L["OPT_DR_ICON"],
        function()
            local t = DRIconTable(false)
            local v = t and t[selDRIcon]
            if v == nil or v == "" then v = P().drIcons and P().drIcons[selDRIcon] end
            if v == nil then v = UAMixin.defaultSettings.profile.drIcons[selDRIcon] end
            return v
        end,
        function(text)
            local t = DRIconTable(true)
            text = text and strtrim(text) or ""
            if text == "" then t[selDRIcon] = nil else t[selDRIcon] = tonumber(text) or text end
        end, L["OPT_DR_ICON_TIP"]), staticOn)
    local preview = page:CreateTexture(nil, "ARTWORK")
    preview:SetWidth(22); preview:SetHeight(22)
    preview:SetPoint("RIGHT", edit, "RIGHT", 26, 0)
    tabRefresh.drIconPreview = function()
        local v = edit.box:GetText()
        preview:SetTexture(ns.ResolveIcon(tonumber(v) or v) or Compat.QUESTION)
    end
end

-- 8. Raciales y abalorio -----------------------------------------------------
local RACES = { "Human", "Dwarf", "NightElf", "Gnome", "Draenei", "Worgen", "Pandaren", "Orc", "Scourge", "Tauren", "Troll", "BloodElf", "Goblin" }
builders[8] = function(F)
    F:Header(L["H_RACIALS"])
    F:Hint(L["RACIALS_HINT"])
    for i, race in ipairs(RACES) do
        local col = (i % 2 == 1) and 1 or 2
        local data = UAMixin.racialData[race]
        local icon = data and data.texture and ("|T" .. data.texture .. ":16|t ") or ""
        F:Toggle(col, icon .. (L["RACE_" .. race] or race),
            function() return P().racialCategories and P().racialCategories[race] end,
            function(v) P().racialCategories = P().racialCategories or {}; P().racialCategories[race] = v; Rebuild() end)
    end
    F:Header(L["H_TRINKET"])
    F:Toggle(0, L["OPT_FORCE_HUMAN"], function() return P().forceShowTrinketOnHuman end,
        function(v) P().forceShowTrinketOnHuman = v; Rebuild() end, L["OPT_FORCE_HUMAN_TIP"])
    F:Toggle(0, L["OPT_SWAP_RACIAL"], function() return P().swapRacialTrinket end,
        function(v) P().swapRacialTrinket = v; Rebuild() end, L["OPT_SWAP_RACIAL_TIP"])
    F:Toggle(0, L["OPT_HUMAN_RACIAL_TRINKET"], function() return P().replaceHumanRacialWithTrinket end,
        function(v) P().replaceHumanRacialWithTrinket = v; Rebuild() end, L["OPT_HUMAN_RACIAL_TRINKET_TIP"])
    F:Info(L["INFO_TRINKET_T"], L["INFO_TRINKET"])
end

-- 9. Disipaciones --------------------------------------------------------------
builders[9] = function(F)
    F:Header(L["H_DISPELS"])
    F:Toggle(0, L["OPT_SHOW_DISPELS"], function() return P().showDispels end,
        function(v) P().showDispels = v; Rebuild() end, L["OPT_SHOW_DISPELS_TIP"])
    local on = function() return P().showDispels end
    local healer, dps = {}, {}
    for spellID, data in pairs(UAMixin.dispelData) do
        if data.healer or data.sharedSpecSpellID then healer[#healer + 1] = spellID end
        if not data.healer or data.sharedSpecSpellID then dps[#dps + 1] = spellID end
    end
    table.sort(healer); table.sort(dps)
    local function Block(list, suffix)
        local col = 1
        for _, spellID in ipairs(list) do
            local data = UAMixin.dispelData[spellID]
            local key = data.sharedSpecSpellID and (spellID .. suffix) or spellID
            local name = Compat.GetSpellName(spellID) or data.name
            local label = "|T" .. (data.texture or Compat.QUESTION) .. ":16|t " .. name .. " |cff888888(" .. data.classes .. ")|r"
            Dependent(F:Toggle(col, label,
                function() return P().dispelCategories and P().dispelCategories[key] end,
                function(v)
                    P().dispelCategories = P().dispelCategories or {}
                    P().dispelCategories[key] = v
                    for i = 1, UAMixin.maxArenaOpponents do UA()["arena" .. i]:UpdateDispel() end
                    if UA():IsTestShown() then UA():Test() end
                end, L["DISPEL_TIP"]:format(data.cooldown or 8, spellID)), on)
            col = (col == 1) and 2 or 1
        end
    end
    F:Header(L["H_DISPELS_HEALER"])
    Block(healer, "_healer")
    F:Header(L["H_DISPELS_DPS"])
    F:Hint(L["DISPELS_DPS_HINT"])
    Block(dps, "_dps")
    F:Toggle(0, L["OPT_DESAT_DISPEL"], function() return P().desaturateDispelCD end,
        function(v) P().desaturateDispelCD = v; Rebuild() end)
end

-- 10. Alertas ------------------------------------------------------------------
local SCAN_CHANNELS = { "self", "group", "both" }
builders[10] = function(F)
    local function H() return P().healerCC end
    local function E() return P().enemyScan end
    F:Header(L["H_CC_ALERT"])
    F:Toggle(0, L["OPT_CC_ON"], function() return H().enabled end,
        function(v)
            H().enabled = v
            ns.Alerts:SetMoving(v and UA():IsTestShown())
            ns.Alerts:ScanHealers()
        end, L["OPT_CC_ON_TIP"])
    local on = function() return H().enabled end
    Dependent(F:Toggle(1, L["OPT_CC_ARENA"], function() return H().onlyArena end,
        function(v) H().onlyArena = v; ns.Alerts:ScanHealers() end, L["OPT_CC_ARENA_TIP"]), on)
    Dependent(F:Toggle(2, L["OPT_CC_SOUND"], function() return H().sound end, function(v) H().sound = v end), on)
    Dependent(F:Toggle(1, L["OPT_CC_SELF"], function() return H().includeSelf end,
        function(v) H().includeSelf = v; ns.Alerts:ScanHealers() end, L["OPT_CC_SELF_TIP"]), on)
    Dependent(F:Slider(2, L["OPT_SCALE"], 0.5, 3, 0.05, "%.2f", function() return H().scale or 1 end,
        function(v) H().scale = v; ns.Alerts:ApplyPosition() end), on)
    Dependent(F:Slider(1, L["OPT_POS_X"], -1200, 1200, 1, "%d", function() return H().posX or 0 end,
        function(v) H().posX = v; ns.Alerts:ApplyPosition() end), on)
    Dependent(F:Slider(2, L["OPT_POS_Y"], -800, 800, 1, "%d", function() return H().posY or 0 end,
        function(v) H().posY = v; ns.Alerts:ApplyPosition() end), on)
    Dependent(F:Button(1, L["OPT_CC_TEST"], function() ns.Alerts:Test() end, L["OPT_CC_TEST_TIP"]), on)
    F:Info(L["INFO_CC_T"], L["INFO_CC"])

    local function EC() return P().enemyCC end
    F:Header(L["H_ENEMY_CC"])
    F:Toggle(1, L["OPT_ENEMY_CC_ON"], function() return EC().enabled end,
        function(v) EC().enabled = v; ns.Alerts:RefreshEnemyCC() end, L["OPT_ENEMY_CC_ON_TIP"])
    Dependent(F:Toggle(2, L["OPT_ENEMY_CC_TIME"], function() return EC().showTime end,
        function(v) EC().showTime = v; ns.Alerts:RefreshEnemyCC() end, L["OPT_ENEMY_CC_TIME_TIP"]),
        function() return EC().enabled end)

    F:Header(L["H_SCAN"])
    F:Toggle(0, L["OPT_SCAN_ON"], function() return E().enabled end, function(v) E().enabled = v end, L["OPT_SCAN_ON_TIP"])
    local son = function() return E().enabled end
    Dependent(F:Cycle(1, L["OPT_SCAN_CHANNEL"], SCAN_CHANNELS, Named("SCAN_CH_"), function() return E().channel end,
        function(v) E().channel = v end, L["OPT_SCAN_CHANNEL_TIP"]), son)
    Dependent(F:Button(1, L["OPT_SCAN_TEST"], function() ns.Alerts:TestScan() end, L["OPT_SCAN_TEST_TIP"]), son)
end

-- 11. Aspecto global ---------------------------------------------------------
builders[11] = function(F)
    local function T(key) return function() return P()[key] end end
    local function S(key) return function(v) P()[key] = v; Rebuild() end end
    F:Header(L["H_STATUS"])
    F:Toggle(1, L["OPT_ST_ALWAYS"], function() return P().statusText.alwaysShow end, function(v) P().statusText.alwaysShow = v; Rebuild() end, L["OPT_ST_ALWAYS_TIP"])
    F:Toggle(2, L["OPT_ST_PERCENT"], function() return P().statusText.usePercentage end, function(v) P().statusText.usePercentage = v; Rebuild() end)
    F:Toggle(1, L["OPT_ST_FORMAT"], function() return P().statusText.formatNumbers end, function(v) P().statusText.formatNumbers = v; Rebuild() end, L["OPT_ST_FORMAT_TIP"])
    F:Toggle(2, L["OPT_HIDE_POWER"], T("hidePowerText"), S("hidePowerText"))

    F:Header(L["H_DARK"])
    F:Toggle(1, L["OPT_DARK"], T("darkMode"), function(v) P().darkMode = v; if v then P().classColorFrameTexture = false end; Rebuild() end, L["OPT_DARK_TIP"])
    Dependent(F:Toggle(2, L["OPT_DARK_DESAT"], T("darkModeDesaturate"), S("darkModeDesaturate")), function() return P().darkMode end)
    Dependent(F:Slider(1, L["OPT_DARK_VALUE"], 0, 1, 0.01, "%.2f", function() return P().darkModeValue or 0.2 end,
        function(v)
            P().darkModeValue = v
            for i = 1, UAMixin.maxArenaOpponents do UA()["arena" .. i]:UpdateFrameColors() end
        end), function() return P().darkMode end)

    F:Header(L["H_TRINKET_LOOK"])
    F:Toggle(1, L["OPT_COLOR_TRINKET"], T("colorTrinket"), S("colorTrinket"), L["OPT_COLOR_TRINKET_TIP"])
    F:Toggle(2, L["OPT_DESAT_TRINKET"], T("desaturateTrinketCD"), S("desaturateTrinketCD"))
    F:Toggle(0, L["OPT_NO_TRINKET_TEX"], T("removeUnequippedTrinketTexture"), S("removeUnequippedTrinketTexture"), L["OPT_NO_TRINKET_TEX_TIP"])

    F:Header(L["H_TIMERS"])
    local function TT(key) return function() return P().timers[key] end end
    local function TS(key) return function(v) P().timers[key] = v; UA():SetupCustomCD() end end
    F:Toggle(0, L["OPT_TIMER_ON"], TT("enabled"), TS("enabled"), L["OPT_TIMER_ON_TIP"])
    local ton = function() return P().timers.enabled end
    Dependent(F:Toggle(1, L["OPT_TIMER_COLORS"], TT("colors"), TS("colors"), L["OPT_TIMER_COLORS_TIP"]), ton)
    Dependent(F:Toggle(2, L["OPT_TIMER_SOON"], TT("soonScale"), TS("soonScale"), L["OPT_TIMER_SOON_TIP"]), ton)
    Dependent(F:Toggle(1, L["OPT_TIMER_MMSS"], TT("mmss"), TS("mmss"), L["OPT_TIMER_MMSS_TIP"]), ton)
    F:Toggle(2, L["OPT_TIMER_PULSE"], TT("pulse"), TS("pulse"), L["OPT_TIMER_PULSE_TIP"])

    F:Header(L["H_COOLDOWNS"])
    F:Toggle(1, L["OPT_CI_DECIMALS"], T("showDecimalsClassIcon"), S("showDecimalsClassIcon"))
    F:Slider(2, L["OPT_DECIMAL_THRESHOLD"], 1, 10, 1, "%d", function() return P().decimalThreshold or 6 end,
        function(v) P().decimalThreshold = v; UA():UpdateDecimalThreshold() end, L["OPT_DECIMAL_THRESHOLD_TIP"])
    F:Toggle(1, L["OPT_NO_EDGE"], T("disableSwipeEdge"), S("disableSwipeEdge"))
    F:Toggle(2, L["OPT_NO_CI_SWIPE"], T("disableClassIconSwipe"), S("disableClassIconSwipe"))
    F:Toggle(1, L["OPT_NO_DR_SWIPE"], T("disableDRSwipe"), S("disableDRSwipe"))
    F:Toggle(2, L["OPT_NO_TR_SWIPE"], T("disableTrinketRacialSwipe"), S("disableTrinketRacialSwipe"))
    F:Toggle(1, L["OPT_INV_CI"], T("invertClassIconCooldown"), S("invertClassIconCooldown"))
    F:Toggle(2, L["OPT_INV_DR"], T("invertDRCooldown"), S("invertDRCooldown"))
    F:Toggle(1, L["OPT_INV_TR"], T("invertTrinketRacialCooldown"), S("invertTrinketRacialCooldown"))
    F:Toggle(2, L["OPT_MASQUE"], T("enableMasque"), function(v) P().enableMasque = v; UA():AddMasqueSupport(); Rebuild() end, L["OPT_MASQUE_TIP"])
    F:Info(L["INFO_CD_T"], L["INFO_CD"])
end

-- 11. Perfiles -----------------------------------------------------------------
builders[12] = function(F, page)
    local DB = ns.DBObject
    F:Header(L["H_PROFILES"])
    local current = F:Hint("")
    local x, y = F:Place(0, 156)
    local listFrame = CreateFrame("Frame", nil, page)
    listFrame:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    listFrame:SetWidth(HALF); listFrame:SetHeight(156)
    listFrame:SetBackdrop(FLAT)
    Paint(listFrame, C.panel, C.line)
    listFrame:EnableMouseWheel(true)
    local rows, offset, selected = {}, 0, nil
    for i = 1, 8 do
        local r = CreateFrame("Button", nil, listFrame)
        r:SetHeight(18)
        r:SetPoint("TOPLEFT", listFrame, "TOPLEFT", 4, -4 - (i - 1) * 18.5)
        r:SetPoint("RIGHT", listFrame, "RIGHT", -4, 0)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints(r)
        r.fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.fs:SetPoint("LEFT", r, "LEFT", 6, 0)
        r:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
        r:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
        r:SetScript("OnClick", function(self) selected = self.value; tabRefresh.profiles() end)
        r:SetScript("OnDoubleClick", function(self)
            local ok, err = DB:SetProfile(self.value)
            if not ok and err then Msg(err) end
            selected = nil
            Refresh()
        end)
        rows[i] = r
    end
    listFrame:SetScript("OnMouseWheel", function(_, delta)
        local n = #DB:GetProfiles()
        offset = math.max(0, math.min(n - #rows, offset - delta))
        tabRefresh.profiles()
    end)
    tabRefresh.profiles = function()
        if not listFrame:IsVisible() then return end
        local list = DB:GetProfiles()
        current:SetText(L["PROFILE_CURRENT"]:format("|cff66ccff" .. (DB:GetCurrentProfile() or "?") .. "|r"))
        if selected and not DB:ProfileExists(selected) then selected = nil end
        for i, r in ipairs(rows) do
            local name = list[i + offset]
            if name then
                r.value = name
                local active = (name == DB:GetCurrentProfile())
                r.fs:SetText((active and "|cff66ff99" or "") .. name .. (active and ("  " .. L["PROFILE_ACTIVE_TAG"] .. "|r") or ""))
                if name == selected then r.bg:SetTexture(C.accent[1], C.accent[2], C.accent[3], 0.25) else r.bg:SetTexture(0, 0, 0, 0) end
                r:Show()
            else
                r:Hide()
            end
        end
    end

    -- Botones a la derecha de la lista
    local bx = COL2
    local function Btn(i, label, fn, tip)
        return NewButton(page, label, bx, y - (i - 1) * 26, HALF, 22, fn, tip)
    end
    Btn(1, L["PROF_USE"], function()
        if not selected then Msg(L["PROFILE_SELECT_FIRST"]); return end
        local ok, err = DB:SetProfile(selected); if not ok and err then Msg(err) end
        Refresh()
    end, L["PROF_USE_TIP"])
    Btn(2, L["PROF_NEW"], function()
        ShowDialog(L["PROF_NEW"], L["PROF_NEW_TEXT"], true, "", function(name)
            local ok, err = DB:CreateProfile(name); if not ok and err then Msg(err) end
            Refresh()
        end)
    end, L["PROF_NEW_TIP"])
    Btn(3, L["PROF_RENAME"], function()
        ShowDialog(L["PROF_RENAME"], L["PROF_RENAME_TEXT"], true, DB:GetCurrentProfile(), function(name)
            local ok, err = DB:RenameProfile(name); if not ok and err then Msg(err) end
            Refresh()
        end)
    end)
    Btn(4, L["PROF_COPY"], function()
        if not selected or selected == DB:GetCurrentProfile() then Msg(L["PROFILE_SELECT_OTHER"]); return end
        ShowDialog(L["PROF_COPY"], L["PROF_COPY_TEXT"]:format(selected, DB:GetCurrentProfile()), false, nil, function()
            local ok, err = DB:CopyProfile(selected); if not ok and err then Msg(err) end
            Refresh()
        end)
    end, L["PROF_COPY_TIP"])
    Btn(5, L["PROF_DELETE"], function()
        if not selected or selected == DB:GetCurrentProfile() then Msg(L["ERR_DELETE_ACTIVE"]); return end
        ShowDialog(L["PROF_DELETE"], L["PROF_DELETE_TEXT"]:format(selected), false, nil, function()
            local ok, err = DB:DeleteProfile(selected); if not ok and err then Msg(err) end
            selected = nil
            Refresh()
        end)
    end)
    Btn(6, L["PROF_RESET"], function()
        ShowDialog(L["PROF_RESET"], L["PROF_RESET_TEXT"]:format(DB:GetCurrentProfile()), false, nil, function()
            local ok, err = DB:ResetProfile(); if not ok and err then Msg(err) end
            Refresh()
        end)
    end)

    F:Header(L["H_SHARE"])
    local sx, sy = F:Place(0, 110)
    local sf = CreateFrame("ScrollFrame", "UltimateArenasShareScroll", page, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", page, "TOPLEFT", sx + 4, sy - 4)
    sf:SetWidth(FULL - 30); sf:SetHeight(102)
    local bgBox = CreateFrame("Frame", nil, page)
    bgBox:SetPoint("TOPLEFT", page, "TOPLEFT", sx, sy)
    bgBox:SetWidth(FULL); bgBox:SetHeight(110)
    bgBox:SetBackdrop(FLAT)
    Paint(bgBox, C.off, C.line)
    bgBox:SetFrameLevel(sf:GetFrameLevel() - 1 > 0 and sf:GetFrameLevel() - 1 or 0)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFontObject("GameFontHighlightSmall")
    eb:SetWidth(FULL - 40)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    sf:SetScrollChild(eb)
    eb:SetHeight(100)
    F:Button(1, L["PROF_EXPORT"], function()
        local ok, text = pcall(ns.ExportProfile, ns)
        if ok and text then
            eb:SetText(text); eb:SetFocus(); eb:HighlightText()
            Msg(L["EXPORT_DONE"])
        else
            Msg(L["EXPORT_FAIL"])
        end
    end, L["PROF_EXPORT_TIP"])
    F:Button(2, L["PROF_IMPORT"], function()
        local ok, name, err = pcall(ns.ImportProfile, ns, eb:GetText())
        if ok and name then
            Msg(L["IMPORT_DONE"]:format(name))
            eb:SetText("")
        else
            Msg((ok and err) or L["IMPORT_BAD_DATA"])
        end
        Refresh()
    end, L["PROF_IMPORT_TIP"])
    F:Info(L["INFO_PROFILES_T"], L["INFO_PROFILES"])
end

-- 12. Minimapa ------------------------------------------------------------------
builders[13] = function(F)
    F:Header(L["H_MINIMAP"])
    F:Toggle(0, L["OPT_MINIMAP_SHOW"], function() return not MM().hide end,
        function(v) MM().hide = not v; RefreshMinimapButton() end, L["OPT_MINIMAP_SHOW_TIP"])
    Dependent(F:Toggle(0, L["OPT_MINIMAP_MOVE"], function() return not MM().locked end,
        function(v) MM().locked = not v end, L["OPT_MINIMAP_MOVE_TIP"]), function() return not MM().hide end)
    Dependent(F:Toggle(0, L["OPT_MINIMAP_FREE"], function() return MM().free end,
        function(v)
            if v and not (MM().x and MM().y) then SaveFreePosition() end
            MM().free = v
            RefreshMinimapButton()
        end, L["OPT_MINIMAP_FREE_TIP"]), function() return not MM().hide and not MM().locked end)
    F:Hint(L["OPT_MINIMAP_HINT"])
    F:Info(L["INFO_COMMANDS_T"], L["INFO_COMMANDS"])
end

------------------------------------------------------------------------
-- Ventana principal
------------------------------------------------------------------------
local function BuildWindow()
    win = CreateFrame("Frame", "UltimateArenasWindow", UIParent)
    win:SetWidth(WIN_W); win:SetHeight(WIN_H)
    win:SetPoint("CENTER")
    win:SetFrameStrata("HIGH")
    win:SetMovable(true); win:EnableMouse(true); win:SetClampedToScreen(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    win:SetBackdrop(FLAT)
    Paint(win, C.bg, C.line)
    win:Hide()
    tinsert(UISpecialFrames, "UltimateArenasWindow")   -- se cierra con ESC

    -- Cabecera
    Text(win, "UltimateArenas", 16, -12, "GameFontNormalLarge", C.accent[1], C.accent[2], C.accent[3])
    Text(win, "v" .. ns.version .. "  -  " .. L["UI_SUBTITLE"], 16, -34, "GameFontHighlightSmall", HINT[1], HINT[2], HINT[3])

    local line = win:CreateTexture(nil, "ARTWORK")
    line:SetHeight(2)
    line:SetPoint("TOPLEFT", win, "TOPLEFT", 1, -54)
    line:SetPoint("TOPRIGHT", win, "TOPRIGHT", -1, -54)
    line:SetTexture(C.accent[1], C.accent[2], C.accent[3], 0.9)

    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -2, -2)

    -- Interruptor general
    local master = CreateFrame("Button", nil, win)
    master:SetWidth(120); master:SetHeight(26)
    master:SetPoint("TOPRIGHT", win, "TOPRIGHT", -40, -14)
    master:SetBackdrop(FLAT)
    local mfs = master:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    mfs:SetPoint("CENTER")
    master:SetScript("OnClick", function() ns:SetEnabled(not ns:IsEnabled()) end)
    master:SetScript("OnEnter", function(self) Tip(self, L["UI_MASTER"], L["UI_MASTER_TIP"]) end)
    master:SetScript("OnLeave", function() GameTooltip:Hide() end)
    master.refresh = function()
        local on = ns:IsEnabled()
        Paint(master, on and C.on or C.red, C.line)
        mfs:SetText(on and L["UI_ON"] or L["UI_OFF"])
    end
    Register(master)

    -- Probar / Ocultar (enemigos de ejemplo fuera de arena)
    local test = CreateFrame("Button", nil, win)
    test:SetWidth(100); test:SetHeight(26)
    test:SetPoint("RIGHT", master, "LEFT", -8, 0)
    test:SetBackdrop(FLAT)
    local tfs = test:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    tfs:SetPoint("CENTER")
    test:SetScript("OnClick", function()
        local ua = UA()
        if ua:IsTestShown() then
            ua:HideTest()
        else
            local _, instanceType = IsInInstance()
            if InCombatLockdown() or instanceType == "arena" then Msg(L["CMD_NOT_IN_ARENA"]); return end
            ua:Test(true)
        end
        Refresh()
    end)
    test:SetScript("OnEnter", function(self) Tip(self, L["OPT_TEST"], L["OPT_TEST_TIP"]) end)
    test:SetScript("OnLeave", function() GameTooltip:Hide() end)
    test.refresh = function()
        local shown = UA() and UA():IsTestShown()
        Paint(test, shown and C.red or C.on, C.line)
        tfs:SetText(shown and L["OPT_HIDE"] or L["OPT_TEST"])
    end
    Register(test)

    -- Pestañas en dos filas
    local tabButtons, pages, scrolls = {}, {}, {}
    local function SelectTab(index)
        CloseDropList()
        for i = 1, #TABS do
            local sel = (i == index)
            if sel then scrolls[i]:Show() else scrolls[i]:Hide() end
            Paint(tabButtons[i], sel and C.panel or C.off, sel and C.accent or C.line)
        end
        win.selected = index
        ns:RefreshOptions()
    end
    ns.SelectTab = SelectTab

    local TAB_W, TAB_H = 84, 24
    for i, key in ipairs(TABS) do
        local row, colI = math.floor((i - 1) / 7), (i - 1) % 7
        local tb = CreateFrame("Button", nil, win)
        tb:SetWidth(TAB_W); tb:SetHeight(TAB_H)
        tb:SetPoint("TOPLEFT", win, "TOPLEFT", 12 + colI * (TAB_W + 4), -62 - row * (TAB_H + 4))
        tb:SetBackdrop(FLAT)
        local fs = tb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("CENTER")
        fs:SetText(L[key])
        tb:SetScript("OnClick", function() SelectTab(i) end)
        -- Al pasar el ratón: qué se configura en esta pestaña
        tb:SetScript("OnEnter", function(self) Tip(self, L[key], L[key .. "_DESC"]) end)
        tb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        tabButtons[i] = tb

        local sf = CreateFrame("ScrollFrame", "UltimateArenasPage" .. i, win, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -124)
        sf:SetWidth(CONTENT_W + 6); sf:SetHeight(WIN_H - 124 - 78)
        local page = CreateFrame("Frame", nil, sf)
        page:SetWidth(CONTENT_W)
        page:SetHeight(10)
        sf:SetScrollChild(page)
        sf:Hide()
        scrolls[i], pages[i] = sf, page

        local F = NewFlow(page)
        -- Descripción de la pestaña al principio
        if L[key .. "_DESC"] then F:Intro(L[key .. "_DESC"]) end
        local ok, err = pcall(builders[i], F, page)
        if not ok then geterrorhandler()(err) end
        if page:GetHeight() <= 10 then page:SetHeight(F:Height()) end
        if F:Height() > page:GetHeight() then page:SetHeight(F:Height()) end
    end

    -- Pie
    footerHint = Text(win, L["UI_FOOTER_HINT"], 14, -(WIN_H - 66), "GameFontHighlightSmall", HINT[1], HINT[2], HINT[3], 380)
    NewButton(win, L["UI_RESET"], 12, -(WIN_H - 40), 190, 24, function()
        ShowDialog(L["UI_RESET"], L["PROF_RESET_TEXT"]:format(ns.DBObject:GetCurrentProfile()), false, nil, function()
            local ok, err = ns.DBObject:ResetProfile()
            if not ok and err then Msg(err) else Msg(L["RESET_DONE"]) end
            Refresh()
        end)
    end)
    local author = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    author:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -14, 30)
    author:SetJustifyH("RIGHT")
    author:SetText("|cffffffff" .. L["UI_AUTHOR"] .. "|r")
    local discord = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    discord:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -14, 14)
    discord:SetJustifyH("RIGHT")
    discord:SetText("|cffffffff" .. L["UI_DISCORD"] .. "|r")

    win:SetScript("OnShow", function() ns:RefreshOptions() end)
    win:SetScript("OnHide", function() CloseDropList() end)
    SelectTab(1)
end

------------------------------------------------------------------------
-- Panel de Opciones de Interfaz (acceso directo)
------------------------------------------------------------------------
local function BuildLauncher()
    local launcher = CreateFrame("Frame", "UltimateArenasOptions", UIParent)
    launcher.name = "UltimateArenas"

    local title = launcher:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", launcher, "TOPLEFT", 16, -16)
    title:SetText("UltimateArenas")
    local desc = launcher:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", launcher, "TOPLEFT", 16, -44)
    desc:SetText(L["UI_LAUNCHER_DESC"])

    -- v1.0.0.13: créditos
    local credits = launcher:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    credits:SetPoint("TOPLEFT", launcher, "TOPLEFT", 16, -116)
    credits:SetWidth(580); credits:SetJustifyH("LEFT")
    credits:SetText(L["UI_CREDITS"])

    local btn = CreateFrame("Button", "UltimateArenasOptOpen", launcher, "UIPanelButtonTemplate")
    btn:SetPoint("TOPLEFT", launcher, "TOPLEFT", 16, -76)
    btn:SetWidth(240); btn:SetHeight(26)
    btn:SetText(L["UI_OPEN"])
    btn:SetScript("OnClick", function()
        if InterfaceOptionsFrame then InterfaceOptionsFrame:Hide() end
        if HideUIPanel and GameMenuFrame then HideUIPanel(GameMenuFrame) end
        ns:ShowWindow()
    end)

    launcher.refresh, launcher.okay, launcher.cancel, launcher.default = function() end, function() end, function() end, function() end
    if InterfaceOptions_AddCategory then InterfaceOptions_AddCategory(launcher) end
end

------------------------------------------------------------------------
-- API pública
------------------------------------------------------------------------
function ns:ShowWindow()
    if win then win:Show(); win:Raise() end
end

function ns:ToggleWindow()
    if not win then return end
    if win:IsShown() then win:Hide() else win:Show(); win:Raise() end
end

function ns:BuildOptions()
    if win then return end
    local function Safe(name, fn)
        local ok, err = pcall(fn)
        if not ok then geterrorhandler()("UltimateArenas (" .. name .. "): " .. tostring(err)) end
    end
    Safe("Ventana", BuildWindow)
    Safe("Minimapa", BuildMinimapButton)
    Safe("Opciones UI", BuildLauncher)
end
