-- Modified for ForeverAuras, 2026-09-18.
local MAJOR_VERSION = "LibGetFrame-1.0"
local MINOR_VERSION = 80
if not LibStub then
  error(MAJOR_VERSION .. " requires LibStub.")
end
local lib = LibStub:NewLibrary(MAJOR_VERSION, MINOR_VERSION)
if not lib then
  return
end

lib.callbacks = lib.callbacks or LibStub("CallbackHandler-1.0"):New(lib)
local callbacks = lib.callbacks

local GetPlayerInfoByGUID, UnitExists, C_Timer, UnitIsUnit, SecureButton_GetUnit, C_AddOns =
  GetPlayerInfoByGUID, UnitExists, C_Timer, UnitIsUnit, SecureButton_GetUnit, C_AddOns
local tinsert, CopyTable, wipe = tinsert, CopyTable, wipe

local maxDepth = 50

local defaultFramePriorities = {
  -- raid frames
  "^Vd1", -- vuhdo
  "^Vd2", -- vuhdo
  "^Vd3", -- vuhdo
  "^Vd4", -- vuhdo
  "^Vd5", -- vuhdo
  "^Vd", -- vuhdo
  "^HealBot_HealUnit", -- healbot
  "^hbPet_HealUnit", -- healbot
  "^GridLayout", -- grid
  "^Grid2Layout", -- grid2
  "^NugRaid%d+UnitButton%d+", -- Aptechka
  "^PlexusLayout", -- plexus
  "^ElvUF_Raid%d*Group", -- elv
  "^oUF_bdGrid", -- bdgrid
  "^oUF_.-Raid", -- generic oUF
  "^LimeGroup", -- lime
  "^InvenRaidFrames3Group%dUnitButton", -- InvenRaidFrames3
  "^SUFHeaderraid", -- suf
  "^LUFHeaderraid", -- luf
  "^AshToAshUnit%d+Unit%d+", -- AshToAsh
  "^Cell", -- Cell
  "^XPerl_Raid_Grp", -- xperl
  "^DandersRaidGroup%dHeader$", -- Danders
  "^DandersRaidGroup%dHeaderUnitButton%d+$", -- Danders
  "^DandersFlatRaidHeader$", -- Danders (alternative style name)
  "^DandersFlatRaidHeaderUnitButton%d+$", -- Danders (alternative style name)
  "^DandersRaidFrame", -- Danders
  "^ERFExtraFrame%d+$", -- EllesmereUI (extra/spotlight frames, preferred over the regular raid frames)
  "^ERFGroupHeader%dUnitButton%d+$", -- EllesmereUI (separated groups)
  "^ERFFlatHeaderUnitButton%d+$", -- EllesmereUI (merged groups)
  -- party frames
  "^AleaUI_GroupHeader", -- Alea
  "^SUFHeaderparty", --suf
  "^LUFHeaderparty", --luf
  "^ElvUF_PartyGroup", -- elv
  "^oUF_.-Party", -- generic oUF
  "^PitBull4_Groups_Party", -- pitbull4
  "^XPerl_party%d", -- xperl
  "^DandersPartyHeader$", -- Danders
  "^DandersPartyHeaderUnitButton%d$", -- Danders
  "^DandersFrames_Party", -- Danders
  "^DandersFrames_Player$", -- Danders (used for party frames)
  "^ERFPartyHeaderUnitButton%d+$", -- EllesmereUI
  "^ERFPartySelfButton$", -- EllesmereUI (static self frame)
  "^SpotlightsSlotHeader%d+UnitButton%d+$", -- Spotlights
  "^CompactRaid", -- blizz
  "^CompactParty", -- blizz
  "^PartyFrame",
  -- boss frames
  "^ElvUF_Boss%d$", -- elv
  "^SUFHeaderbossUnitButton%d$", -- suf
  "^LUFHeaderbossUnitButton%d$", -- luf
  "^Boss%dTargetFrame$", -- blizz
  "^UUF_Boss%d$", -- unhalted
  "^EllesmereUIUnitFrames_Boss%d$", -- EllesmereUI
  -- player frame
  "^InvenUnitFrames_Player$",
  "^SUFUnitplayer$",
  "^LUFUnitplayer$",
  "^PitBull4_Frames_Player$",
  "^ElvUF_Player$",
  "^oUF_.-Player$",
  "^XPerl_Player$",
  "^UUF_Player$",
  "^EllesmereUIUnitFrames_Player$", -- EllesmereUI
  "^PlayerFrame$",
}
local getDefaultFramePriorities = function()
  return CopyTable(defaultFramePriorities)
end
lib.getDefaultFramePriorities = getDefaultFramePriorities

local defaultPlayerFrames = {
  "^InvenUnitFrames_Player$",
  "^SUFUnitplayer$",
  "^LUFUnitplayer$",
  "^PitBull4_Frames_Player$",
  "^ElvUF_Player$",
  "^oUF_.-Player$",
  "^oUF_PlayerPlate$",
  "^XPerl_Player$",
  "^UUF_Player$",
  "^EllesmereUIUnitFrames_Player$", -- EllesmereUI
  "^PlayerFrame$",
}
local getDefaultPlayerFrames = function()
  return CopyTable(defaultPlayerFrames)
end
lib.getDefaultPlayerFrames = getDefaultPlayerFrames
local defaultTargetFrames = {
  "^InvenUnitFrames_Target$",
  "^SUFUnittarget$",
  "^LUFUnittarget$",
  "^PitBull4_Frames_Target$",
  "^ElvUF_Target$",
  "^oUF_.-Target$",
  "^TargetFrame$",
  "^hbExtra_HealUnit$",
  "^UUF_Target$",
  "^EllesmereUIUnitFrames_Target$", -- EllesmereUI
  "^XPerl_Target$"
}
local getDefaultTargetFrames = function()
  return CopyTable(defaultTargetFrames)
