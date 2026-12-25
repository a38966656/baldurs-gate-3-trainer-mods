-- Baldur's Gate III Complete Suite (Patch 8 verified, DX11 & Vulkan).
local bridge = require("bridge")
local game = require("game")
local nativeMods = require("native_mods")
local effects = require("data.effects")
local resources = require("data.resources")
local forms = require("data.forms")
local romance = require("data.romance")

local active = {}
local unlimited = {}
local boosts = {}
local partyBoosts = {}
local abilityBoosts = {}  -- key: targetKey .. ":" .. abilityName -> { targetUuid, boost }
local attrTarget = "player"
local jumpBoost = nil
local customDiceBoost = nil
local transformed = false

local GUID = "^%x+%-%x+%-%x+%-%x+%-%x+$"

function enable()
  bridge.prepare()
end

local function integer(value, low, high, message)
  value = tonumber(value)
  if not value or value ~= math.floor(value) or value < low or value > high then error(message, 0) end
  return math.floor(value)
end

-- One-shot commands -------------------------------------------------------------------------

function addGold(params) game.addGold(integer(params.value, 1, 999999, "Enter a gold amount from 1 to 999999.")) end
function addExperience(params) game.addExperience(integer(params.value, 1, 1000000, "Enter an experience amount from 1 to 1000000.")) end
function addInspiration() game.addInspiration() end
function addTadpole() game.addTadpole() end
function respec() game.respec() end
function restoreParty() game.restoreParty() end
function resetCooldowns() game.resetCooldowns() end
function restoreActionPoints() game.restoreActionPoints() end
function setPartyLimit(params) game.setPartyLimit(integer(params.value, 1, 50, "Enter a party size from 1 to 50.")) end
function rescueParty() game.rescueParty() end
function longRest() game.longRest() end
function shortRest() game.shortRest() end
function magicMirror() game.magicMirror() end
function hirelings() game.hirelings() end
function clearCrimes() game.clearCrimes() end
function stopDialog() game.stopDialog() end

-- Native Speed, Dice Override, Approval Modifier & Bonus Combat XP --------------------------

function gameSpeedSet(params) nativeMods.setGameSpeed(tostring(params.value)) end
function diceOverrideSet(params) nativeMods.setDiceOverride(tostring(params.value)) end
function approvalModifierSet(params) nativeMods.setApprovalModifier(tostring(params.value)) end
function bonusCombatXpSet(params)
  nativeMods.setBonusCombatXp(integer(params.value, 0, 999999, "Enter bonus combat XP from 0 (off) to 999999."))
end

-- Six-Ability Editor (Party Leader or Any of 10 Companions) ---------------------------------

function attrTargetSet(params)
  local t = tostring(params.value)
  if t ~= "player" and not romance.allCharacters[t] then error("Choose a valid character.", 0) end
  attrTarget = t
end

local function setAbility(abilityName, value)
  local val = integer(value, 0, 30, "Enter an ability value from 0 (reset) to 30.")
  local targetUuid = (attrTarget == "player") and game.host() or romance.allCharacters[attrTarget]
  local slotKey = attrTarget .. ":" .. abilityName
  local prev = abilityBoosts[slotKey]
  if prev then
    game.removeBoosts(prev.boost, prev.target)
    abilityBoosts[slotKey] = nil
  end
  if val > 0 then
    local b = "AbilityOverrideMinimum(" .. abilityName .. "," .. val .. ")"
    game.addBoosts(b, targetUuid)
    abilityBoosts[slotKey] = { target = targetUuid, boost = b }
  end
end

function setStrength(params) setAbility("Strength", params.value) end
function setDexterity(params) setAbility("Dexterity", params.value) end
function setConstitution(params) setAbility("Constitution", params.value) end
function setIntelligence(params) setAbility("Intelligence", params.value) end
function setWisdom(params) setAbility("Wisdom", params.value) end
function setCharisma(params) setAbility("Charisma", params.value) end

-- Reversible boosts (solo & party) ----------------------------------------------------------

local function toggleBoost(key, boost, on)
  if on then
    if boosts[key] then return end
    game.addBoosts(boost)
    boosts[key] = boost
  elseif boosts[key] then
    game.removeBoosts(boosts[key])
    boosts[key] = nil
  end
