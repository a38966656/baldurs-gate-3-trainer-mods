-- Stand-in game for the console bridge: a registry of recording command functions, the instruction
-- pair the capture hook patches, and a trampoline that runs that pair the way the game's lookup does.
local T = {}

local function data(ctx) return ctx.fixture.modules[1].dataAddress end

local SITE = 0x1000           -- capture hook pattern
local REGISTRY = 0x2000       -- registry object (+0x20 entry table, +0x2C count)
local TABLE = 0x2100          -- up to 64 command pointers
local ENTRIES = 0x2400        -- 0x80 per entry (up to 64 = 0x2000 -> 0x4400)
local NAMES = 0x4400          -- 0x40 per name (up to 64 = 0x1000 -> 0x5400)
local TRAMPOLINE = 0x5600
local HOST = 0x5800
local WEAPON = 0x5840
local BAG = 0x5880
local FACTION = 0x58C0
local COUNTER = 0x6000
local LOG = 0x8000            -- 0x200 per recorded call (up to 128 calls -> 0x18000)
local FUNCTIONS = 0x20000     -- 0x400 per command function (up to 64 -> 0x30000, fits in 0x40000)

local HOST_NAME = "host-character-id"
local WEAPON_NAME = "equipped-weapon-id"
local BAG_NAME = "treasure-bag-id"
local FACTION_NAME = "HeroFaction"

local COMMANDS = {
  { "GetHostCharacter", result = { slot = 0, text = HOST } },
  { "GetFlag", strings = { 0, 1 }, resultInt = { slot = 2, value = 0 } },
  { "GetFaction", strings = { 0 }, result = { slot = 1, text = FACTION } },
  { "AddBoosts", strings = { 0, 1 }, longs = { 2, 3 } },
  { "RemoveBoosts", strings = { 0, 1 }, longs = { 2, 3, 4 } },
  { "AddPassive", strings = { 0, 1 } },
  { "RemovePassive", strings = { 0, 1 } },
  { "ApplyStatus", strings = { 0, 1 }, longs = { 3, 4 } },
  { "RemoveStatus", strings = { 0, 1 }, longs = { 2 } },
  { "AddSpell", strings = { 0, 1 }, longs = { 2, 3 } },
  { "RemoveSpell", strings = { 0, 1 }, longs = { 2 } },
  { "SetTag", strings = { 0, 1 } },
  { "ClearTag", strings = { 0, 1 } },
  { "SetFlag", strings = { 0, 1 }, longs = { 2, 3 } },
  { "ClearFlag", strings = { 0, 1 }, longs = { 2, 3 } },
  { "TemplateAddTo", strings = { 0, 1 }, longs = { 2, 3 } },
  { "CreateAtObject", strings = { 0, 1 }, longs = { 2 }, result = { slot = 6, text = BAG } },
  { "GenerateTreasure", strings = { 0, 1, 3 }, longs = { 2 } },
  { "GetEquippedWeapon", strings = { 0 }, result = { slot = 1, text = WEAPON } },
  { "RestoreParty", strings = { 0 } },
  { "ResetCooldowns", strings = { 0 } },
  { "AddActionPoints", strings = { 0 }, longs = { 1 } },
  { "AddExplorationExperience", strings = { 0 }, longs = { 1 } },
  { "GiveInspirationPoints", strings = { 0 }, longs = { 1 } },
  { "AddTadpole", strings = { 0 }, longs = { 1 } },
  { "RequestRespec", strings = { 0 } },
  { "RequestLongRest", strings = { 0 }, longs = { 1 } },
  { "ShortRest", strings = { 0 } },
  { "StartChangeAppearance", strings = { 0 } },
  { "StartHenchmen", strings = { 0 } },
  { "CrimeClearAll", strings = { 0 } },
  { "DialogRequestStop", strings = { 0 } },
  { "SetCanJoinCombat", strings = { 0 }, longs = { 1 } },
  { "SetFaction", strings = { 0, 1 } },
  { "RemoveAllNegativeStatuses", strings = { 0 } },
  { "RemoveAllSplatters", strings = { 0 } },
  { "ChangeApprovalRating", strings = { 0, 1 }, longs = { 2 } },
  { "Transform", strings = { 0, 1, 2 } },
  { "RemoveTransforms", strings = { 0 } },
  { "SetMaxPartySizeOverride", longs = { 0 } },
  { "ShroudRender", longs = { 0 } },
  { "IsDead", strings = { 0 }, resultInt = { slot = 1, value = 0 } },
  { "AddBackgroundGoal", strings = { 0, 1, 2 } },
}
local INDEX = {}
for i, c in ipairs(COMMANDS) do INDEX[c[1]] = i end

