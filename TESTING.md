# Team release checks

Run from the engine development worktree. Use the private PR to record both revisions, the output of **Barony Status**, the Windows and Steam build, a tester and any exceptions. Keep save files and logs local.

## Repeatable checks

| Test | Expected result |
|---|---|
| `scripts/Test-Worktrees.ps1` | Two disposable local clones can initialize twice. A dirty checkout blocks a paired switch. Both stable branches stay unchanged. |
| `scripts/Test-AgentGuidance.ps1` | The two policies and handbooks match. Missing or stale assistant entry points fail validation. |
| `scripts/Team.ps1 Test` | Instructions agree, PowerShell parses, valid data passes and bad definitions, unknown fields, inconsistent API and unsafe replacements fail. |
| `scripts/Build.ps1`, then `scripts/Team.ps1 Native` | The production reader compiles. Synthetic package tests, the lobby comparison and the enabled local package pass. |
| `scripts/Team.ps1 Smoke` | The launcher opens and closes two hidden games, checks the main loop and audio, and finds the expected package in the normal run. |
| `scripts/Test-Setup.ps1 -Prepared` | The selected executable, DLLs, shortcuts and sample runtime files match their sources. |
| `scripts/Package.ps1 -Preview` | Extract the ZIP outside Git. Compare every runtime path with **Barony Content paths** and verify build-info.json. Run Launch-Content.ps1 with -ContentRoot pointing to the extracted folder. |

## Playtest on fresh save slots

1. Launch the compiled baseline and the enabled package separately. Confirm ordinary art, music, maps and menu behavior. Confirm the holiday toggle is absent. Verify an existing class such as Warrior still starts with its usual loadout.
2. Start a Cook. Compare HP, MP, attributes, skills, frying pans, food scrolls and juice with the definition. Check required fuel, ingredients and buff duration. In a disposable extracted copy, test 0 and 100 percent double-buff outcomes with eligible food.
3. Start a Captain. Check equipment, hotbar, supplies, leadership, Rally cost, duration, armor, mana timing and Presence with a nearby ally. Change one allowed weapon and one numeric setting in a disposable package. Confirm the next launch updates the preview and loadout.
4. Verify normal and challenge XP with and without the package using equivalent solo encounters. Check floor coverage for regular and blessed Magic Mapping scrolls and the cursed behavior. Record rounding, level changes and other effects.
5. Save and reload both new classes, then change floors. Compare identity, inventory, hotbar and stats. Use backups for older saves. Do not overwrite a player's only copy.
6. Use two separate installations on matching builds and packages without third-party mods. Check both directions of a direct-IP join, level changes, Rally replication and Cook effects. Repeat after changing one valid value on one machine, then with one client using team vanilla. Both mismatches should be refused before a slot is assigned. Finally restore matching packages and reconnect.
7. Revert to the last tested pair in clean worktrees, rebuild, and verify that a backed-up save from that pair still loads. Never use a successful startup as evidence for gameplay or compatibility.

## GitHub rollout

The public workflow checks scripts, a silent Linux game build and synthetic native tests. The upstream SDK builds are manual because they need private credentials. The private workflow checks the paired approved engine and content. Keep private links, digests and build records in the private review. Require passing checks and a second reviewer where the repository plan supports it. Block force pushes and deletion of stable branches. Enable squash merges and retire merged topic branches after verification.
