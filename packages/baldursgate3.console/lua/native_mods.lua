-- Verified Patch 8 HotFix 3 native hooks (DX11 bg3_dx11.exe & Vulkan bg3.exe).
local hook = require("helpers.hook")

local M = {}

local SPEED_VARIANT = {
  pattern = "F3 0F 59 50 40 0F 57 DB F3 0F 5A DA",
  on = [==[
alloc(@P@cave, 0x1000, @SITE@)
label(@P@ret)
label(bg3_speed_mult)
@P@cave:
  mulss xmm2, dword ptr [rax+0x40]
  mulss xmm2, dword ptr [bg3_speed_mult]
  jmp @P@ret
@P@cave+0x100:
bg3_speed_mult:
  .dd 0x40000000
@SITE@:
  jmp @P@cave
@P@ret:
registerSymbol(bg3_speed_mult)
]==],
  off = [==[
@SITE@:
  .db 0xF3, 0x0F, 0x59, 0x50, 0x40
unregisterSymbol(bg3_speed_mult)
dealloc(@P@cave)
]==],
}

local DICE_VARIANT = {
  pattern = "41 88 85 88 00 00 00 49 8D 95 90 01 00 00",
  on = [==[
alloc(@P@cave, 0x1000, @SITE@)
label(@P@ret)
label(bg3_dice_val)
label(bg3_dice_ok)
@P@cave:
  mov byte ptr [r13+0x88], al
  push rax
  mov al, byte ptr [bg3_dice_val]
  mov byte ptr [r13+0x42], al
  mov byte ptr [r13+0x43], al
  mov byte ptr [r13+0xCC], al
  mov byte ptr [r13+0xD0], al
  mov al, byte ptr [bg3_dice_ok]
  mov byte ptr [r13+0x4C], al
  pop rax
  jmp @P@ret
@P@cave+0x100:
bg3_dice_val:
  .db 0x14
bg3_dice_ok:
  .db 0x01
@SITE@:
  jmp @P@cave
  nop
  nop
@P@ret:
registerSymbol(bg3_dice_val)
registerSymbol(bg3_dice_ok)
]==],
  off = [==[
@SITE@:
  .db 0x41, 0x88, 0x85, 0x88, 0x00, 0x00, 0x00
unregisterSymbol(bg3_dice_ok)
unregisterSymbol(bg3_dice_val)
dealloc(@P@cave)
]==],
}

local APPROVAL_VARIANT = {
  pattern = "48 63 45 A4 44 89 3C 81 4C 8B 6D 80 49 8B 7D 00",
  on = [==[
alloc(@P@cave, 0x1000, @SITE@)
label(@P@ret)
label(@P@clamp)
label(@P@done)
label(bg3_appr_mode)
label(bg3_appr_bonus)
@P@cave:
  cmp dword ptr [bg3_appr_mode], 1
  je @P@clamp
  add r15d, dword ptr [bg3_appr_bonus]
  jmp @P@done
@P@clamp:
  cmp r15d, 0
  jge @P@done
  xor r15d, r15d
@P@done:
  movsxd rax, dword ptr [rbp-0x5C]
  mov dword ptr [rcx+rax*4], r15d
  jmp @P@ret
@P@cave+0x100:
bg3_appr_mode:
  .dd 1
bg3_appr_bonus:
  .dd 0
@SITE@:
  jmp @P@cave
  nop
  nop
  nop
@P@ret:
registerSymbol(bg3_appr_mode)
registerSymbol(bg3_appr_bonus)
]==],
  off = [==[
@SITE@:
  .db 0x48, 0x63, 0x45, 0xA4, 0x44, 0x89, 0x3C, 0x81
unregisterSymbol(bg3_appr_bonus)
unregisterSymbol(bg3_appr_mode)
dealloc(@P@cave)
]==],
}

local EXP_VARIANT = {
  pattern = "44 01 38 83 7C 24 60 03 7F 11 45 33 C0 41 8D 50 04",
  on = [==[
alloc(@P@cave, 0x1000, @SITE@)
label(@P@ret)
label(bg3_xp_bonus)
@P@cave:
  add r15d, dword ptr [bg3_xp_bonus]
  add dword ptr [rax], r15d
  cmp dword ptr [rsp+0x60], 3
  jmp @P@ret
@P@cave+0x100:
bg3_xp_bonus:
  .dd 0
@SITE@:
  jmp @P@cave
  nop
  nop
  nop
@P@ret:
registerSymbol(bg3_xp_bonus)
]==],
  off = [==[
@SITE@:
  .db 0x44, 0x01, 0x38, 0x83, 0x7C, 0x24, 0x60, 0x03
unregisterSymbol(bg3_xp_bonus)
dealloc(@P@cave)
]==],
}

local speedCtx, diceCtx, apprCtx, xpCtx = nil, nil, nil, nil

function M.setGameSpeed(mode)
  local mults = { ["2x"] = 2.0, ["3x"] = 3.0, ["4x"] = 4.0 }
  if mode == "1x" or mode == "off" then
    if speedCtx then hook.remove(speedCtx); speedCtx = nil end
    return
  end
  local mult = mults[mode]
  if not mult then error("Choose a game speed multiplier.", 0) end
  if not speedCtx then speedCtx = hook.install({ SPEED_VARIANT }, "bg3speed") end
  hook.setFloat("bg3_speed_mult", mult)
end

function M.setDiceOverride(mode)
  local modes = {
    ["20"] = { 20, 1 },
    ["30"] = { 30, 1 },
    ["40"] = { 40, 1 },
    ["crit_fail"] = { 1, 0 },
  }
  if mode == "off" then
    if diceCtx then hook.remove(diceCtx); diceCtx = nil end
    return
  end
  local cfg = modes[mode]
  if not cfg then error("Choose a dice roll override.", 0) end
  if not diceCtx then diceCtx = hook.install({ DICE_VARIANT }, "bg3dice") end
  writeBytes(getAddress("bg3_dice_val"), cfg[1])
  writeBytes(getAddress("bg3_dice_ok"), cfg[2])
end

function M.setApprovalModifier(mode)
  local modes = {
    ["no_negative"] = { 1, 0 },
    ["small_bonus"] = { 2, 10 },
    ["super_bonus"] = { 2, 100 },
  }
  if mode == "off" then
    if apprCtx then hook.remove(apprCtx); apprCtx = nil end
    return
  end
  local cfg = modes[mode]
  if not cfg then error("Choose an approval modifier.", 0) end
  if not apprCtx then apprCtx = hook.install({ APPROVAL_VARIANT }, "bg3appr") end
  hook.setInt("bg3_appr_mode", cfg[1])
  hook.setInt("bg3_appr_bonus", cfg[2])
end

function M.setBonusCombatXp(amount)
  if amount <= 0 then
    if xpCtx then hook.remove(xpCtx); xpCtx = nil end
    return
  end
  if not xpCtx then xpCtx = hook.install({ EXP_VARIANT }, "bg3xp") end
  hook.setInt("bg3_xp_bonus", amount)
end

function M.release()
  if speedCtx then pcall(hook.remove, speedCtx); speedCtx = nil end
  if diceCtx then pcall(hook.remove, diceCtx); diceCtx = nil end
  if apprCtx then pcall(hook.remove, apprCtx); apprCtx = nil end
  if xpCtx then pcall(hook.remove, xpCtx); xpCtx = nil end
end

return M