local function slotOffset(slot) return 0x10 + slot * 0x58 end

local function functionText(base, index, command)
  local lines = {
    string.format("0x%X:", base + FUNCTIONS + index * 0x400),
    string.format("  mov r11, 0x%X", base + COUNTER),
    "  mov eax, dword ptr [r11]",
    "  inc dword ptr [r11]",
    "  and eax, 127",
    "  imul rax, rax, 0x200",
    string.format("  mov r10, 0x%X", base + LOG),
    "  add r10, rax",
    string.format("  mov dword ptr [r10], %d", index + 1),
    "  mov qword ptr [r10+8], rcx",
  }
  for _, slot in ipairs(command.strings or {}) do
    lines[#lines + 1] = string.format("  mov r9, qword ptr [rdx+0x%X]", 0x08 + 0x10 * slot)
    for j = 0, 10 do
      lines[#lines + 1] = string.format("  mov r8, qword ptr [r9+0x%X]", 8 * j)
      lines[#lines + 1] = string.format("  mov qword ptr [r10+0x%X], r8", slotOffset(slot) + 8 * j)
    end
  end
  for _, slot in ipairs(command.longs or {}) do
    lines[#lines + 1] = string.format("  mov r8, qword ptr [rdx+0x%X]", 0x08 + 0x10 * slot)
    lines[#lines + 1] = string.format("  mov qword ptr [r10+0x%X], r8", slotOffset(slot))
  end
  if command.result then
    lines[#lines + 1] = string.format("  mov r8, 0x%X", base + command.result.text)
    lines[#lines + 1] = string.format("  mov qword ptr [rdx+0x%X], r8", 0x08 + 0x10 * command.result.slot)
  end
  if command.resultInt then
    lines[#lines + 1] = string.format("  mov dword ptr [rdx+0x%X], %d", 0x08 + 0x10 * command.resultInt.slot, command.resultInt.value)
  end
  lines[#lines + 1] = "  mov eax, 1"
  lines[#lines + 1] = "  ret"
  return table.concat(lines, "\n") .. "\n"
end

function T.setup(ctx)
  local base = data(ctx)
  fullAccess(base, 0x40000)
  writeBytes(base + SITE, 0x3B, 0x50, 0x2C, 0x73, 0x0A, 0x48, 0x8B, 0x40, 0x20, 0x48, 0x8B, 0x3C, 0xD0, 0xC3)
  writeInteger(base + REGISTRY + 0x2C, #COMMANDS)
  writeQword(base + REGISTRY + 0x20, base + TABLE)
  writeString(base + HOST, HOST_NAME, true)
  writeString(base + WEAPON, WEAPON_NAME, true)
  writeString(base + BAG, BAG_NAME, true)
  writeString(base + FACTION, FACTION_NAME, true)
  local text = {}
  for i, command in ipairs(COMMANDS) do
    local index = i - 1
    writeQword(base + TABLE + index * 8, base + ENTRIES + index * 0x80)
    writeQword(base + ENTRIES + index * 0x80 + 0x08, base + NAMES + index * 0x40)
    writeQword(base + ENTRIES + index * 0x80 + 0x40, 0x7000 + i)
    writeQword(base + ENTRIES + index * 0x80 + 0x48, base + FUNCTIONS + index * 0x400)
    writeString(base + NAMES + index * 0x40, command[1], true)
    text[#text + 1] = functionText(base, index, command)
  end
  text[#text + 1] = string.format("0x%X:\n  mov rax, 0x%X\n  xor edx, edx\n  mov rdi, 0x%X\n  jmp rdi\n", base + TRAMPOLINE, base + REGISTRY, base + SITE + 5)
  local ok, message = autoAssemble(table.concat(text))
  assert(ok, message)
  writeInteger(base + COUNTER, 0)
end

function T.game_lookup(ctx)
  local result, message = executeCode(data(ctx) + TRAMPOLINE, 0, 3000)
  assert(result ~= nil, message)
end

function T.hooked(ctx) assert(readBytes(data(ctx) + SITE + 5, 1, true)[1] == 0xE9, "capture hook jump missing") end
function T.restored(ctx)
  local expected = { 0x3B, 0x50, 0x2C, 0x73, 0x0A, 0x48, 0x8B, 0x40, 0x20, 0x48, 0x8B, 0x3C, 0xD0 }
  local actual = readBytes(data(ctx) + SITE, #expected, true)
  for i, b in ipairs(expected) do assert(actual[i] == b, "capture site byte " .. i) end
end

function T.reset_log(ctx) writeInteger(data(ctx) + COUNTER, 0) end

local function entry(ctx, n)
  return data(ctx) + LOG + (n - 1) * 0x200
end

local function text(ctx, n, slot)
  return readString(entry(ctx, n) + slotOffset(slot), 87, false)
end

local function expectCall(ctx, n, name, strings, longs)
  assert(readInteger(data(ctx) + COUNTER) >= n, "call " .. n .. " (" .. name .. ") was not made")
  assert(readInteger(entry(ctx, n)) == INDEX[name], "call " .. n .. " is not " .. name)
  assert(readQword(entry(ctx, n) + 8) == 0x7000 + INDEX[name], name .. " receiver")
  for slot, value in pairs(strings or {}) do
    assert(text(ctx, n, slot) == value, name .. " string " .. slot .. " is " .. tostring(text(ctx, n, slot)))
  end
  for slot, value in pairs(longs or {}) do
    assert(readQword(entry(ctx, n) + slotOffset(slot)) == value, name .. " long " .. slot)
  end
end

local function hasCall(ctx, name, strings, longs)
  local total = readInteger(data(ctx) + COUNTER)
  for n = 1, math.min(total, 128) do
    if readInteger(entry(ctx, n)) == INDEX[name] then
      local ok = true
      for slot, value in pairs(strings or {}) do
        if text(ctx, n, slot) ~= value then ok = false; break end
      end
      if ok then
        for slot, value in pairs(longs or {}) do
          if readQword(entry(ctx, n) + slotOffset(slot)) ~= value then ok = false; break end
        end
      end
      if ok then return true end
    end
  end
  return false
end

local function calls(ctx, count)
  assert(readInteger(data(ctx) + COUNTER) == count, "expected " .. count .. " calls, saw " .. readInteger(data(ctx) + COUNTER))
end

-- Legacy assertions
function T.gold(ctx)
  calls(ctx, 2)
  expectCall(ctx, 1, "GetHostCharacter")
  expectCall(ctx, 2, "TemplateAddTo", { [0] = "1c3c9c74-34a1-4685-989e-410dc080be6f", [1] = HOST_NAME }, { [2] = 250, [3] = 1 })
end

function T.experience(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "AddExplorationExperience", { [0] = HOST_NAME }, { [1] = 1500 })
end

function T.restore_party(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "RestoreParty", { [0] = HOST_NAME })
end

function T.restore_ap(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "AddActionPoints", { [0] = HOST_NAME }, { [1] = 10 })
end

function T.party_limit(ctx)
  calls(ctx, 1)
  expectCall(ctx, 1, "SetMaxPartySizeOverride", nil, { [0] = 20 })
end

function T.fall_on(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "AddBoosts", { [0] = HOST_NAME, [1] = "FallDamageMultiplier(0.0)" }, { [2] = 0, [3] = 0 })
end

function T.fall_off(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "RemoveBoosts", { [0] = HOST_NAME, [1] = "FallDamageMultiplier(0.0)" }, { [2] = 0, [3] = 0, [4] = 0 })
end

function T.jump_twenty(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "AddBoosts", { [1] = "JumpMaxDistanceMultiplier(20)" })
end

function T.jump_swap(ctx)
  calls(ctx, 4)
  expectCall(ctx, 2, "RemoveBoosts", { [1] = "JumpMaxDistanceMultiplier(20)" })
  expectCall(ctx, 4, "AddBoosts", { [1] = "JumpMaxDistanceMultiplier(5)" })
end

function T.fog(ctx)
  calls(ctx, 1)
  expectCall(ctx, 1, "ShroudRender", nil, { [0] = 1 })
end

function T.transform(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "Transform", { [0] = HOST_NAME, [1] = "89e84eea-13f8-4a3e-a7a7-2280b8e0d0a7", [2] = "b40d9ab4-57a7-4632-b8d7-188904b00606" })
end

function T.transform_removed(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "RemoveTransforms", { [0] = HOST_NAME })
end

-- New Party & Utility assertions
function T.rescue_party(ctx)
  assert(hasCall(ctx, "SetCanJoinCombat", { [0] = HOST_NAME }, { [1] = 1 }), "SetCanJoinCombat missing")
  assert(hasCall(ctx, "RemoveAllNegativeStatuses", { [0] = HOST_NAME }), "RemoveAllNegativeStatuses missing")
  assert(hasCall(ctx, "RemoveAllSplatters", { [0] = HOST_NAME }), "RemoveAllSplatters missing")
end

function T.long_rest(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "RequestLongRest", { [0] = HOST_NAME }, { [1] = 1 })
end

function T.short_rest(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "ShortRest", { [0] = HOST_NAME })
end

function T.magic_mirror(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "StartChangeAppearance", { [0] = HOST_NAME })
end

function T.hirelings(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "StartHenchmen", { [0] = HOST_NAME })
end

function T.clear_crimes(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "CrimeClearAll", { [0] = HOST_NAME })
end

function T.stop_dialog(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "DialogRequestStop", { [0] = HOST_NAME })
end

function T.party_invuln_on(ctx)
  assert(hasCall(ctx, "AddBoosts", { [0] = HOST_NAME, [1] = "Invulnerable()" }), "Invulnerable boost missing")
  assert(hasCall(ctx, "AddBoosts", { [0] = HOST_NAME, [1] = "Resistance(All,Immune)" }), "Resistance boost missing")
end

function T.party_invuln_off(ctx)
  assert(hasCall(ctx, "RemoveBoosts", { [0] = HOST_NAME, [1] = "Invulnerable()" }), "RemoveBoosts Invulnerable missing")
end

-- Smart Dice assertions
function T.anti_crit_fail_on(ctx)
  assert(hasCall(ctx, "AddBoosts", { [0] = HOST_NAME, [1] = "MinimumRollResult(RawAbility,2)" }), "RawAbility min 2 missing")
  assert(hasCall(ctx, "AddBoosts", { [0] = HOST_NAME, [1] = "MinimumRollResult(Attack,2)" }), "Attack min 2 missing")
end

function T.dialogue_nat20_on(ctx)
  assert(hasCall(ctx, "AddBoosts", { [0] = HOST_NAME, [1] = "MinimumRollResult(SkillCheck,20)" }), "SkillCheck 20 missing")
end

function T.guaranteed_crits_on(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "AddBoosts", { [0] = HOST_NAME, [1] = "CriticalHit(AttackRoll,Success,Always)" })
end

function T.custom_dice_15(ctx)
  assert(hasCall(ctx, "AddBoosts", { [0] = HOST_NAME, [1] = "MinimumRollResult(RawAbility,15)" }), "RawAbility 15 missing")
  assert(hasCall(ctx, "AddBoosts", { [0] = HOST_NAME, [1] = "MinimumRollResult(SkillCheck,15)" }), "SkillCheck 15 missing")
end

function T.custom_dice_off(ctx)
  assert(hasCall(ctx, "RemoveBoosts", { [0] = HOST_NAME, [1] = "MinimumRollResult(RawAbility,15)" }), "Remove RawAbility 15 missing")
end

-- Surface assertions (effects, Patch 8 resources, fixed Rage r18, passives/feats, items, romance)
function T.passive_effect(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "AddPassive", { [0] = HOST_NAME, [1] = "MAG_FreeCast_Level3_Passive" })
end

function T.passive_effect_off(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "RemovePassive", { [0] = HOST_NAME, [1] = "MAG_FreeCast_Level3_Passive" })
end

function T.status_effect(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "ApplyStatus", { [0] = HOST_NAME, [1] = "INVULNERABLE" }, { [3] = 1, [4] = 0 })
end

function T.weapon_effect(ctx)
  calls(ctx, 3)
  expectCall(ctx, 2, "GetEquippedWeapon", { [0] = HOST_NAME })
  expectCall(ctx, 3, "AddPassive", { [0] = WEAPON_NAME })
end

function T.resource_add_patch8(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "AddBoosts", { [0] = HOST_NAME, [1] = "ActionResource(ArcaneShot,3,0)" })
end

function T.resource_unlimited_rage(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "AddBoosts", { [0] = HOST_NAME, [1] = "ActionResourceConsumeMultiplier(Rage,0,0)" })
end

function T.resource_normal_rage(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "RemoveBoosts", { [0] = HOST_NAME, [1] = "ActionResourceConsumeMultiplier(Rage,0,0)" })
end

function T.passive_add(ctx)
  calls(ctx, 3)
  expectCall(ctx, 2, "AddPassive", { [0] = HOST_NAME, [1] = "Alert" })
  expectCall(ctx, 3, "AddPassive", { [0] = HOST_NAME, [1] = "Tough" })
end

function T.passive_remove(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "RemovePassive", { [0] = HOST_NAME, [1] = "Tough" })
end

function T.item_add(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "TemplateAddTo", { [0] = "ab150a98-0a8e-4ee2-9dca-580d77f99be3", [1] = HOST_NAME }, { [2] = 3, [3] = 1 })
end

function T.treasure(ctx)
  calls(ctx, 3)
  expectCall(ctx, 2, "CreateAtObject", { [0] = "3e6aac21-333b-4812-a554-376c2d157ba9", [1] = HOST_NAME })
  expectCall(ctx, 3, "GenerateTreasure", { [0] = BAG_NAME, [1] = "TEST_Potions", [3] = HOST_NAME }, { [2] = 12 })
end

function T.romance_dating(ctx)
  assert(hasCall(ctx, "SetFlag", { [0] = "e87f1e21-a758-47ae-8c0e-9e715eb289b5", [1] = HOST_NAME }), "Shadowheart Dating flag not set")
  assert(hasCall(ctx, "ClearFlag", { [0] = "41320aeb-8e1a-433d-a82e-3d78aff578da", [1] = HOST_NAME }), "DoubleDating lock not cleared")
end

function T.romance_partnered(ctx)
  assert(hasCall(ctx, "SetFlag", { [0] = "3808ae35-ad4e-465b-800b-63d32b77211e", [1] = HOST_NAME }), "Shadowheart Partnered flag not set")
  assert(hasCall(ctx, "ClearFlag", { [0] = "542e6cf4-bfd1-471d-b4b5-693d630376cb", [1] = HOST_NAME }), "Shadowheart WasPartnered lock not cleared")
end

function T.romance_halsin_sec(ctx)
  assert(hasCall(ctx, "SetFlag", { [0] = "6af0be74-d032-4a20-876a-11bab5f86db2", [1] = HOST_NAME }), "Halsin secondary flag not set")
end

function T.romance_kiss_c(ctx)
  assert(hasCall(ctx, "SetFlag", { [0] = "98e473ed-0144-482c-853a-e4fc739646f5", [1] = HOST_NAME }), "Kiss version C not set")
  assert(hasCall(ctx, "ClearFlag", { [0] = "6061dd44-55fe-41b0-a79c-fc696073de0a", [1] = HOST_NAME }), "Kiss version A not cleared")
end

function T.romance_approval(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "ChangeApprovalRating", { [0] = "3ed74f06-3c60-42dc-83f6-f034cb47c679", [1] = HOST_NAME }, { [2] = 50 })
end


local SPEED_SITE = 0x1100
local DICE_SITE = 0x1140
local APPR_SITE = 0x1180
local XP_SITE = 0x11C0

function T.setup_native(ctx)
  local base = data(ctx)
  fullAccess(base, 0x40000)
  writeBytes(base + SPEED_SITE, 0xF3, 0x0F, 0x59, 0x50, 0x40, 0x0F, 0x57, 0xDB, 0xF3, 0x0F, 0x5A, 0xDA, 0xC3)
  writeBytes(base + DICE_SITE, 0x41, 0x88, 0x85, 0x88, 0x00, 0x00, 0x00, 0x49, 0x8D, 0x95, 0x90, 0x01, 0x00, 0x00, 0xC3)
  writeBytes(base + APPR_SITE, 0x48, 0x63, 0x45, 0xA4, 0x44, 0x89, 0x3C, 0x81, 0x4C, 0x8B, 0x6D, 0x80, 0x49, 0x8B, 0x7D, 0x00, 0xC3)
  writeBytes(base + XP_SITE, 0x44, 0x01, 0x38, 0x83, 0x7C, 0x24, 0x60, 0x03, 0x7F, 0x11, 0x45, 0x33, 0xC0, 0x41, 0x8D, 0x50, 0x04, 0xC3)
end

local function caveTarget(site)
  assert(readBytes(site, 1, true)[1] == 0xE9, "expected E9 jmp at hook site")
  local rel = readInteger(site + 1, true)
  if rel >= 0x80000000 then rel = rel - 0x100000000 end
  return site + 5 + rel
end

function T.speed_hooked(ctx)
  local cave = caveTarget(data(ctx) + SPEED_SITE)
  assert(math.abs(readFloat(cave + 0x100) - 3.0) < 0.01, "speed mult != 3.0")
end

function T.speed_restored(ctx)
  assert(readBytes(data(ctx) + SPEED_SITE, 1, true)[1] == 0xF3, "speed hook not restored")
end

function T.dice_hooked(ctx)
  local cave = caveTarget(data(ctx) + DICE_SITE)
  assert(readBytes(cave + 0x100, 1, true)[1] == 30, "dice val != 30")
end

function T.dice_restored(ctx)
  assert(readBytes(data(ctx) + DICE_SITE, 1, true)[1] == 0x41, "dice hook not restored")
end

function T.appr_hooked(ctx)
  local cave = caveTarget(data(ctx) + APPR_SITE)
  assert(readInteger(cave + 0x100) == 2 and readInteger(cave + 0x104) == 100, "approval super bonus mismatch")
end

function T.appr_restored(ctx)
  assert(readBytes(data(ctx) + APPR_SITE, 1, true)[1] == 0x48, "approval hook not restored")
end

function T.xp_hooked(ctx)
  local cave = caveTarget(data(ctx) + XP_SITE)
  assert(readInteger(cave + 0x100) == 500, "xp bonus != 500")
end

function T.xp_restored(ctx)
  assert(readBytes(data(ctx) + XP_SITE, 1, true)[1] == 0x44, "xp hook not restored")
end

function T.attr_shadowheart_str(ctx)
  calls(ctx, 1)
  expectCall(ctx, 1, "AddBoosts", { [0] = "3ed74f06-3c60-42dc-83f6-f034cb47c679", [1] = "AbilityOverrideMinimum(Strength,24)" })
end

function T.attr_shadowheart_reset(ctx)
  calls(ctx, 1)
  expectCall(ctx, 1, "RemoveBoosts", { [0] = "3ed74f06-3c60-42dc-83f6-f034cb47c679", [1] = "AbilityOverrideMinimum(Strength,24)" })
end

function T.minsc_approval(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "ChangeApprovalRating", { [0] = "0de603c5-42e2-4811-9dad-f652de080eba", [1] = HOST_NAME }, { [2] = 25 })
end

-- v2.2.0 assertions (Spell DC, Mute Banter, Companion Targeting, New Effects/Slots, Advanced Console & Rescue)
function T.spell_dc_on(ctx)
  assert(hasCall(ctx, "AddBoosts", { [0] = HOST_NAME, [1] = "SpellSaveDC(100)" }), "SpellSaveDC(100) missing")
  assert(hasCall(ctx, "AddBoosts", { [0] = HOST_NAME, [1] = "RollBonus(Attack,100)" }), "RollBonus(Attack,100) missing")
end

function T.spell_dc_off(ctx)
  assert(hasCall(ctx, "RemoveBoosts", { [0] = HOST_NAME, [1] = "SpellSaveDC(100)" }), "Remove SpellSaveDC(100) missing")
end

function T.mute_banter_on(ctx)
  assert(hasCall(ctx, "AddBoosts", { [0] = HOST_NAME, [1] = "VoicebarkBlock()" }), "VoicebarkBlock() missing")
end

function T.mute_banter_off(ctx)
  assert(hasCall(ctx, "RemoveBoosts", { [0] = HOST_NAME, [1] = "VoicebarkBlock()" }), "Remove VoicebarkBlock() missing")
end

function T.gale_warlock_lvl9(ctx)
  calls(ctx, 1)
  expectCall(ctx, 1, "AddBoosts", { [0] = "ad9af97d-75da-406a-ae13-7071c563f604", [1] = "ActionResource(WarlockSpellSlot,2,9)" })
end

function T.shadowheart_shar_plaque(ctx)
  calls(ctx, 1)
  expectCall(ctx, 1, "ApplyStatus", { [0] = "3ed74f06-3c60-42dc-83f6-f034cb47c679", [1] = "SCL_PLAQUES_CHA_PASS" })
end

function T.bound_weapon(ctx)
  calls(ctx, 3)
  expectCall(ctx, 2, "GetEquippedWeapon", { [0] = HOST_NAME })
  expectCall(ctx, 3, "ApplyStatus", { [0] = WEAPON_NAME, [1] = "MAG_WEAPON_BOND" })
end

function T.karlach_passive(ctx)
  calls(ctx, 1)
  expectCall(ctx, 1, "AddPassive", { [0] = "2c76687d-93a2-477b-8b18-8a14b549304c", [1] = "FightingStyle_TwoWeaponFighting" })
end

function T.console_spell_on(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "AddSpell", { [0] = HOST_NAME, [1] = "Zone_Mag_WeaponAction_GiantBlade" })
end

function T.console_spell_off(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "RemoveSpell", { [0] = HOST_NAME, [1] = "Zone_Mag_WeaponAction_GiantBlade" })
end

function T.rescue_jaheira(ctx)
  assert(hasCall(ctx, "SetFlag", { [0] = "52dc4aeb-bb06-46bb-9c6c-ff3d3ef21857", [1] = HOST_NAME }), "Debug_AddJaheira flag missing")
end

function T.rescue_sh_flags(ctx)
  assert(hasCall(ctx, "SetFlag", { [0] = "287f7fbb-cc6f-4021-9772-3a2d9c936822", [1] = HOST_NAME }), "WolfDream flag missing")
  assert(hasCall(ctx, "SetFlag", { [0] = "82893505-534a-461a-8dd5-0f4677dad6ce", [1] = HOST_NAME }), "Nightsong flag missing")
end

function T.background_goal(ctx)
  calls(ctx, 2)
  expectCall(ctx, 2, "AddBackgroundGoal", {
    [0] = HOST_NAME,
    [1] = "174fb83b-d81d-46c5-847d-637009d89aa5",
    [2] = "9c38904c-4aed-4d22-9038-fc7d103aaed5",
  })
end

return T
