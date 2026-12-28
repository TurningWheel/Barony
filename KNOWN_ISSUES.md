# Known engine and integration issues

- The team launcher reads a snapshot at startup. Restart after changes. Original game clients and older builds cannot join team lobbies, including in the team build's vanilla profile.
- The launcher's SHA-256 covers the manifest, definitions, scripts, patch data and recognized native overlay files. It cannot verify third-party mods, executable equivalence, saved characters or purchased files. Use [TEAM.md](TEAM.md) to compare revisions. A live multiplayer session and cross-version save behavior still need verification.

- Use [SETUP.md](SETUP.md) to create BaronyDev from both sibling checkouts. Each developer supplies a compatible Steam installation and, for the normal profile, FMOD Studio API Windows 2.02.14. Setup checks required files. Test-Content -Log checks the observed game version after starting a run.
- The reference tests used one Windows machine with an existing VS installation. First-time WinGet installation and the second developer’s machine still need confirmation. Existing CMake deprecation, PNG/ZLIB discovery and C++ compiler warnings remain.
- Launching the executable directly bypasses synchronization. Use the launcher after edits. There is no live reload. The normal Play Game path applies the validated package snapshot. Mounted third-party mods can mask it.
- The native gameplay modifier marks runs as customized, disables achievements and leaves normal challenge XP rules active. Use -Vanilla for a comparison without the file. It shares saves and settings.
- If an unmanaged runtime file or a missing receipt blocks deployment, preserve local work and inspect runtime-fmod/data/gameplaymodifiers.json and content-staging/runtime-fmod-gameplaymodifiers.sha256. Never overwrite an unrelated file to force a launch.
- An isolated control using only -datadir for base assets reported missing local language and compendium files. Use the normal complete runtime layout for comparisons. The full control succeeded.
- A prior modded run can leave save, configuration or achievement state. Removing the managed file does not rewrite those files or reverse XP already awarded. Keep experiments separate.
- Engine JSON readers have different merge and buffer limits. The validator checks paths, references and typed settings. Native preflight checks Lua syntax, sample results and nested JSON. No general schema or patch engine exists.
- Platform services, Opus and Theora are disabled in this profile. LAN and direct-IP content equivalence remain untested. Use reviewed Lua scripts. Preflight cannot cover all live contexts.
- Backups remain under BaronyDev/content-staging for review. After an interrupted swap inspect the latest game-* transaction before repeating deployment. Do not delete unrelated files.
