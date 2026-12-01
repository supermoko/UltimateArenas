local ADDON_NAME, ns = ...
local Compat = ns.Compat
local isRetail = false
local GetTime = GetTime

local racialSpells
local racialData
local trinkets

-- 283167 "PvP Trinket" spell
-- 336139 Adapted Aura/Spell

	UAMixin.defaultSettings.profile.racialCategories = {
		["Human"] = true,
		["Scourge"] = true,
		["Gnome"] = true,
		["Dwarf"] = true,
		["Orc"] = true,
		["Tauren"] = true,
		["BloodElf"] = true,
		["Troll"] = true,
		["Draenei"] = true,
		["NightElf"] = true,
		["Goblin"] = true,
		["Worgen"] = true,
		["Pandaren"] = true,
	}
	racialSpells = {
		[20549] = 120, -- War Stomp
		[7744] = 120, -- Will of the Forsaken
		[20554] = 180, -- Berserking
		[20572] = 120, -- Blood Fury
		[58984] = 10, -- Shadowmeld
		[20589] = 105, -- Escape Artist
		[20594] = 180, -- Stoneform
		[59752] = 120, -- Will to Survive
		[26297] = 180, -- Berserking - Rogue
		[28880] = 180, -- Gift of the Naaru
		[26296] = 180, -- Berserking - Warr
		[33702] = 120, -- Blood Fury - Caster
		[25046] = 120, -- Arcane Torrent - Rogue
		[28730] = 120, -- Arcane Torrent
		[50613] = 120, -- Arcane Torrent - Death Knight
		[69070] = 120, -- Rocket Jump
		[69041] = 120, -- Rocket Barrage
		[68992] = 120, -- Darkflight
		[107079] = 120, -- Quaking Palm
	}
	racialData = {
		["Human"] = { texture = GetSpellTexture(59752), sharedCD = 120, spellID = 59752 },
		["Scourge"] = { texture = GetSpellTexture(7744), sharedCD = 45, spellID = 7744 },
		["Gnome"] = { texture = GetSpellTexture(20589), spellID = 20589 },
		["Dwarf"] = { texture = GetSpellTexture(20594), spellID = 20594 },
		["Orc"] = { texture = GetSpellTexture(20572), spellID = 20572 },
		["Tauren"] = { texture = GetSpellTexture(20549), spellID = 20549 },
		["BloodElf"] = { texture = GetSpellTexture(28730), spellID = 28730 },
		["Troll"] = { texture = GetSpellTexture(26297), spellID = 26297 },
		["Draenei"] = { texture = GetSpellTexture(28880), spellID = 28880 },
		["NightElf"] = { texture = GetSpellTexture(58984), spellID = 58984 },
		["Goblin"] = { texture = GetSpellTexture(69041), spellID = 69041 },
		["Worgen"] = { texture = GetSpellTexture(68992), spellID = 68992 },
		["Pandaren"] = { texture = GetSpellTexture(107079), spellID = 107079 },
	}

	trinkets = {
		[42292] = true, -- Trinket Spell Cast
	}

UAMixin.racialSpells = racialSpells
UAMixin.racialData = racialData

-- Helper function to get racial cooldown duration for a given race
function UAFrameMixin:GetRacialDuration()
	if not self.race or not racialData[self.race] then return nil end
	local spellID = racialData[self.race].spellID
	if not spellID then return nil end
	return racialSpells[spellID]
end


local function GetRemainingCD(frame)
    local startTime, duration = frame:GetCooldownTimes()
    if ( startTime == 0 ) then return 0 end

    local currTime = GetTime()

    return (startTime + duration) / 1000 - currTime
end

function UAFrameMixin:GetSharedCD()
    -- Human healers have Will to Survive Shared CD reduced from 90 to 60 sec on Retail.
    if self.race == "Human" and self.isHealer and isRetail and self.Trinket.spellID == UAMixin.trinketID then
        return 60
    end
    return racialData[self.race] and racialData[self.race].sharedCD
end

