# Portable Fork Changelog

Every fork-specific file added or modified relative to upstream is documented here with its purpose and upstream-merge impact.

## Current fork baseline (aligned to upstream v2)

| File | Status | Purpose | Upstream-merge impact |
| --- | --- | --- | --- |
| `.github/workflows/windows-portable.yml` | Fork-only (updated for v2) | Manual (`workflow_dispatch`) Windows x64 build of `reopenscad.exe` (`cargo build --release --locked -p reopenscad`), staging of `examples/` + `designs/` + `data/cache/`, smoke-test execution, and ZIP + SHA-256 artifact upload | None (isolated workflow filename) |
| `portable/windows/Start-ReOpenSCAD.cmd` | Fork-only (updated for v2) | Portable Windows launcher: validates `PORT` (default `7373`), ensures `data\cache\` is writable, sets `XDG_CACHE_HOME=data\cache` and `REOPENSCAD_NO_UPDATE_CHECK=1`, opens `examples\starter-case.reopenscad` or a passed/dragged `.reopenscad` file on `127.0.0.1` | None |
| `portable/windows/smoke-test.ps1` | Fork-only (updated for v2) | Copies staged package to a temp path containing spaces and verifies `guide`, `check` (pass and `-D` fail), `info`, `render` (PNG header), `export` (STL output), viewer HTTP endpoints (`/api/viewer`, `/`, `/js/app.js`, `/style.css`, `/api/designs`), portable state under `data\cache\reopenscad\`, clean `/api/quit` shutdown, and restart persistence | None |
| `portable/windows/starter-case.reopenscad` | Fork-only (added for v2) | Minimal 2-part example design copied to `examples\starter-case.reopenscad` for double-click launch and smoke tests | None |
| `portable/windows/README-PORTABLE.md` | Fork-only (updated for v2) | End-user documentation for the portable v2 Windows ZIP (viewer, CLI, env vars, data storage, removal) | None |
| `portable/CHANGELOG.md` | Fork-only (updated for v2) | Inventory of fork files, rationale, and upstream-sync checks | None |
| `README.md` | Minimal edit (updated for v2) | Adds a short "Windows portable releases" section below the upstream hero image | Low (small top-of-file conflict on README updates) |
| `AGENTS.md` | Fork-only | Repository workflow and safety rules for agent-assisted maintenance | None |
| `ReopenscadPortableHowTo.md` | Fork-only (historical v1 guide) | Original v1 portable packaging plan and acceptance criteria (superseded by upstream v2 rewrite; kept for history) | None |

## Removed v1 fork modifications

- `web/backend/src/main.rs`: the v1 fork patch gating Unix directory `sync_all()` was removed during the sync to upstream v2 because `web/` no longer exists in upstream. **No upstream Rust source files are modified in v2.**

## Upstream sync assumptions checklist (ReOpenSCAD v2)

When syncing from upstream in the future, re-verify:

1. Workspace package and binary name: `reopenscad` (`target/x86_64-pc-windows-msvc/release/reopenscad.exe`) built from root `Cargo.toml`.
2. Zero external crate dependencies (or update `Cargo.lock` caching in `.github/workflows/windows-portable.yml` if dependencies are introduced).
3. Viewer UI assets remain embedded into `reopenscad.exe` by `crates/cli/build.rs` (no separate static web root required).
4. Default viewer port (`7373`) and loopback-only binding (`127.0.0.1`).
5. Viewer cache directory resolution checks `XDG_CACHE_HOME` before `LOCALAPPDATA` (`crates/cli/src/viewer/hub.rs`) and writes `viewer-<port>.json` / `designs.json` / `designs-<port>.json` under `reopenscad/`.
6. Update check suppression env var remains `REOPENSCAD_NO_UPDATE_CHECK=1` (`crates/cli/src/update.rs`).
7. CLI subcommands and viewer routes used by `smoke-test.ps1`: `guide`, `check`, `info`, `render`, `export`, `open`, `GET /api/viewer`, `GET /api/designs`, `POST /api/quit` (with `X-Viewer-Token`), and static routes `/`, `/js/app.js`, `/style.css`.
8. `designs/` directory and `LICENSE` file remain present at repository root.
9. Windows compatibility of any newly introduced `#[cfg(unix)]` / filesystem / locking code (note: `progress.rs` relies on `File::try_lock`, stabilized in Rust 1.89).

## History

- `2026-12-27` (branch `sync/upstream-v2`): Merged upstream v2 rewrite (`5ef4533`), dropped obsolete `web/backend/src/main.rs` patch, and migrated portable build, launcher, starter design, smoke tests, and documentation from v1 web server to v2 CLI + embedded viewer.
- Backup branch prior to sync: `backup/v1-before-v2-sync` (`b254c15`).
