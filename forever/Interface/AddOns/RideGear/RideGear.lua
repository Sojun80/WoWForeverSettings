-- RideGear: switches Equipment Manager sets when you mount and dismount.
-- By default it puts on the set named "riding" when you mount and "normal" when you get off.
-- Change the names with /rg sets <mount set> <dismount set>.
-- The game blocks gear changes in combat, so a swap waits until combat ends.

local ADDON = ...
local PREFIX = "|cff66ccffRideGear|r: "

local db                -- RideGearDB (per character)
local wantMounted       -- the state the gear should match; nil = check again
local pending = false   -- a swap is waiting (combat, dead, item on cursor)
local warned = {}

local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg) end

-- Find a set by name, ignoring upper/lower case. Returns setID, isEquipped.
local function FindSet(name)
    if not (C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs) or not name then return end
    local want = name:lower()
    for _, id in ipairs(C_EquipmentSet.GetEquipmentSetIDs()) do
        local setName, _, setID, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(id)
        if setName and setName:lower() == want then return setID or id, isEquipped end
    end
end

local function IsRiding()
    if not IsMounted() then return false end
    if UnitOnTaxi and UnitOnTaxi("player") then return false end -- leave flight paths alone
    return true
end

local function CanSwap()
    return not InCombatLockdown() and not UnitIsDeadOrGhost("player")
        and not (CursorHasItem and CursorHasItem())
end

local function UseSet(name)
    local id, equipped = FindSet(name)
    if not id then
        if not warned[name] then
            warned[name] = true
            Print("no equipment set called \"" .. name .. "\". Make one in the character window, or see /rg.")
        end
        return
    end
    if not equipped then C_EquipmentSet.UseEquipmentSet(id) end
end

local function Sync()
    if not db or not db.enabled then return end
    local riding = IsRiding()
    if riding == wantMounted and not pending then return end
    wantMounted = riding
    if not CanSwap() then pending = true return end
    pending = false
    UseSet(riding and db.mountSet or db.dismountSet)
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("PLAYER_UNGHOST")
f:RegisterEvent("PLAYER_ALIVE")
pcall(f.RegisterEvent, f, "PLAYER_MOUNT_DISPLAY_CHANGED")
f:RegisterUnitEvent("UNIT_AURA", "player")

f:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        RideGearDB = RideGearDB or {}
        db = RideGearDB
        db.riding, db.back = nil, nil -- left over from the first version
        if db.enabled == nil then db.enabled = true end
        db.mountSet = db.mountSet or "riding"
        db.dismountSet = db.dismountSet or "normal"
        return
    end
    Sync()
end)

-- Light backup check, in case the mount events don't fire on this client.
local acc = 0
f:SetScript("OnUpdate", function(self, el)
    acc = acc + el
    if acc < 0.5 then return end
    acc = 0
    Sync()
end)

-- Slash commands ---------------------------------------------------------

local function Status()
    local function line(label, name)
        local id, equipped = FindSet(name)
        Print(("  %s: \"%s\" %s"):format(label, name,
            not id and "|cffff6060(no set with this name)|r" or (equipped and "(wearing it now)" or "")))
    end
    Print(db.enabled and "switched ON" or "|cffff6060switched OFF|r")
    line("mount", db.mountSet)
    line("dismount", db.dismountSet)
    if pending then Print("  a swap is waiting for combat to end.") end
end

local HELP = "/rg  |  /rg on  |  /rg off  |  /rg sets <mount set> <dismount set>"

SLASH_RIDEGEAR1 = "/rg"
SLASH_RIDEGEAR2 = "/ridegear"
SlashCmdList.RIDEGEAR = function(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "on" then
        db.enabled = true; wantMounted = nil; wipe(warned)
        Print("switched ON."); Sync()
    elseif cmd == "off" then
        db.enabled = false
        Print("switched OFF. Your gear won't change when you mount.")
    elseif cmd == "sets" then
        local a, b = rest:match('^"(.-)"%s+"(.-)"$')
        if not a then a, b = rest:match("^(%S+)%s+(%S+)$") end
        if not a then Print('usage: /rg sets riding normal   (use "quotes" for names with spaces)') return end
        db.mountSet, db.dismountSet = a, b
        wantMounted = nil; wipe(warned)
        Status(); Sync()
    else
        Status()
        Print(HELP)
    end
end
