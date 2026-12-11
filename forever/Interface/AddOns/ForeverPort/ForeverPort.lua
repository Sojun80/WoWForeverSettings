-- ForeverPort: one-time import of the Classic Era setup into WoW Forever.
-- Runs once on first login. /fport reruns it, /fport status reports state.
-- Uses the game's own API rather than editing cache files, so that server
-- sync of macros and bindings treats the results as normal changes.

local PREFIX = "|cff33ff99ForeverPort|r: "
local ACCOUNT_BINDINGS = 1
local CHARACTER_BINDINGS = 2
local QUESTION_MARK_ICON = 134400

-- Source: _classic_era_\WTF\Account\WILKINRU\macros-cache.txt
-- "self bandage" had a typo in the item name ("Bandgage"), corrected here.
local MACROS = {
    { "AutoTaunt", 136080, "#showtooltip Taunt\n/cast Taunt\n/startattack" },
    { "ChargeRend", 132337, "#showtooltip Charge\n/cast Charge\n/cast Rend\n/startattack" },
    { "chicken", 132111, "/chicken" },
    { "Decursive", QUESTION_MARK_ICON, "/stopcasting\n/cast [@mouseover,nomod,exists] Remove Lesser Curse;  [@mouseover,exists,mod:ctrl] Polymorph; [@mouseover,exists,mod:shift] Remove Lesser Curse" },
    { "HeroicStroke", 132282, "#showtooltip Heroic Strike\n/startattack\n/cast Heroic Strike" },
    { "NewExecute", 132169, "#showtooltip Execute\n/startattack\n/cast Execute" },
    { "NewHamstring", 132316, "#showtooltip Hamstring\n/startattack\n/cast Hamstring" },
    { "NewRetailation", 132336, "#showtooltip Retaliation\n/startattack\n/cast Retaliation" },
    { "NewShieldBash", 132357, "#showtooltip Shield Bash\n/startattack\n/cast Shield Bash" },
    { "NewSunder", 132363, "#showtooltip Sunder Armor\n/startattack\n/cancelaura Greater Blessing of Salvation\n/cancelaura Blessing of Salvation\n/cast Sunder Armor" },
    { "NewSweeping", 132306, "#showtooltip Sweeping Strikes\n/startattack\n/cast Sweeping Strikes" },
    { "NewThunderClap", 132326, "#showtooltip Thunder Clap\n/startattack\n/cast Thunder Clap" },
    { "self bandage", 132093, "/use [@mouseover] Heavy Runecloth Bandage" },
}

-- Source: _classic_era_\...\Whitemane\Tenergy\bindings-cache.wtf
-- Dominos buttons 8, 49 and 50 map to native commands per Dominos' button.lua.
-- Button 17 (bar 2) has no native command, so it stays a click binding.
-- false means the key is cleared, matching "bind X NONE" in the source file.
local BINDINGS = {
    { "LEFT", false },
    { "RIGHT", false },
    { "Q", "TOGGLEBACKPACK" },
    { "E", "TARGETNEARESTENEMY" },
    { "X", "MULTIACTIONBAR3BUTTON3" },
    { "Z", "MULTIACTIONBAR3BUTTON12" },
    { "BUTTON4", "CLICK DominosActionButton17:HOTKEY" },
    { "R", "MULTIACTIONBAR3BUTTON2" },
    { "SHIFT-R", "REPLY" },
    { "9", "MULTIACTIONBAR3BUTTON10" },
    { "SHIFT-1", "SHAPESHIFTBUTTON1" },
    { "SHIFT-2", "SHAPESHIFTBUTTON2" },
    { "SHIFT-UP", false },
    { "SHIFT-MOUSEWHEELUP", false },
    { "SHIFT-DOWN", false },
    { "SHIFT-MOUSEWHEELDOWN", false },
    { "TAB", false },
    { "F4", "MULTIACTIONBAR3BUTTON11" },
    { "F5", "ACTIONBUTTON9" },
    { "G", "ACTIONBUTTON8" },
    { "F", "MULTIACTIONBAR3BUTTON7" },
    { "V", "MULTIACTIONBAR3BUTTON6" },
    { "T", "MULTIACTIONBAR3BUTTON5" },
    { "B", false },
    { "F9", "MULTIACTIONBAR4BUTTON8" },
    { "SHIFT-SPACE", "MULTIACTIONBAR3BUTTON4" },
    { "HOME", false },
    { "CTRL-'", "FOREVERPORT_TOGGLEFPS" }, -- was TOGGLEFPS; see the FPS counter below
    { "SHIFT-C", "MULTIACTIONBAR3BUTTON9" },
    { "BUTTON5", "MULTIACTIONBAR3BUTTON1" },
    { "`", "MULTIACTIONBAR4BUTTON1" },
    { "SHIFT-W", "MULTIACTIONBAR2BUTTON2" },
    { "SHIFT-F", "MULTIACTIONBAR2BUTTON1" },
    { "'", "INTERACTTARGET" },
    { "NUMLOCK", "TOGGLEAUTORUN" },
}

