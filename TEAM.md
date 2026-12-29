# Barony team handbook

## Open the right checkout
Start with the engine's [Windows setup guide](https://github.com/izimar/Barony/blob/master/SETUP.md) and the matching content revision. Open **BaronyDev/source/Barony/Barony.code-workspace**. In VS Code use **Terminal → Run Task**. The Engine and Content folders are Git worktrees. Each has its own files and branch but shares history with its stable checkout.

| Relative to the directory holding both clones | Purpose |
|---|---|
| `Barony` and `Barony-Content` | Stable checkouts on `master` and `main`. Keep them clean. |
| `BaronyDev/source/Barony` | Engine C++, build tools, automation and tests |
| `BaronyDev/source/Barony-Content` | Private definitions, schemas, balance and original assets |
| `BaronyDev/source/BaronyDev` | Generated dependencies, builds, runtime, logs, packages and local saves |

The nested runtime keeps older installations separate and preserves the sibling paths used by the Windows tools. The outer launch shortcuts still target the older installation. Use the workspace tasks for this project.

## One workspace per contributor
Once both stable clones contain the paired tools, install the prerequisites in SETUP.md and run this from the clones' parent directory in Windows PowerShell.

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Barony\scripts\Start-Team.ps1 -Setup -Open
~~~

This creates missing worktrees, runs team checks, builds and verifies the isolated FMOD runtime, then opens VS Code. Use **File > Open Workspace from File** with the printed path if needed. On later days reopen the workspace or use just `-Open`. Existing branches and edits stay in place. Keep `tooling/onboarding` local and start a unique topic before editing.

For parallel tasks or a busy workspace, run `git worktree add -b <topic> <path> <verified-base>` once per repository from its stable clone. Choose a fresh short parent and sibling paths `<parent>/BaronyDev/source/Barony` and `<parent>/BaronyDev/source/Barony-Content`. Use the same topic and each repository's matching base. Check both with `git worktree list`, open that pair's workspace and run **Barony Setup** there before playtesting. Each pair gets its own runtime. Keep infrastructure reviews separate from gameplay and art.

## Working with AI
The project owner approves Claude Code, OpenAI Codex, GitHub Copilot and Gemini CLI for work on both Barony and Barony-Content. Use your authorized contributor account, stay within your repository permissions and check that your account settings are suitable for private work. Protect credentials, proprietary assets and private information. Obtain project owner approval before using another AI service. If approval is unclear, open just the public Engine worktree and keep private files, logs and review details out of the session. Every developer is responsible for the code their assistant produces. Start each task by giving the assistant the issue, acceptance checks and files you own. Ask it to name the active branches, intended files and validation plan. If the tool skips project instructions, provide the authorized guides manually before giving it work.

**AGENTS.md** is the shared policy. Tools that support AGENTS.md can read it directly. Claude Code and Gemini CLI have small import files. GitHub Copilot has a generated copy. Other tools can read AGENTS.md and TEAM.md directly. Personal preferences must respect the team's privacy, scope and review rules. Never paste private logs or content into public issues or unapproved AI services.

Use one working directory per active agent and a distinct branch per task. For example, one developer can own a Cook ability, another a scroll and a third the engine hook. Agree on the event and return values before editing. Assign one owner to shared contracts such as the manifest, event names, loader and schemas. Review both sides of a conflict with the other owner. Test the combined result, including changes Git merged automatically.

To revise shared instructions, review matching edits to AGENTS.md and TEAM.md in both worktrees. From the engine run `.\scripts\Test-AgentGuidance.ps1 -Refresh` to regenerate the three assistant files, then `.\scripts\Team.ps1 Test`. Check the generated diff and include it in the same review. Refresh never copies the private policy into the public engine. A standalone engine checkout can run `.\scripts\Test-AgentGuidance.ps1 -EngineOnly`. These checks detect file drift. Each reviewer still checks that the work follows the instructions.

## A normal change
1. Pick an issue. Record the owner, expected outcome, acceptance checks and dependencies. Move it through Ready, In progress, Review, Testing and Done.
2. Run **Barony Check updates** and **Barony Status**. Check fetches each stable tip and reports ahead/behind counts and potential path overlaps, including staged, unstaged and untracked files. Review GitHub branches and PRs for shared contracts. Retry unavailable checks before integration. Save and review local work first. Run **Barony New feature** and select Engine, Content or Both. The helper fetches the stable tip for each selected repository and creates a branch. Use a short name such as `feature/cook-balance`, `fix/rally`, `tooling/setup`, `refactor/loader`, `docs/playtest` or `hotfix/startup`.
3. Edit the smallest relevant files. Update affected documentation. Run **Barony Test**. Rebuild after C++ changes. Restart after JSON or Lua edits. Choose **Play Game** and use new characters. The FMOD profiles share development saves.
4. Review `git diff`, `git diff --cached` and `git status --short` in each changed folder. Repeat the update check. Have the assistant draft commit messages and PR descriptions with verification, risks and rollback. With explicit authorization for each action, stage reviewed paths, commit, push and open a pull request (PR) against the corresponding stable branch. Keep private data, assets, links and logs out of public reviews. Put cross-repository details in the private PR.
5. Have the assistant review the full PR diff, resolve conflicts and run applicable validation, build and multiplayer compatibility checks. Address review comments and repeat affected checks after edits. Verify required CI passes on the final revision.
6. Before approval, the assistant reports significant risks, unverified behavior, test results and rollback steps. After reviewing the report, you may approve your own changes and squash merge the PR where repository rules permit. Explicitly authorize the assistant if it will perform the merge. Independent developer review is optional and encouraged for complex changes.
7. Start the next feature from the latest stable tip. After a squash, the old topic may have diverged. Leave it intact and create a new branch.