end
lib.getDefaultTargetFrames = getDefaultTargetFrames
local defaultTargettargetFrames = {
  "^InvenUnitFrames_TargetTarget$",
  "^SUFUnittargettarget$",
  "^LUFUnittargettarget$",
  "^PitBull4_Frames_Target's target$",
  "^ElvUF_TargetTarget$",
  "^oUF_.-TargetTarget$",
  "^oUF_ToT$",
  "^UUF_TargetTarget$",
  "^TargetTargetFrame$",
  "^XPerl_TargetTarget$",
  "^EllesmereUIUnitFrames_TargetTarget$", -- EllesmereUI
  "^TargetFrameToT$"
}
local getDefaultTargettargetFrames = function()
  return CopyTable(defaultTargettargetFrames)
end
lib.getDefaultTargettargetFrames = getDefaultTargettargetFrames
local defaultPartyFrames = {
  "^InvenUnitFrames_Party%d",
  "^AleaUI_GroupHeader",
  "^SUFHeaderparty",
  "^LUFHeaderparty",
  "^ElvUF_PartyGroup",
  "^oUF_.-Party",
  "^PitBull4_Groups_Party",
  "^XPerl_party%d",
  "^DandersPartyHeader",
  "^DandersPartyHeaderUnitButton%d$",
  "^DandersFrames_Player$", -- depricated?
  "^DandersFrames_Party", -- depricated?
  "^ERFPartyHeaderUnitButton%d+$", -- EllesmereUI
  "^ERFPartySelfButton$", -- EllesmereUI (static self frame)
  "^PartyFrame",
  "^CompactParty",
}
local getDefaultPartyFrames = function()
  return CopyTable(defaultPartyFrames)
end
lib.getDefaultPartyFrames = getDefaultPartyFrames
local defaultPartyTargetFrames = {
  "SUFChildpartytarget%d",
  "XPerl_party%dtargetFrame"
}
local getDefaultPartyTargetFrames = function()
  return CopyTable(defaultPartyTargetFrames)
end
lib.getDefaultPartyTargetFrames = getDefaultPartyTargetFrames
local defaultFocusFrames = {
  "^InvenUnitFrames_Focus$",
  "^ElvUF_FocusTarget$",
  "^SUFUnitfocus$",
  "^LUFUnitfocus$",
  "^FocusFrame$",
  "^hbExtra_HealUnit$",
  "^UUF_Focus$",
  "^EllesmereUIUnitFrames_Focus$", -- EllesmereUI
  "^XPerl_Focus$"
}
local getDefaultFocusFrames = function()
  return CopyTable(defaultFocusFrames)
end
lib.getDefaultFocusFrames = getDefaultFocusFrames
local defaultRaidFrames = {
  "^Vd",
  "^HealBot_HealUnit",
  "^hbPet_HealUnit",
  "^GridLayout",
  "^Grid2Layout",
  "^PlexusLayout",
  "^InvenRaidFrames3Group%dUnitButton",
  "^ElvUF_Raid%d*Group",
  "^oUF_.-Raid",
  "^AshToAsh",
  "^Cell",
  "^LimeGroup",
  "^SUFHeaderraid",
  "^LUFHeaderraid",
  "^XPerl_Raid_Grp",
  "^DandersRaidGroup%dHeader$", -- New Danders format
  "^DandersRaidGroup%dHeaderUnitButton%d+$", -- New Danders format
  "^DandersFlatRaidHeader$", -- alternative style name
  "^DandersFlatRaidHeaderUnitButton%d+$", -- alternative style name
  "^DandersRaidFrame", -- depricated
  "^ERFExtraFrame%d+$", -- EllesmereUI (extra/spotlight frames)
  "^ERFGroupHeader%dUnitButton%d+$", -- EllesmereUI (separated groups)
  "^ERFFlatHeaderUnitButton%d+$", -- EllesmereUI (merged groups)
  "^CompactRaid",
}
local getDefaultRaidFrames = function()
  return CopyTable(defaultRaidFrames)
end
lib.getDefaultRaidFrames = getDefaultRaidFrames
local defaultBossFrames = {
  "^ElvUF_Boss%d$",
  "^SUFHeaderbossUnitButton%d$",
  "^LUFHeaderbossUnitButton%d$",
  "^UUF_Boss%d$",
  "^EllesmereUIUnitFrames_Boss%d$", -- EllesmereUI
  "^Boss%dTargetFrame$",
}
local getDefaultBossFrames = function()
  return CopyTable(defaultBossFrames)
end
lib.getDefaultBossFrames = getDefaultBossFrames

--
local CacheMonitorMixin = {}
function CacheMonitorMixin:Init(makeDiff)
  self.data = {}
  self.cache = {}
  if makeDiff then
    self.makeDiff = makeDiff
    self.added = {}
    self.updated = {}
    self.removed = {}
  end
end
-- fill cache, added, updated
function CacheMonitorMixin:Add(key, ...)
  local args = select("#", ...)
  if args > 1 then
    if self.makeDiff then
      if type(self.data[key]) == "table" then
        for i = 1, args do
          local arg = select(i, ...)
          if self.data[key][i] ~= arg then
            self.updated[key] = self.data[key]
            break
          end
        end
      else
        self.added[key] = true
      end
    end
    self.cache[key] = {...}
  else
    local value = ...
    if self.makeDiff then
      if self.data[key] ~= value then
        if self.data[key] == nil then
          self.added[key] = true
        else
          self.updated[key] = self.data[key]
        end
      end
    end
    self.cache[key] = value
  end
end
function CacheMonitorMixin:CalcRemoved()
  if not self.makeDiff then return end
  for key, value in pairs(self.data) do
    if self.cache[key] == nil then
      self.removed[key] = value
    end
  end
