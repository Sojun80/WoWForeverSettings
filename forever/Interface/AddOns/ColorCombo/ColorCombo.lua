-- ColorCombo: a coloured box in the middle of the screen for each combo point.
-- Light green at 1 point through dark green, yellow and orange to red at 5. /ccp for options.

local _, class = UnitClass("player")
if class ~= "ROGUE" and class ~= "DRUID" then return end

local COMBO = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4

local DEFAULTS = {
    point = "CENTER", x = 0, y = -140,
    size = 30, gap = 6, scale = 1,
    showEmpty = true,   -- faint outlines for points you don't have yet
    locked = true,
    showSnd = true,     -- Slice and Dice timer bar under the boxes
    showEnergy = true,  -- thin energy bar with 35/45 lines
    showShank = true,   -- Shank icon beside the boxes
}

-- 1 point -> 5 points: light green, dark green, yellow, orange, red
local RAMP = {
    { 0.55, 1.00, 0.45 },
    { 0.10, 0.60, 0.15 },
    { 1.00, 0.90, 0.10 },
    { 1.00, 0.50, 0.05 },
    { 0.95, 0.08, 0.08 },
}

local function RampColor(i, max)
    if max <= 1 then return unpack(RAMP[#RAMP]) end
    local t = (i - 1) / (max - 1) * (#RAMP - 1) + 1
    local lo = math.floor(t)
    local hi = math.min(lo + 1, #RAMP)
    local f = t - lo
    local a, b = RAMP[lo], RAMP[hi]
    return a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f
end

local db
local frame = CreateFrame("Frame", "ColorComboFrame", UIParent)
frame:SetFrameStrata("MEDIUM")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", function(self) if not db.locked then self:StartMoving() end end)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, _, x, y = self:GetPoint()
    db.point, db.x, db.y = point, x, y
end)

local boxes = {}
local maxShown = 0
local testUntil = 0

local function MakeBox(i)
    local b = CreateFrame("Frame", nil, frame)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetAllPoints()
    b.border:SetColorTexture(0, 0, 0, 0.9)
    b.fill = b:CreateTexture(nil, "ARTWORK")
    b.fill:SetPoint("TOPLEFT", 2, -2)
    b.fill:SetPoint("BOTTOMRIGHT", -2, 2)
    b.shine = b:CreateTexture(nil, "OVERLAY")
    b.shine:SetPoint("TOPLEFT", b.fill, "TOPLEFT")
    b.shine:SetPoint("TOPRIGHT", b.fill, "TOPRIGHT")
    b.shine:SetHeight(1)
    b.shine:SetColorTexture(1, 1, 1, 0.35)
    boxes[i] = b
    return b
end

local function Layout(max)
    if max == maxShown then return end
    maxShown = max
    local s, g = db.size, db.gap
    frame:SetSize(max * s + (max - 1) * g, s)
    for i = 1, math.max(max, #boxes) do
        local b = boxes[i] or MakeBox(i)
        if i <= max then
            b:SetSize(s, s)
            b:ClearAllPoints()
            b:SetPoint("LEFT", frame, "LEFT", (i - 1) * (s + g), 0)
            b.r, b.g, b.b = RampColor(i, max)
            b:Show()
        else
            b:Hide()
        end
    end
end

-- Gentle pulse when you're at full combo points.
local pulse = frame:CreateAnimationGroup()
pulse:SetLooping("BOUNCE")
local fade = pulse:CreateAnimation("Alpha")
fade:SetFromAlpha(1)
fade:SetToAlpha(0.55)
fade:SetDuration(0.45)
fade:SetSmoothing("IN_OUT")

local function RawPoints()
    local t = GetComboPoints and GetComboPoints("player", "target") or 0
    return t, UnitPower("player", COMBO) or 0
end

-- /ccp clear: a reading that was stuck is ignored until the game changes it.
local ignoreT, ignoreU
local function GetPoints()
    local t, u = RawPoints()
    if ignoreT and t ~= ignoreT then ignoreT = nil end
    if ignoreU and u ~= ignoreU then ignoreU = nil end
    if ignoreT then t = 0 end
    if ignoreU then u = 0 end
    return math.max(t, u)
end

local function GetMax()
    local m = UnitPowerMax("player", COMBO) or 0
    if m < 5 then m = 5 end
    return m
end

local last = -1
local function Update(force)
    local max = GetMax()
    Layout(max)
    local points = GetPoints()
    if GetTime() < testUntil then points = max end
    if points == last and not force then return end
    last = points

    if points == 0 and db.locked then
        frame:Hide()
        pulse:Stop()
        return
    end
    frame:Show()
    for i = 1, max do
        local b = boxes[i]
        if i <= points then
            b.fill:SetColorTexture(b.r, b.g, b.b, 1)
            b.border:SetColorTexture(0, 0, 0, 0.9)
            b.shine:Show()
            b:SetAlpha(1)
        else
            b.fill:SetColorTexture(0.1, 0.1, 0.1, 0.5)
            b.border:SetColorTexture(0, 0, 0, 0.6)
            b.shine:Hide()
            b:SetAlpha((db.showEmpty or not db.locked) and 0.8 or 0)
        end
    end
    if points >= max then
        if not pulse:IsPlaying() then pulse:Play() end
    else
        pulse:Stop()
        frame:SetAlpha(1)
    end
end

--------------------------------------------------------------------------------
-- Slice and Dice timer
--
-- Forever hides aura timings from addons during combat ("secret values"), so:
--  * when the buff is readable (out of combat) it is read directly, and the
--    duration seen for each combo-point count is remembered (talents included);
--  * in combat the timer runs from your own Slice and Dice casts, using the
--    remembered duration for the points spent (6 + 3 per point until learned).
--------------------------------------------------------------------------------
local SND_NAME = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(5171)) or "Slice and Dice"
local snd = { exp = 0, dur = 0 }
local castAt, castPoints = 0, 0
local lastPoints, spentPoints, spentAt = 0, 0, 0

local function Secret(v) return issecretvalue and issecretvalue(v) end

local sndBar = CreateFrame("StatusBar", "ColorComboSndBar", UIParent)
sndBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
sndBar:SetMinMaxValues(0, 1)
sndBar:Hide()
sndBar.bg = sndBar:CreateTexture(nil, "BACKGROUND")
sndBar.bg:SetPoint("TOPLEFT", -2, 2)
sndBar.bg:SetPoint("BOTTOMRIGHT", 2, -2)
sndBar.bg:SetColorTexture(0, 0, 0, 0.75)
sndBar.label = sndBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
sndBar.label:SetPoint("LEFT", sndBar, "LEFT", 4, 0)
sndBar.label:SetText("Slice and Dice")
sndBar.label:SetTextColor(1, 1, 1, 0.9)
sndBar.time = sndBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
sndBar.time:SetPoint("RIGHT", sndBar, "RIGHT", -4, 0)

local function SndLayout()
    sndBar:ClearAllPoints()
    sndBar:SetPoint("TOP", frame, "BOTTOM", 0, db.showEnergy and -16 or -6)
    sndBar:SetSize(math.max(frame:GetWidth(), 5 * db.size + 4 * db.gap), math.max(10, math.floor(db.size * 0.55)))
    sndBar:SetScale(db.scale)
end

-- Reads the buff if this client lets us right now; nil when hidden by combat rules.
local function ReadSndAura()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local okS, hidden = pcall(C_Secrets.ShouldAurasBeSecret)
        if not okS or Secret(hidden) or hidden then return nil end
    end
    local ok, aura = pcall(function()
        if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellName then
            return C_UnitAuras.GetPlayerAuraBySpellName(SND_NAME) or false
        end
        local name, _, _, _, duration, expirationTime = AuraUtil.FindAuraByName(SND_NAME, "player", "HELPFUL")
        if name then return { duration = duration, expirationTime = expirationTime } end
        return false
    end)
    if not ok or aura == nil then return nil end
    if aura == false then return false end
    if Secret(aura) or Secret(aura.duration) or Secret(aura.expirationTime) then return nil end
    return aura
end

local function TrackPoints(points)
    if points == 0 and lastPoints > 0 then spentPoints, spentAt = lastPoints, GetTime() end
    lastPoints = points
end

local function OnSndCast()
    local cp = lastPoints
    if cp == 0 and GetTime() - spentAt < 1.5 then cp = spentPoints end
    if cp < 1 then cp = 1 end
    castAt, castPoints = GetTime(), cp
    local dur = (db.sndDur and db.sndDur[cp]) or (6 + 3 * cp)
    snd.exp, snd.dur = GetTime() + dur, dur
end

local function UpdateSnd()
    if not db.showSnd then sndBar:Hide(); return end
    local now = GetTime()
    local aura = ReadSndAura()
    if now < testUntil then
        aura = nil
        if snd.exp < now then snd.exp, snd.dur = now + 15, 21 end
    end
    if aura then
        snd.exp, snd.dur = aura.expirationTime or 0, aura.duration or 0
        -- Fresh from a cast we saw: remember how long that many points lasts.
        if snd.dur > 0 and now - castAt < 2 and math.abs((snd.exp - snd.dur) - castAt) < 1.5 then
            db.sndDur = db.sndDur or {}
            db.sndDur[castPoints] = snd.dur
        end
    elseif aura == false then
        snd.exp = 0
    end
    local left = snd.exp - now
    if left <= 0 or snd.dur <= 0 then sndBar:Hide(); return end
    sndBar:Show()
    sndBar:SetValue(math.min(1, left / snd.dur))
    if left <= 3 then
        sndBar:SetStatusBarColor(0.95, 0.15, 0.1)
    elseif left <= 6 then
        sndBar:SetStatusBarColor(1, 0.6, 0.1)
    else
        sndBar:SetStatusBarColor(0.85, 0.75, 0.2)
    end
    sndBar.time:SetText(left < 10 and string.format("%.1f", left) or string.format("%d", left))
end

local sndEvents = CreateFrame("Frame")
sndEvents:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
sndEvents:SetScript("OnEvent", function(_, _, _, _, spellID)
    if not db or Secret(spellID) or not spellID then return end
    local ok, name = pcall(function()
        return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)) or GetSpellInfo(spellID)
    end)
    if ok and not Secret(name) and name == SND_NAME then OnSndCast() end
end)

sndEvents:SetScript("OnUpdate", function()
    if not db then return end
    TrackPoints(GetPoints())
    UpdateSnd()
end)

--------------------------------------------------------------------------------
-- Energy bar and Shank icon
--
-- Energy and cooldown numbers can be secret in combat. A StatusBar accepts a
-- secret value, and the Shank cooldown is drawn from a duration object, so
-- neither needs to read the numbers.
--------------------------------------------------------------------------------
local ENERGY = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3
local MARKS = { 35, 45 }

local energyBar = CreateFrame("StatusBar", "ColorComboEnergyBar", UIParent)
energyBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
energyBar:SetStatusBarColor(0.95, 0.85, 0.2)
energyBar:Hide()
energyBar.bg = energyBar:CreateTexture(nil, "BACKGROUND")
energyBar.bg:SetPoint("TOPLEFT", -1, 1)
energyBar.bg:SetPoint("BOTTOMRIGHT", 1, -1)
energyBar.bg:SetColorTexture(0, 0, 0, 0.8)
energyBar.marks = {}
for i = 1, #MARKS do
    -- Taller than the bar, with a dark edge so it shows over the fill.
    local edge = energyBar:CreateTexture(nil, "OVERLAY", nil, 1)
    edge:SetColorTexture(0, 0, 0, 1)
    local line = energyBar:CreateTexture(nil, "OVERLAY", nil, 2)
    line:SetColorTexture(1, 1, 1, 1)
    edge:SetPoint("TOPLEFT", line, "TOPLEFT", -1, 0)
    edge:SetPoint("BOTTOMRIGHT", line, "BOTTOMRIGHT", 1, 0)
    energyBar.marks[i] = line
end

local shank = CreateFrame("Frame", "ColorComboShank", UIParent)
shank:Hide()
shank.border = shank:CreateTexture(nil, "BACKGROUND")
shank.border:SetAllPoints()
shank.border:SetColorTexture(0, 0, 0, 0.9)
shank.gray = shank:CreateTexture(nil, "ARTWORK")
shank.gray:SetPoint("TOPLEFT", 2, -2)
shank.gray:SetPoint("BOTTOMRIGHT", -2, 2)
shank.gray:SetTexCoord(0.08, 0.92, 0.08, 0.92)
shank.gray:SetDesaturated(true)
shank.gray:SetVertexColor(0.45, 0.45, 0.45)
-- The lit copy sits on top of the gray one and only its alpha changes.
shank.lit = CreateFrame("Frame", nil, shank)
shank.lit:SetAllPoints()
shank.lit.glow = shank.lit:CreateTexture(nil, "BACKGROUND")
shank.lit.glow:SetPoint("TOPLEFT", -2, 2)
shank.lit.glow:SetPoint("BOTTOMRIGHT", 2, -2)
shank.lit.glow:SetColorTexture(1, 0.82, 0.1, 1)
shank.lit.icon = shank.lit:CreateTexture(nil, "ARTWORK")
shank.lit.icon:SetPoint("TOPLEFT", 1, -1)
shank.lit.icon:SetPoint("BOTTOMRIGHT", -1, 1)
shank.lit.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
shank.cd = CreateFrame("Cooldown", nil, shank, "CooldownFrameTemplate")
shank.cd:SetAllPoints(shank.gray)
shank.cd:SetDrawEdge(false)
shank.cd:SetDrawBling(false)
shank.cd:SetDrawSwipe(false)   -- just the countdown number; the icon is already gray

local SHANK = "Shank"
local shankID
local function FindShank()
    shankID = nil
    if class ~= "ROGUE" or not (C_Spell and C_Spell.GetSpellInfo) then return end
    local info = C_Spell.GetSpellInfo(SHANK)   -- by name: only found once learned
    if not info then return end
    shankID = info.spellID
    shank.gray:SetTexture(info.iconID)
    shank.lit.icon:SetTexture(info.iconID)
end

-- Remaining time -> alpha: ready = 1, anything left = 0.
local readyCurve
if C_CurveUtil and C_CurveUtil.CreateCurve then
    readyCurve = C_CurveUtil.CreateCurve()
    readyCurve:AddPoint(0, 1)
    readyCurve:AddPoint(0.001, 0)
end

local function UpdateShank()
    local usable = true
    local okU, u = pcall(C_Spell.IsSpellUsable, shankID)
    if okU and not Secret(u) then usable = u end

    -- true: ignore the global cooldown, so it doesn't flicker on every attack
    local dur = C_Spell.GetSpellCooldownDuration and C_Spell.GetSpellCooldownDuration(shankID, true)
    local alpha
    if dur and readyCurve then
        shank.cd:SetCooldownFromDurationObject(dur, true)
        alpha = dur:EvaluateRemainingDuration(readyCurve)
    else
        local info = C_Spell.GetSpellCooldown(shankID)
        local start, length = info and info.startTime, info and info.duration
        if not info then
            alpha = 1
        elseif Secret(start) or Secret(length) then
            -- Can't read the time: go by whether a cooldown is running at all.
            local active = info.isActive
            alpha = (not Secret(active) and active) and 0 or 1
        elseif length > 1.5 then
            shank.cd:SetCooldown(start, length)
            alpha = 0
        else
            shank.cd:Clear()
            alpha = 1
        end
    end
    -- alpha may be secret: hand it straight to the widget, never compare it.
    if usable then shank.lit:SetAlpha(alpha) else shank.lit:SetAlpha(0) end
end

local function ExtrasLayout()
    local h = 5
    local w = math.max(frame:GetWidth(), 5 * db.size + 4 * db.gap)
    energyBar:ClearAllPoints()
    energyBar:SetPoint("TOP", frame, "BOTTOM", 0, -5)
    energyBar:SetSize(w, h)
    energyBar:SetScale(db.scale)
    local max = UnitPowerMax("player", ENERGY)
    if Secret(max) or not max or max <= 0 then max = 100 end
    energyBar:SetMinMaxValues(0, max)
    for i, mark in ipairs(energyBar.marks) do
        mark:ClearAllPoints()
        mark:SetSize(1, h + 4)
        mark:SetPoint("CENTER", energyBar, "LEFT", w * MARKS[i] / max, 0)
    end
    shank:ClearAllPoints()
    shank:SetPoint("LEFT", frame, "RIGHT", db.gap + 4, 0)
    shank:SetSize(db.size * 1.5, db.size * 1.5)
    shank:SetScale(db.scale)
end

-- Shown while fighting, with an enemy targeted, or while moving things around.
local function ExtrasWanted()
    return not db.locked or GetTime() < testUntil or UnitAffectingCombat("player")
        or (UnitCanAttack("player", "target") and not UnitIsDead("target"))
end

local function UpdateExtras()
    local wanted = ExtrasWanted()
    if wanted and db.showEnergy and UnitPowerType("player") == ENERGY then
        energyBar:Show()
        local e = UnitPower("player", ENERGY)
        energyBar:SetValue(e)
        if Secret(e) then
            energyBar:SetStatusBarColor(0.95, 0.85, 0.2)
        elseif e >= MARKS[2] then
            energyBar:SetStatusBarColor(1, 0.9, 0.2)
        elseif e >= MARKS[1] then
            energyBar:SetStatusBarColor(0.85, 0.65, 0.15)
        else
            energyBar:SetStatusBarColor(0.5, 0.42, 0.2)
        end
    else
        energyBar:Hide()
    end
    if wanted and db.showShank and shankID then
        shank:Show()
        UpdateShank()
    else
        shank:Hide()
    end
end

local extras = CreateFrame("Frame")
extras:RegisterEvent("SPELLS_CHANGED")
extras:RegisterEvent("PLAYER_ENTERING_WORLD")
extras:RegisterUnitEvent("UNIT_MAXPOWER", "player")
extras:SetScript("OnEvent", function(_, event)
    if not db then return end
    if event ~= "UNIT_MAXPOWER" then FindShank() end
    ExtrasLayout()
end)
local extrasElapsed = 0
extras:SetScript("OnUpdate", function(_, dt)
    extrasElapsed = extrasElapsed + dt
    if extrasElapsed < 0.05 or not db then return end
    extrasElapsed = 0
    UpdateExtras()
end)

local function ApplyPosition()
    frame:ClearAllPoints()
    frame:SetPoint(db.point, UIParent, db.point, db.x, db.y)
    frame:SetScale(db.scale)
    frame:EnableMouse(not db.locked)
    maxShown = 0
    Update(true)
    SndLayout()
    ExtrasLayout()
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_TARGET_CHANGED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
frame:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
frame:RegisterUnitEvent("UNIT_MAXPOWER", "player")
pcall(frame.RegisterEvent, frame, "PLAYER_COMBO_POINTS")   -- older clients only
pcall(frame.RegisterEvent, frame, "UPDATE_SHAPESHIFT_FORM") -- druid cat form

frame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        ColorComboDB = ColorComboDB or {}
        db = ColorComboDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = v end
        end
        FindShank()
        ApplyPosition()
        return
    end
    if db then Update() end
end)