-- Binding changes made after the first import, applied once per character to
-- whichever binding set it uses (account, or its own like the Rogue's).
-- Bump BINDING_FIX_VERSION when adding to this list.
local BINDING_FIXES = {
    { "NUMLOCK", "TOGGLEAUTORUN" },
}
local BINDING_FIX_VERSION = 1

-- Source: _classic_era_\WTF\Config.wtf
local CVARS = {
    { "Sound_MasterVolume", "0.405" },
    { "Sound_MusicVolume", "0.4" },
    { "Sound_AmbienceVolume", "0.6" },
    { "mouseSpeed", "0.9" },
    { "cameraDistanceMaxZoomFactor", "2" },
    { "cameraPitchMoveSpeed", "50" },
    { "cameraYawMoveSpeed", "100" },
    { "instantQuestText", "1" },
    { "profanityFilter", "0" },
    { "guildShowOffline", "0" },
    { "guildMemberNotify", "0" },
    { "UnitNameNPC", "1" },
    -- View distance maximum. The slider's 1-10 is stored as 0-9, and 10000 is
    -- farclip's documented ceiling; going past it can crash the client.
    { "graphicsViewDistance", "9" },
    { "farclip", "10000" },
}

-- Bump when CVARS changes so the new values apply on the next login, even
-- though the account import has already run.
local CVAR_VERSION = 3

-- Per-class extras, keyed by class token because Forever character names don't
-- follow the old "Name - Realm" pattern.
-- ROGUE macros: _classic_\...\Fairbanks\Revolver\macros-cache.txt. Left out are
-- FR and frostdag (need GearQuipper) and ressit fire (not usable by a Rogue).
-- ROGUE bindings: where that character's bindings-cache.wtf differs from the
-- account set; these are saved as a character-specific set.
-- MAGE macro: _classic_era_\...\Whitemane\Tenergy\macros-cache.txt.
local CLASS_EXTRAS = {
    ROGUE = {
        macros = {
            { "Backstab", 132090, "#showtooltip Backstab\n/startattack\n/cast Backstab" },
            { "SS", 132157, "#showtooltip Sinister Strike\n/startattack\n/cast Sinister Strike" },
            { "new ambush", 132090, "/cast Pick Pocket\n/cast ambush" },
            { "new cheap", 132353, "/cast Pick Pocket\n/cast Cheap Shot" },
            { "pocket n run", 132159, "/cast Pick Pocket\n/cast Ambush" },
            { "cold dagger", 132114, "#showtooltip Coldrage Dagger\n/equipslot 17 Coldrage Dagger\n/equipslot 17 Core Hound Tooth" },
            { "vael1", 132116, "/castsequence reset=target Backstab, Backstab, Backstab, Backstab, Slice and Dice, Vanish, Ambush" },
            { "vael2", 132147, "/castsequence reset=target Sinister Strike, Sinister Strike, Sinister Strike, Sinister Strike, Sinister Strike, Eviscerate" },
        },
        bindings = {
            { "BUTTON4", "SHAPESHIFTBUTTON1" },
            { "G", "MULTIACTIONBAR3BUTTON7" },
            { "HOME", "TOGGLEAUTORUN" },
            { "NUMLOCK", "TOGGLEAUTORUN" },
        },
        -- Rewrites of macros that already exist. [stealth] keeps Pick Pocket
        -- from erroring outside stealth, and auto attack only starts out of
        -- stealth so it can't break stealth before the opener lands.
        macroUpdates = {
            { "Backstab", 132090, "#showtooltip Backstab\n/cast [stealth] Pick Pocket\n/cast Backstab\n/startattack [nostealth]" },
            -- Eureka! (Gnome Rogue racial, off the GCD) fires whenever ready, never
            -- from stealth; its "not ready" error is muted. Shank can't be macroed
            -- in behind Sinister Strike on Forever (tested in game), so it has its
            -- own key.
            { "SS", 132157, "#showtooltip Sinister Strike\n/startattack\n/console Sound_EnableErrorSpeech 0\n/cast [nostealth] Eureka!\n/cast Riposte\n/cast Sinister Strike\n/console Sound_EnableErrorSpeech 1\n/run UIErrorsFrame:Clear()" },
            { "new ambush", 132090, "#showtooltip Ambush\n/cast [stealth] Pick Pocket\n/cast Ambush" },
            -- Same two-press setup as Garrote below: Cheap Shot on the same press
            -- cancels the pickpocket loot on Forever. Shift = Cheap Shot right away.
            { "new cheap", 132353, "#showtooltip Cheap Shot\n/cast [mod:shift] Cheap Shot\n/castsequence [nomod] reset=target/combat Pick Pocket, Cheap Shot" },
            -- On Forever, Garrote on the same press cancels the pickpocket loot, so
            -- this is two presses: Pick Pocket, then Garrote (new target starts over).
            -- Hold Shift to Garrote straight away (beasts, already-picked targets).
            { "new garrote", QUESTION_MARK_ICON,"#showtooltip Garrote\n/cast [mod:shift] Garrote\n/castsequence [nomod] reset=target/combat Pick Pocket, Garrote" },
        },
        -- Every bar slot holding the plain spell gets the macro instead, on
        -- every page including the stealth page.
        barSwaps = {
            { "Backstab", "Backstab" },
            { "Sinister Strike", "SS" },
            { "Ambush", "new ambush" },
            { "Cheap Shot", "new cheap" },
            { "Garrote", "new garrote" },
        },
        -- Bar layout read from the 2019-2020 Classic screenshots (matched
        -- against the official icons). Slots 1-12 are the main bar, 25-36 the
        -- bar on Mouse 5/R/X/etc., and 73-84 the main bar's stealth page
        -- (Dominos pages bar 1 by +6 in stealth, 12 buttons per bar). The
        -- stealth page copies the main bar until a stealth layout is chosen.
        -- Slots 10, 34 and 35 held trinkets or items that couldn't be
        -- identified and are left alone.
        layout = {
            [1] = { macro = "SS" },
            [2] = { macro = "Backstab" },
            [3] = { spell = "Eviscerate" },
            [4] = { spell = "Kidney Shot" },
            [5] = { spell = "Rupture" },
            [6] = { spell = "Adrenaline Rush" },
            [7] = { spell = "Feint" },
            [8] = { spell = "Expose Armor" },
            [9] = { spell = "Sprint" },
            [11] = { item = 7676 },  -- Thistle Tea
            -- was the plain spell; the macro adds auto attack, and barSwaps
            -- would turn the spell into it anyway
            [12] = { macro = "Backstab" },
            [25] = { spell = { "Shoot", "Throw", "Shoot Bow", "Shoot Gun", "Shoot Crossbow" } },
            [26] = { spell = "Blade Flurry" },
            [27] = { spell = "Kick" },
            [28] = { spell = "Slice and Dice" },
            [29] = { spell = "Blind" },
            [30] = { spell = "Vanish" },
            [31] = { spell = "Gouge" },
            [32] = { item = 13446 }, -- Major Healing Potion
            [33] = { item = 10646 }, -- Goblin Sapper Charge
            [36] = { spell = "Escape Artist" },
        },
        stealthCopy = { from = 1, to = 73, count = 12 },
        -- Stealth page entries that replace the copy. Key 2 stays the Backstab
        -- macro (Pick Pocket first in stealth); key 3 becomes Garrote.
        stealthLayout = {
            [75] = { macro = "new garrote" },
        },
    },
    MAGE = {
        macros = {
            { "MB FrostBolt", 135846, "#showtooltip Frostbolt\n/target Revolver\n/follow Revolver\n/cast [@targettarget,harm] [] Frostbolt" },
        },
        -- Spells placed to match the mage's keys (Tenergy-Gushnush's binding
        -- set, same as the Classic mage's). The Classic spell placement was
        -- server-side and lost, so this is a fresh layout. Run with
        -- /fport layout ON THE MAGE ONLY. CLASS_UPDATE_VERSION is deliberately
        -- not bumped for this, so it never reruns on the Rogue by itself.
        -- Slots: 1-12 main bar (keys 1-7, G=8, F5=9, 0, -, =), 17 = Mouse 4,
        -- 25-36 = Mouse5 R X Shift-Space T V F (8) Shift-C 9 F4 Z,
        -- 37 = `, 44 = F9, 49 = Shift-F, 50 = Shift-W.
        layout = {
            [1] = { spell = "Frostbolt" },
            [2] = { spell = "Fireball" },
            [3] = { spell = "Fire Blast" },
            [4] = { spell = "Arcane Missiles" },
            [5] = { spell = "Scorch" },
            [6] = { spell = "Arcane Explosion" },
            [7] = { spell = "Frost Nova" },
            [8] = { spell = "Polymorph" },          -- G
            [9] = { spell = "Evocation" },          -- F5
            [10] = { spell = "Conjure Water" },     -- 0
            [11] = { spell = "Conjure Food" },      -- -
            [12] = { spell = "Arcane Intellect" },  -- =
            [17] = { spell = { "Ice Barrier", "Mana Shield" } }, -- Mouse 4
            [25] = { spell = "Blink" },             -- Mouse 5
            [26] = { spell = "Frostbolt" },         -- R
            [27] = { spell = "Counterspell" },      -- X
            [28] = { spell = "Ice Block" },         -- Shift-Space
            [29] = { spell = "Fireball" },          -- T
            [30] = { spell = "Cone of Cold" },      -- V
            [31] = { spell = "Frost Nova" },        -- F
            [33] = { spell = "Mana Shield" },       -- Shift-C
            [34] = { spell = "Remove Lesser Curse" }, -- 9
            [35] = { spell = { "Ice Armor", "Frost Armor" } }, -- F4
            [36] = { spell = "Fire Blast" },        -- Z
            [37] = { spell = "Shoot" },             -- ` (wand)
            [44] = { spell = "Slow Fall" },         -- F9
            [49] = { spell = "Frost Ward" },        -- Shift-F
            [50] = { spell = "Fire Ward" },         -- Shift-W
        },
    },
}

