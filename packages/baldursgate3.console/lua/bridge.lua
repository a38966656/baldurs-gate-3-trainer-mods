-- Game command registry bridge (Patch 8 verified for DX11 & Vulkan).
local hook = require("helpers.hook")

local M = {}

local ARG_BASE = 0x200
local STRING_BASE = 0x400
local STRING_SIZE = 0x200
local STRING_COUNT = 5
local ARG_COUNT = 8
local CALL_TIMEOUT = 5000
local MAX_REGISTRY_ENTRIES = 16384

local STUB_ON = [==[
alloc(bg3_cmd_block, 0x2000)
label(bg3_cmd_call)
label(bg3_cmd_addr)
label(bg3_cmd_self)
label(bg3_cmd_args)
bg3_cmd_block:
bg3_cmd_call:
  sub rsp, 0x38
  mov rdx, bg3_cmd_args
  mov rax, bg3_cmd_addr
  mov rcx, bg3_cmd_self
  mov rcx, qword ptr [rcx]
  call qword ptr [rax]
  add rsp, 0x38
  movzx rax, al
  ret
bg3_cmd_block+0x100:
bg3_cmd_addr:
  .dq 0
bg3_cmd_block+0x110:
bg3_cmd_self:
  .dq 0
bg3_cmd_block+0x200:
bg3_cmd_args:
  .dq 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
registerSymbol(bg3_cmd_block)
registerSymbol(bg3_cmd_call)
registerSymbol(bg3_cmd_addr)
registerSymbol(bg3_cmd_self)
registerSymbol(bg3_cmd_args)
]==]

local STUB_OFF = [==[
unregisterSymbol(bg3_cmd_args)
unregisterSymbol(bg3_cmd_self)
unregisterSymbol(bg3_cmd_addr)
unregisterSymbol(bg3_cmd_call)
unregisterSymbol(bg3_cmd_block)
dealloc(bg3_cmd_block)
]==]

local CAPTURE = {
  pattern = "3B ?? 2C 73 ?? 48 8B ?? ?? 48 8B ?? ??",
  slots = { orig = { offset = 5, size = 8 } },
  hookOffset = 5,
  cave = true,
  on = [==[
alloc(@P@cave, 0x1000, @SITE@)
label(@P@ret)
label(bg3_cmd_list)
@P@cave:
  push rcx
  mov rcx, bg3_cmd_list
  mov qword ptr [rcx], rax
  pop rcx
  .db {origb}
  jmp @P@ret
@P@cave+0x100:
bg3_cmd_list:
  .dq 0
@SITE+0x5@:
  jmp @P@cave
  nop
  nop
  nop
@P@ret:
registerSymbol(bg3_cmd_list)
]==],
  off = [==[
@SITE+0x5@:
  .db {origb}
unregisterSymbol(bg3_cmd_list)
dealloc(@P@cave)
]==],
}

local capture = nil
local stubReady = false
local commands = nil
local commandsFrom = nil

local function assemble(text, what)
  local ok, message = autoAssemble(text)
  if not ok then error((what or "assembly") .. " failed: " .. tostring(message)) end
end

function M.prepare()
  if not stubReady then
    assemble(STUB_ON, "command stub")
    stubReady = true
  end
  if not capture then
    local ok, result = pcall(hook.install, { CAPTURE }, "console")
    if not ok then
      pcall(assemble, STUB_OFF)
      stubReady = false
      error(result, 0)
    end
    capture = result
  end
end

function M.release()
  commands, commandsFrom = nil, nil
  if capture then
    local context = capture
    capture = nil
    hook.remove(context)
  end
  if stubReady then
    stubReady = false
    pcall(assemble, STUB_OFF)
  end
end

function M.isReady()
  if not capture then return false end
  local list = readQword(getAddress("bg3_cmd_list"))
  if not list or list == 0 then return false end
  local count = readInteger(list + 0x2C)
  return count ~= nil and count > 0 and count <= MAX_REGISTRY_ENTRIES
end

local function readRegistry()
  if not capture then error("The game command bridge is not ready.") end
  local list = readQword(getAddress("bg3_cmd_list"))
  if not list or list == 0 then error("The game commands are not available yet. Load a saved game first.") end
  local count = readInteger(list + 0x2C)
  if not count or count <= 0 then error("The game commands are not available yet. Load a saved game first.") end
  if count > MAX_REGISTRY_ENTRIES then count = MAX_REGISTRY_ENTRIES end
  local tablePtr = readPointer(list + 0x20)
  if not tablePtr or tablePtr == 0 then error("The game commands are not available yet. Load a saved game first.") end
  local found = {}
  for index = 0, count - 1 do
    local entry = readPointer(tablePtr + index * 8)
    if entry and entry ~= 0 then
      local namePtr = readPointer(entry + 0x08)
      if namePtr and namePtr ~= 0 then
        local name = readString(namePtr, 256, false)
        local fn = readPointer(entry + 0x48)
        if type(name) == "string" and #name > 0 and fn and fn > 0x1000 then
          found[name] = { fn = fn, receiver = readPointer(entry + 0x40) }
        end
      end
    end
  end
  commands, commandsFrom = found, list
end

local function command(name)
  local list = capture and readQword(getAddress("bg3_cmd_list")) or 0
  if not commands or commandsFrom ~= list or not commands[name] then readRegistry() end
  local entry = commands[name]
  if not entry then error("The game command " .. name .. " was not found.") end
  return entry
end

local function slot(index)
  if index < 0 or index >= ARG_COUNT then error("argument slot out of range") end
  return getAddress("bg3_cmd_block") + ARG_BASE + 0x10 * index + 0x08
end

function M.clearArgs()
  for index = 0, ARG_COUNT - 1 do writeQword(slot(index), 0) end
end

function M.setLong(index, value) writeQword(slot(index), value) end
function M.setInteger(index, value) writeQword(slot(index), value) end
function M.getInteger(index) return readInteger(slot(index)) or 0 end

function M.setFloat(index, value)
  writeQword(slot(index), 0)
  writeFloat(slot(index), value)
end

function M.setString(index, text)
  if index < 0 or index >= STRING_COUNT then error("string slot out of range") end
  text = tostring(text)
  if #text >= STRING_SIZE then error("The text is too long for the game command.") end
  local buffer = getAddress("bg3_cmd_block") + STRING_BASE + STRING_SIZE * index
  writeString(buffer, text, true)
  writeQword(slot(index), buffer)
end

function M.getString(index)
  local pointer = readQword(slot(index))
  if pointer and pointer > 0 then return readString(pointer, 256, false) end
  return nil
end

function M.call(name, paceMs)
  local entry = command(name)
  writeQword(getAddress("bg3_cmd_addr"), entry.fn)
  writeQword(getAddress("bg3_cmd_self"), entry.receiver or 0)
  local result, message = executeCodeEx(0, CALL_TIMEOUT, getAddress("bg3_cmd_call"))
  if result == nil then error("The game did not finish " .. name .. ": " .. tostring(message)) end
  if paceMs and paceMs > 0 then sleep(paceMs) end
  return result ~= 0
end

return M