end

local function togglePartyBoost(key, list, on)
  if on then
    if partyBoosts[key] then return end
    game.addPartyBoosts(list)
    partyBoosts[key] = list
  elseif partyBoosts[key] then
    game.removePartyBoosts(partyBoosts[key])
    partyBoosts[key] = nil
  end
end

function noFallDamageOn() toggleBoost("fall", "FallDamageMultiplier(0.0)", true) end
function noFallDamageOff() toggleBoost("fall", nil, false) end
function carryCapacityOn() toggleBoost("carry", "CarryCapacityMultiplier(1000)", true) end
function carryCapacityOff() toggleBoost("carry", nil, false) end

local PARTY_INVULN = { "Invulnerable()", "Resistance(All,Immune)", "SpellResistance(Immune)" }
local PARTY_SAFE_MOVE = {
  "ActionResourceConsumeMultiplier(Movement,0,0)",
  "ActionResourcePreventReduction(Movement)",
  "StatusImmunity(SG_DifficultTerrain)",
  "IgnoreFallDamage()",
}
function partyInvulnOn() togglePartyBoost("party_invuln", PARTY_INVULN, true) end
function partyInvulnOff() togglePartyBoost("party_invuln", nil, false) end
function partySafeMoveOn() togglePartyBoost("party_move", PARTY_SAFE_MOVE, true) end
function partySafeMoveOff() togglePartyBoost("party_move", nil, false) end
function muteBanterOn() togglePartyBoost("mute_banter", { "VoicebarkBlock()" }, true) end
function muteBanterOff() togglePartyBoost("mute_banter", nil, false) end

-- Smart Dice Controls -----------------------------------------------------------------------

local ANTI_CRIT_FAIL = {
  "MinimumRollResult(RawAbility,2)",
  "MinimumRollResult(SkillCheck,2)",
  "MinimumRollResult(SavingThrow,2)",
  "MinimumRollResult(Attack,2)",
}
local DIALOGUE_NAT20 = {
  "MinimumRollResult(RawAbility,20)",
  "MinimumRollResult(SkillCheck,20)",
}
local GUARANTEED_SPELL_DC = {
  "SpellSaveDC(100)",
  "RollBonus(Attack,100)",
  "RollBonus(SkillCheck,100)",
  "RollBonus(RawAbility,100)",
  "RollBonus(SavingThrow,100)",
}

function antiCritFailOn() toggleBoost("anti_crit_fail", ANTI_CRIT_FAIL, true) end
function antiCritFailOff() toggleBoost("anti_crit_fail", nil, false) end
function dialogueNat20On() toggleBoost("dialogue_nat20", DIALOGUE_NAT20, true) end
function dialogueNat20Off() toggleBoost("dialogue_nat20", nil, false) end
function savingThrowNat20On() toggleBoost("save_nat20", "MinimumRollResult(SavingThrow,20)", true) end
function savingThrowNat20Off() toggleBoost("save_nat20", nil, false) end
function guaranteedCritsOn() toggleBoost("crits", "CriticalHit(AttackRoll,Success,Always)", true) end
function guaranteedCritsOff() toggleBoost("crits", nil, false) end
function guaranteedSpellDcOn() toggleBoost("spell_dc_100", GUARANTEED_SPELL_DC, true) end
function guaranteedSpellDcOff() toggleBoost("spell_dc_100", nil, false) end

function customDiceFloorSet(params)
  local floorVal = integer(params.value, 0, 20, "Enter a roll floor from 0 (off) to 20.")
  if customDiceBoost then
    game.removeBoosts(customDiceBoost)
    customDiceBoost = nil
  end
  if floorVal > 0 then
    local list = {
      "MinimumRollResult(RawAbility," .. floorVal .. ")",
      "MinimumRollResult(SkillCheck," .. floorVal .. ")",
    }
    game.addBoosts(list)
    customDiceBoost = list
  end
end

function extraMovementSet(params)
  local amount = integer(params.value, 0, 20000, "Enter an extra movement amount from 0 to 20000.")
  if boosts.movement then
    game.removeBoosts(boosts.movement)
    boosts.movement = nil
  end
  if amount > 0 then
    local boost = "ActionResourceMultiplier(Movement," .. amount .. ",0)"
    game.addBoosts(boost)
    boosts.movement = boost
  end
