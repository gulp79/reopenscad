# Portable Fork Changelog

This fork adds minimal, additive Windows x64 portable packaging around upstream ReOpenSCAD without modifying upstream Rust, frontend, tests, manifests, or lockfiles.

## Fork-added files

| Path | Purpose | Upstream overlap | Merge impact |
| --- | --- | --- | --- |
| `.github/workflows/windows-portable.yml` | Manual (`workflow_dispatch`) Windows x64 build, staging, smoke-test trigger, ZIP + SHA-256 artifact upload | None (no `.github/` in upstream) | Low; recheck Cargo manifest path, binary name, and runtime asset list |
| `portable/windows/Start-ReOpenSCAD.cmd` | Double-click launcher: resolves `%~dp0`, sets `REOPENSCAD_WEB_ROOT` and `REOPENSCAD_DATA_DIR`, enforces `127.0.0.1` loopback, polls `/api/health`, opens browser only when ready | None | Low; recheck binary name, default port, bind flags, and `/api/health` |
| `portable/windows/README-PORTABLE.md` | End-user usage, `data/` persistence, browser cache/`localStorage` limits, port override, local MCP URL, known Windows limitations | None | Low; update if ports, MCP route, or Windows limitations change |
| `portable/windows/smoke-test.ps1` | Automated smoke test against staged `ReOpenSCAD-Portable` in a path with spaces (UI/assets, `POST /mcp`, render/STL export, restart persistence) | None | Medium; recheck `/api/health`, `/api/render`, `/api/export`, `/api/designs`, and `/mcp` contracts |
| `portable/CHANGELOG.md` | Fork file inventory and upstream-sync verification checklist | None | None |
| `AGENTS.md` | Repository agent operating rules for the fork | None | None |
| `ReopenscadPortableHowTo.md` | Staged packaging playbook and acceptance criteria | None | None |

## Upstream-owned files modified

| Path | Change | Reason | Merge impact |
| --- | --- | --- | --- |
| `web/backend/src/main.rs` | Guard `fs::File::open(&self.root)?.sync_all()` in `persist` (line 1551) with `#[cfg(unix)]` | `fs::File::open` on a directory fails on Windows with `Access is denied. (os error 5)`, blocking `POST /api/designs` | Low; keep `#[cfg(unix)]` if upstream has not fixed Windows directory `sync_all` |

## Assumptions to recheck after every upstream merge

1. **Binary name and Cargo manifest**: `web/backend/Cargo.toml` defines `name = "reopenscad-server"` with default binary `src/main.rs` producing `web/backend/target/release/reopenscad-server.exe` using default features (`[]`).
2. **Runtime resource paths**: `REOPENSCAD_WEB_ROOT` is still honored in `web/backend/src/main.rs`, fonts remain embedded via `include_bytes!` in `web/backend/src/engine/typeface.rs`, and the staged `web/` whitelist (`index.html`, `app.js`, `styles.css`, `legacy-assets/icons/reopenscad.svg`, `logos/*.svg`, `media/*`, `examples/*`) covers all files requested by `index.html` and `app.js`.
3. **Default port and bind address**: `HOST` defaults to `127.0.0.1`, `PORT` defaults to `5180`, `--host` and `--port` CLI flags remain supported, and `Host`/`Origin` loopback validation remains intact.
4. **Storage and `REOPENSCAD_DATA_DIR`**: `REOPENSCAD_DATA_DIR` selects filesystem workspace storage, `DATABASE_URL` stays empty in the launcher so Postgres is not selected, and no new state paths are written outside `data/`.
5. **MCP transport and endpoint**: `/mcp` remains JSON-RPC 2.0 over `POST` (`GET` returns `405`) supporting `initialize` and `tools/list`, and `/api/health`, `/api/render`, `/api/export`, `/api/designs` keep their expected HTTP contracts.
6. **Rust toolchain and lockfile**: `web/backend/Cargo.lock` format (`version = 4`) and any new crate dependencies (especially native C/OpenSSL/Windows crates) remain compatible with `dtolnay/rust-toolchain@stable` (`x86_64-pc-windows-msvc`) and `--locked`.
7. **GitHub Actions versions**: `actions/checkout@v4`, `dtolnay/rust-toolchain@stable`, `actions/upload-artifact@v4`, and `windows-latest` remain current and supported.
8. **Windows-specific upstream gaps**: Check whether upstream replaced `/dev/urandom` reads in `assetstore::mint_token()` and ID/share-token generators, or added Windows console shutdown handling.
