# Baldur's Gate 3 Patch 8 Trainer Troubleshooting & Save Rescue

Setup tips and common fixes for running **`Baldur's Gate III Trainer.exe`** on Steam PC (Patch 8 Hotfix 3 / `v4.1.1.6848561`) under DirectX 11 and Vulkan.

---

## DirectX 11 vs. Vulkan Support

Both renderers (`bg3_dx11.exe` and `bg3.exe`) are supported automatically. If you switch renderers in the Larian Launcher, no extra configuration is required — simply load into your save and activate features normally.

---

## Wait Until Your Save Is Loaded

Always load past the main menu and wait until your party is standing in the world before running:
- **Gold / XP / Tadpoles / Inspiration** injections
- **Item Spawner (`824` items & Custom UUIDs)**
- **Feats & Passives**, **Spells & Effects**, and **Romance Flags** editors

Triggering character-targeted actions while on the title screen or a loading screen will have no active character pointer to write to.

---

## Fixing Stuck Dialogue or Broken Combat States

If an NPC conversation freezes your camera or a party member refuses to join turn-based combat (especially with Party Size > 4):
1. Open the **Party** category in the trainer.
2. Run **Force Stop Stuck Dialogue** or **Rescue Save State**.
3. Quicksave to a fresh slot once control returns.

---

## Standalone EXE First-Launch Behavior

`Baldur's Gate III Trainer.exe` (`~370 KB`) is an EV code-signed direct-open launcher with no multi-step setup wizard. On its very first launch, it pulls the isolated runtime files automatically so it can coexist cleanly with the full [Hexinton Mod](https://www.hexinton.com) desktop app without modifying your existing installation.

---

## Save File Location (Manual Backup)

Before bulk-editing companion romance flags or Honour Mode passives, back up your local Steam save folder:

```text
%LOCALAPPDATA%\Larian Studios\Baldur's Gate 3\PlayerProfiles\Public\Savegames\Story\
```

---

## Need Help or Want a Feature Added?

Join Discord: https://discord.gg/fpJQhEbtHB

Back to [README](../README.md) | [Patch 8 Panels & Smart Dice Guide](patch-8-panels-and-dice.md) | [Changelog](../CHANGELOG.md)