**Barony Update** fetches the stable tip and fast-forwards clean development branches where possible. It leaves stable checkouts untouched. Both branches are checked before switching. Git operations run sequentially, so inspect both statuses after an interruption. `Sync.ps1` refreshes purchased game assets only.

## Commands
Run from the development engine in 64-bit Windows PowerShell. If execution policy blocks a script, invoke `powershell.exe -NoProfile -ExecutionPolicy Bypass -File` followed by the script and its arguments. The VS Code tasks already use this form.

~~~powershell
.\scripts\Team.ps1 Check
.\scripts\Team.ps1 Status
.\scripts\Team.ps1 Paths
.\scripts\Team.ps1 Doctor
.\scripts\Team.ps1 Feature -Name feature/example -Project Barony-Content
.\scripts\Team.ps1 Test
.\scripts\Team.ps1 Native
.\scripts\Launch-Content.ps1 -Build
.\scripts\Launch-Content.ps1 -Vanilla
.\scripts\Team.ps1 Smoke
~~~

Omit `-Project` for paired work. Close the game between launches. **Native** compiles the exact C++ reader and tests it without starting the game. **Smoke** starts and closes two hidden FMOD games, checking the main loop, audio device, package marker and successful read. For debugging, start the game and attach the workspace debugger to the development executable.

## Adding gameplay
Start with the private `docs/CONTENT_LAYOUT.md`, `docs/ABILITIES.md` and `CAPABILITIES.md`. **Barony Content paths** lists every file in the launch inventory. **Barony New ability** creates the definition and Lua script together. Choose the event, class and numeric power. The tool mirrors class-specific paths under `definitions/abilities/` and `lua/abilities/`. The `all` target uses `shared/`. Review the result before launching. **Barony Status** lists the active bindings and warns about unused definitions and scripts. **Barony Test** checks file structure and references. **Barony Test native loader** runs Lua preflight and synthetic event tests. Use both for a content PR.

An existing event and effect can ship through a private content PR alone. New inputs, targets, persistent state, class or spell IDs and network behavior may also need an engine PR. A new data category is available to Lua by reference. It has no implicit gameplay effect.

## Compatibility and release
The FMOD launcher validates schema 5 and API 3, retires managed legacy overrides and mounts the package at `/content` and `game/` at `/`. The loader indexes the full paths of definitions, Lua scripts, patch data and native game files. **Barony Test native loader** verifies the inventory by opening each file through PhysFS and probing runtime directories using disposable files. It applies registered class and item settings and checks ability bindings before publishing a snapshot. Keep the package unchanged during play.

`-Vanilla` omits the package while retaining the modified engine, compiled classes and original year-round assets. The team build uses a separate lobby protocol even in this mode. Use matching team builds and launch modes. Compare both engine revisions and package SHA-256 values with **Barony Status**. Lobby protocol 3 checks a digest covering the manifest, definitions, scripts, patch data and native overlay. Text line endings are normalized and binary files are hashed as-is. It does not cover other mods, purchased data or the executable. A new team build may require a protocol bump. No save migration is provided.

For a paired change, verify both worktrees locally. Public CI runs synthetic tests only. The private workflow pins an exact public engine commit in ENGINE_REVISION. For paired changes, review and push the public feature commit first. Update the pin in the private workflow to that exact SHA and test the pair. Before merging content, land the engine, update the pin to its reviewed master commit if the SHA changed, then rerun the private checks. Coordinate both merges before team rollout. Apply the same AI review, reporting and approval steps to both PRs, including any final pin change. Admins manage repository protections separately.

Use `.\scripts\Package.ps1 -Preview` for a local content snapshot. Without `-Preview` both repositories must be clean. Check `build-info.json` for the two revisions and file hashes, then test the extracted directory with `.\scripts\Launch-Content.ps1 -ContentRoot <folder>`. Packaging runs native validation and remains local. Review original asset ownership before opting game files into Git. Keep purchased assets outside the content checkout. For release, test fresh installs, XP, mapping, both classes, save/reload and matching and mismatched peers. Record known issues and tag the tested pair with approval. Roll back both revisions together in clean worktrees and rebuild. Back up saves first.
