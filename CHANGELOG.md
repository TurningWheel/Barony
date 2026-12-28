# Engine integration changelog

## 0.5.0 · Unreleased

- Separated class loadouts from class-owned ability settings. Moved Lua bindings into matching owner folders and grouped schemas by subject.
- Added full path lookup, JSON patch inputs by reference, a VS Code path listing and native checks covering all runtime directories. Pair schema 5 with engine API 3. Lobby protocol 2 is unchanged.

## 0.4.0 · Unreleased

- Added automatic definition and script discovery, Lua abilities, native validation, a VS Code creation task and a runtime inventory for packages and lobby checks.
- Moved Magic Mapping into the item category and ration duration into an ability. Use matching schema 4, API 2 and protocol 2 builds.

## 0.3.0 · Unreleased

- Removed the team XP override. Normal and challenge XP rules remain active.
- Added shared worktree setup, VS Code tasks, AI instructions and automated checks.
- Introduced schema 3 and engine API 1 with a direct package mount and class definitions for Captain and Cook.
- Enabled original assets year-round and added a team lobby version and package comparison. Use matching builds and profiles.

## Unreleased | 2026-12-23

- Added optional Magic Mapping scroll radii to the gameplay manager and content validator.

- Added [Windows setup](SETUP.md), pinned public dependencies, portable MSVC build files, profile checks and repository versions of the local shortcuts. Verified both profiles in a disposable workspace.
- The standard launcher now installs enabled content directly into the development game before Play Game. Added -Vanilla, local edit protection and a native log check. This supersedes menu-based mod activation.
- Added Validate-Content.ps1, Deploy-Content.ps1, Launch-Content.ps1 and Test-Content.ps1 under scripts/ and narrow Git exceptions for them.
- Documented the two repositories, loader audit, test results, rollback and unfinished work.
- Verified a separate content-only XP experiment with the existing FMOD executable. The content experiment required no gameplay source changes.
