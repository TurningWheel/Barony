# Set up Barony on Windows

Use this guide for the Windows x64 development game and its sibling content checkout. Use Barony v5.0.2 (Steam app 371970, reference build 22630456). Get both repositories from the project owner at matching revisions. Begin in their **parent directory** in 64-bit Windows PowerShell 5.1.

## 1. Prepare your machine

- Install VS Code with its `code` command on PATH for automatic workspace opening. Install the workspace recommendations when prompted.
- Use Windows 10 or 11 x64 with Git for Windows, `curl.exe`, `tar.exe` and `robocopy.exe`. If Git is missing, run `winget.exe install --id Git.Git --exact --source winget` and reopen PowerShell. Confirm access to both project repositories through your own Git account.
- Install [Barony from Steam](https://store.steampowered.com/app/371970/Barony/) using your own purchase. Let Steam finish downloading. Check game version 5.0.2 for the verified setup. A different build needs a compatibility check. Close the game before setup. The scripts only read the purchased installation.
- For audio, sign in to [FMOD downloads](https://www.fmod.com/download) and install **FMOD Studio API for Windows 2.02.14**. Select the programmer API package. The Studio authoring application alone lacks the required Core SDK. Keep the SDK outside both clones. If unavailable, see the silent profile below.
- Use Visual Studio **2026** with [Desktop development with C++](https://learn.microsoft.com/en-us/visualstudio/install/workload-component-id-vs-community?view=vs-2026), MSVC x64/x86 tools, C++ CMake tools for Windows and a Windows 10 or 11 SDK. Install manually or add `-InstallTools` to setup to request Community via WinGet if VS 2026 is absent. Review installer prompts. If VS is already installed, use Visual Studio Installer → Modify for missing components. Restart Windows if requested, then rerun setup.
- The reference machine uses Community 2026, MSVC 14.52, MSBuild 18, SDK 10.0.26100.0 and bundled CMake 4.3.1. The scripts locate these through `vswhere` and require the [Visual Studio 18 2026 generator](https://cmake.org/cmake/help/latest/generator/Visual%20Studio%2018%202026.html). No global CMake installation or developer command prompt is needed.

## 2. Clone both repositories together

Choose a short writable local path outside the Steam library. Keep these folder names. Paths with spaces work. Skip the clone commands for existing checkouts.

```powershell
$workspace = Join-Path $HOME 'Dev'
New-Item -ItemType Directory -Force -Path $workspace | Out-Null
Set-Location -LiteralPath $workspace
git clone https://github.com/izimar/Barony.git Barony
$contentUrl = Read-Host 'Paste the private HTTPS clone URL supplied by the project owner'
git clone -- $contentUrl Barony-Content
```

```text
<workspace>\
  Barony\           Engine, setup, build, launch and content tools
  Barony-Content\   Authored JSON, Lua and project documentation
  BaronyDev\        Created locally by setup. Keep this outside Git.
```

## 3. Create the worktrees and build

Use this procedure once both stable branches include the paired tooling. Before rollout, reviewers with access to the matching infrastructure tips can use the extra-worktree procedure in TEAM.md with those verified bases. Open the resulting workspace directly and use **Barony Setup**. Wait for both stable branches to include the tools before using **Barony New feature** from stable.

After both repositories contain the paired changes, run from the parent folder of the stable clones. First-time setup downloads pinned dependencies, builds the FMOD profile and prepares a private runtime using your Steam assets.

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Barony\scripts\Start-Team.ps1 -Setup -Open
Set-Location .\BaronyDev\source
~~~

Setup checks the paired guides and content, verifies the prepared runtime and opens **Barony/Barony.code-workspace**. If VS Code is unavailable, open that file manually. Confirm Explorer shows **Engine** and **Content**. Use **Terminal > Run Task > Barony Check updates** before starting work. Reopen this workspace each day or rerun Start-Team from the stable parent with just `-Open`. Running Start-Team again reuses linked worktrees without switching branches. For a custom Steam or FMOD path, offline setup, silent fallback or tool installation, omit `-Setup` first, enter `BaronyDev\source` and run the appropriate command below.

**All remaining paths in this guide are relative to BaronyDev\source**, except commands explicitly run from the engine folder. The generated `BaronyDev` directory inside it is separate from older installations. Close the game before any build or runtime update.

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Barony\scripts\Setup.ps1 -SteamPath 'D:\My Games\steamapps\common\Barony' -FmodRoot 'E:\Tools\FMOD Studio API Windows'
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Barony\scripts\Setup.ps1 -Fallback
~~~

Supply only the overrides you need. Paths resolve in command-line, environment (`BARONY_STEAM_PATH` or `FMOD_DIR`), `BaronyDev\setup.local.json` and discovery order. Use the game folder containing `barony.exe` and the FMOD folder containing `api\core`. Explicit setup overrides persist locally. Use `-InstallTools` if needed. Avoid parallel profile builds because CMake generates `Barony\src\Config.hpp`.

## 4. Verify the installation

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Barony\scripts\Test-Setup.ps1 -Prepared
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Barony\scripts\Team.ps1 Native
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Barony\scripts\Team.ps1 Smoke
~~~

For the silent build use only the first command with `-Fallback`. For FMOD, run **Barony Launch** from VS Code, listen for sound and try **Play Game** with a fresh character. Use [TEAM.md](TEAM.md) for editing, branching, testing and packaging.

## Everyday workflow

- Run `.\BaronyDev\Launch.ps1` to play. Add `-Build` after C++ changes. Use `-Vanilla` to omit the package for one run or `-Fallback` for a prepared silent profile.
- Edit the matching file in `Barony-Content\definitions\classes` for class settings. Adjust optional Magic Mapping radii in `Barony-Content\definitions\items\scrolls\scroll_magicmapping.json`. A zero base radius reveals the whole floor for uncursed and blessed scrolls. Omit both radii for the 16 and 8 tile defaults.
- Check `.\Barony\scripts\Team.ps1 Test` and relaunch after edits. The launcher mounts the validated package directly. To opt out persistently set `enabled` to false. The manifest and inputs still have to validate. A direct executable launch lacks the launcher's environment.
- Use `.\Barony\scripts\Test-Content.ps1 -Log .\BaronyDev\runtime-fmod\log.txt` to verify package selection. Both FMOD modes share development saves. Loading the package affects custom conduct and achievements. The package leaves XP rules unchanged.
- To add an ability, use **Barony New ability** and review the generated JSON and Lua together. Run **Barony Test** and **Barony Test native loader**, then relaunch. See the private Content folder’s `docs/ABILITIES.md`.

## What setup downloads and generates

[dependencies.json](scripts/windows/dependencies.json) pins six dependency archives, the [Lua 5.4.9 source archive](https://www.lua.org/ftp/) and nine individual headers with SHA-256 hashes. CMake builds the pinned Lua core into the game and test program. A separate Lua installation is unnecessary. Include [the Lua license](LUA-LICENSE.md) with redistributed engine builds. Setup downloads SDL2 2.32.10, SDL2_image 2.8.8, SDL2_net 2.2.0, SDL2_ttf 2.24.0, GLEW 2.2.0, RapidJSON, dirent, Khronos headers, PhysFS 3.0.2, libpng 1.6.44 and zlib 1.3.1 headers. MSVC `dumpbin` and `lib` generate x64 import libraries from your own PhysFS, libpng and zlib DLL exports. The Steam executable is never copied into the development game.

- `BaronyDev\downloads` holds the verified cache. Preload it with `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Barony\scripts\windows\Install-Dependencies.ps1 -DownloadOnly`. Then `Setup.ps1 -Offline` uses local packages. Offline mode still requires installed tools, game data and the selected SDK. A cache mismatch stops installation. Move the reported file aside and retry online after checking the source.
- `BaronyDev\deps` holds assembled headers, libraries and SDL binaries. `build-fmod\Release` receives the executable and matching FMOD DLL. `build-fmod.log` records compilation output. `runtime-fmod` contains selected purchased assets, DLLs and separate development saves, settings and logs. `content-staging` holds receipts and rollback copies.
- Setup syncs missing assets. After a compatible Steam update, back up any local asset edits, then use `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\BaronyDev\Sync.ps1` to refresh selected files. This can replace local asset edits and leaves stale files in place. It excludes saves, mods and the legacy gameplay override. Rerun setup if DLL exports changed. Check compatibility first if Steam updated to another game version.
- The profile disables Steamworks, Epic Online Services, PlayFab, Opus, Theora, CURL, OpenAL and the editor. See [known issues](KNOWN_ISSUES.md) for remaining differences.

### Voxel Studio and the Uruk-hai test room

After preparing the normal Windows FMOD profile, run these commands from the engine checkout.
The script compiles the local editor with the Windows .NET Framework 4.x C# compiler.

```powershell
.\scripts\VoxelStudio.ps1 -Test
.\scripts\VoxelStudio.ps1
```

Drag either view to rotate both models. Use the wheel to zoom. The left goblin comes
from `BaronyDev/runtime-fmod` and is read-only. Choose a part and isolate it, or
click a visible face on the right. Add places a cell against that face within the
original grid. Right-click samples color. Editing a swatch recolors all cells using
it on the selected part. Each part has 16 editable colors. Ctrl+Z undoes an edit
and Ctrl+S saves. Alternate heads, torsos, legs and bent arms have separate files.

Save writes 12 native slab files to `BaronyDev/VoxelStudio/UrukHai`. Copy this
folder to keep a version. Missing files are generated from `scripts/voxel/Slab.cs`.
The fixed project uses goblin dimensions. The comparison view approximates the
standing pose and lighting. Keep its local comparison image private as it shows
the purchased reference model.

Close the previous test game and click **Save + play test**. The first run copies
selected assets from the Steam installation and subsequent runs replace the 12
goblin parts, game executable, FMOD DLL and test map in `BaronyDev/runtime-voxel`.
Keep edits in the project folder. The test uses a separate FMOD quick-start game
and a custom map with an unequipped goblin on a small platform. Barony flags
the room as modded. The creature can occasionally spawn asleep. Stock equipment
in normal dungeons may cover the helmet or replace the torso.

Use `-Play` to launch the room, `-Deploy` to stage without launching, or
`-Restore` to copy the reference goblin back into the test runtime. Use
`-SteamPath` with the purchased game directory if discovery fails on first use.
These commands leave Steam, existing development runtimes and the content manifest
untouched. Close the editor before rebuilding it after a source change.

### Fell Beast and cockatrice test room

Use the Voxel Studio prerequisites above. Add `-FellBeast` to select the
cockatrice project. Omitting it selects the goblin project.

```powershell
.\scripts\VoxelStudio.ps1 -FellBeast -Test
.\scripts\VoxelStudio.ps1 -FellBeast
.\scripts\VoxelStudio.ps1 -FellBeast -Play
```

The editor is `BaronyDev/VoxelStudio/FellBeastStudio.exe`. Keep its filename
because it selects the project. Back up `BaronyDev/VoxelStudio/FellBeast`
to preserve custom edits to all eight parts. Isolate individual parts or use
**Sweep wings back** and **Hide wings** to inspect the body. Saves update
`FellBeastViews.png` and `FellBeastComparison.png` in the editor directory.

**Save + play test** launches a friendly cockatrice in `fellbeast.lmp`.
The two rooms share `runtime-voxel`. Close the test game before switching
rooms. The normal cockatrice still uses its original AI, sounds, attacks
and collision bounds. The mesh extends beyond those bounds. Use
`-FellBeast -Restore` to restore only the cockatrice model files from the
reference runtime. This does not change saved work in the editor.

### Dwarf merchant and guard

Run `.\scripts\VoxelStudio.ps1 -Dwarves` to open the merchant editor. **Open guard**
opens a second window for the armored automaton. Keep the executable name
`DwarfStudio.exe`. Save edits in both windows before testing. The two independent
projects live in `BaronyDev/VoxelStudio/DwarfMerchant` and `DwarfGuard`.

The base dwarves wear plain cloth. Their swept hair and beard are part of the
head mesh. The editor saves `DwarfHeights.png` beside its executable when both
sets are available. This front view compares the standing meshes to the
standard gnome on a common ground line using the game's two-to-one conversion
for positions and focal offsets. It measures visible geometry, not collision.

Close the previous test game and click **Save + play test** or run
`.\scripts\VoxelStudio.ps1 -Dwarves -Play`. The shared room `dwarves.lmp` starts
both creatures friendly. The launcher stages six merchant and nine guard parts,
including the alternate automaton head and both bent arms. It also handles
existing shopkeeper overrides in the merry and scarony themes. Shared human arms,
player skins and equipment models stay unchanged. Equipped gear can obscure
the reskin. Use `-Dwarves -Test` for both editor checks and `-Dwarves -Restore`
to restore the normal and seasonal models from the FMOD reference runtime.

### Optional Steamworks multiplayer build

Close Barony first. This profile uses the FMOD prerequisites above, Steamworks SDK 1.65
and Native File Dialog release_116. Build NFD from nfd_common.c and nfd_win.cpp
as an x64 Release static library with /MT. Place nfd.lib in BaronyDev/deps/lib
and nfd.h in BaronyDev/deps/include. Keep the SDK outside both repositories.
From the engine checkout, adjust the SDK folder as needed.

```powershell
.\scripts\Build.ps1 -SteamworksSdk ..\BaronyDev\steam165\sdk
.\scripts\Sync.ps1 -Steamworks
Push-Location ..\BaronyDev\runtime-steam
try { Start-Process .\barony.exe -WorkingDirectory $PWD.Path } finally { Pop-Location }
```

Sync refreshes the executable, DLLs, Steam app ID and selected purchased assets.
Keep Steam running. This profile does not deploy gameplay modifiers. Steam account
statistics and achievements can still be shared with the purchased game.

## Troubleshooting and boundaries

- For an incomplete VS workload, use the installer to add C++, CMake and SDK components. Run builds under the desktop user if a restricted environment blocks MSBuild FileTracker. If a checkout moved or CMake cached a different toolchain, preserve the old build folder under a different name and rerun setup.
- If startup fails, inspect `log.txt` and `log.previous.txt` in the selected runtime. Check that an audio output device is available. Always use the development launcher and its own working directory.
- If deployment detects an unmanaged file or local edits, preserve that file and inspect `BaronyDev\content-staging\runtime-fmod-gameplaymodifiers.sha256` and the latest `game-*` backup. Never overwrite unknown data to bypass the check.
- Keep the purchased installation, SDKs, generated data, credentials, local settings, logs and builds outside Git. Never force-add ignored paths. Inspect both working trees before sharing. Only reviewed sources and authored inputs belong in the repositories.
