-- Typed wrappers over game commands, party rescue, and companion relationship state.
local bridge = require("bridge")
local romance = require("data.romance")

local M = {}

local GOLD_TEMPLATE = "1c3c9c74-34a1-4685-989e-410dc080be6f"
local TREASURE_BAG_TEMPLATE = "3e6aac21-333b-4812-a554-376c2d157ba9"
local TREASURE_LEVEL = 12
local PARTY_PACE_MS = 8

local function list(value)
  if type(value) == "table" then return value end
  return { value }
end

function M.host()
  bridge.clearArgs()
  bridge.call("GetHostCharacter")
  local id = bridge.getString(0)
  if not id or id == "" then error("No party leader was found. Load a saved game first.") end
  return id
end

function M.getFlag(flagUuid, target)
  local tgt = target or M.host()
  bridge.clearArgs()
  bridge.setString(0, flagUuid)
  bridge.setString(1, tgt)
  bridge.call("GetFlag")
  return bridge.getInteger(2)
end

function M.getFaction(target)
  local tgt = target or M.host()
  bridge.clearArgs()
  bridge.setString(0, tgt)
  bridge.call("GetFaction")
  return bridge.getString(1)
end

function M.party()
  local hero = M.host()
  local members = { hero }
  local seen = { [hero] = true }
  for _, c in ipairs(romance.origins) do
    local ok, val = pcall(M.getFlag, c.flag, hero)
    if ok and val and val ~= 0 and not seen[c.id] then
      members[#members + 1] = c.id
      seen[c.id] = true
    end
  end
  for _, hid in ipairs(romance.hirelings) do
    local ok, val = pcall(M.getFlag, "0052da16-4401-4873-8176-16336d8942da", hid)
    if ok and val and val ~= 0 and not seen[hid] then
      members[#members + 1] = hid
      seen[hid] = true
    end
  end
  return members
end

local function eachText(commandName, target, texts, prepare, paceMs)
  for _, text in ipairs(list(texts)) do
    bridge.clearArgs()
    bridge.setString(0, target)
    bridge.setString(1, text)
    if prepare then prepare() end
    bridge.call(commandName, paceMs)
  end
end

function M.addBoosts(boosts, target, paceMs)
  eachText("AddBoosts", target or M.host(), boosts, function()
    bridge.setLong(2, 0)
    bridge.setLong(3, 0)
  end, paceMs)
end

function M.removeBoosts(boosts, target, paceMs)
  eachText("RemoveBoosts", target or M.host(), boosts, function()
    bridge.setLong(2, 0)
    bridge.setLong(3, 0)
    bridge.setLong(4, 0)
  end, paceMs)
end

function M.addPassive(ids, target) eachText("AddPassive", target or M.host(), ids) end
function M.removePassive(ids, target) eachText("RemovePassive", target or M.host(), ids) end

function M.applyStatus(statuses, duration, target)
  eachText("ApplyStatus", target or M.host(), statuses, function()
    bridge.setFloat(2, duration or -1.0)
    bridge.setLong(3, 1)
    bridge.setLong(4, 0)
  end)
end

function M.removeStatus(statuses, target)
  eachText("RemoveStatus", target or M.host(), statuses, function() bridge.setLong(2, 0) end)
end

function M.addSpell(spells, target)
  eachText("AddSpell", target or M.host(), spells, function()
    bridge.setLong(2, 0)
    bridge.setLong(3, 1)
  end)
end

function M.removeSpell(spells, target)
  eachText("RemoveSpell", target or M.host(), spells, function() bridge.setLong(2, 0) end)
end

function M.setTag(tags, target) eachText("SetTag", target or M.host(), tags) end
function M.clearTag(tags, target) eachText("ClearTag", target or M.host(), tags) end

local function flags(commandName, flagIds, target)
  target = target or M.host()
  for _, flag in ipairs(list(flagIds)) do
    bridge.clearArgs()
    bridge.setString(0, flag)
    bridge.setString(1, target)
    bridge.setLong(2, 0)
    bridge.setLong(3, 1)
    bridge.call(commandName)
  end
end

function M.setFlag(ids, target) flags("SetFlag", ids, target) end
function M.clearFlag(ids, target) flags("ClearFlag", ids, target) end

function M.equippedWeapon(target)
  bridge.clearArgs()
  bridge.setString(0, target or M.host())
  bridge.call("GetEquippedWeapon")
  local id = bridge.getString(1)
  if not id or id == "" then error("Equip a weapon first.") end
  return id
end

function M.addTemplates(templates, count, target)
  target = target or M.host()
  for _, template in ipairs(list(templates)) do
    bridge.clearArgs()
    bridge.setString(0, template)
    bridge.setString(1, target)
    bridge.setLong(2, count or 1)
    bridge.setLong(3, 1)
    bridge.call("TemplateAddTo")
  end
end

function M.addGold(amount) M.addTemplates(GOLD_TEMPLATE, amount) end

function M.treasureBag(treasure)
  local player = M.host()
  bridge.clearArgs()
  bridge.setString(0, TREASURE_BAG_TEMPLATE)
  bridge.setString(1, player)
  bridge.call("CreateAtObject")
  local bag = bridge.getString(6)
  if not bag or bag == "" then error("The game could not create the treasure bag.") end
  bridge.clearArgs()
  bridge.setString(0, bag)
  bridge.setString(1, treasure)
  bridge.setLong(2, TREASURE_LEVEL)
  bridge.setString(3, player)
  bridge.call("GenerateTreasure")
end

function M.spawn(template)
  local player = M.host()
  bridge.clearArgs()
  bridge.setString(0, template)
  bridge.setString(1, player)
  bridge.call("CreateAtObject")
end

local function onHost(commandName, prepare)
  local player = M.host()
  bridge.clearArgs()
  bridge.setString(0, player)
  if prepare then prepare() end
  bridge.call(commandName)
end

function M.restoreParty() onHost("RestoreParty") end
function M.resetCooldowns() onHost("ResetCooldowns") end
function M.restoreActionPoints() onHost("AddActionPoints", function() bridge.setInteger(1, 10) end) end
function M.addExperience(amount) onHost("AddExplorationExperience", function() bridge.setLong(1, amount) end) end
function M.addInspiration() onHost("GiveInspirationPoints", function() bridge.setLong(1, 1) end) end
function M.addTadpole() onHost("AddTadpole", function() bridge.setLong(1, 1) end) end
function M.respec() onHost("RequestRespec") end
function M.longRest() onHost("RequestLongRest", function() bridge.setInteger(1, 1) end) end
function M.shortRest() onHost("ShortRest") end
function M.magicMirror() onHost("StartChangeAppearance") end
function M.hirelings() onHost("StartHenchmen") end
function M.clearCrimes() onHost("CrimeClearAll") end
function M.stopDialog() onHost("DialogRequestStop") end

function M.rescueParty()
  local members = M.party()
  local hero = members[1]
  local okFac, heroFaction = pcall(M.getFaction, hero)
  for _, m in ipairs(members) do
    bridge.clearArgs()
    bridge.setString(0, m)
    bridge.setInteger(1, 1)
    bridge.call("SetCanJoinCombat", PARTY_PACE_MS)
    if okFac and heroFaction and heroFaction ~= "" and m ~= hero then
      bridge.clearArgs()
      bridge.setString(0, m)
      bridge.setString(1, heroFaction)
      bridge.call("SetFaction", PARTY_PACE_MS)
    end
    bridge.clearArgs()
    bridge.setString(0, m)
    pcall(bridge.call, "RemoveAllNegativeStatuses", PARTY_PACE_MS)
    bridge.clearArgs()
    bridge.setString(0, m)
    pcall(bridge.call, "RemoveAllSplatters", PARTY_PACE_MS)
  end
end

function M.addPartyBoosts(boosts)
  for _, m in ipairs(M.party()) do
    M.addBoosts(boosts, m, PARTY_PACE_MS)
  end
end

function M.removePartyBoosts(boosts)
  for _, m in ipairs(M.party()) do
    M.removeBoosts(boosts, m, PARTY_PACE_MS)
  end
end

function M.changeApproval(companionId, delta)
  local hero = M.host()
  bridge.clearArgs()
  bridge.setString(0, companionId)
  bridge.setString(1, hero)
  bridge.setInteger(2, delta)
  bridge.call("ChangeApprovalRating")
end

-- Companion romance state management -----------------------------------------------------------

local function findCompanion(key)
  for _, c in ipairs(romance.companions) do
    if c.key == key then return c end
  end
  error("Unknown companion.", 0)
end

function M.clearRomanceLocks(key)
  local hero = M.host()
  local targets = key and { findCompanion(key) } or romance.companions
  for _, c in ipairs(targets) do
    M.clearFlag(c.locks, hero)
    M.clearFlag(romance.global.conflict, c.char)
  end
  M.clearFlag(romance.global.doubleDating, hero)
end

function M.setDating(key, enabled)
  local hero = M.host()
  local c = findCompanion(key)
  if not c.dating then error("This companion skips the dating stage and uses partner status directly.", 0) end
  if enabled then
    M.clearRomanceLocks(key)
    M.setFlag(c.dating, hero)
  else
    M.clearFlag(c.dating, hero)
    M.clearRomanceLocks(key)
  end
end

function M.setPartnered(key, enabled, cleanSwitch)
  local hero = M.host()
  local c = findCompanion(key)
  if enabled then
    if cleanSwitch then
      for _, other in ipairs(romance.companions) do
        if other.key ~= key and M.getFlag(other.partnered, hero) ~= 0 then
          M.clearFlag(other.partnered, hero)
          M.clearRomanceLocks(other.key)
        end
      end
    end
    M.clearRomanceLocks(key)
    if c.dating then M.setFlag(c.dating, hero) end
    M.setFlag(c.partnered, hero)
  else
    M.clearFlag(c.partnered, hero)
    if c.dating then M.clearFlag(c.dating, hero) end
    M.clearRomanceLocks(key)
  end
end

function M.setHalsinSecondary(enabled)
  local hero = M.host()
  local c = findCompanion("halsin")
  if enabled then
    M.clearRomanceLocks("halsin")
    M.setFlag(c.secondary, hero)
  else
    M.clearFlag(c.secondary, hero)
  end
end

function M.setHalsinFlirtPrep()
  local hero = M.host()
  local c = findCompanion("halsin")
  M.setFlag(c.flirt, hero)
end

function M.setDoubleDatingLock(enabled)
  local hero = M.host()
  if enabled then M.setFlag(romance.global.doubleDating, hero)
  else M.clearFlag(romance.global.doubleDating, hero) end
end

function M.setStableRelationship(enabled)
  local hero = M.host()
  if enabled then M.setFlag(romance.global.stable, hero)
  else M.clearFlag(romance.global.stable, hero) end
end

function M.setKissVersion(ver)
  local hero = M.host()
  for k, uuid in pairs(romance.global.kiss) do
    if k == ver then M.setFlag(uuid, hero)
    else M.clearFlag(uuid, hero) end
  end
end

function M.inspectRomance()
  if not bridge.isReady() then
    return { available = false }
  end
  local okHero, hero = pcall(M.host)
  if not okHero or not hero then
    return { available = false }
  end
  local rows = {}
  for _, c in ipairs(romance.companions) do
    local dating = c.dating ~= nil and (M.getFlag(c.dating, hero) ~= 0)
    local partnered = M.getFlag(c.partnered, hero) ~= 0
    local secondary = c.secondary ~= nil and (M.getFlag(c.secondary, hero) ~= 0)
    local locked = false
    for _, lf in ipairs(c.locks) do
      if M.getFlag(lf, hero) ~= 0 then locked = true; break end
    end
    rows[#rows + 1] = {
      key = c.key,
      hasDating = c.dating ~= nil,
      hasSecondary = c.secondary ~= nil,
      dating = dating,
      partnered = partnered,
      secondary = secondary,
      locked = locked,
    }
  end
  return {
    available = true,
    doubleDating = M.getFlag(romance.global.doubleDating, hero) ~= 0,
    stableRelationship = M.getFlag(romance.global.stable, hero) ~= 0,
    companions = rows,
  }
end

local TRANSFORM_RULESET = "b40d9ab4-57a7-4632-b8d7-188904b00606"
function M.transform(template)
  onHost("Transform", function()
    bridge.setString(1, template)
    bridge.setString(2, TRANSFORM_RULESET)
  end)
end
function M.removeTransforms() onHost("RemoveTransforms") end

function M.setPartyLimit(size)
  bridge.clearArgs()
  bridge.setInteger(0, size)
  bridge.call("SetMaxPartySizeOverride")
end

function M.setFog(visible)
  bridge.clearArgs()
  bridge.setLong(0, visible and 1 or 0)
  bridge.call("ShroudRender")
end

function M.resolveTargets(targetKey)
  if targetKey == nil or targetKey == "" or targetKey == "player" then
    return { M.host() }
  end
  if targetKey == "party" then
    return M.party()
  end
  local uuid = romance.allCharacters[targetKey]
  if not uuid then error("Choose a valid character.", 0) end
  return { uuid }
end

function M.isDead(entityUuid)
  bridge.clearArgs()
  bridge.setString(0, entityUuid)
  bridge.call("IsDead")
  return bridge.getInteger(1) ~= 0
end

function M.addBackgroundGoal(goalUuid, backgroundUuid, target)
  bridge.clearArgs()
  bridge.setString(0, target or M.host())
  bridge.setString(1, goalUuid)
  bridge.setString(2, backgroundUuid)
  bridge.call("AddBackgroundGoal")
end

local JAHEIRA_UUID = "91b6b200-7d00-4d62-8dc9-99e8339dfa1a"
local FLAG_DEBUG_ADD_JAHEIRA = "52dc4aeb-bb06-46bb-9c6c-ff3d3ef21857"
local FLAG_DEBUG_REMOVE_JAHEIRA = "d47267d6-86a4-4b2d-92fb-3a8e0b89ee2f"
local FLAG_SH_WOLF_DREAM = "287f7fbb-cc6f-4021-9772-3a2d9c936822"
local FLAG_SH_NIGHTSONG = "82893505-534a-461a-8dd5-0f4677dad6ce"

function M.inspectRescue()
  if not bridge.isReady() then
    return { available = false }
  end
  local okHero, hero = pcall(M.host)
  if not okHero or not hero then
    return { available = false }
  end
  local okDead, jaheiraDead = pcall(M.isDead, JAHEIRA_UUID)
  return {
    available = true,
    jaheiraDead = okDead and jaheiraDead or false,
    shadowheartWolfDream = M.getFlag(FLAG_SH_WOLF_DREAM, hero) ~= 0,
    shadowheartNightsong = M.getFlag(FLAG_SH_NIGHTSONG, hero) ~= 0,
  }
end

function M.rescueJaheira(action)
  local hero = M.host()
  if action == "recruit" then
    M.setFlag(FLAG_DEBUG_ADD_JAHEIRA, hero)
  elseif action == "dismiss" then
    M.setFlag(FLAG_DEBUG_REMOVE_JAHEIRA, hero)
  else
    error("Unknown rescue action.", 0)
  end
end

function M.setShadowheartFlag(which, enabled)
  local hero = M.host()
  local flagUuid = nil
  if which == "wolf_dream" then
    flagUuid = FLAG_SH_WOLF_DREAM
  elseif which == "nightsong" then
    flagUuid = FLAG_SH_NIGHTSONG
  else
    error("Unknown Shadowheart flag.", 0)
  end
  if enabled then
    M.setFlag(flagUuid, hero)
  else
    M.clearFlag(flagUuid, hero)
  end
end

local OPS = {
  boost = function(boosts, _, target) M.addBoosts(boosts, target) end,
  unboost = function(boosts, _, target) M.removeBoosts(boosts, target) end,
  passive = function(ids, _, target) M.addPassive(ids, target) end,
  unpassive = function(ids, _, target) M.removePassive(ids, target) end,
  status = function(ids, duration, target) M.applyStatus(ids, duration, target) end,
  unstatus = function(ids, _, target) M.removeStatus(ids, target) end,
  weaponPassive = function(ids, _, target) M.addPassive(ids, M.equippedWeapon(target)) end,
  unweaponPassive = function(ids, _, target) M.removePassive(ids, M.equippedWeapon(target)) end,
  weaponStatus = function(ids, _, target) M.applyStatus(ids, -1.0, M.equippedWeapon(target)) end,
  unweaponStatus = function(ids, _, target) M.removeStatus(ids, M.equippedWeapon(target)) end,
  spell = function(ids, _, target) M.addSpell(ids, target) end,
  unspell = function(ids, _, target) M.removeSpell(ids, target) end,
  tag = function(ids, _, target) M.setTag(ids, target) end,
  untag = function(ids, _, target) M.clearTag(ids, target) end,
  flag = function(ids, _, target) M.setFlag(ids, target) end,
  unflag = function(ids, _, target) M.clearFlag(ids, target) end,
}

function M.run(ops, target)
  for _, op in ipairs(ops) do
    local fn = OPS[op[1]]
    if not fn then error("unknown effect operation " .. tostring(op[1])) end
    fn(op[2], op[3], target)
  end
end

return M
