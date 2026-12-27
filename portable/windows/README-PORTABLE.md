# ReOpenSCAD Portable (Windows x64)

Self-contained portable distribution of **ReOpenSCAD v2** for Windows 10/11 (x64).

- No installer
- No Rust/Cargo toolchain required on the target PC
- No administrator rights required
- No registry writes, Windows services, scheduled tasks, or PATH changes
- Embedded viewer UI assets (compiled directly into `reopenscad.exe`)
- Loopback-only viewer (`127.0.0.1`)

## Quick start (viewer)

1. Extract the **entire** ZIP archive to a user-writable folder (paths with spaces are supported, for example `C:\Tools\ReOpenSCAD Portable\`).
2. Double-click `Start-ReOpenSCAD.cmd` to open `examples\starter-case.reopenscad` in the browser viewer on `http://127.0.0.1:7373`.
3. To open your own design, drag a `.reopenscad` file onto `Start-ReOpenSCAD.cmd`, or run:
   ```cmd
   Start-ReOpenSCAD.cmd "C:\path\to\my-part.reopenscad"
   ```
4. Press `Ctrl+C` (or close the console window) to stop the viewer.

## Command-line usage (CLI)

ReOpenSCAD v2 is designed to be driven directly from the terminal (or by an AI coding agent):

```cmd
reopenscad.exe guide
reopenscad.exe check examples\starter-case.reopenscad
reopenscad.exe info examples\starter-case.reopenscad
reopenscad.exe render examples\starter-case.reopenscad -o preview.png
reopenscad.exe export examples\starter-case.reopenscad -o out.stl
reopenscad.exe open examples\starter-case.reopenscad --port 7373
```

When invoking `reopenscad.exe` directly without `Start-ReOpenSCAD.cmd`, set these two environment variables in your shell if you want fully portable behavior:

```cmd
set "XDG_CACHE_HOME=%CD%\data\cache"
set "REOPENSCAD_NO_UPDATE_CHECK=1"
```

Otherwise, ReOpenSCAD stores viewer state under `%LOCALAPPDATA%\reopenscad\`.

## Custom port

Set `PORT` before running `Start-ReOpenSCAD.cmd`:

```cmd
set PORT=7380
Start-ReOpenSCAD.cmd
```

The viewer always binds strictly to `127.0.0.1`.

## Data storage and removal

- `Start-ReOpenSCAD.cmd` sets `XDG_CACHE_HOME` to `data\cache\` inside the portable folder, so viewer registry and design lists are saved in `data\cache\reopenscad\`.
- When you open or check a `.reopenscad` file, ReOpenSCAD writes a local `.cache\` directory next to that design file (for incremental build caching and viewer progress). Pass `--no-cache` to disable it.
- Your web browser manages its own history/cache outside this folder.
- Because the package writes no registry entries or services, delete the extracted folder to uninstall it completely.

## Contents

| Item | Purpose |
| --- | --- |
| `reopenscad.exe` | Single statically compiled ReOpenSCAD v2 CLI + viewer binary (embedded web UI, zero external runtime dependencies beyond standard Windows DLLs) |
| `Start-ReOpenSCAD.cmd` | Portable launcher that sets `XDG_CACHE_HOME`, disables update checks, and runs the local viewer on `127.0.0.1:7373` |
| `examples\starter-case.reopenscad` | Minimal two-part starter design opened by default |
| `designs\` | Upstream example designs included from the repository |
| `data\cache\` | Portable viewer state directory created for `XDG_CACHE_HOME` |
| `BUILD-INFO.txt` | Build metadata, source commit, toolchain versions, and binary SHA-256 |
| `LICENSE` | Upstream license (`GPL-3.0-or-later`) |