end
function CacheMonitorMixin:WriteCache()
  local tmp = self.data
  self.data = self.cache
  self.cache = tmp
  wipe(self.cache)
end
function CacheMonitorMixin:Reset()
  if self.makeDiff then
    wipe(self.updated)
    wipe(self.removed)
    wipe(self.added)
  end
end
--
-- Classification depends only on a discovered frame name and the default name
-- filters. Unit assignments, visibility, aliases and frame selection stay live.
local defaultNameFilters = {}
local rosterNamePriorities
local FrameToFrameName = {}   -- frame adress => frame name
local FrameToUnit = {}        -- frame adress => unitToken
Mixin(FrameToFrameName, CacheMonitorMixin)
Mixin(FrameToUnit, CacheMonitorMixin)
FrameToFrameName:Init()
FrameToUnit:Init(true)

local profiling = false
local profileData
local status = "ready"
local scanProfile, pendingSources, currentSources

-- Requests may merge into one walk. Keep at most one entry per known source,
-- and never retain a frame, unit token or arbitrary caller-supplied string.
local function RecordScanStart(route)
  scanProfile.started[route] = scanProfile.started[route] + 1
  if not next(pendingSources) then
    pendingSources["settle timer"] = true
  end
  currentSources, pendingSources = pendingSources, currentSources
  wipe(pendingSources)
  local first = next(currentSources)
  if next(currentSources, first) then scanProfile.mixed = scanProfile.mixed + 1 end
  for source in pairs(currentSources) do
    local row = scanProfile.bySource[source]
    if not row then
      row = {walks=0, changed=0, unchanged=0, failed=0, added=0, rebound=0,
             removed=0, alone=0, aloneChanged=0}
      scanProfile.bySource[source] = row
    end
    row.walks = row.walks + 1
  end
end

local function RecordScanOutcome(success)
  local first = next(currentSources)
  if not first then return end -- This walk started before profiling.
  local outcome = "failed"
  local added, rebound, removed
  if success then
    -- These sets are already maintained to dispatch the library's callbacks.
    added = next(FrameToUnit.added) ~= nil
    rebound = next(FrameToUnit.updated) ~= nil
    removed = next(FrameToUnit.removed) ~= nil
    outcome = (added or rebound or removed) and "changed" or "unchanged"
    scanProfile.completed = scanProfile.completed + 1
  end
  scanProfile[outcome] = scanProfile[outcome] + 1
  local alone = success and not next(currentSources, first)
  for source in pairs(currentSources) do
    local row = scanProfile.bySource[source]
    row[outcome] = row[outcome] + 1
    if added then row.added = row.added + 1 end
    if rebound then row.rebound = row.rebound + 1 end
    if removed then row.removed = row.removed + 1 end
    if alone then
      row.alone = row.alone + 1
      if outcome == "changed" then row.aloneChanged = row.aloneChanged + 1 end
    end
  end
  wipe(currentSources)
end

function lib.GetScanProfile()
  return scanProfile
end

local function doNothing()
end

local StartProfiling = doNothing
local StopProfiling = doNothing

-- ForeverAuras (1.4.6-dev.7, Astra's 01:18 capture review: the finder's share of single slow
-- frames was not visible, only its total): measurement only. While the addon's profile runs
-- it hands two functions (faProfileStart/faProfileStop, Profiling.lua); every run measured
-- here is then also given to the addon's per-frame capture under "LibGetFrame: <id>".
-- Nothing is forwarded, and no string is made, when no profile runs (the library's own
-- no-op profiling calls still run then, as they always have around a scan step).
local hookNames = {}
local function HookName(id)
  local name = hookNames[id]
  if not name then name = "LibGetFrame: " .. id; hookNames[id] = name end
  return name
end

local function _StartProfiling(id)
  if lib.faProfileStart then lib.faProfileStart(HookName(id)) end
  if not profileData[id] then
    profileData[id] = {}
    profileData[id].count = 1
    profileData[id].start = debugprofilestop()
    profileData[id].elapsed = 0
    profileData[id].spike = 0
    -- ForeverAuras 1.2.5: runs and Lua allocation, as the addon's own profile has them
    profileData[id].calls = 1
    profileData[id].memStart = collectgarbage("count")
    return
  end

  if profileData[id].count == 0 then
    profileData[id].count = 1
    profileData[id].start = debugprofilestop()
    profileData[id].calls = (profileData[id].calls or 0) + 1
    profileData[id].memStart = collectgarbage("count")
  else
    profileData[id].count = profileData[id].count + 1
  end
end

local function _StopProfiling(id)
  if lib.faProfileStop then lib.faProfileStop(HookName(id)) end
  profileData[id].count = profileData[id].count - 1
  if profileData[id].count == 0 then
    local elapsed = debugprofilestop() - profileData[id].start
    profileData[id].elapsed = profileData[id].elapsed + elapsed
    if elapsed > profileData[id].spike then
      profileData[id].spike = elapsed
    end
    -- ForeverAuras 1.2.5: the net heap growth over the run (a collector step inside makes it negative: nothing)
    if profileData[id].memStart then
      local delta = collectgarbage("count") - profileData[id].memStart
      if delta > 0 then profileData[id].alloc = (profileData[id].alloc or 0) + delta end
    end
  end
end

function lib.StartProfile()
  if profiling then
    print(MAJOR_VERSION, " (StartProfile) Profiling already started")
    return false
  end
  profiling = true
  profileData = {}
  local inProgress = status == "scanning" or status == "scan_queued"
  scanProfile = {requests={}, bySource={}, started={immediate=0, timer=0, followup=0},
                 changed=0, unchanged=0, failed=0, completed=0, mixed=0,
                 carryIn=inProgress and 1 or 0}
  pendingSources, currentSources = {}, {}
  if status == "scan_delay" or status == "scan_queued" then
    pendingSources["before capture"] = true
  end
  StartProfiling = _StartProfiling
  StopProfiling = _StopProfiling
