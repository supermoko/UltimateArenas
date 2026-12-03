--[[
    UltimateArenas - Alerts.lua
    1) Aviso parpadeante "CUIDADO CC HEAL" cuando nuestro sanador está bajo control de masas,
       con el tiempo restante del control.
    2) Escaneo de rivales antes de empezar la arena (clase y especialización) y mensaje
       solo para mí, para el grupo o para ambos.
]]

local ADDON_NAME, ns = ...
local Compat = ns.Compat
local L = ns.L
local GetTime = GetTime

local defaults = UAMixin.defaultSettings.profile
defaults.healerCC = {
    enabled = true,
    onlyArena = true,
    sound = true,
    includeSelf = false,
    scale = 1,
    posX = 0,
    posY = 180,
}
defaults.enemyScan = {
    enabled = true,
    channel = "self",     -- "self", "group" o "both"
}

local function P() return ns.db and ns.db.profile end
local function InArena() return select(2, IsInInstance()) == "arena" end

-- Categorías de rendimientos decrecientes que cuentan como control de masas
-- (no se cuentan inmovilizar ni desarmar: el sanador puede seguir sanando).
local CC_CATEGORIES = {
    Incapacitate = true, Stun = true, RandomStun = true, Fear = true, Disorient = true,
    Silence = true, Horror = true, MindControl = true, Cyclone = true, Charge = true,
}

------------------------------------------------------------------------
-- ¿Quién es nuestro sanador?
------------------------------------------------------------------------
local specByGUID = {}
local inspectQueue, inspectPending = {}, nil

local function GroupUnits()
    local units = {}
    for i = 1, 4 do
        if UnitExists("party" .. i) then units[#units + 1] = "party" .. i end
    end
    return units
end

local function UnitSpec(unit)
    if UnitIsUnit(unit, "player") then
        local idx = GetSpecialization and GetSpecialization()
        return idx and GetSpecializationInfo(idx) or nil
    end
    local guid = UnitGUID(unit)
    return guid and specByGUID[guid]
end

local function IsHealer(unit)
    if not UnitExists(unit) then return false end
    if UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit) == "HEALER" then return true end
    local spec = UnitSpec(unit)
    return spec and UAMixin.healerSpecIDs[spec] or false
end