local function Report(message)
    print(PREFIX .. message)
end

local function ImportMacros(macros, perCharacter)
    local created, existing, failed = 0, 0, {}
    for _, macro in ipairs(macros) do
        local name, icon, body = macro[1], macro[2], macro[3]
        if GetMacroIndexByName(name) ~= 0 then
            existing = existing + 1
        else
            local ok, index = pcall(CreateMacro, name, icon, body, perCharacter)
            if ok and index then
                created = created + 1
            else
                failed[#failed + 1] = name
            end
        end
    end
    return created, existing, failed
end

-- Rewrites macros that exist and creates any that are missing.
local function UpdateMacros(macros, perCharacter)
    local updated, failed = 0, {}
    for _, macro in ipairs(macros) do
        local name, icon, body = macro[1], macro[2], macro[3]
        local index = GetMacroIndexByName(name)
        local ok
        if index ~= 0 then
            ok = pcall(EditMacro, index, name, icon, body)
        else
            local created, newIndex = pcall(CreateMacro, name, icon, body, perCharacter)
            ok = created and newIndex
        end
        if ok then
            updated = updated + 1
        else
            failed[#failed + 1] = name
        end
    end
    return updated, failed
end

local function SpellName(spellID)
    if C_Spell and C_Spell.GetSpellName then
        return C_Spell.GetSpellName(spellID)
    end
    return (GetSpellInfo(spellID))
end

-- Puts each macro into every action slot that holds the matching spell.
local MAX_ACTION_SLOT = 180
local function SwapBarSpells(swaps)
    local macroBySpell = {}
    for _, swap in ipairs(swaps) do
        macroBySpell[swap[1]] = swap[2]
    end
    local swapped, missing = 0, {}
    for slot = 1, MAX_ACTION_SLOT do
        local actionType, id = GetActionInfo(slot)
        local macroName = actionType == "spell" and id and macroBySpell[SpellName(id)]
        if macroName then
            local index = GetMacroIndexByName(macroName)
            if index ~= 0 then
                ClearCursor()
                PickupMacro(index)
                PlaceAction(slot)
                ClearCursor()
                swapped = swapped + 1
            else
                missing[macroName] = true
            end
        end
    end
    local missingNames = {}
    for name in pairs(missing) do
        missingNames[#missingNames + 1] = name
    end
    return swapped, missingNames
end

-- Whether a slot already holds what the layout wants there.
local function SlotHolds(slot, entry, spellName)
    local actionType, id = GetActionInfo(slot)
    if entry.macro then
        return actionType == "macro" and id == GetMacroIndexByName(entry.macro)
    elseif entry.item then
        return actionType == "item" and id == entry.item
    end
    return actionType == "spell" and id and SpellName(id) == spellName
end

-- Puts the entry on the cursor. Returns the spell name used, or true for a
-- macro or item, or nil when the character doesn't have it.
local function PickupEntry(entry)
    ClearCursor()
    if entry.macro then
        local index = GetMacroIndexByName(entry.macro)
        if index == 0 then
            return nil
        end
        PickupMacro(index)
        return GetCursorInfo() and true
    elseif entry.item then
        local count = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(entry.item) or GetItemCount(entry.item)
        if not count or count == 0 then
            return nil
        end
        if C_Item and C_Item.PickupItem then
            C_Item.PickupItem(entry.item)
        else
            PickupItem(entry.item)
        end
        return GetCursorInfo() and true
    end
    local names = type(entry.spell) == "table" and entry.spell or { entry.spell }
    for _, name in ipairs(names) do
        if C_Spell and C_Spell.PickupSpell then
            pcall(C_Spell.PickupSpell, name)
        else
            pcall(PickupSpell, name)
        end
        if GetCursorInfo() then
            return name
        end
    end
    return nil
end

local function EntryLabel(entry)
    if entry.macro then
        return entry.macro
    elseif entry.item then
        return C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(entry.item) or ("item " .. entry.item)
    end
    return type(entry.spell) == "table" and entry.spell[1] or entry.spell
end

-- Places each layout entry into its slot. Entries the character doesn't have
-- yet are skipped and their slots left as they are.
local function PlaceLayout(layout, stealthCopy, stealthLayout)
    local entries = {}
    for slot, entry in pairs(layout) do
        entries[slot] = entry
    end
    if stealthCopy then
        for i = 0, stealthCopy.count - 1 do
            local entry = layout[stealthCopy.from + i]
            if entry then
                entries[stealthCopy.to + i] = entry
            end
        end
    end
    for slot, entry in pairs(stealthLayout or {}) do
        entries[slot] = entry
    end
    local slots = {}
    for slot in pairs(entries) do
        slots[#slots + 1] = slot
    end
    table.sort(slots)

    local placed, already, missing, seen = 0, 0, {}, {}
    for _, slot in ipairs(slots) do
        local entry = entries[slot]
        local got = PickupEntry(entry)
        if not got then
            local label = EntryLabel(entry)
            if not seen[label] then
                seen[label] = true
                missing[#missing + 1] = label
            end
        elseif SlotHolds(slot, entry, got) then
            already = already + 1
        else
            PlaceAction(slot)
            placed = placed + 1
        end
        ClearCursor()
    end
    return placed, already, missing
end

local function ImportBindings(bindings, bindingSet)
    local applied, failed = 0, {}
    for _, binding in ipairs(bindings) do
        local key, action = binding[1], binding[2]
        local ok, result
        if action then
            ok, result = pcall(SetBinding, key, action)
        else
            -- Clearing a key that is already empty is not a failure.
            ok = pcall(SetBinding, key)
            result = true
        end
        if ok and result then
            applied = applied + 1
        else
            failed[#failed + 1] = key
        end
    end
    SaveBindings(bindingSet)
    return applied, failed
end

local function ImportCVars()
    for _, cvar in ipairs(CVARS) do
        pcall(SetCVar, cvar[1], cvar[2])
    end
end

local function FormatFailures(failed)
    if #failed == 0 then
        return ""
    end
    return " |cffff5555failed: " .. table.concat(failed, ", ") .. "|r"
end

local function RunAccountImport()
    local created, existing, macroFailures = ImportMacros(MACROS, false)
    local applied, bindingFailures = ImportBindings(BINDINGS, ACCOUNT_BINDINGS)

    Report(("account macros: %d created, %d already there.%s"):format(created, existing, FormatFailures(macroFailures)))
    Report(("account keybinds: %d of %d applied.%s"):format(applied, #BINDINGS, FormatFailures(bindingFailures)))
    ForeverPortDB.imported = true
end

local function RunCharacterImport()
    local _, classToken = UnitClass("player")
    local extras = CLASS_EXTRAS[classToken]
    if extras then
        if extras.macros then
            local created, existing, failed = ImportMacros(extras.macros, true)
            Report(("%s macros: %d created, %d already there.%s"):format(classToken, created, existing, FormatFailures(failed)))
        end
        if extras.bindings then
            local applied, failed = ImportBindings(extras.bindings, CHARACTER_BINDINGS)
            Report(("%s keybinds: %d of %d applied.%s"):format(classToken, applied, #extras.bindings, FormatFailures(failed)))
        end
    end
    ForeverPortCharDB.imported = true
end

-- Bump when macroUpdates or barSwaps change so they run again once per
-- character. Kept apart from the character import so later changes don't
-- reapply keybinds the player may have changed since.
local CLASS_UPDATE_VERSION = 3

local function RunLayout()
    local _, classToken = UnitClass("player")
    local extras = CLASS_EXTRAS[classToken]
    if not (extras and extras.layout) then
        Report("no saved bar layout for this class.")
        return
    end
    local placed, already, missing = PlaceLayout(extras.layout, extras.stealthCopy, extras.stealthLayout)
    Report(("%s layout: %d placed, %d already in place."):format(classToken, placed, already))
    if #missing > 0 then
        Report("not learned or not in bags yet (rerun /fport layout later): " .. table.concat(missing, ", "))
    end
end

local function RunClassUpdate()
    local _, classToken = UnitClass("player")
    local extras = CLASS_EXTRAS[classToken]
    if extras and extras.macroUpdates then
        local updated, failed = UpdateMacros(extras.macroUpdates, true)
        Report(("%s macros updated: %d of %d.%s"):format(classToken, updated, #extras.macroUpdates, FormatFailures(failed)))
    end
    if extras and extras.layout then
        RunLayout()
    end
    if extras and extras.barSwaps then
        local swapped, missing = SwapBarSpells(extras.barSwaps)
        Report(("%s bars: %d slots switched to macros.%s"):format(classToken, swapped, FormatFailures(missing)))
    end
    ForeverPortCharDB.classUpdateVersion = CLASS_UPDATE_VERSION
end

local function RunBindingFixes()
    local applied, failed = ImportBindings(BINDING_FIXES, GetCurrentBindingSet())
    Report(("keybind updates: %d of %d applied.%s"):format(applied, #BINDING_FIXES, FormatFailures(failed)))
    ForeverPortCharDB.bindingFixVersion = BINDING_FIX_VERSION
end

local function RunImport(force)
    if InCombatLockdown() then
        Report("in combat, run /fport afterwards.")
        return
    end
    if force or not ForeverPortDB.imported then
        RunAccountImport()
    end
    if force or not ForeverPortCharDB.imported then
        RunCharacterImport()
    end
    if force or ForeverPortCharDB.classUpdateVersion ~= CLASS_UPDATE_VERSION then
        RunClassUpdate()
    end
    if force or ForeverPortCharDB.bindingFixVersion ~= BINDING_FIX_VERSION then
        RunBindingFixes()
    end
    if force or ForeverPortDB.cvarVersion ~= CVAR_VERSION then
        ImportCVars()
        ForeverPortDB.cvarVersion = CVAR_VERSION
        Report(("settings: %d applied."):format(#CVARS))
    end
end

SLASH_FOREVERPORT1 = "/fport"
SlashCmdList.FOREVERPORT = function(message)
    if message and message:lower():match("status") then
        local _, build, _, interface = GetBuildInfo()
        Report(("interface %s, build %s, account imported: %s, character imported: %s"):format(
            tostring(interface), tostring(build),
            tostring(ForeverPortDB.imported == true), tostring(ForeverPortCharDB.imported == true)))
        return
    end
    if message and message:lower():match("layout") then
        if InCombatLockdown() then
            Report("in combat, run /fport layout afterwards.")
            return
        end
        RunLayout()
        return
    end
    if message and message:lower():match("bars") then
        if InCombatLockdown() then
            Report("in combat, run /fport bars afterwards.")
            return
        end
        RunClassUpdate()
        return
    end
    RunImport(true)
end

-- FPS counter of our own: Blizzard's toggle shows nothing on Forever. Ctrl+'
-- (via Bindings.xml) and /fps toggle it; it stays on across logins once shown.
local FPS_INTERVAL = 0.25
local fpsFrame = CreateFrame("Frame", "ForeverPortFPS", UIParent)
fpsFrame:SetSize(120, 24)
fpsFrame:SetPoint("TOP", UIParent, "TOP", 0, -6)
fpsFrame:SetFrameStrata("HIGH")
fpsFrame:Hide()
fpsFrame.text = fpsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
fpsFrame.text:SetPoint("CENTER")
fpsFrame.elapsed = 0
fpsFrame:SetScript("OnUpdate", function(self, elapsed)
    self.elapsed = self.elapsed + elapsed
    if self.elapsed >= FPS_INTERVAL then
        self.elapsed = 0
        self.text:SetFormattedText("%.0f fps", GetFramerate())
    end
end)

BINDING_HEADER_FOREVERPORT = "ForeverPort"
BINDING_NAME_FOREVERPORT_TOGGLEFPS = "Toggle FPS counter"

function ForeverPort_ToggleFPS()
    local shown = not fpsFrame:IsShown()
    fpsFrame.elapsed = FPS_INTERVAL
    fpsFrame:SetShown(shown)
    ForeverPortDB = ForeverPortDB or {}
    ForeverPortDB.showFps = shown
end

SLASH_FOREVERPORTFPS1 = "/fps"
SlashCmdList.FOREVERPORTFPS = ForeverPort_ToggleFPS

-- Keys still on Blizzard's FPS toggle are moved to ours, in whichever binding
-- set (account or character) is active.
local function RebindFPSKeys()
    if InCombatLockdown() then
        return
    end
    local keys = { GetBindingKey("TOGGLEFPS") }
    for _, key in ipairs(keys) do
        SetBinding(key, "FOREVERPORT_TOGGLEFPS")
    end
    if #keys > 0 then
        SaveBindings(GetCurrentBindingSet())
    end
end

-- Auto loot: Forever opens the loot window for Pick Pocket even with Auto
-- Loot on. Take everything when the window opens, the way Classic did. Holding
-- the auto loot modifier (Shift by default) still opens the window, and with
-- Auto Loot off the modifier loots instead, matching the game's own rule.
local lootFrame = CreateFrame("Frame")
lootFrame:RegisterEvent("LOOT_READY")
lootFrame:SetScript("OnEvent", function()
    if GetCVarBool("autoLootDefault") == IsModifiedClick("AUTOLOOTTOGGLE") then
        return
    end
    for slot = GetNumLootItems(), 1, -1 do
        LootSlot(slot)
    end
end)

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function()
    ForeverPortDB = ForeverPortDB or {}
    if ForeverPortDB.showFps then
        fpsFrame:Show()
    end
    pcall(RebindFPSKeys)
    ForeverPortCharDB = ForeverPortCharDB or {}
    if not ForeverPortDB.imported or not ForeverPortCharDB.imported
        or ForeverPortCharDB.classUpdateVersion ~= CLASS_UPDATE_VERSION
        or ForeverPortCharDB.bindingFixVersion ~= BINDING_FIX_VERSION
        or ForeverPortDB.cvarVersion ~= CVAR_VERSION then
        C_Timer.After(3, function()
            RunImport(false)
        end)
    end
end)