end

function lib.StopProfile()
  if not profiling then
    print(MAJOR_VERSION, " (StopProfile) Profiling not running")
    return false
  end
  profiling = false
  lib.SetHiddenSearchCapture(false)
  pendingSources, currentSources = nil, nil
  StartProfiling = doNothing
  StopProfiling = doNothing
end

function lib.GetProfileData()
  return profileData or {}
end

-- if frame doesn't have a name, try to use the key from it's parent
local function recurseGetName(frame)
  local name = frame.GetName and frame:GetName() or nil
  if name then
    return name
  end
  local parent = frame.GetParent and frame:GetParent()
  if parent then
    local parentKey = frame.GetParentKey and frame:GetParentKey()
    if not parentKey then
      for key, child in pairs(parent) do
        if child == frame then
          parentKey = key
          break
        end
      end
    end
    if parentKey then
      return (recurseGetName(parent) or "") .. "." .. parentKey
    end
  end
end

local notAUnitFrameTypeAttribute = {
  cancelaura = true
}

local coroutineFrame = CreateFrame("Frame")
coroutineFrame:Hide()
local nativeIsVisible = coroutineFrame.IsVisible
local nativeIsShown = coroutineFrame.IsShown
local hiddenSearchTotals, countHiddenSearch
local currentLists, currentHidden, currentRoots, hiddenDepth

-- Count only complete walks wholly inside a hitch capture; keep no frame references.
function lib.SetHiddenSearchCapture(enabled)
  local previous = hiddenSearchTotals
  hiddenSearchTotals = enabled and { completed = 0, lists = 0, hidden = 0, roots = 0 } or nil
  countHiddenSearch = false
  return previous
end

-- The normal walk is depth-first. A sibling at the same depth ends a hidden branch.
-- A branch is classified at its first visit; visibility can change later in the walk.
local function CountSearchList(depth, frame)
  currentLists = currentLists + 1
  if hiddenDepth and depth > hiddenDepth then
    currentHidden = currentHidden + 1
    return
  end
  hiddenDepth = nil
  if type(frame) == "table" and rawget(frame, "IsShown") == nil then
    local ok, shown = pcall(nativeIsShown, frame)
    if ok and not (issecretvalue and issecretvalue(shown)) and shown == false then
      hiddenDepth = depth
      currentRoots = currentRoots + 1
      currentHidden = currentHidden + 1
    end
  end
end
local scanStart
local function YieldIfScanSliceElapsed()
  if debugprofilestop() - scanStart >= 2 then coroutine.yield() end
end

local function ButtonPoolIsHidden(frame)
  local ok, visible = pcall(nativeIsVisible, frame)
  return ok and not (issecretvalue and issecretvalue(visible)) and visible == false
end

local ScanFrames
local function ScanChildren(depth, hiddenPool, parent, frame, ...)
  if not frame then return end
  -- Probe a group once. Small lists and visible groups use the usual button lookup.
  if not hiddenPool and select("#", ...) >= 7 then
    hiddenPool = ButtonPoolIsHidden(parent)
  end
  return ScanFrames(depth, hiddenPool, frame, ...)
end