end

local JUMP = { ["1"] = false, ["5"] = "JumpMaxDistanceMultiplier(5)", ["20"] = "JumpMaxDistanceMultiplier(20)", ["1000"] = "JumpMaxDistanceMultiplier(1000)" }

function jumpDistanceSet(params)
  local boost = JUMP[tostring(params.value)]
  if boost == nil then error("Choose a jump distance.", 0) end
  if jumpBoost then
    game.removeBoosts(jumpBoost)
    jumpBoost = nil
  end
  if boost then
    game.addBoosts(boost)
    jumpBoost = boost
  end
end

function fogOfWarOn() game.setFog(true) end
function fogOfWarOff() game.setFog(false) end

-- Transformations ---------------------------------------------------------------------------

function transformSet(params)
  local value = tostring(params.value)
  if value == "none" then
    if transformed then game.removeTransforms() end
    transformed = false
    return
  end
  if not forms[value] then error("Choose a form.", 0) end
  game.transform(value)
  transformed = true
end

-- Effects, Resources, Passives & Items ------------------------------------------------------

function effectSet(params)
  local id = tostring(params.id)
  local effect = effects[id]
  if not effect then error("Unknown effect.", 0) end
  local targets = game.resolveTargets(params.target)
  for _, tgt in ipairs(targets) do
    local key = tgt .. ":" .. id
    if params.enabled then
      game.run(effect.on, tgt)
      active[key] = { id = id, target = tgt }
    else
      if #effect.off == 0 then error("This effect cannot be taken back.", 0) end
      game.run(effect.off, tgt)
      active[key] = nil
    end
  end
end

function resourceAdd(params)
  local resource = resources[tostring(params.id)]
  if not resource or not resource.add then error("Unknown resource.", 0) end
  local amount = integer(params.amount, 1, 100, "Enter an amount from 1 to 100.")
  local boost = (resource.add:gsub("{n}", tostring(amount)))
  for _, tgt in ipairs(game.resolveTargets(params.target)) do
    game.addBoosts(boost, tgt)
  end
end

function resourceUnlimited(params)
  local id = tostring(params.id)
  local resource = resources[id]
  if not resource or not resource.unlimited then error("Unknown resource.", 0) end
  for _, tgt in ipairs(game.resolveTargets(params.target)) do
    local key = tgt .. ":" .. id
    if params.enabled then
      game.addBoosts(resource.unlimited, tgt)
      unlimited[key] = { id = id, target = tgt }
    else
      game.removeBoosts(resource.unlimited, tgt)
      unlimited[key] = nil
    end
  end
end

local function names(value, pattern, message)
  if type(value) ~= "table" or #value == 0 or #value > 64 then error(message, 0) end
  for _, name in ipairs(value) do
    if type(name) ~= "string" or not name:match(pattern) then error(message, 0) end
  end
  return value
end

function passiveAdd(params)
  local list = names(params.names, "^[%w_%.%-]+$", "Choose a passive first.")
  for _, tgt in ipairs(game.resolveTargets(params.target)) do
    game.addPassive(list, tgt)
  end
end

function passiveRemove(params)
  local list = names(params.names, "^[%w_%.%-]+$", "Choose a passive first.")
  for _, tgt in ipairs(game.resolveTargets(params.target)) do
    game.removePassive(list, tgt)
  end
end

function itemAdd(params)
  local quantity = integer(params.quantity or 1, 1, 99999, "Enter a quantity from 1 to 99999.")
  if params.spawn ~= nil then
    if type(params.spawn) ~= "string" or not params.spawn:match(GUID) then error("Choose an item first.", 0) end
    game.spawn(params.spawn)
    return
  end
  if params.treasure ~= nil then
    if type(params.treasure) ~= "string" or not params.treasure:match("^[%w_]+$") then error("Choose an item first.", 0) end
    game.treasureBag(params.treasure)
    return
  end
  game.addTemplates(names(params.templates, GUID, "Choose an item first."), quantity)
end

-- Romance & Companion Relationship Actions & Query ------------------------------------------

function romanceInspect()
  return game.inspectRomance()
