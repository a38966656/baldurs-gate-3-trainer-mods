# Baldur's Gate 3 Trainer & Mods — Patch 8 Hotfix 3 (PC | DX11 & Vulkan)

A lightweight, EV code-signed **Windows PC trainer and Patch 8 editor for Baldur's Gate 3** (verified on **Patch 8 Hotfix 3 / `v4.1.1.6848561`**, supporting both **DirectX 11** and **Vulkan**), powered by **[Hexinton Mod](https://www.hexinton.com)**.

Includes **Smart Dice** (auto Nat 20 on dialogue and skill checks without breaking combat), **Party-Only God Mode & Unlimited Movement** (enemies never get buffed), an **824-Item & Custom UUID Spawner**, **1,552 Searchable Feats & Passives**, **767 Patch 8 / Honour Mode Spells & Effects**, and a **Companion Romance & Approval Flags Editor**.

- **Direct Standalone Download (EV-Signed ~370 KB):** [Download Baldur's Gate III Trainer.exe (Releases)](../../releases)
- **Official Baldur's Gate 3 Mod Page (Hexinton Mod):** https://hexinton.com/mods/b6d3c39e-efb2-4071-baa7-dc23081dd0ba
- **Hexinton Mod Home:** https://www.hexinton.com
- **Discord Support & Mod Requests:** https://discord.gg/fpJQhEbtHB
- **Supported Game:** [Baldur's Gate 3 on Steam (AppID 1086940)](https://store.steampowered.com/app/1086940/Baldurs_Gate_3/)

---

## Table of Contents

- [Compatibility Matrix](#compatibility-matrix)
- [Features Overview](#features-overview)
- [Installation and Usage](#installation-and-usage)
- [Documentation](#documentation)
- [Frequently Asked Questions](#frequently-asked-questions)
- [Package Source Code](#package-source-code)

---

## Compatibility Matrix

| Property | Supported Configuration |
|---|---|
| **Game Title** | Baldur's Gate 3 |
| **Platform / Store** | Steam PC (`AppID 1086940`) |
| **Tested Version** | Patch 8 Hotfix 3 (`v4.1.1.6848561`) |
| **Renderers** | DirectX 11 (`bg3_dx11.exe`) and Vulkan (`bg3.exe`) |
| **Operating System** | Windows 10 / Windows 11 (64-bit) |
| **Delivery Format** | EV code-signed standalone executable (`~370 KB`) or [Hexinton Mod](https://www.hexinton.com) Desktop App |

---

## Features Overview

| Category | Feature | What It Does In-Game |
|---|---|---|
| **Smart Dice** | **Dialogue & Skill Nat 20** | Roll automatic Nat 20 on dialogue and ability/skill checks while keeping combat rolls fair. |
| **Smart Dice** | **No Critical Misses / Crits / Saves** | Prevent Nat 1s (`Min Roll 2`), guarantee saving throws or critical hits, or override live on-screen rolls. |
| **Party Combat** | **Party-Only God Mode & Unlimited Movement** | Damage immunity and infinite movement applied **only to active party members** (never buffs enemies). |
| **Party Utilities** | **Party Size 1–50, Respec, Magic Mirror, Save Rescue** | Expand party cap, trigger Long/Short Rest anywhere, clear crimes, fix stuck dialogue or broken combat-join flags. |
| **Rewards & Stats** | **Gold, XP, Tadpoles, Inspiration & Attributes (1–30)** | Add custom Gold, XP, or Tadpoles and override STR, DEX, CON, INT, WIS, CHA per character. |
| **Romance & Companions** | **Companion Romance & Approval Flags Editor** | Edit companion approval, block disapproval, inspect/toggle dating and partnered flags, breakup locks, and double-dating limits. |
| **Searchable Panel** | **Item Spawner (`824` Items + Custom UUIDs)** | Search and spawn weapons, armor, consumables, or batch-spawn any custom template UUID directly into inventory. |
| **Searchable Panel** | **Feats & Passives (`1,552` Entries)** | Search and grant official feats, fighting styles, Honour Mode legendary passives, and character passives. |
| **Searchable Panel** | **Spells & Effects (`767` Entries)** | Search and apply combat buffs, Patch 8 spells, Honour Mode spells, and dice or temporary effects. |
| **Searchable Panel** | **Class & Subclass Resources (`53` Types)** | Refill or unlock unlimited spell slots, Ki, Rage, Channel Divinity, and Patch 8 subclass charges. |
| **Movement & World** | **Jump Multiplier, 1000x Carry Weight, 29 Shapeshifts** | Jump `1x–1000x`, no fall damage, `1000x` carry capacity, 29 creature transforms, game speed, Fog of War toggle. |

---

## Installation and Usage

### Option 1 — Standalone Direct-Open Trainer
1. Download **`Baldur's Gate III Trainer.exe`** (`~370 KB`, EV code-signed) from the [Releases](../../releases) page.
2. Double-click to open — no multi-step installer wizard; first launch initializes the isolated runtime automatically.
3. Launch *Baldur's Gate 3* (DirectX 11 or Vulkan) and load into your save before using Gold, XP, Item Spawner, or Romance/Passive panels.

### Option 2 — Hexinton Mod Desktop App
1. Download the **[Baldur's Gate 3 Trainer on Hexinton Mod](https://hexinton.com/mods/b6d3c39e-efb2-4071-baa7-dc23081dd0ba)** for automatic Patch 8+ updates and access to all supported PC games.

---

## Documentation

Detailed Patch 8 feature guides and troubleshooting hosted directly in this repository:

- [Patch 8 Searchable Panels, Smart Dice & Romance Editor Guide](docs/patch-8-panels-and-dice.md) — Breakdown of Smart Dice modes, Party-Only combat toggles, the 824-item & custom UUID spawner, 1,552 Feats/Passives, 767 Spells/Effects, and Romance Flag controls.
- [Troubleshooting & Save Rescue Guide](docs/troubleshooting.md) — DX11 vs. Vulkan notes, standalone launch tips, and fixing stuck dialogues or broken combat states.
- [Changelog](CHANGELOG.md) — Patch 8 release notes and updates.

---

## Frequently Asked Questions

### Does this Baldur's Gate 3 trainer work with Patch 8 Hotfix 3 on both DX11 and Vulkan?
Yes. Verified on Steam `v4.1.1.6848561` (Patch 8 Hotfix 3) under both DirectX 11 and Vulkan renderers.

### Does Party Invulnerability also make enemies invincible?
No. Both **Party Invulnerability** and **Party Unlimited Movement** specifically target your active party members only.

### Can I edit companion romance flags and approval without corrupting my save?
Yes — the built-in **Companion Romance & Flags Panel** modifies approval, dating/partnered flags, and breakup locks cleanly. Keep a manual save before editing story flags just in case you want to roll back a branch.

---

## Package Source Code

This repository includes the full trainer package source code (`baldursgate3.console`) — Lua runtime hooks, native memory mods, Patch 8 data tables, 6 custom HTML/JS panels, 6-locale i18n bundles, and smoke tests:

- **Package Manifest & Definition:** [`packages/baldursgate3.console/package.json`](packages/baldursgate3.console/package.json) | [`packages/baldurs-gate-3.studio/manifest.json`](packages/baldurs-gate-3.studio/manifest.json)
- **Lua Runtime & Native Mods:** [`packages/baldursgate3.console/lua/main.lua`](packages/baldursgate3.console/lua/main.lua), [`lua/game.lua`](packages/baldursgate3.console/lua/game.lua), [`lua/bridge.lua`](packages/baldursgate3.console/lua/bridge.lua), [`lua/native_mods.lua`](packages/baldursgate3.console/lua/native_mods.lua)
- **Custom Surface Frontends (HTML/JS):** [`frontend/items/`](packages/baldursgate3.console/frontend/items/index.html), [`frontend/passives/`](packages/baldursgate3.console/frontend/passives/index.html), [`frontend/effects/`](packages/baldursgate3.console/frontend/effects/index.html), [`frontend/resources/`](packages/baldursgate3.console/frontend/resources/index.html), [`frontend/romance/`](packages/baldursgate3.console/frontend/romance/index.html), [`frontend/console/`](packages/baldursgate3.console/frontend/console/index.html)
- **Smoke Tests:** [`packages/baldursgate3.console/tests/smoke.lua`](packages/baldursgate3.console/tests/smoke.lua)
