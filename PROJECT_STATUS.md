# Engine project status

## Team infrastructure · 2026-12-26 · Local candidate

See [TEAM.md](TEAM.md) for current setup and verification. The Windows FMOD build, dual-profile startup, native package reader, invalid-input suite and disposable worktree tests have run locally. Captain and Cook remain compiled classes. Their starting settings now come from separate class definitions when the package is enabled.

The 0.5.0 worktrees include Lua 5.4, separate ability files and full runtime paths. PhysFS opened the launch inventory and read synthetic files across the runtime subdirectories. Local tests exercised all three events in the native reader, plus the Windows FMOD build, both launch profiles and preview packaging. Startup alone does not verify gameplay.

Outstanding checks include onboarding on another machine, actual class play, save/reload, paired multiplayer sessions and hosted CI. Repository rules, team invitations and publishing are separate administrator actions.

## Earlier test records

The development payload now enables full-floor Magic Mapping scrolls. Disposable deployment tests passed. In-game and multiplayer behavior still need verification.

## 2026-12-23 | Windows onboarding audit

Follow [SETUP.md](SETUP.md) from the common parent directory. All active Windows tools now have source files in this checkout. The audit tested a separate workspace made from Git-visible sources in a path containing spaces. It used the existing VS toolchain, Steam files and FMOD SDK on the reference PC.

- Verified SHA-256 for all 15 public inputs, built x64 Release, repeated setup from cache, and verified both the normal FMOD and silent profiles. Each launcher reached the main loop. The silent profile contained no gameplay modifier.
- Checked automatic Steam discovery, explicit Steam and FMOD overrides, an alternate library with a simulated Steam manifest and rejection of a damaged cached archive.
- The FMOD game selected an audio device. An isolated solo quickstart loaded start.lmp and logged a successful read of the native modifier. Test-Content confirmed the deployed bytes matched the test file. The development baseline restores `global_xp_award_percent` to `100` for normal XP (1×).
- Outstanding checks include a second machine, first-time optional WinGet installation, audible playback on the target machine and measured XP awards. The original XP experiment used the stock engine.

### Local files and their sources

| Local file or directory in BaronyDev | Maintained source or replacement in Barony |
|---|---|
| Build.ps1, Sync.ps1, Launch.ps1 | Exact templates in scripts/windows/entrypoints forward to scripts/Build.ps1, scripts/Sync.ps1 and scripts/Launch-Content.ps1. |
| compat.hpp and windows.cmake | The build now uses scripts/windows/compat.hpp and scripts/windows/windows.cmake directly. |
| Previously assembled headers, libraries and tools | scripts/windows/dependencies.json and scripts/windows/Install-Dependencies.ps1 reproduce the inputs locally. |
| fallback-scripts and content-staging/Launch-before-main-content.ps1 | Historical backups only. Use the maintained setup and launcher with -Fallback for silent operation and -Vanilla for an FMOD comparison. |

The original machine-specific Build and Sync shortcuts are backed up locally under
`content-staging/pre-onboarding-shortcuts-20261223`. No backup, runtime, installed
SDK or cache is needed from another developer. Existing upstream files already
tracked by Git stay tracked. Check the actual pending file list before sharing.

## 2026-12-23 | Main game integration

The default FMOD launcher installs the enabled Barony-Content/game payload
directly under runtime-fmod. Use **Play Game**. Release 0.2.0-poc.1 targets
Barony v5.0.2 at 962a5ce3. The manifest enables the XP experiment. The native JSON sets the percentage.

- The standard launcher installed the native file, initialized FMOD and reached the main loop. The -Vanilla launch removed the managed file. Default content was restored afterward.
- A fresh runtime copy without mods or previous settings used the normal single-player quickstart. It read `.//data/gameplaymodifiers.json` and loaded start.lmp at 19:05:02. Local evidence is under BaronyDev/content-staging/main-game-001.
- Test-Content verified the file against the source. Its disposable fixture also changed the percentage, checked invalid inputs and local edits, and exercised disable and removal. Controlled XP measurement and multiplayer remain open.
- Barony still marks the run as customized and disables achievements when the gameplay modifiers file is active. No C++ changes or changes to achievement eligibility were made.

After starting a **new Play Game session**, verify the active deployment from this repository.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Test-Content.ps1 -Log ..\BaronyDev\runtime-fmod\log.txt
```

Check a fresh log, since the test uses the last successful gameplay modifier read. See [architecture](ARCHITECTURE.md), [limitations](KNOWN_ISSUES.md) and [roadmap](ROADMAP.md).

## Historical local mod proof, superseded by main game integration

| Check | Result |
|---|---|
| FMOD build | Existing Release executable launched. FMOD selected an output device and reached the main loop. |
| Deployment | Validated, staged and installed under runtime-fmod/mods/Overhaul. Repeat deployment was a no-op. |
| Mod recognition | In a separate copy of this runtime, Local Mods listed /mods/Overhaul/ at load order 1, one mod loaded, achievements disabled. |
| Activation | The test log reported successful reads of the deployed gameplaymodifiers.json at 18:50:18 and 18:50:46, including the start map. |
| Payload | Exact source and deployed bytes matched. The parser reads integer 200 and the XP calculation uses percentage divided by 100. |
| Removal | Tested twice in runtime-fmod. No active Overhaul directory or base gameplaymodifiers.json remained. The silent fallback was untouched. |
| Control | After removal, a fresh full runtime copy reached start.lmp without a modifier read and exited cleanly. |
| Integrity | Before and after, 13,982 Steam files had identical path, timestamp and SHA-256 records. The FMOD build, runtime executable and silent fallback retained their hashes and timestamps. |
| Outstanding | Controlled XP comparison and multiplayer tests. |
