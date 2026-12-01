--[[
    UltimateArenas - Profiles.lua
    Base de datos guardada y perfiles (sin librerías Ace).

    UltimateArenasDB = {
        profiles    = { [nombre] = ajustes },
        profileKeys = { ["Personaje - Reino"] = nombre },
        minimap     = { ... }   -- botón del minimapa (común a todos los perfiles)
    }
]]

local ADDON_NAME, ns = ...
local Compat = ns.Compat
local L = ns.L

local DEFAULT_PROFILE = "Predeterminado"
ns.DEFAULT_PROFILE = DEFAULT_PROFILE

local defaults            -- defaultSettings.profile
local DB = {}             -- objeto con .profile y los métodos de perfiles
ns.DBObject = DB

local function CharKey()
    local name = UnitName("player") or "?"
    local realm = GetRealmName() or "?"
    return name .. " - " .. realm
end

-- Rellena lo que falte en `dst` con una copia de `src` (no pisa lo que ya hay).
local function FillDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            FillDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end
ns.FillDefaults = FillDefaults

local function Root()
    if type(UltimateArenasDB) ~= "table" then UltimateArenasDB = {} end
    local root = UltimateArenasDB
    if type(root.profiles) ~= "table" then root.profiles = {} end
    if type(root.profileKeys) ~= "table" then root.profileKeys = {} end
    if type(root.minimap) ~= "table" then root.minimap = {} end
    FillDefaults(root.minimap, { hide = false, angle = 200, locked = false, free = false })
    return root
end

local function Activate(name)
    local root = Root()
    if type(root.profiles[name]) ~= "table" then root.profiles[name] = {} end
    FillDefaults(root.profiles[name], defaults)
    root.profileKeys[CharKey()] = name
    DB.profile = root.profiles[name]
    DB.currentName = name
end

function ns:InitDB(defaultSettings)
    defaults = defaultSettings.profile
    local root = Root()
    local name = root.profileKeys[CharKey()]
    if type(name) ~= "string" or name == "" then name = DEFAULT_PROFILE end
    Activate(name)
    ns.minimapDB = root.minimap
    return DB
end

------------------------------------------------------------------------
-- Métodos de perfiles
------------------------------------------------------------------------
local function Changed()
    if UltimateArenas and UltimateArenas.OnProfileChanged then
        UltimateArenas:OnProfileChanged()
    end
end

function DB:GetCurrentProfile() return self.currentName end

function DB:GetProfiles()
    local list = {}
    for name in pairs(Root().profiles) do list[#list + 1] = name end
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    return list
end

function DB:ProfileExists(name)
    return type(Root().profiles[name]) == "table"
end

function DB:SetProfile(name)
    if InCombatLockdown() then return false, L["ERR_COMBAT"] end
    if type(name) ~= "string" or name == "" then return false end
    Activate(name)
    Changed()
    return true
end

-- Crea un perfil nuevo copiando el actual.
function DB:CreateProfile(name)
    if InCombatLockdown() then return false, L["ERR_COMBAT"] end
    name = name and strtrim(name) or ""
    if name == "" then return false, L["ERR_NAME_EMPTY"] end
    if self:ProfileExists(name) then return false, L["ERR_NAME_EXISTS"] end
    Root().profiles[name] = Compat.CopyTable(self.profile)
    Activate(name)
    Changed()
    return true
end

function DB:CopyProfile(from)
    if InCombatLockdown() then return false, L["ERR_COMBAT"] end
    local src = Root().profiles[from]
    if type(src) ~= "table" or from == self.currentName then return false end
    local root = Root()
    root.profiles[self.currentName] = Compat.CopyTable(src)
    Activate(self.currentName)
    Changed()
    return true
end

function DB:RenameProfile(newName)
    if InCombatLockdown() then return false, L["ERR_COMBAT"] end
    newName = newName and strtrim(newName) or ""
    if newName == "" then return false, L["ERR_NAME_EMPTY"] end
    if self:ProfileExists(newName) then return false, L["ERR_NAME_EXISTS"] end
    local root = Root()
    local old = self.currentName
    root.profiles[newName] = root.profiles[old]
    root.profiles[old] = nil
    for char, p in pairs(root.profileKeys) do
        if p == old then root.profileKeys[char] = newName end
    end
    Activate(newName)
    Changed()
    return true
end

function DB:DeleteProfile(name)
    if InCombatLockdown() then return false, L["ERR_COMBAT"] end
    if name == self.currentName then return false, L["ERR_DELETE_ACTIVE"] end
    local root = Root()
    if type(root.profiles[name]) ~= "table" then return false end
    root.profiles[name] = nil
    for char, p in pairs(root.profileKeys) do
        if p == name then root.profileKeys[char] = nil end
    end
    return true
end

function DB:ResetProfile()
    if InCombatLockdown() then return false, L["ERR_COMBAT"] end
    local root = Root()
    root.profiles[self.currentName] = {}
    Activate(self.currentName)
    Changed()
    return true
end

------------------------------------------------------------------------
-- Exportar / importar
------------------------------------------------------------------------
local PREFIX, SUFFIX = "!UA:", ":UA!"

function ns:ExportProfile()
    local LibDeflate = LibStub("LibDeflate")
    local LibSerialize = LibStub("LibSerialize")
    local exportTable = {
        dataType = "UltimateArenasProfile",
        profileName = DB.currentName,
        data = DB.profile,
    }
    local serialized = LibSerialize:Serialize(exportTable)
    local compressed = LibDeflate:CompressDeflate(serialized)
    local encoded = LibDeflate:EncodeForPrint(compressed)
    return PREFIX .. encoded .. SUFFIX
end

function ns:ImportProfile(text)
    if InCombatLockdown() then return nil, L["ERR_COMBAT"] end
    local LibDeflate = LibStub("LibDeflate")
    local LibSerialize = LibStub("LibSerialize")
    text = text and text:gsub("%s+", "") or ""
    local encoded = text:match("^!UA:(.+):UA!$")
    if not encoded then return nil, L["IMPORT_BAD_FORMAT"] end
    local compressed = LibDeflate:DecodeForPrint(encoded)
    if not compressed then return nil, L["IMPORT_BAD_FORMAT"] end
    local serialized = LibDeflate:DecompressDeflate(compressed)
    if not serialized then return nil, L["IMPORT_BAD_DATA"] end
    local ok, importTable = LibSerialize:Deserialize(serialized)
    if not ok or type(importTable) ~= "table" or importTable.dataType ~= "UltimateArenasProfile"
        or type(importTable.data) ~= "table" then
        return nil, L["IMPORT_BAD_DATA"]
    end

    local base = (type(importTable.profileName) == "string" and importTable.profileName ~= "") and importTable.profileName
        or L["PROFILE_IMPORTED"]
    base = base:gsub(" %d%d:%d%d$", "")
    local name = base
    if DB:ProfileExists(name) then name = base .. " " .. date("%H:%M") end
    local n = 2
    while DB:ProfileExists(name) do
        name = base .. " (" .. n .. ")"
        n = n + 1
    end

    Root().profiles[name] = importTable.data
    Activate(name)
    Changed()
    return name
end
