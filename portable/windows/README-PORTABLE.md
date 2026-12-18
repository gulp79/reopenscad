# ReOpenSCAD Portable (Windows x64)

Self-contained portable distribution of ReOpenSCAD for Windows 10/11 (x64). No installer, administrator rights, Rust toolchain, Docker, Node.js, or OpenSCAD installation is required.

## Quick start

1. Extract the entire ZIP archive to a user-writable folder (spaces in the path are supported, e.g. `D:\Portable Apps\ReOpenSCAD-Portable\`).
2. Double-click `Start-ReOpenSCAD.cmd`.
3. A console window opens, starts `reopenscad-server.exe` on `127.0.0.1:5180`, waits for `/api/health` to respond, and opens `http://127.0.0.1:5180/` in your default browser.

## Stopping the server

- Press `Ctrl+C` in the `Start-ReOpenSCAD.cmd` console window, or close that console window.
- Do not force-kill unrelated processes; each launcher window manages only the server process it started.

## Portable layout and data persistence

- `reopenscad-server.exe`: Native Rust backend and geometry engine (fonts are embedded in the executable).
- `web/`: Static web UI, examples, logos, and media assets served via `REOPENSCAD_WEB_ROOT`.
- `data/`: Created automatically on first launch and configured via `REOPENSCAD_DATA_DIR`. All server-side workspaces, history, feedback, render cache, and assets are stored here.
- `BUILD-INFO.txt`: Commit SHA, build timestamp, and target metadata from the GitHub Actions build.

To reset or remove all server-side ReOpenSCAD data, stop the server and delete the `data\` folder (or delete the entire extracted portable folder).

## Browser cache and history limitations

While ReOpenSCAD keeps all server-side workspaces inside `data\`, your web browser still stores its own browsing history, HTTP cache, and `localStorage` entries (such as recent workspace references and local draft caches) in your Windows browser profile outside the portable folder.

If you require minimal local traces in the browser, open `http://127.0.0.1:5180/` in an InPrivate / Incognito browser window after the server starts.

## Port conflicts and custom port

By default, the launcher binds exclusively to loopback `127.0.0.1` on port `5180`.

- If port `5180` is already in use, the launcher stops with an error instead of terminating the existing process.
- To run on another port without modifying system environment variables, run from Command Prompt:

```cmd
set PORT=5181 && Start-ReOpenSCAD.cmd
```

Non-loopback `HOST` values are blocked by the launcher to prevent accidental network exposure.

## Local MCP endpoint

While the server is running, the Model Context Protocol endpoint is available locally at:

- URL: `http://127.0.0.1:5180/mcp`
- Transport: JSON-RPC 2.0 over HTTP `POST` (`Content-Type: application/json`)

## Known Windows limitations (unmodified upstream)

- **Chunked/one-time STL asset uploads**: Upstream `assetstore::mint_token()` reads `/dev/urandom`, which does not exist on Windows. Standard UI editing, example models, rendering, STL/3MF export, workspace persistence, and base `POST /mcp` work normally, but chunked upload / `create_asset_upload` token minting and `Mcp-Session-Id` generation are unavailable on Windows without an upstream source change.
- **Graceful signal drain**: Windows does not use Unix `SIGTERM` handlers; closing the console or pressing `Ctrl+C` terminates the server process directly.
