# ReOpenSCAD fork: agent instructions

## Mission
Maintain a minimal, upstream-friendly fork that produces a self-contained Windows x64 portable ZIP using manually triggered GitHub Actions. Keep upstream application behavior intact. Prefer additive packaging files over edits to existing source.

## Repository rules
- Inspect the current tree and relevant upstream documentation before making assumptions; paths, ports, binary names, asset resolution, and MCP routes may change.
- Do not modify existing Rust, frontend, tests, manifests, lockfiles, or upstream workflows unless packaging demonstrably cannot work otherwise. Explain the evidence and request approval before touching upstream-owned files.
- Put fork-specific automation in `.github/workflows/` and `portable/windows/`; document every added or changed file in `portable/CHANGELOG.md` with purpose and upstream-merge impact.
- Use English for code, comments, documentation, commits, and user-facing launcher messages. Keep scripts dependency-light and paths relative to the portable root.
- No installer, registry writes, services, scheduled tasks, persistent PATH edits, global runtimes, or mandatory Docker on the end-user PC.
- Keep app data inside `data/` using `REOPENSCAD_DATA_DIR`; account for browser history/cache separately. Bind only to loopback unless explicitly requested.
- Never assume a successful compilation proves portability. Verify web assets, startup, local HTTP, MCP endpoint, rendering/export, persistence, and shutdown on a clean Windows environment.
- Prefer `workflow_dispatch`, least-privilege `contents: read`, pinned/maintained Actions, explicit artifact paths, build logs, and a ZIP checksum. Do not auto-publish releases or expose secrets.

## Workflow discipline
1. Before editing: `git status --short`, inspect branch/remotes, identify existing workflows and build commands; report intended files.
2. Make one narrowly scoped change per task. Do not reformat unrelated files or silently fix upstream bugs.
3. Run the smallest relevant tests, then report what passed, failed, or was not run. Never claim Windows runtime verification from Linux alone.
4. Provide a concise change summary, commands/results, risks, and a proposed commit message; do not commit, push, merge, reset, clean, or delete without explicit instruction.
5. For upstream sync: fetch and compare first, create a backup branch, review changes to packaging assumptions, merge in a dedicated branch, resolve conservatively, rebuild and retest before updating main. Never force-push or overwrite local work.

## Reference commands (confirm against current upstream)
- Backend: `cargo test --manifest-path web/backend/Cargo.toml`
- Frontend: `npm --prefix web test`
- Local backend: `cargo run --manifest-path web/backend/Cargo.toml --release`

## Source of truth
Read `ReopenscadPortableHowTo.md` for the staged implementation and acceptance criteria. If it conflicts with current upstream behavior, document the discrepancy before changing anything.
