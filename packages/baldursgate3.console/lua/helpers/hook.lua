-- Shared helper for the game's AOB code-cave hooks.
-- A feature is a list of variants (the same instruction as compiled in different game builds). The
-- first variant whose pattern is present, and whose captured displacement bytes are in range, is
-- installed; its AA templates are expanded with the match address and the captured bytes, so the
-- hook always reproduces the displaced instruction exactly as the running build encodes it.
local M = {}

-- The Vulkan build runs as bg3.exe and the DX11 build as bg3_dx11.exe.
local MODULES = { "bg3.exe", "bg3_dx11.exe" }

local function moduleNames()
  local list, seen = {}, {}
  local candidates = { process, MODULES[1], MODULES[2] }
  for _, name in ipairs(candidates) do
    -- a scan of a module that is not loaded raises, so only loaded modules are tried
    if type(name) == "string" and not seen[name:lower()] and getAddressSafe(name) then
      seen[name:lower()] = true
      list[#list + 1] = name
    end
  end
  return list
end

-- Every address matching the pattern in the first module that has a match.
function M.scanAll(pattern)
  local found = {}
  for _, name in ipairs(moduleNames()) do
    local ok, hits = pcall(AOBScanModule, name, pattern)
    if ok and hits then
      for i = 0, #hits - 1 do found[#found + 1] = tonumber(hits[i], 16) end
      hits:destroy()
      if #found > 0 then break end
    end
  end
  return found
end

-- Read the pattern's captured byte slots (little endian). Returns nil when a slot is outside the
-- range the source allows, so a coincidental match is skipped.
local function slotValues(variant, address)
  local values = {}
  for name, slot in pairs(variant.slots or {}) do
    local raw = readBytes(address + slot.offset, slot.size, true)
    local value = 0
    for i = slot.size, 1, -1 do value = value * 256 + raw[i] end
    if (slot.min and value < slot.min) or (slot.max and value > slot.max) then return nil end
    local disp = value
    if slot.size == 1 and value >= 0x80 then disp = value - 0x100 end
    local bytes = {}
    for i = 1, slot.size do bytes[i] = string.format("0x%02X", raw[i]) end
    values[name] = {
      disp = disp < 0 and string.format("-0x%X", -disp) or string.format("0x%X", disp),
      bytes = table.concat(bytes, ", "),
    }
  end
  return values
end

local function expand(template, context)
  local text = template:gsub("@P@", function() return context.prefix end)
  text = text:gsub("@SITE%+0x(%x+)@", function(hex) return string.format("0x%X", context.site + tonumber(hex, 16)) end)
  text = text:gsub("@SITE@", function() return string.format("0x%X", context.site) end)
  for name, value in pairs(context.slots) do
    text = text:gsub("{" .. name .. "b}", function() return value.bytes end)
    text = text:gsub("{" .. name .. "}", function() return value.disp end)
  end
  return (text:gsub("%+%-0x", "-0x"))
end

local function assemble(text, what)
  local ok, message = autoAssemble(text)
  if not ok then error((what or "assembly") .. " failed: " .. tostring(message)) end
end

-- The first variant that matches the running build, without installing it.
function M.find(variants)
  for index, variant in ipairs(variants) do
    for _, address in ipairs(M.scanAll(variant.pattern)) do
      if slotValues(variant, address) then return variant, index, address end
    end
  end
  return nil
end

-- Install the first matching variant. `tag` names its allocations (letters and underscores).
function M.install(variants, tag)
  for index, variant in ipairs(variants) do
    for _, address in ipairs(M.scanAll(variant.pattern)) do
      local slots = slotValues(variant, address)
      if slots then
        local context = { variant = variant, site = address, slots = slots, prefix = tag .. "_v" .. index .. "_" }
        local ok, message = autoAssemble(expand(variant.on, context))
        if not ok then
          pcall(autoAssemble, expand(variant.off, context))
          error(tag .. " failed: " .. tostring(message))
        end
        return context
      end
    end
  end
  error(tag .. ": the game code pattern was not found")
end

function M.remove(context)
  if context then assemble(expand(context.variant.off, context), "restore") end
end

-- A hook shared by several controls (flags in one cave): installed while any control needs it and
-- removed when none does. Flags live in the cave, so every control rewrites its own flag after
-- the hook is (re)installed.
function M.shared(variants, tag)
  local shared = { users = {}, context = nil }
  local function anyUser()
    for _, active in pairs(shared.users) do if active then return true end end
    return false
  end
  function shared.set(key, active)
    shared.users[key] = active and true or nil
    if active and not shared.context then shared.context = M.install(variants, tag) end
    if not anyUser() and shared.context then
      local context = shared.context
      shared.context = nil
      M.remove(context)
    end
  end
  function shared.installed() return shared.context ~= nil end
  function shared.release()
    shared.users = {}
    if shared.context then
      local context = shared.context
      shared.context = nil
      M.remove(context)
    end
  end
  return shared
end

-- Byte patches at pattern-relative sites. Each site is {pattern, offset, original, patch}; the original
-- bytes are verified before anything is written, and either every site is patched or none is.
function M.patches(sites, tag)
  local applied = {}
  local function write(address, bytes)
    local parts = {}
    for i, b in ipairs(bytes) do parts[i] = string.format("0x%02X", b) end
    assemble("0x" .. string.format("%X", address) .. ":\n  .db " .. table.concat(parts, ", ") .. "\n", tag)
  end
  local function undo()
    for i = #applied, 1, -1 do write(applied[i].address, applied[i].original) end
    applied = {}
  end
  for _, site in ipairs(sites) do
    local found = nil
    for _, address in ipairs(M.scanAll(site.pattern)) do
      local actual = readBytes(address + site.offset, #site.original, true)
      local same = true
      for i, b in ipairs(site.original) do if actual[i] ~= b then same = false end end
      if same then found = address + site.offset break end
    end
    if not found then
      undo()
      error(tag .. ": the game code pattern was not found")
    end
    write(found, site.patch)
    applied[#applied + 1] = { address = found, original = site.original }
  end
  return { undo = undo }
end

-- The first site set that can be applied completely (one set per game build).
function M.patchesAny(sets, tag)
  local lastError = tag .. ": the game code pattern was not found"
  for _, sites in ipairs(sets) do
    local ok, result = pcall(M.patches, sites, tag)
    if ok then return result end
    lastError = result
  end
  error(lastError, 0)
end

function M.setInt(symbol, value) writeInteger(getAddress(symbol), value) end
function M.setFloat(symbol, value) writeFloat(getAddress(symbol), value) end
function M.setDouble(symbol, value) writeDouble(getAddress(symbol), value) end

-- The game's global settings record (godmode byte at the displacement read from the scanned
-- instruction, weighted dice byte at +0x810, game speed float at +0x5C).
function M.settings()
  local pattern = "48 8B 05 ?? ?? ?? ?? 80 B8 ?? ?? ?? ?? 00 74 ?? BA 01 00 00 00"
  for _, address in ipairs(M.scanAll(pattern)) do
    local cell = address + 7 + readInteger(address + 3, true)
    local base = readPointer(cell)
    if base and base ~= 0 then
      return { base = base, godmode = base + readInteger(address + 9), speed = base + 0x5C, weightedDice = base + 0x810 }
    end
  end
  return nil
end

return M
