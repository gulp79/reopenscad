# ReOpenSCAD Portable for Windows x64

## Goal and operating model

Create a **Windows x64 portable ZIP** from your existing fork of [Matvey-Kuk/reopenscad](https://github.com/Matvey-Kuk/reopenscad), built by **GitHub Actions** rather than on the user's Windows machine. The ZIP should contain a native server executable, required web assets, a double-click launcher, and a private data directory. It should run without installing Rust, Docker, Node.js, or OpenSCAD on the target PC. Preserve the upstream application unchanged wherever possible and keep the fork easy to synchronize.

**Important:** This document is an implementation playbook, **not a claim that a tested Windows ZIP already exists**. The exact executable name, resource-loading behavior, current port, and MCP endpoint must be discovered in the checked-out commit. The upstream README and web README have shown different default ports (5173 and 5180); do not hard-code one without inspecting the actual server implementation. An application running in the browser can still leave browser cache/history outside the portable folder; address that explicitly in testing.

### Deliverable contract

Expected output: `ReOpenSCAD-Portable-Windows-x64.zip` (plus a SHA-256 checksum, ideally also included in the ZIP or as a separate workflow artifact). Suggested layout, subject to source inspection:

```text
ReOpenSCAD-Portable/
  Start-ReOpenSCAD.cmd
  Stop-ReOpenSCAD.cmd                 # Only if safe and necessary
  ReOpenSCAD.exe                     # Replace with actual binary name
  web/                               # Only assets actually required at runtime
  data/                              # Created on first launch
  README-PORTABLE.md
  BUILD-INFO.txt
```

**Acceptance criteria:**

- ZIP created by a manually triggered `workflow_dispatch` on `windows-latest`; no mandatory push build or automatic release.
- Fresh extraction into a path containing spaces; launch by double-click with no administrator rights or installed development tools.
- Browser UI works, an example `.scad` renders, an export succeeds, and the server's MCP endpoint responds as documented.
- All ReOpenSCAD workspace data remains under `data/`, survives restart, and is removed by deleting the extracted folder **after the process stops**.
- No registry changes, Windows services, scheduled tasks, global environment changes, or installation steps.
- Only loopback listening by default; no public network exposure.
- Upstream source changes avoided; any unavoidable change is isolated, justified, documented, and tested.

### Project hygiene and Git setup

Work from a local clone of **your fork**, not from upstream directly. Use your actual fork URL in place of `<YOUR-FORK-URL>`.

```bash
git clone <YOUR-FORK-URL>
cd reopenscad
git remote -v
git remote add upstream https://github.com/Matvey-Kuk/reopenscad.git  # Only if missing
git fetch upstream
git status --short
git switch -c feature/windows-portable
```

Keep `main` close to upstream. Develop packaging on `feature/windows-portable`, open a pull request to your fork's `main`, review the diff, and merge only after checks. Put `AGENTS.md` and this guide at the repository root. OpenCode recognizes **`AGENTS.md`** (plural); `AGENT.md` is not the conventional project instruction filename.

### How to use the prompts

Run **one prompt per session or tightly scoped task** with Gemini or GPT in OpenCode. Review the output and diff before moving to the next step. The first two prompts are read-only. Do not paste the entire guide as one giant prompt. At the end of each step ask the agent to provide a summary, changed files, verification evidence, and a suggested commit message. **Commit manually** after review; do not let the agent push automatically.

---

## Step 1: Read-only repository and portability audit

**Purpose:** Identify what the current upstream version really needs. **No edits.**

**Prompt for OpenCode:**

> Inspect this ReOpenSCAD fork in read-only mode. Follow AGENTS.md. Do not edit, install, build, commit, or push anything. Identify: (1) Rust binary target and its Windows output filename; (2) how the server locates `web/index.html`, JavaScript, CSS, examples, fonts, and other runtime resources; (3) whether those assets are embedded or read from disk and what working directory is required; (4) the actual default port and configurable bind address; (5) workspace storage and `REOPENSCAD_DATA_DIR`; (6) the MCP endpoint and transport; (7) existing GitHub workflows, toolchain constraints, lockfiles, and Windows-specific build risks. Cite exact repository file paths and relevant code lines. Provide a minimal portable ZIP file manifest and a list of verified facts vs open questions. Do not propose source modifications unless you can show why additive packaging cannot work.

**Gate:** You have a verified binary name, runtime asset list, port/bind behavior, and data location. If any are unknown, resolve them before proceeding.

## Step 2: Minimal packaging design, read-only

**Purpose:** Agree on the packaging layout before coding.

**Prompt for OpenCode:**

> Using the verified findings from Step 1 and AGENTS.md, design a minimal Windows x64 portable packaging strategy. Do not modify files. Prefer one manually triggered GitHub Actions workflow plus new files under `portable/windows/`. Explain the exact build command, runtime asset copy rules, executable location, launcher working directory, environment variables, data persistence, startup readiness check, browser URL, and shutdown behavior. Determine whether Windows MSVC linking needs anything beyond the GitHub-hosted runner. Address paths with spaces, port conflicts, no-admin use, and local-only binding. Identify which assumptions require a Windows runner test. List any proposed changes to existing upstream files separately and mark them as requiring approval.

**Gate:** Confirm the plan does not depend on globally installed software on the target PC.

## Step 3: Add the Windows launcher and portable documentation

**Purpose:** Implement only the end-user startup experience.

**Prompt for OpenCode:**

> Implement only the Windows portable launcher and `README-PORTABLE.md` under `portable/windows/`, following the approved Step 2 plan. Do not touch existing upstream files or GitHub workflows. Use a `.cmd` launcher unless PowerShell is demonstrably necessary. Resolve all paths from `%~dp0`, set `REOPENSCAD_DATA_DIR` to a `data` directory inside the extracted portable root, ensure the server uses the correct working directory, avoid permanent environment changes, and open the browser only when the local server is ready (bounded timeout and useful error if startup fails). Do not assume the port or binary name: use verified values from the source audit. Keep the console visible for errors and make shutdown straightforward without killing unrelated processes. If loopback binding cannot be configured, report this as a blocker rather than exposing the service. Explain browser cache/history limitations. Add focused validation checks where practical, but do not build or push.

**Gate:** Review quoting, process lifecycle, readiness timeout, and port-conflict behavior. A CMD script that starts a browser before the server is ready is not sufficient.

## Step 4: Add a manual GitHub Actions build

**Purpose:** Build the native Windows binary and assemble a ZIP on GitHub.

**Prompt for OpenCode:**

> Add a new, fork-specific GitHub Actions workflow, `.github/workflows/windows-portable.yml`, with `workflow_dispatch` only and least-privilege `permissions: contents: read`. Use a GitHub-hosted `windows-latest` runner, checkout the repository, install/select the Rust toolchain appropriate to the current project, and build the correct backend binary in release mode using the repository lockfile where applicable. Stage only the runtime assets identified in Step 1, the compiled `.exe`, launcher, and portable README in a `ReOpenSCAD-Portable` directory. Produce `ReOpenSCAD-Portable-Windows-x64.zip` and a SHA-256 checksum; upload them with a current supported `actions/upload-artifact` action and a short retention period. Fail clearly if the expected executable or required assets are missing. Include commit SHA and build date in `BUILD-INFO.txt`. Do not alter existing workflows, application source, manifests, or lockfiles. Do not publish a GitHub Release or request write permissions. Explain any toolchain, path, or asset assumptions before finalizing.

**Gate:** The YAML parses, paths are explicit, build failures are visible, and the artifact is a real ZIP, not merely the ZIP wrapper produced by GitHub artifact download.

## Step 5: Add automated Windows smoke tests

**Purpose:** Reject ZIPs that compile but cannot run.

**Prompt for OpenCode:**

> Extend only the new Windows portable workflow and/or add a focused test script under `portable/windows/`. Test the **staged portable directory** on the Windows runner, not only the build tree. Launch the packaged executable from a directory whose path contains spaces, set a temporary in-package data directory, wait with a bounded timeout, and verify that the HTTP UI and essential static assets respond successfully. Verify the MCP endpoint/transport using its actual protocol, not an arbitrary GET that may be invalid. Where practical, perform a minimal `.scad` render/export request and verify nonempty output; confirm persistence across restart. Capture server logs, ensure the process is stopped in a `finally`-equivalent cleanup, and fail the workflow on a genuine regression. Do not use administrator rights, install services, or alter upstream code. Clearly distinguish automated checks from manual Windows checks.

**Gate:** The workflow tests the packaged files and closes the server even after a failed assertion. If MCP requires a JSON-RPC handshake, test it correctly.

## Step 6: Document fork-only changes and merge safety

**Purpose:** Make future upstream updates predictable.

**Prompt for OpenCode:**

> Create or update `portable/CHANGELOG.md` with a compact inventory of every fork-added file, its purpose, whether it overlaps upstream paths, and the assumptions to recheck after an upstream merge (binary name, resource paths, default port, bind address, storage, MCP transport, Rust toolchain, and workflow versions). Update only fork-specific documentation. Inspect `git diff` and `git status --short` for unintended edits. Do not change upstream-owned source files. Report test status and a proposed commit message. Do not commit or push.

**Gate:** The fork delta is small and explainable; any upstream source change is explicitly approved and logged.

## Step 7: Run GitHub Actions and inspect the artifact

**User actions (not an autonomous agent task):**

1. Review the local diff; commit the approved additions on `feature/windows-portable` and push that branch.
2. Open a PR into your fork's `main`; inspect the changed-file list.
3. Merge after review, because manual workflows are normally selected from the default branch in the GitHub Actions UI.
4. In your fork, open **Actions → Windows Portable → Run workflow** and choose the intended branch.
5. Wait for the Windows job and smoke tests. Download the workflow artifact; extract the actual `ReOpenSCAD-Portable-Windows-x64.zip` if GitHub wraps it.
6. Check the SHA-256 checksum against the ZIP. Extract into e.g. `D:\Portable Apps\ReOpenSCAD-Portable\` (a path with spaces).
7. Double-click the launcher as a standard Windows user; verify the UI, sample model, rendering, STL/3MF export, local MCP, and data persistence after restart.
8. Close the server, verify no process remains, and inspect the folder for saved data. Review browser history/cache separately if strict no-trace operation matters.

**Prompt for OpenCode after a failed workflow (one failure at a time):**

> Diagnose only this GitHub Actions failure using the attached log and the current repository state. Identify the first actionable root cause, show the exact file/line evidence, and propose the smallest fix restricted to fork-specific workflow or portable files. Do not edit upstream source without explicit approval. Do not combine unrelated cleanup or refactoring. After the fix, state what must be rerun and what remains unverified.

## Step 8: Optional OpenCode MCP integration

Do this **only after** the local ZIP passes Windows smoke tests. An MCP endpoint is a local service and should not be exposed publicly by default.

**Prompt for OpenCode:**

> Read the current ReOpenSCAD MCP implementation and the installed OpenCode version's MCP configuration documentation. Do not modify ReOpenSCAD. Provide a minimal OpenCode configuration example for the verified local MCP URL and transport, with correct JSON keys for this OpenCode version. Explain whether OpenCode needs the ReOpenSCAD launcher to be running first. Test the connection if tools are available; otherwise mark it unverified. Keep the endpoint on loopback and do not add credentials or expose ports.

## Step 9: Safe upstream synchronization, repeated as needed

Use a dedicated branch and review the upstream diff before any merge. **Never automate blind merges into `main`.**

```bash
git status --short
git fetch upstream
git fetch origin
git switch main
git pull --ff-only origin main
git branch backup/pre-upstream-sync-YYYYMMDD
git switch -c maintenance/upstream-sync-YYYYMMDD
git log --oneline --left-right main...upstream/main
# Review changes, then only after approval:
git merge upstream/main
```

Replace `YYYYMMDD` with the actual date. If the merge conflicts, stop and resolve carefully; do not use `-X theirs`, reset, force-push, or overwrite local packaging files as a shortcut.

**Prompt for OpenCode, audit phase (read-only):**

> Audit the current fork against `upstream/main` in read-only mode. Do not merge, reset, commit, or push. Identify changes affecting Rust build targets, asset loading, ports, environment variables, storage, MCP endpoints, frontend files, and GitHub Actions. Cross-check `portable/CHANGELOG.md` and `AGENTS.md`. Classify each as compatible, requires packaging update, or unresolved. Propose a conservative merge plan and tests, preserving all fork-specific files.

**Prompt for OpenCode, after you explicitly authorize the merge:**

> On the dedicated upstream-sync branch, perform only the approved merge of `upstream/main` and resolve conflicts conservatively. Preserve fork-specific packaging and documentation. Do not force-push, rebase published branches, or modify unrelated code. If a conflict requires changing upstream application source or cannot be resolved confidently, stop and explain. Update `portable/CHANGELOG.md` for any packaging adaptation, rerun relevant tests, and report the diff and remaining risks. Do not commit or push unless I explicitly request it.

Afterward, rerun the **manual Windows Portable workflow** and test the resulting ZIP before merging the synchronization PR into your fork's main branch.

---

## Common failure modes and decisions

| Symptom | Investigate first | Preferred response |
| --- | --- | --- |
| `.exe` builds but web UI is 404 | Asset lookup and working directory | Fix staging/layout/launcher first; do not patch server blindly |
| UI works only from repository checkout | Missing runtime assets | Add exact assets to ZIP; test extracted layout |
| Port is occupied | Configurable port/bind and readiness check | Show actionable error; never kill the occupying process |
| Windows Defender/SmartScreen warning | Unsigned newly built executable | Do not bypass security; validate artifact provenance and hash |
| MCP test fails with HTTP 405/400 | Transport/handshake expectations | Use protocol-correct MCP client request |
| Data appears outside portable folder | Storage environment variable or fallback | Stop release; verify all persistent paths |
| Build passes, rendering fails | Missing fonts/examples/assets or runtime issue | Reproduce with packaged directory; inspect logs |
| Upstream changes break ZIP | Runtime contract drift | Audit and update fork-specific packaging only where possible |

## Sources and reference documentation

- [ReOpenSCAD upstream repository](https://github.com/Matvey-Kuk/reopenscad)
- [ReOpenSCAD web/backend documentation](https://github.com/Matvey-Kuk/reopenscad/blob/main/web/README.md)
- [GitHub Actions: workflow triggers](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/control-deployments)
- [GitHub Actions: workflow artifacts](https://docs.github.com/en/actions/tutorials/store-and-share-data)
- [OpenCode project instructions (`AGENTS.md`)](https://opencode.ai/docs/instructions/)

The current checked-out source and successful Windows tests take precedence over any example paths or ports in this guide.