-- Safety net in case this client skips a power event: a cheap check 10x a second.
local poll = CreateFrame("Frame")
local elapsed = 0
poll:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.1 or not db then return end
    elapsed = 0
    Update()
end)

local function Print(msg) print("|cffffd000ColorCombo:|r " .. msg) end

SLASH_COLORCOMBO1 = "/ccp"
SLASH_COLORCOMBO2 = "/colorcombo"
SlashCmdList.COLORCOMBO = function(msg)
    local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(.-)$")
    if cmd == "unlock" or cmd == "move" then
        db.locked = false
        ApplyPosition()
        frame:Show()
        Print("unlocked - drag the boxes, then /ccp lock")
    elseif cmd == "lock" then
        db.locked = true
        ApplyPosition()
        Print("locked")
    elseif cmd == "scale" and tonumber(arg) then
        db.scale = math.max(0.3, math.min(4, tonumber(arg)))
        ApplyPosition()
        Print("scale " .. db.scale)
    elseif cmd == "size" and tonumber(arg) then
        db.size = math.max(8, math.min(120, tonumber(arg)))
        ApplyPosition()
        Print("box size " .. db.size)
    elseif cmd == "empty" then
        db.showEmpty = not db.showEmpty
        Update(true)
        Print("empty slots " .. (db.showEmpty and "shown" or "hidden"))
    elseif cmd == "snd" then
        db.showSnd = not db.showSnd
        Print("Slice and Dice timer " .. (db.showSnd and "on" or "off"))
    elseif cmd == "shank" then
        db.showShank = not db.showShank
        Print("Shank icon " .. (db.showShank and "on" or "off")
            .. ((db.showShank and not shankID) and " (not learned on this character)" or ""))
    elseif cmd == "energy" then
        db.showEnergy = not db.showEnergy
        SndLayout()
        Print("energy bar " .. (db.showEnergy and "on" or "off"))
    elseif cmd == "test" then
        snd.exp = 0
        testUntil = GetTime() + 4
        Update(true)
        Print("showing full combo points for 4 seconds")
    elseif cmd == "clear" then
        local t, u = RawPoints()
        ignoreT, ignoreU = t > 0 and t or nil, u > 0 and u or nil
        testUntil = 0
        snd.exp, snd.dur = 0, 0
        castAt, lastPoints, spentPoints, spentAt = 0, 0, 0, 0
        db.locked = true
        ApplyPosition()
        Print(string.format("cleared (the game reported %d on target, %d on you)", t, u))
    elseif cmd == "reset" then
        for k, v in pairs(DEFAULTS) do db[k] = v end
        ApplyPosition()
        Print("reset to defaults")
    else
        Print("/ccp unlock | lock | clear | test | snd | shank | energy | scale <n> | size <px> | empty | reset")
    end
end