function UAFrameMixin:FindRacial(spellID)
	local duration = racialSpells[spellID]
	local currTime = GetTime()

	-- Racial used
	if duration and not trinkets[spellID] then
		-- Check if we're using replaceHumanRacialWithTrinket (MoP specific)
		if not isRetail and self.race == "Human" and self.parent.db.profile.replaceHumanRacialWithTrinket then
			-- Apply racial cooldown to the racial slot (which shows trinket texture)
			if self.Racial.Texture:GetTexture() then
				self.Racial.Cooldown:SetCooldown(currTime, duration)
			end
		-- Check if we're using swapRacialTrinket and racial is displayed on trinket slot
		elseif self.updateRacialOnTrinketSlot then
			-- Apply racial cooldown to trinket slot instead (only if spellID exists)
			if self.Trinket.spellID and (self.Trinket.Texture:GetTexture() ~= UAMixin.noTrinketTexture) then
				self.Trinket.Cooldown:SetCooldown(currTime, duration)
			end
			if self.parent.db.profile.colorTrinket then
				self.Trinket.Texture:SetColorTexture(1, 0, 0)
			else
				-- Since racial is on trinket slot, desaturate the trinket texture when on cooldown
				self.Trinket.Texture:SetDesaturated(self.parent.db.profile.desaturateTrinketCD)
			end
		else
			-- Normal racial cooldown handling
			if self.Racial.Texture:GetTexture() then
				self.Racial.Cooldown:SetCooldown(currTime, duration)
			end
		end

		-- Handle shared CD from racial -> trinket (only if not using swapped display)
		if not self.updateRacialOnTrinketSlot and self.Trinket.spellID == UAMixin.trinketID then
			local remainingCD = GetRemainingCD(self.Trinket.Cooldown)
			local sharedCD = self:GetSharedCD()

			if sharedCD and remainingCD < sharedCD then
				if self.Trinket.spellID and (self.Trinket.Texture:GetTexture() ~= UAMixin.noTrinketTexture) then
					self.Trinket.Cooldown:SetCooldown(currTime, sharedCD)
				end
				if self.parent.db.profile.colorTrinket then
					self.Trinket.Texture:SetColorTexture(1, 0, 0)
				else
					self.Trinket.Texture:SetDesaturated(self.parent.db.profile.desaturateTrinketCD)
				end
			end
		end

		-- Trinket used
	elseif self.Racial.Texture:GetTexture() then
		-- Handle shared CD from trinket -> racial (inverse case)
		local remainingCD = GetRemainingCD(self.Racial.Cooldown)
		local sharedCD = self:GetSharedCD()

		if sharedCD and remainingCD < sharedCD then
			self.Racial.Cooldown:SetCooldown(currTime, sharedCD)
		end
	end
end

function UAFrameMixin:UpdateRacial()
	self.race = nil
	self.race = select(2, UnitRace(self.unit))
	self.Racial.Texture:SetTexture(nil)

	if (self.race) then

		if (self.parent.db and (self.parent.db.profile.racialCategories[self.race] or (self.parent.db.profile.swapRacialTrinket or self.parent.db.profile.swapHumanTrinket) and self.race == "Human")) then
			-- Handle MoP-specific Human racial replacement with trinket
			if not isRetail and self.race == "Human" and self.parent.db.profile.replaceHumanRacialWithTrinket then
				-- Replace Human racial with Alliance trinket texture in racial slot
				self.Racial.Texture:SetTexture(self:GetFactionTrinketIcon())
				return
			end

			-- Check if we should display racial on trinket slot instead
			local swapEnabled = self.parent.db.profile.swapRacialTrinket or self.parent.db.profile.swapHumanTrinket
			if swapEnabled then
				local trinketTexture = self.Trinket.Texture:GetTexture()

				-- If updateRacialOnTrinketSlot is false, it means we should restore racial to racial slot
				if not self.updateRacialOnTrinketSlot then
					self.Racial.Texture:SetTexture(racialData[self.race].texture)
				else
					if not trinketTexture or (trinketTexture == UAMixin.noTrinketTexture) or (racialData[self.race] and trinketTexture == racialData[self.race].texture) then
						self.Racial.Texture:SetTexture(nil)

						if self.parent.db.profile.colorTrinket then
							local start, duration = self.Racial.Cooldown:GetCooldownTimes()
							if duration and duration > 0 and (start > 0) then
								self.Trinket.Texture:SetColorTexture(1, 0, 0)
							else
								self.Trinket.Texture:SetColorTexture(0, 1, 0)
							end
						else
							self.Trinket.Texture:SetTexture(racialData[self.race].texture)
							self.Racial.Texture:SetTexture(nil)
						end

						local start, duration = self.Racial.Cooldown:GetCooldownTimes()
						if duration and duration > 0 and (start > 0) then
							if self.Trinket.spellID and (self.Trinket.Texture:GetTexture() ~= UAMixin.noTrinketTexture)then
								self.Trinket.Cooldown:SetCooldown(start / 1000.0, duration / 1000.0)
							end
						end
						self.Racial.Cooldown:Clear()
					else
						self.Racial.Texture:SetTexture(racialData[self.race].texture)
						if self.RacialMsq then
							self.RacialMsq:Show()
						end
					end
				end
			else
				self.Racial.Texture:SetTexture(racialData[self.race].texture)
			end
		end
	end
end

function UAFrameMixin:ResetRacial()
    self.race = nil
    self.Racial.Texture:SetTexture(nil)
    self.Racial.Cooldown:Clear()
    self.updateRacialOnTrinketSlot = nil
    self:UpdateRacial()
end