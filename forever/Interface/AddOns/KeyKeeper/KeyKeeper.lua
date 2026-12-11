-- KeyKeeper: makes sure these keys always do the same thing, on every character.
-- It checks at login and whenever bindings change, and puts back any that were changed.
-- Edit the list below to add or change keys.

local KEYS = {
    NUMLOCK = "TOGGLEAUTORUN",      -- autorun on/off
    E       = "TARGETNEARESTENEMY", -- closest enemy
    Q       = "OPENALLBAGS",        -- bags
}

local PREFIX = "|cff66ccffKeyKeeper|r: "
local queued = false

local function Fix()
    queued = false
    if InCombatLockdown() then queued = true return end -- bindings can't change in combat
    local changed = {}
    for key, action in pairs(KEYS) do
        if GetBindingAction(key) ~= action then
            if SetBinding(key, action) then changed[#changed + 1] = key end
        end
    end
    if #changed > 0 then
        SaveBindings(GetCurrentBindingSet())
        DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. "set " .. table.concat(changed, ", ") .. " back.")
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("UPDATE_BINDINGS")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" and not queued then return end
    if queued and event ~= "PLAYER_REGEN_ENABLED" then return end
    queued = true
    C_Timer.After(0.5, Fix) -- let other addons and the game finish loading bindings first
end)