local function QueueInspects()
    for _, unit in ipairs(GroupUnits()) do
        local guid = UnitGUID(unit)
        if guid and not specByGUID[guid] then inspectQueue[#inspectQueue + 1] = unit end
    end
end

local function NextInspect()
    if inspectPending and GetTime() - inspectPending.time < 3 then return end
    if inspectPending then
        -- sin respuesta: se vuelve a intentar más tarde
        local unit = inspectPending.unit
        inspectPending = nil
        if UnitGUID(unit) and not specByGUID[UnitGUID(unit)] then inspectQueue[#inspectQueue + 1] = unit end
        return
    end
    if InCombatLockdown() or (InspectFrame and InspectFrame:IsShown()) then return end
    while #inspectQueue > 0 do
        local unit = table.remove(inspectQueue, 1)
        local guid = UnitGUID(unit)
        if guid and not specByGUID[guid] and CanInspect and CanInspect(unit) then
            inspectPending = { guid = guid, unit = unit, time = GetTime() }
            NotifyInspect(unit)
            return
        end
    end
end

local function OnInspectReady(guid)
    -- Vale cualquier compañero (también si la inspección la pidió otro addon)
    for _, unit in ipairs(GroupUnits()) do
        if UnitGUID(unit) == guid and GetInspectSpecialization then
            local spec = GetInspectSpecialization(unit)
            if spec and spec > 0 then specByGUID[guid] = spec end
        end
    end
    if inspectPending and inspectPending.guid == guid then inspectPending = nil end
end

------------------------------------------------------------------------
-- Aviso en pantalla
------------------------------------------------------------------------
local alert

local function CreateAlert()
    alert = Compat.CreateFrame("Frame", "UltimateArenasHealerCCAlert", UIParent)
    alert:SetSize(420, 70)
    alert:SetFrameStrata("HIGH")
    alert:SetMovable(true)
    alert:SetClampedToScreen(true)
    alert:RegisterForDrag("LeftButton")
    alert:Hide()

    alert.bg = alert:CreateTexture(nil, "BACKGROUND")
    alert.bg:SetAllPoints(alert)
    alert.bg:SetColorTexture(0, 0, 0, 0.35)
    alert.bg:Hide()

    alert.icon = alert:CreateTexture(nil, "ARTWORK")
    alert.icon:SetSize(44, 44)
    alert.icon:SetPoint("LEFT", alert, "LEFT", 6, 0)
    alert.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    alert.title = alert:CreateFontString(nil, "OVERLAY")
    alert.title:SetFont("Fonts\\FRIZQT__.TTF", 30, "THICKOUTLINE")
    alert.title:SetPoint("TOPLEFT", alert.icon, "TOPRIGHT", 10, 4)
    alert.title:SetTextColor(1, 0.15, 0.1)
    alert.title:SetText(L["CC_ALERT_TITLE"])

    alert.timer = alert:CreateFontString(nil, "OVERLAY")
    alert.timer:SetFont("Fonts\\FRIZQT__.TTF", 18, "OUTLINE")
    alert.timer:SetPoint("TOPLEFT", alert.title, "BOTTOMLEFT", 0, -3)
    alert.timer:SetTextColor(1, 1, 1)
    ns.WatchNameFont(alert.timer, false)

    -- Se mueve igual que los marcos: con Ctrl+Mayús pulsado y arrastrando
    alert:EnableMouse(false)
    alert:SetScript("OnMouseDown", function(self)
        if self.moving and IsShiftKeyDown() and IsControlKeyDown() and not InCombatLockdown() then
            self.dragging = true
            self:StartMoving()
        end
    end)
    alert:SetScript("OnMouseUp", function(self)
        if not self.dragging then return end
        self.dragging = nil
        self:StopMovingOrSizing()
        local cfg = P().healerCC
        local x, y = self:GetCenter()
        local px, py = UIParent:GetCenter()
        local s = self:GetScale()
        cfg.posX = math.floor(x * s - px + 0.5)
        cfg.posY = math.floor(y * s - py + 0.5)
        ns.Alerts:ApplyPosition()
        if ns.RefreshOptions then ns:RefreshOptions() end
    end)

    alert:SetScript("OnUpdate", function(self, elapsed)
        local now = GetTime()
        -- parpadeo
        self.title:SetAlpha(0.35 + 0.65 * math.abs(math.sin(now * 5)))
        if self.moving and not self.testing then return end
        local remaining = (self.expires or 0) - now
        if self.expires and self.expires > 0 then
            if remaining <= 0 then
                if self.moving then return end
                self:Hide()
                return
            end
            self.timer:SetText(self.label .. "  |cffffd100" .. string.format("%.1f s", remaining) .. "|r")
        else
            self.timer:SetText(self.label)
        end
    end)
end

local Alerts = {}
ns.Alerts = Alerts

function Alerts:ApplyPosition()
    if not alert then CreateAlert() end
    local cfg = P().healerCC
    alert:SetScale(cfg.scale or 1)
    alert:ClearAllPoints()
    local s = cfg.scale or 1
    alert:SetPoint("CENTER", UIParent, "CENTER", (cfg.posX or 0) / s, (cfg.posY or 0) / s)
end

local function ShowAlert(icon, label, expires, test)
    if not alert then CreateAlert() end
    Alerts:ApplyPosition()
    local isNew = not alert:IsShown() or alert.testing ~= test
    alert.icon:SetTexture(icon or Compat.QUESTION)
    alert.label = label or ""
    alert.expires = expires
    alert.testing = test
    alert:Show()
    if isNew and P().healerCC.sound then PlaySound("RaidWarning") end
end

local function HideAlert()
    if alert and not alert.moving and not alert.testing then alert:Hide() end
end

-- Busca el control de masas más largo sobre nuestros sanadores.
function Alerts:ScanHealers()
    local p = P()
    if not p or not p.healerCC.enabled or not ns:IsEnabled() then HideAlert(); return end
    if p.healerCC.onlyArena and not InArena() then HideAlert(); return end

    local units = GroupUnits()
    if p.healerCC.includeSelf then table.insert(units, 1, "player") end

    local best
    for _, unit in ipairs(units) do
        if IsHealer(unit) and not UnitIsDeadOrGhost(unit) then
            for i = 1, 40 do
                local name, _, icon, _, _, duration, expirationTime, _, _, _, spellId = UnitDebuff(unit, i)
                if not name then break end
                local cat = spellId and UAMixin.drList[spellId]
                if cat and CC_CATEGORIES[cat] then
                    local exp = (expirationTime and expirationTime > 0) and expirationTime or 0
                    if not best or exp > best.exp then
                        best = { exp = exp, icon = icon, cat = cat, unit = unit, name = name }
                    end
                end
            end
        end
    end

    if best then
        local who = UnitName(best.unit) or ""
        local label = (L["DRCAT_" .. best.cat] or best.cat) .. " · " .. who
        ShowAlert(best.icon, label, best.exp > 0 and best.exp or nil, false)
    else
        HideAlert()
    end
end

function Alerts:Test()
    local cfg = P().healerCC
    ShowAlert(Compat.GetSpellTexture(408), (L["DRCAT_Stun"]) .. " · " .. (UnitName("player") or ""), GetTime() + 6, true)
    Compat.After(6.2, function()
        if alert and alert.testing then
            alert.testing = nil
            if alert.moving then Alerts:SetMoving(true) else alert:Hide() end
        end
    end)
end

-- Con la prueba de los marcos a la vista, el aviso también se muestra para colocarlo.
function Alerts:SetMoving(state)
    if not alert then CreateAlert() end
    local p = P()
    if state and not (p and p.healerCC.enabled) then state = false end
    alert.moving = state and true or nil
    alert.dragging = nil
    alert:EnableMouse(state and true or false)
    if state then
        Alerts:ApplyPosition()
        alert.bg:Show()
        alert.icon:SetTexture(Compat.GetSpellTexture(408))
        alert.label = L["CC_ALERT_DRAG"]
        alert.timer:SetText(L["CC_ALERT_DRAG"])
        alert.expires = nil
        alert:Show()
    else
        alert.bg:Hide()
        alert:Hide()
        Alerts:ScanHealers()
    end
end

function Alerts:IsMoving() return alert and alert.moving end

------------------------------------------------------------------------
-- Rival en control de masas: su nombre se cambia por "EN CC" en rojo,
-- en negrita, 2 puntos más grande y parpadeando, con el tiempo que le queda.
------------------------------------------------------------------------
defaults.enemyCC = {
    enabled = true,
    showTime = true,
}

local TEST_CC_DURATION = 4

local function EnemyCCDriver_OnUpdate(driver, elapsed)
    local f = driver.owner
    local now = GetTime()
    -- parpadeo
    f.CCText:SetAlpha(0.3 + 0.7 * math.abs(math.sin(now * 5)))
    driver.acc = (driver.acc or 0) + elapsed
    if driver.acc < 0.05 then return end
    driver.acc = 0
    if f.ccTest then
        -- en la prueba, el control se repite sin parar
        if not f.ccExpires or f.ccExpires <= now then f.ccExpires = now + TEST_CC_DURATION end
    elseif f.ccExpires and f.ccExpires > 0 and f.ccExpires <= now then
        f:UpdateEnemyCC()
        return
    end
    f:SetEnemyCCText(now)
end

local function SetupEnemyCC(f)
    if f.CCText then return end
    local parent = f.Name:GetParent() or f
    f.CCText = parent:CreateFontString(nil, "OVERLAY")
    f.CCText:SetWordWrap(false)
    f.CCText:Hide()
    f.CCDriver = CreateFrame("Frame", nil, f)
    f.CCDriver.owner = f
    f.CCDriver:Hide()
    f.CCDriver:SetScript("OnUpdate", EnemyCCDriver_OnUpdate)
end

-- Copia la fuente y la posición del nombre (cambian según el diseño elegido).
local function StyleEnemyCC(f)
    local fs, name = f.CCText, f.Name
    local file, size = name:GetFont()
    fs:SetFont(file or STANDARD_TEXT_FONT, (size or 12) + 2, "THICKOUTLINE")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetTextColor(1, 0.1, 0.1)
    fs:ClearAllPoints()
    local n = name:GetNumPoints() or 0
    if n > 0 then
        for i = 1, n do
            local point, rel, relPoint, x, y = name:GetPoint(i)
            fs:SetPoint(point, rel or name:GetParent(), relPoint, x, y)
        end
    else
        fs:SetPoint("CENTER", name, "CENTER")
    end
    fs:SetJustifyH(name:GetJustifyH() or "CENTER")
    fs:SetJustifyV(name:GetJustifyV() or "MIDDLE")
end

function UAFrameMixin:SetEnemyCCText(now)
    local text = L["ENEMY_CC_TEXT"]
    local cfg = P().enemyCC
    if cfg.showTime and self.ccExpires and self.ccExpires > 0 then
        text = text .. " " .. string.format("%.1f", math.max(0, self.ccExpires - (now or GetTime())))
    end
    self.CCText:SetText(text)
end

function UAFrameMixin:ShowEnemyCC(expires, test)
    SetupEnemyCC(self)
    self.ccExpires = expires
    self.ccTest = test or nil
    StyleEnemyCC(self)
    if not self.CCText:IsShown() then
        self.Name:SetAlpha(0)
        self.CCText:Show()
        self.CCDriver:Show()
    end
    self:SetEnemyCCText()
end

function UAFrameMixin:HideEnemyCC()
    self.ccExpires, self.ccTest = nil, nil
    if not self.CCText or not self.CCText:IsShown() then return end
    self.CCText:Hide()
    self.CCDriver:Hide()
    self.Name:SetAlpha(1)
end

-- Busca controles de masas sobre el rival (mismas categorías que el aviso del sanador).
function UAFrameMixin:UpdateEnemyCC()
    local p = P()
    if not p or not p.enemyCC.enabled or not ns:IsEnabled() then self:HideEnemyCC(); return end
    if self.testMode then
        if not self.ccTest then self:HideEnemyCC() end
        return
    end
    local unit = self.unit
    if not unit or not UnitExists(unit) or UnitIsDeadOrGhost(unit) then self:HideEnemyCC(); return end

    local found, permanent, best = false, false, 0
    for i = 1, 40 do
        local name, _, _, _, _, _, expirationTime, _, _, _, spellId = UnitDebuff(unit, i)
        if not name then break end
        local cat = spellId and UAMixin.drList[spellId]
        if cat and CC_CATEGORIES[cat] then
            found = true
            if expirationTime and expirationTime > 0 then
                if expirationTime > best then best = expirationTime end
            else
                permanent = true
            end
        end
    end

    if found then
        self:ShowEnemyCC(permanent and 0 or best, false)
    else
        self:HideEnemyCC()
    end
end

-- Prueba: uno de los marcos de ejemplo sale en CC.
function Alerts:TestEnemyCC(ua, numUnits)
    local p = P()
    for i = 1, UAMixin.maxArenaOpponents do
        local f = ua["arena" .. i]
        if f then f:HideEnemyCC() end
    end
    if not p or not p.enemyCC.enabled then return end
    local f = ua["arena" .. math.min(2, numUnits or 1)]
    if f then f:ShowEnemyCC(GetTime() + TEST_CC_DURATION, true) end
end

function Alerts:RefreshEnemyCC()
    local ua = UltimateArenas
    if not ua then return end
    if ua:IsTestShown() then
        local n = math.min(UAMixin.testUnits or UAMixin.maxArenaOpponents, UAMixin.maxArenaOpponents)
        Alerts:TestEnemyCC(ua, n)
        return
    end
    for i = 1, UAMixin.maxArenaOpponents do
        local f = ua["arena" .. i]
        if f then f:UpdateEnemyCC() end
    end
end

------------------------------------------------------------------------
-- Escaneo de rivales antes de empezar
------------------------------------------------------------------------
local lastScanKey

local function ChatChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        return "INSTANCE_CHAT"
    end
    if IsInRaid and IsInRaid() then return "RAID" end
    if (IsInGroup and IsInGroup()) or (GetNumGroupMembers and GetNumGroupMembers() > 0) then return "PARTY" end
    return nil
end

-- specs: lista de IDs de especialización
local function BuildMessages(specs)
    local plain, colored = {}, {}
    for _, specID in ipairs(specs) do
        local specName, _, class = Compat.GetSpecInfo(specID)
        local className = class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class or "?"
        local text = className .. " " .. (specName or "?")
        plain[#plain + 1] = text
        colored[#colored + 1] = "|c" .. Compat.ClassColorStr(class) .. text .. "|r"
    end
    return L["SCAN_PREFIX"] .. table.concat(plain, ", "), L["SCAN_PREFIX"] .. table.concat(colored, ", ")
end

local function Announce(specs, forceSelf)
    local cfg = P().enemyScan
    local plain, colored = BuildMessages(specs)
    local channel = forceSelf and "self" or cfg.channel
    if channel == "self" or channel == "both" then
        UltimateArenas:Print(colored)
    end
    if channel == "group" or channel == "both" then
        local chat = ChatChannel()
        if chat then
            SendChatMessage(plain, chat)
        elseif channel == "group" then
            UltimateArenas:Print(colored)
        end
    end
end

function Alerts:ScanEnemies()
    local p = P()
    if not p or not p.enemyScan.enabled or not ns:IsEnabled() or not InArena() then return end
    local n = GetNumArenaOpponentSpecs and GetNumArenaOpponentSpecs() or 0
    if n == 0 then return end
    local specs = {}
    for i = 1, n do
        local spec = GetArenaOpponentSpec(i)
        if spec and spec > 0 then specs[#specs + 1] = spec end
    end
    if #specs == 0 then return end
    local key = table.concat(specs, ",")
    if key == lastScanKey then return end   -- una vez por partida
    lastScanKey = key
    Announce(specs)
end

function Alerts:TestScan()
    Announce({ 64, 256, 261 }, true)
end

------------------------------------------------------------------------
-- Eventos
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("UNIT_AURA")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
Compat.SafeRegisterEvent(ev, "INSPECT_READY")
Compat.SafeRegisterEvent(ev, "ARENA_PREP_OPPONENT_SPECIALIZATIONS")
Compat.SafeRegisterEvent(ev, "PLAYER_ROLES_ASSIGNED")

local scanPending
local function ScheduleEnemyScan(delay)
    if scanPending then return end
    scanPending = true
    Compat.After(delay or 1, function()
        scanPending = nil
        Alerts:ScanEnemies()
    end)
end

local inspectTicker = 0
ev:SetScript("OnUpdate", function(_, elapsed)
    inspectTicker = inspectTicker + elapsed
    if inspectTicker < 1 then return end
    inspectTicker = 0
    if #inspectQueue > 0 or inspectPending then NextInspect() end
end)

ev:SetScript("OnEvent", function(_, event, arg1)
    if not ns.db then return end
    if event == "UNIT_AURA" then
        if arg1 == "player" or (arg1 and arg1:match("^party%d$")) then Alerts:ScanHealers() end
    elseif event == "INSPECT_READY" then
        OnInspectReady(arg1)
        Alerts:ScanHealers()
    elseif event == "ARENA_PREP_OPPONENT_SPECIALIZATIONS" then
        ScheduleEnemyScan(1)
    elseif event == "PLAYER_ENTERING_WORLD" then
        if InArena() then
            ScheduleEnemyScan(3)
        else
            lastScanKey = nil
        end
        QueueInspects()
        Alerts:ScanHealers()
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" or event == "PLAYER_REGEN_ENABLED" then
        QueueInspects()
        Alerts:ScanHealers()
    end
end)
