local ADDON_NAME, ns = ...
local Compat = ns.Compat
local GetTime = GetTime

--[[
    Abalorio JcJ en 5.4.8.
    El cliente 5.4.8 no tiene C_PvP ni avisa del abalorio del rival, así que:
      - se muestra el abalorio de la facción del enemigo desde que se le ve;
      - el enfriamiento se detecta cuando lo usa (lanzamiento con éxito del hechizo).
]]

-- Hechizos que ponen el abalorio en enfriamiento: ID -> duración (s)
UAMixin.trinketSpells = {
    [42292] = 120, -- Medallón / Insignia del gladiador (Todos a una)
}

function UAFrameMixin:FindTrinket()
    local trinket = self.Trinket
    trinket.Cooldown:SetCooldown(GetTime(), 120)
end

function UAFrameMixin:GetFactionTrinketIcon()
    local faction = self.unit and UnitFactionGroup(self.unit)
    if (faction == "Alliance") then
        return "Interface\\Icons\\INV_Jewelry_TrinketPVP_01"
    else
        return "Interface\\Icons\\INV_Jewelry_TrinketPVP_02"
    end
end

function UAFrameMixin:ShouldForceHumanTrinket()
    return self.race == "Human" and self.parent.db.profile.forceShowTrinketOnHuman
end

function UAFrameMixin:UpdateTrinketIcon(available)
    if available then
        if self.parent.db.profile.colorTrinket then
            self.Trinket.Texture:SetColorTexture(0, 1, 0)
        else
            self.Trinket.Texture:SetDesaturated(false)
        end
    else
        if self.parent.db.profile.colorTrinket then
            if not self.Trinket.spellID then
                self.Trinket.Texture:SetTexture(nil)
            else
                self.Trinket.Texture:SetColorTexture(1, 0, 0)
            end
        else
            local desaturate
            if self.updateRacialOnTrinketSlot then
                desaturate = false
            else
                desaturate = self.parent.db.profile.desaturateTrinketCD
            end
            self.Trinket.Texture:SetDesaturated(desaturate)
        end
    end
end

local function TrinketOnCooldown(trinket)
    return trinket.Cooldown:GetCooldownDuration() > 0
end

-- Decide qué se ve en el hueco del abalorio. No toca un enfriamiento que ya esté corriendo.
function UAFrameMixin:UpdateTrinket()
    if not self.unit or not UnitExists(self.unit) then return end
    local profile = self.parent.db.profile
    local race = select(2, UnitRace(self.unit))
    self.race = race or self.race

    local isHuman = (self.race == "Human")
    local hasTrinket = true
    if isHuman and not profile.forceShowTrinketOnHuman then
        hasTrinket = false   -- el humano suele usar su racial como abalorio
    end

    local wasRacialOnTrinketSlot = self.updateRacialOnTrinketSlot
    if hasTrinket then
        self.Trinket.spellID = UAMixin.trinketID
        self.updateRacialOnTrinketSlot = nil
        self.Trinket.Texture:SetTexture(self:GetFactionTrinketIcon())
        if wasRacialOnTrinketSlot then self:UpdateRacial() end
        self:UpdateTrinketIcon(not TrinketOnCooldown(self.Trinket))
    else
        local swapEnabled = profile.swapRacialTrinket or profile.swapHumanTrinket
        if swapEnabled and self.race then
            self.Trinket.spellID = UAMixin.trinketID
            self.updateRacialOnTrinketSlot = true
            self:UpdateRacial()
        else
            self.Trinket.spellID = nil
            self.updateRacialOnTrinketSlot = nil
            if profile.removeUnequippedTrinketTexture then
                self.Trinket.Texture:SetTexture(nil)
            else
                self.Trinket.Texture:SetTexture(UAMixin.noTrinketTexture)
            end
            self:UpdateTrinketIcon(false)
            if wasRacialOnTrinketSlot then self:UpdateRacial() end
        end
    end
end

-- El enemigo usó un hechizo: abalorio y/o racial (con su enfriamiento compartido).
local lastUse = {}
function UAFrameMixin:OnSpellUsed(spellID)
    if self.testMode then return end
    local key = self.unit .. ":" .. spellID
    local now = GetTime()
    if lastUse[key] and now - lastUse[key] < 1 then return end -- el mismo uso llega por dos eventos
    lastUse[key] = now

    local trinketCD = UAMixin.trinketSpells[spellID]
    if trinketCD then
        local trinket = self.Trinket
        if not trinket.spellID then
            -- No se mostraba abalorio (humano sin abalorio forzado): ahora sabemos que lo lleva
            trinket.spellID = UAMixin.trinketID
            if not self.updateRacialOnTrinketSlot then
                trinket.Texture:SetTexture(self:GetFactionTrinketIcon())
            end
        end
        if not self.updateRacialOnTrinketSlot then
            trinket.Cooldown:SetCooldown(now, trinketCD)
            self:UpdateTrinketIcon(false)
        end
        self:FindRacial(spellID)
    elseif UAMixin.racialSpells[spellID] then
        self:FindRacial(spellID)
    end
end

function UAFrameMixin:ResetTrinket()
    -- Si la racial estaba en el hueco del abalorio, vuelve a su sitio
    if self.updateRacialOnTrinketSlot then
        self.updateRacialOnTrinketSlot = nil
        self:UpdateRacial()
    end

    self.Trinket.spellID = nil
    self.Trinket.Texture:SetTexture(nil)
    self.Trinket.Cooldown:Clear()
    self.Trinket.Texture:SetDesaturated(false)
end