ScanFrames = function(depth, hiddenPool, frame, ...)
  if not frame then return end
  YieldIfScanSliceElapsed()
  local accessible, frameType = false, nil
  if depth < maxDepth and frame.IsForbidden and not frame:IsForbidden() then
    accessible, frameType = pcall(frame.GetObjectType, frame)
  end
  if accessible then
    -- Aura containers expose this public interface, but their descendants become
    -- inaccessible during combat. They cannot contain discoverable unit buttons.
    local isAuraContainer = frame.GetUnit and frame.UpdateAllAuras
    if (frameType == "Frame" or frameType == "Button") and not isAuraContainer then
      if countHiddenSearch then CountSearchList(depth, frame) end
      ScanChildren(depth + 1, hiddenPool, frame, frame:GetChildren())
    end
    if frameType == "Button" then
      -- A deep branch can finish several parents in succession. Keep the
      -- slice budget while unwinding as well as while visiting children.
      YieldIfScanSliceElapsed()
      -- Providers can move or show a button between slices. Check it here,
      -- after visiting its children, and leave custom visibility methods alone.
      if hiddenPool and (frame:IsForbidden()
          or (frame.IsVisible == nativeIsVisible and ButtonPoolIsHidden(frame))) then
        return ScanFrames(depth, hiddenPool, ...)
      end
      local typeAttribute = frame:GetAttribute("type")
      if not notAUnitFrameTypeAttribute[typeAttribute] then
        local unit = SecureButton_GetUnit(frame)
        if unit and frame:IsVisible() then
          local name = recurseGetName(frame)
          if name then
            FrameToFrameName:Add(frame, name)
            FrameToUnit:Add(frame, unit)
          end
        end
      end
    end
  end
  -- Tail-call siblings so wide child lists do not retain every remaining argument list.
  -- ForeverAuras 1.2.10-dev.5 (Astra's LibGetFrame allocation review): every suspended caller kept its
  -- remaining sibling arguments; a wide child list retained them quadratically.
  return ScanFrames(depth, hiddenPool, ...)
end

local co

local function doScanForUnitFrames(route)
  if not coroutineFrame:IsShown() then
    if profiling then RecordScanStart(route) end
    -- ForeverAuras (1.4.6-dev.7): how many scans began (the "scan frames" runs are its steps)
    StartProfiling("scan started")
    StopProfiling("scan started")
    status = "scanning"
    countHiddenSearch = hiddenSearchTotals ~= nil
    if countHiddenSearch then currentLists, currentHidden, currentRoots, hiddenDepth = 0, 0, 0, nil end
    co = coroutine.create(ScanFrames)
    coroutineFrame:Show()
  end
end

coroutineFrame:SetScript("OnUpdate", function()
  scanStart = debugprofilestop()
  StartProfiling("scan frames")
  local ok, message = coroutine.resume(co, 0, false, UIParent)
  if not ok then
    countHiddenSearch = false
    -- Keep serving the last complete inventory if a frame became inaccessible.
    if profiling then
      RecordScanOutcome(false)
      wipe(pendingSources) -- The scheduler abandons the queued follow-up here.
    end
    wipe(FrameToFrameName.cache)
    wipe(FrameToUnit.cache)
    FrameToFrameName:Reset()
    FrameToUnit:Reset()
    coroutineFrame:Hide()
    status = "ready"
    co = nil
    StopProfiling("scan frames")
    geterrorhandler()(message)
    return
  end
  StopProfiling("scan frames")
  if coroutine.status(co) == "dead" then
    if countHiddenSearch then
      hiddenSearchTotals.completed = hiddenSearchTotals.completed + 1
      hiddenSearchTotals.lists = hiddenSearchTotals.lists + currentLists
      hiddenSearchTotals.hidden = hiddenSearchTotals.hidden + currentHidden
      hiddenSearchTotals.roots = hiddenSearchTotals.roots + currentRoots
      countHiddenSearch = false
    end
    StartProfiling("callbacks")
    -- Preserve the name rules for surviving buttons; unit bindings and the
    -- candidate tiers are still rebuilt. Bound this work on the completion
    -- frame for UIs with an unusually large inventory of unit buttons.
    if next(defaultNameFilters) or rosterNamePriorities then
      local inspected = 0
      for frame, name in pairs(FrameToFrameName.data) do
        inspected = inspected + 1
        local current = FrameToFrameName.cache[frame]
        if inspected > 256 or (issecretvalue and (issecretvalue(name) or issecretvalue(current))) then
          wipe(defaultNameFilters)
          rosterNamePriorities = nil
          break
        end
        if current ~= name then
          for _, filters in pairs(defaultNameFilters) do filters.excluded[name] = nil end
          if rosterNamePriorities then rosterNamePriorities.byName[name] = nil end
        end
      end
      if rosterNamePriorities then
        rosterNamePriorities.filter, rosterNamePriorities.tiers = nil, nil
      end
    end
    FrameToFrameName:WriteCache()
    FrameToUnit:CalcRemoved()
    FrameToUnit:WriteCache()
    StartProfiling("callback GETFRAME_REFRESH")
    callbacks:Fire("GETFRAME_REFRESH")
    StopProfiling("callback GETFRAME_REFRESH")
    -- FrameToUnit
    if next(FrameToUnit.added) then
      StartProfiling("callback FRAME_UNIT_ADDED")
      for frame in pairs(FrameToUnit.added) do
        callbacks:Fire("FRAME_UNIT_ADDED", frame, FrameToUnit.data[frame])
      end
      StopProfiling("callback FRAME_UNIT_ADDED")
    end
    if next(FrameToUnit.updated) then
      StartProfiling("callback FRAME_UNIT_UPDATE")
      for frame, previousUnit in pairs(FrameToUnit.updated) do
        callbacks:Fire("FRAME_UNIT_UPDATE", frame, FrameToUnit.data[frame], previousUnit)
      end
      StopProfiling("callback FRAME_UNIT_UPDATE")
    end
    if next(FrameToUnit.removed) then
      StartProfiling("callback FRAME_UNIT_REMOVED")
      for frame, unit in pairs(FrameToUnit.removed) do
        callbacks:Fire("FRAME_UNIT_REMOVED", frame, unit)
      end
      StopProfiling("callback FRAME_UNIT_REMOVED")
    end
    coroutineFrame:Hide()
    if profiling then RecordScanOutcome(true) end
    FrameToFrameName:Reset()
    FrameToUnit:Reset()
    StopProfiling("callbacks")
    if status == "scan_queued" then
      doScanForUnitFrames("followup")
    else
      status = "ready"
    end
  end
end)

local function ScanForUnitFrames(noDelay, source)
  if profiling then
    source = source or (noDelay and "public immediate" or "public delayed")
    scanProfile.requests[source] = (scanProfile.requests[source] or 0) + 1
    pendingSources[source] = true
  end
  -- ForeverAuras: an immediate scan asked for while the delayed one is
  -- pending (a roster change a moment ago) runs now; the delayed scan still
  -- follows and finds nothing new.
  if noDelay and status == "scan_delay" then
    doScanForUnitFrames("immediate")
    return
  end
  if status == "ready" then
    if noDelay then
      doScanForUnitFrames("immediate")
    else
      status = "scan_delay"
      C_Timer.After(1, function()
        doScanForUnitFrames("timer")
      end)
    end
  elseif status == "scanning" then
    status = "scan_queued"
  end
end

-- ForeverAuras (1.4.6-dev.12, Astra): explicit false shares the delayed event-scan queue;
-- existing callers (no argument, or true) stay immediate.
function lib.ScanForUnitFrames(noDelay, source)
  local assignment = profiling and not (issecretvalue and issecretvalue(source))
    and source == "FA_UNIT_FRAME_ASSIGNED"
  ScanForUnitFrames(noDelay ~= false, assignment and "FA_UNIT_FRAME_ASSIGNED" or nil)
end

local function isFrameFiltered(name, ignoredFrames, excluded)
  if excluded and excluded[name] ~= nil then return excluded[name] end
  local filtered = false
  for _, filter in pairs(ignoredFrames) do
    if name:find(filter) then
      filtered = true
      break
    end
  end
  if excluded then excluded[name] = filtered end
  return filtered
end

local function SameFilters(saved, current)
  for key, value in pairs(saved) do
    if current[key] ~= value then return false end
  end
  for key in pairs(current) do
    if saved[key] == nil then return false end
  end
  return true
end

local function SecretCheck(value)
  if issecretvalue and issecretvalue(value) then
    return true
  end
  return false
end

local function GetUnitFrames(target, ignoredFrames, excluded)
  if SecretCheck(target) then
    return
  end
  if not UnitExists(target) then
    if type(target) ~= "string" then
      return
    end
    if target:find("Player") then
      target = select(6, GetPlayerInfoByGUID(target))
    else
      target = target:gsub(" .*", "")
    end
    if not UnitExists(target) then
      return
    end
  end

  local frames, firstFrame, firstName
  for frame, frameName in pairs(FrameToFrameName.data) do
    local unit = not frame:IsForbidden() and SecureButton_GetUnit(frame)
    if (not SecretCheck(unit)) and unit and not isFrameFiltered(frameName, ignoredFrames, excluded) then
      -- Public unit tokens can match directly even when UnitIsUnit's result is restricted.
      local matches = unit == target
      if not matches then
        local sameUnit = UnitIsUnit(unit, target)
        matches = not SecretCheck(sameUnit) and sameUnit
      end
      if matches then
        if frames then
          frames[frame] = frameName
        elseif firstFrame then
          frames = {}
          frames[firstFrame] = firstName
          frames[frame] = frameName
          firstFrame = nil
        else
          firstFrame, firstName = frame, frameName
        end
      end
    end
  end
  return frames, firstFrame, firstName
end

local function ElvuiWorkaround(frame)
  if C_AddOns.IsAddOnLoaded("ElvUI") and frame and frame:GetName() and frame:GetName():find("^ElvUF_") and frame.Health then
    return frame.Health
  else
    return frame
  end
end

local defaultOptions = {
  framePriorities = defaultFramePriorities,
  ignorePlayerFrame = true,
  ignoreTargetFrame = true,
  ignoreTargettargetFrame = true,
  ignorePartyFrame = false,
  ignorePartyTargetFrame = true,
  ignoreFocusFrame = true,
  ignoreRaidFrame = false,
  ignoreBossFrame = false,
  playerFrames = defaultPlayerFrames,
  targetFrames = defaultTargetFrames,
  targettargetFrames = defaultTargettargetFrames,
  partyFrames = defaultPartyFrames,
  partyTargetFrames = defaultPartyTargetFrames,
  focusFrames = defaultFocusFrames,
  raidFrames = defaultRaidFrames,
  bossFrames = defaultBossFrames,
  ignoreFrames = {
    "PitBull4_Frames_Target's target's target",
    "ElvUF_PartyGroup%dUnitButton%dTarget",
    "RavenOverlay",
    "AshToAshUnit%d+ShadowGroupHeaderUnitButton%d+",
    "InvenUnitFrames_TargetTargetTarget",
    "CellQuickCastButton",
  },
  skipCellOverrides = false,
  returnAll = false,
}
local getDefaultOptions = function()
  return CopyTable(defaultOptions)
end
lib.getDefaultOptions = getDefaultOptions

local IterateGroupMembers = function(reversed, forceParty)
  local unit = (not forceParty and IsInRaid()) and 'raid' or 'party'
  local numGroupMembers = unit == 'party' and GetNumSubgroupMembers() or GetNumGroupMembers()
  local i = reversed and numGroupMembers or (unit == 'party' and 0 or 1)
  return function()
    local ret
    if i == 0 and unit == 'party' then
      ret = 'player'
    elseif i <= numGroupMembers and i > 0 then
      ret = unit .. i
    end
    i = i + (reversed and -1 or 1)
    return ret
  end
end

local unitPetState = {} -- track if unit's pet exists

local saveGetUnitFrame
local function fixGetUnitFrameIntegrity()
  lib.GetUnitFrame = saveGetUnitFrame
  lib.GetFrame = saveGetUnitFrame
  if WeakAuras and WeakAuras.GetUnitFrame then
    WeakAuras.GetUnitFrame = saveGetUnitFrame
  end
end

local GetFramesCacheListener
local function Init(noDelay)
  GetFramesCacheListener = CreateFrame("Frame")
  GetFramesCacheListener:RegisterEvent("PLAYER_REGEN_DISABLED")
  GetFramesCacheListener:RegisterEvent("PLAYER_REGEN_ENABLED")
  GetFramesCacheListener:RegisterEvent("PLAYER_ENTERING_WORLD")
  GetFramesCacheListener:RegisterEvent("GROUP_ROSTER_UPDATE")
  GetFramesCacheListener:RegisterEvent("UNIT_PET")
  GetFramesCacheListener:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
  GetFramesCacheListener:SetScript("OnEvent", function(self, event, unit, ...)
    if SecretCheck(unit) then return end
    fixGetUnitFrameIntegrity()
    if event == "GROUP_ROSTER_UPDATE" then
      wipe(unitPetState)
      for member in IterateGroupMembers() do
        unitPetState[member] = UnitExists(member .. "pet") and true or nil
      end
    end
    if event == "UNIT_PET" then
      if SecretCheck(UnitIsUnit("player", unit)) then return end
      if not (UnitIsUnit("player", unit) or UnitInParty(unit) or UnitInRaid(unit)) then
        return
      end
      -- skip if unit's pet existance has not changed
      local exists = UnitExists(unit .. "pet") and true or nil
      if unitPetState[unit] == exists then
        return
      else
        unitPetState[unit] = exists
      end
    end
    -- ForeverAuras (1.4.6-dev.7; dev.8, Astra's review: counted here, after the pet filters above,
    -- so an ignored pet event is not counted): which event asked for a scan, while a profile
    -- runs. A request is not a completed scan: requests made close together share one scan.
    if profiling then
      StartProfiling("asked on " .. tostring(event))
      StopProfiling("asked on " .. tostring(event))
    end
    ScanForUnitFrames(false, event)
  end)
  ScanForUnitFrames(noDelay, "first lookup")
end

-- The defaults are exposed as the metatable fallback of caller-supplied options.
-- Compare their contents before reusing an exclusion list, even within one relink.
local filterSources = {
  {"ignorePlayerFrame", "playerFrames"},
  {"ignoreTargetFrame", "targetFrames", "target"},
  {"ignoreTargettargetFrame", "targettargetFrames", "targettarget"},
  {"ignorePartyFrame", "partyFrames"},
  {"ignorePartyTargetFrame", "partyTargetFrames"},
  {"ignoreFocusFrame", "focusFrames", "focus"},
  {"ignoreRaidFrame", "raidFrames"},
  {"ignoreBossFrame", "bossFrames"},
}
local function ActiveFilter(opt, source, exception)
  if opt[source[1]] and not (source[3] and source[3] == exception) then
    return opt[source[2]]
  end
end

local function SameFilterSources(entry, opt, target)
  if not SameFilters(entry.base, opt.ignoreFrames) then return false end
  for i, source in ipairs(filterSources) do
    local current = ActiveFilter(opt, source, target)
    local saved = entry.sources[i]
    if current then
      if not saved or not SameFilters(saved, current) then return false end
    elseif saved then
      return false
    end
  end
  return true
end

local function IgnoreList(target, opt, defaultOpt)
  local key, entry, exception
  if defaultOpt then
    if SecretCheck(target) then return end
    exception = target
    key = (target == "target" or target == "targettarget" or target == "focus") and target or "other"
    entry = defaultNameFilters[key]
    if entry and SameFilterSources(entry, opt, target) then return entry.filters, entry.excluded end
    entry = {base = CopyTable(opt.ignoreFrames), sources = {}, excluded = {}}
  end
  local filters = CopyTable(opt.ignoreFrames)
  for i, source in ipairs(filterSources) do
    local patterns = ActiveFilter(opt, source, exception)
    if patterns then
      if entry then entry.sources[i] = CopyTable(patterns) end
      for _, pattern in pairs(patterns) do tinsert(filters, pattern) end
    end
  end
  if entry then
    entry.filters = filters
    defaultNameFilters[key] = entry
    return filters, entry.excluded
  end
  return filters
end

local function FindUnitFrame(target, opt)
  if type(GetFramesCacheListener) ~= "table" then
    Init(true)
  end
  local defaultOpt = not opt
  if defaultOpt then
    opt = defaultOptions
  else
    setmetatable(opt, { __index = defaultOptions })
  end

  if not target then
    return
  end

  local ignoredFrames, excluded = IgnoreList(target, opt, defaultOpt)
  local frames, single, name = GetUnitFrames(target, ignoredFrames, excluded)
  local cellLookup = not (opt.ignoreRaidFrame or opt.skipCellOverrides)
    and C_AddOns.IsAddOnLoaded("Cell") and Cell.GetUnitFramesForLGF
  if single then
    -- One live match already wins every priority order. Cell can supply other
    -- frames, and returnAll callers expect a fresh table even for a single one.
    if not opt.returnAll and not cellLookup then
      return ElvuiWorkaround(single)
    end
    frames = {[single] = name}
  end

  if cellLookup then
    frames = cellLookup(target, frames, opt.framePriorities)
  end

  if not frames then
    return
  end

  if not opt.returnAll then
    for i = 1, #opt.framePriorities do
      for frame, frameName in pairs(frames) do
        if frameName:find(opt.framePriorities[i]) then
          return ElvuiWorkaround(frame)
        end
      end
    end
    local next = next
    return ElvuiWorkaround(next(frames))
  else
    for frame in pairs(frames) do
      frames[frame] = ElvuiWorkaround(frame)
    end
    return frames
  end
end
-- ForeverAuras (1.4.6-dev.7): the lookup itself is unchanged (FindUnitFrame, above); its calls,
-- time are measured while a profile runs. With no profile the wrapper and its two no-op calls
-- still run on every lookup: a small fixed cost, not measured as significant.
function lib.GetUnitFrame(target, opt)
  StartProfiling("GetUnitFrame")
  local result = FindUnitFrame(target, opt)
  StopProfiling("GetUnitFrame")
  return result
end
saveGetUnitFrame = lib.GetUnitFrame
lib.GetFrame = lib.GetUnitFrame -- compatibility

-- Only frame names and their priorities are shared across this roster event.
-- Providers can reassign button units synchronously, even while we are placing
-- other auras, so each competing button is read at the time of its lookup.
local rosterKey = {}
local function CollectRosterCandidates(previous)
  StartProfiling("raid frame candidates")
  local ignored, excluded = IgnoreList("raid1", defaultOptions, true)
  local priorities = defaultOptions.framePriorities
  -- Callers can edit the inherited default pattern list in place. Only the
  -- priority of a name survives a dispatch; membership and tie order are live.
  if not rosterNamePriorities or not SameFilters(rosterNamePriorities.patterns, priorities) then
    rosterNamePriorities = {patterns = CopyTable(priorities), byName = {}}
  end
  -- A completed discovery replaces this inventory. Between scans, only the
  -- ignore and priority rules can change which frames belong to each tier.
  -- Each dispatch still uses new player slots and re-reads button units.
  if rosterNamePriorities.filter == excluded then
    StopProfiling("raid frame candidates")
    if previous and previous.tiers == rosterNamePriorities.tiers then return previous end
    return {tiers = rosterNamePriorities.tiers, last = #priorities + 1, slots = {}, answers = {}}
  end
  local byName = rosterNamePriorities.byName
  local tiers, last = {}, #priorities + 1
  for frame, name in pairs(FrameToFrameName.data) do
    if not isFrameFiltered(name, ignored, excluded) then
      local priority = byName[name]
      if not priority then
        priority = last
        for i, pattern in ipairs(priorities) do
          if name:find(pattern) then priority = i; break end
        end
        byName[name] = priority
      end
      local tier = tiers[priority]
      if not tier then tier = {}; tiers[priority] = tier end
      tier[#tier + 1] = frame
    end
  end
  rosterNamePriorities.tiers, rosterNamePriorities.filter = tiers, excluded
  local roster = {tiers = tiers, last = last, slots = {}, answers = {}}
  StopProfiling("raid frame candidates")
  return roster
end

-- Two player tokens with distinct, verified raid indices cannot identify the
-- same player. Hidden or refused indices keep the usual UnitIsUnit path.
local function VerifiedRaidSlot(unit, slots)
  if slots[unit] == nil then
    slots[unit] = false
    local number = unit:match("^raid(%d+)$")
    if number and UnitInRaid then
      local ok, index = pcall(UnitInRaid, unit)
      if ok and not SecretCheck(index) and type(index) == "number" and index == tonumber(number) then
        slots[unit] = index
      end
    end
  end
  return slots[unit]
end

local function FindRaidFrame(target, batch)
  if type(GetFramesCacheListener) ~= "table" then Init(true) end
  if not UnitExists(target) then return end
  local roster = batch[rosterKey]
  -- Layout callbacks can change the default filters or publish a new frame list.
  if not roster or batch.recheckBindings then roster = CollectRosterCandidates(roster) end
  batch[rosterKey] = roster
  if batch.recheckBindings then
    local firstTier = next(roster.tiers)
    if not firstTier or not next(roster.tiers, firstTier) then
      -- There is no lower-priority tier to skip on this layout.
      batch.useStandardLookup = true
      return FindUnitFrame(target)
    end
  end
  local answers = roster.answers
  wipe(answers)
  -- The roster index can change between placements. Compare the current units
  -- directly on a layout pass, even when a previous lookup saw both indices.
  local targetSlot = not batch.recheckBindings and VerifiedRaidSlot(target, roster.slots)
  answers[target] = true
  for priority = 1, roster.last do
    local tier = roster.tiers[priority]
    if tier then
      local winner
      for _, frame in ipairs(tier) do
        if not frame:IsForbidden() then
          local unit = SecureButton_GetUnit(frame)
          if not SecretCheck(unit) and type(unit) == "string" then
            local matches = answers[unit]
            if matches == nil then
              local slot = targetSlot and VerifiedRaidSlot(unit, roster.slots)
              matches = false
              if not slot or slot == targetSlot then
                local same = UnitIsUnit(unit, target)
                matches = not SecretCheck(same) and same and true or false
              end
              answers[unit] = matches
            end
            if matches then
              -- The original fallback uses the traversal order of its complete
              -- match table, including lower-priority frames, to break ties.
              if winner then
                -- A layout with duplicate buttons can hit this on every member.
                -- Use the original tie-break directly for the rest of this exit.
                if batch.recheckBindings then batch.useStandardLookup = true end
                return FindUnitFrame(target)
              end
              winner = frame
            end
          end
        end
      end
      if winner then return ElvuiWorkaround(winner) end
    end
  end
end

function lib.NewLiveRosterLookup()
  return {recheckBindings = true}
end

function lib.GetUnitFrameForRoster(target, batch)
  if lib.GetUnitFrame ~= saveGetUnitFrame or not batch or batch.useStandardLookup or SecretCheck(target)
    or type(target) ~= "string" or not target:match("^raid%d+$")
    or C_AddOns.IsAddOnLoaded("Cell") then
    return lib.GetUnitFrame(target)
  end
  StartProfiling("GetUnitFrame")
  local result = FindRaidFrame(target, batch)
  StopProfiling("GetUnitFrame")
  return result
end

-- nameplates
function lib.GetUnitNameplate(unit)
  if not unit then
    return
  end
  local nameplate = C_NamePlate.GetNamePlateForUnit(unit)
  if nameplate then
    -- credit to Exality for https://wago.io/explosiveorbs
    if nameplate.unitFrame and nameplate.unitFrame.Health then
      -- elvui
      return nameplate.unitFrame.Health
    elseif nameplate.unitFramePlater then
      -- plater
      -- use plater anchor frame (with fallback options).
      return nameplate.PlaterAnchorFrame or nameplate.unitFramePlater.healthBar or (nameplate.UnitFrame and nameplate.UnitFrame.healthBar) or nameplate
    elseif nameplate.kui and nameplate.kui.HealthBar then
      -- kui
      return nameplate.kui.HealthBar
    elseif nameplate.extended and nameplate.extended.visual and nameplate.extended.visual.healthbar then
      -- tidyplates
      return nameplate.extended.visual.healthbar
    elseif nameplate.TPFrame and nameplate.TPFrame.visual and nameplate.TPFrame.visual.healthbar then
      -- tidyplates: threat plates
      return nameplate.TPFrame.visual.healthbar
    elseif nameplate.unitFrame and nameplate.unitFrame.Health then
      -- bdui nameplates
      return nameplate.unitFrame.Health
    elseif nameplate.ouf and nameplate.ouf.Health then
      -- bdNameplates
      return nameplate.ouf.Health
    elseif nameplate.slab and nameplate.slab.components and nameplate.slab.components.healthBar and nameplate.slab.components.healthBar.frame then
      -- Slab
      return nameplate.slab.components.healthBar.frame
    elseif nameplate.UnitFrame and nameplate.UnitFrame.healthBar then
      -- default
      return nameplate.UnitFrame.healthBar
    else
      return nameplate
    end
  end
end