end

function romanceSetDating(params)
  game.setDating(tostring(params.companion), params.enabled == true)
end

function romanceSetPartnered(params)
  game.setPartnered(tostring(params.companion), params.enabled == true, params.cleanSwitch == true)
end

function romanceClearLocks(params)
  local key = params and params.companion
  if key == "" or key == "all" then key = nil end
  game.clearRomanceLocks(key)
end

function romanceUnlockDoubleDating()
  game.setDoubleDatingLock(false)
end

function romanceSetStable(params)
  game.setStableRelationship(params.enabled == true)
end

function romanceSetHalsinSecondary(params)
  game.setHalsinSecondary(params.enabled == true)
end

function romanceHalsinFlirtPrep()
  game.setHalsinFlirtPrep()
end

function romanceSetKiss(params)
  local ver = tostring(params.version)
  if not romance.global.kiss[ver] then error("Choose kiss version A, B, C, or D.", 0) end
  game.setKissVersion(ver)
end

function romanceChangeApproval(params)
  local key = tostring(params.companion)
  local delta = integer(params.delta, -100, 100, "Enter an approval change from -100 to 100.")
  local uuid = romance.allCharacters[key]
  if not uuid then error("Unknown companion.", 0) end
  game.changeApproval(uuid, delta)
end

-- Advanced Console & Story Save Rescue ------------------------------------------------------

local CONSOLE_OP_MAP = {
  spell = { apply = "spell", remove = "unspell", pattern = "^[%w_%.%-]+$" },
  boost = { apply = "boost", remove = "unboost", pattern = "^[%g ]+$" },
  status = { apply = "status", remove = "unstatus", pattern = "^[%w_%.%-]+$" },
  weaponStatus = { apply = "weaponStatus", remove = "unweaponStatus", pattern = "^[%w_%.%-]+$" },
  passive = { apply = "passive", remove = "unpassive", pattern = "^[%w_%.%-]+$" },
  flag = { apply = "flag", remove = "unflag", pattern = GUID },
  tag = { apply = "tag", remove = "untag", pattern = GUID },
}

function consoleExec(params)
  local cfg = CONSOLE_OP_MAP[tostring(params.kind)]
  if not cfg then error("Choose a valid command type.", 0) end
  local op = (params.mode == "remove") and cfg.remove or cfg.apply
  local list = names(params.values, cfg.pattern, "Enter at least one valid entry.")
  for _, tgt in ipairs(game.resolveTargets(params.target)) do
    game.run({ { op, list } }, tgt)
  end
end

function consoleInspectRescue()
  return game.inspectRescue()
end

function consoleRescueJaheira(params)
  game.rescueJaheira(tostring(params.action))
end

function consoleShadowheartFlag(params)
  game.setShadowheartFlag(tostring(params.flag), params.enabled == true)
end

function consoleBackgroundGoal(params)
  local goal = tostring(params.goal or "")
  local background = tostring(params.background or "")
  if not goal:match(GUID) then error("Enter a valid goal UUID.", 0) end
  if not background:match(GUID) then error("Enter a valid background UUID.", 0) end
  for _, tgt in ipairs(game.resolveTargets(params.target)) do
    game.addBackgroundGoal(goal, background, tgt)
  end
end

function disable()
  nativeMods.release()
  for _, rec in pairs(active) do pcall(game.run, effects[rec.id].off, rec.target) end
  for _, rec in pairs(unlimited) do pcall(game.removeBoosts, resources[rec.id].unlimited, rec.target) end
  for _, boost in pairs(boosts) do pcall(game.removeBoosts, boost) end
  for _, list in pairs(partyBoosts) do pcall(game.removePartyBoosts, list) end
  for _, rec in pairs(abilityBoosts) do pcall(game.removeBoosts, rec.boost, rec.target) end
  if jumpBoost then pcall(game.removeBoosts, jumpBoost) end
  if customDiceBoost then pcall(game.removeBoosts, customDiceBoost) end
  if transformed then pcall(game.removeTransforms) end
  transformed = false
  active, unlimited, boosts, partyBoosts, abilityBoosts, jumpBoost, customDiceBoost = {}, {}, {}, {}, {}, nil, nil
  bridge.release()
end
