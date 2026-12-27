# ReOpenSCAD fork: agent instructions

## Mission
Maintain a minimal, upstream-friendly fork that produces a self-contained Windows x64 portable ZIP using manually triggered GitHub Actions. Keep upstream application behavior intact. Prefer additive packaging files over edits to existing source.

## Repository rules
- Inspect the current tree and relevant upstream documentation before making assumptions; paths, ports, binary names, asset resolution, and CLI/viewer routes may change.
- Do not modify existing Rust, viewer assets, tests, manifests, lockfiles, or upstream workflows unless packaging demonstrably cannot work otherwise. Explain the evidence and request approval before touching upstream-owned files.
- Put fork-specific automation in `.github/workflows/` and `portable/windows/`; document every added or changed file in `portable/CHANGELOG.md` with purpose and upstream-merge impact.
- Use English for code, comments, documentation, commits, and user-facing launcher messages. Keep scripts dependency-light and paths relative to the portable root.
- No installer, registry writes, services, scheduled tasks, persistent PATH edits, global runtimes, or mandatory Docker on the end-user PC.
- Keep viewer state inside `data\cache\` using `XDG_CACHE_HOME` and disable update checks with `REOPENSCAD_NO_UPDATE_CHECK=1`. Note that per-design `.cache\` directories are written next to opened/checked `.reopenscad` files (unless `--no-cache` is passed) and browser history/cache are managed by the browser. Bind only to loopback (`127.0.0.1`) unless explicitly requested.
- Never assume a successful compilation proves portability. Verify CLI commands (`guide`, `check`, `info`, `render`, `export`), embedded viewer assets, startup, local HTTP, state persistence, clean shutdown, and restart on a clean Windows environment (or Windows CI runner).
- Prefer `workflow_dispatch`, least-privilege `contents: read`, pinned/maintained Actions, explicit artifact paths, build logs, and a ZIP checksum. Do not auto-publish releases or expose secrets.

## Workflow discipline
1. Before editing: `git status --short`, inspect branch/remotes, identify existing workflows and build commands; report intended files.
2. Make one narrowly scoped change per task. Do not reformat unrelated files or silently fix upstream bugs.
3. Run the smallest relevant tests, then report what passed, failed, or was not run. Never claim Windows runtime verification from Linux alone.
4. Provide a concise change summary, commands/results, risks, and a proposed commit message; do not commit, push, merge, reset, clean, or delete without explicit instruction.
5. For upstream sync: fetch and compare first, create a backup branch, review changes to packaging assumptions, merge in a dedicated branch, resolve conservatively, rebuild and retest before updating main. Never force-push or overwrite local work.

## Reference commands (confirm against current upstream)
- Workspace tests: `cargo test --locked` (or CLI crate: `cargo test --locked -p reopenscad`)
- Release binary (Windows x64): `cargo build --release --locked -p reopenscad --target x86_64-pc-windows-msvc`
- Local viewer: `cargo run --release --locked -p reopenscad -- open portable/windows/starter-case.reopenscad`

## Source of truth
Use `portable/CHANGELOG.md` and `portable/windows/README-PORTABLE.md` for the current v2 portable architecture and upstream-sync checklist. `ReopenscadPortableHowTo.md` is kept for historical reference only (it describes the superseded v1 web-server design).
