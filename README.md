# ide-ssh-open

Open a directory from a remote server in a local editor on your Mac, with one command.

The server asks, your Mac opens. The server writes a request line; a watcher on the Mac follows that file over SSH and launches the editor locally. The Mac pulls because the server cannot authenticate back to it.

```
server: cursor-open ~/path  ->  ~/.cursor-open/requests
                                       | tail -F over ssh (on the Mac)
Mac:    cursor-open-watch  ->  cursor-open-launch  ->  Cursor / VS Code / JetBrains
```

Works from any shell on the server: plain terminal, tmux, herdr, or an agent pane.

## Layout

| Path | Purpose |
| --- | --- |
| `bin/cursor-open` | Server side. Writes a request for a path. |
| `bin/cursor-open-watch` | Mac side. Follows request files over SSH and dispatches each one. |
| `bin/cursor-open-launch` | Mac side. Opens one path in one editor (also usable directly). |
| `lib/common.sh` | Shared helpers: validation, URL encoding, editor and app lookup. |
| `editors.conf` | Editor table: `name\|kind\|app-or-cli\|scheme\|JetBrains-hint`. |
| `integrations/` | Key bindings for tmux and herdr, and the macOS LaunchAgent plist. |
| `install.sh` | Installs the commands and, on macOS, the watcher. |
| `test.sh` | Test suite. Uses stubs in `test/stubs/`; no Mac or editor needed. |

## Install

Clone the repository on the server and on your Mac:

```bash
git clone https://github.com/jonathanmmann/ide-ssh-open.git ~/ide-ssh-open
```

On the server (the machine you work on):

```bash
~/ide-ssh-open/install.sh server
```

This links `cursor-open` into `~/.local/bin`. Make sure that directory is on `PATH`.

On your Mac, register the server using the host name or alias you use with SSH. This example uses `devbox`:

```bash
~/ide-ssh-open/install.sh mac devbox
```

`install.sh mac` links the three commands into `~/.local/bin`, adds each host to `~/.config/cursor-open/hosts`, and on macOS installs and starts the LaunchAgent `dev.cursor-open.watch`. Log file: `~/.local/state/cursor-open/cursor-open.log`.

Requirements on the Mac:

- `ssh -o BatchMode=yes devbox true` must succeed (key auth, or a key in your agent).
- The editor you want installed. Cursor is found at `/Applications/Cursor.app`; the CLI does not need to be on `PATH`.
- For JetBrains, the IDE in `/Applications` (or Toolbox's folder). Opening a project uses the Toolbox link by default.

## Use

On the server:

```bash
cursor-open                 # current directory, default editor (cursor)
cursor-open ~/work/app      # a specific path
cursor-open -r              # enclosing git worktree root, if there is one
cursor-open -e idea         # a specific editor
cursor-open -m -r           # pick the editor from a menu
cursor-open -l              # list known editors
cursor-open -n              # print the request line instead of sending it
```

Path fallback: the argument, then `$HERDR_ACTIVE_PANE_CWD`, then `$PWD`. Inside herdr, the focused pane's directory is used.

Default editor precedence: `$CURSOR_OPEN_EDITOR`, then `~/.config/cursor-open/editor` on the Mac, then `cursor`. The server side reads its own `CURSOR_OPEN_EDITOR` only; the Mac's watcher decides the editor for requests that name none.

Menu entries: `$CURSOR_OPEN_MENU`, then `~/.config/cursor-open/menu` on the server, then `cursor code idea`.

After sending, the watcher opens the editor within a second or two. If nothing opens, check the log on the Mac.

### Key bindings

Snippets are in `integrations/`. They are not applied automatically.

- tmux: add `integrations/tmux.conf` to `~/.tmux.conf` and reload with `tmux source-file ~/.tmux.conf`. `prefix E` opens the worktree root; `prefix Ctrl-e` opens the menu.
- herdr: add the entries from `integrations/herdr.toml` to the server's `~/.config/herdr/config.toml`, then run `herdr server reload-config`. `prefix+shift+e` opens the focused pane's worktree root; `prefix+ctrl+e` opens the menu.

### Editors

`editors.conf` is the list the tool knows about. Each row is:

```
name|kind|app-or-cli|scheme|JetBrains-hint
```

- `vscode` kind (`cursor`, `code`, `code-insiders`, `vscodium`, `windsurf`): opens with `--folder-uri vscode-remote://ssh-remote+HOST/PATH`. The `--remote` flag is not used because it ignores the path.
- `jetbrains` kind (`idea`, `pycharm`, `webstorm`, and others): the Toolbox `jetbrains://gateway/ssh/environment` link by default. Set `CURSOR_OPEN_JB_REMOTE=gateway` on the Mac to use the older `jetbrains-gateway://` link, which needs a backend installed on the server.
- Add an editor by adding a row to `~/.config/cursor-open/editors.conf` on the Mac or the server. Rows there override the built-in table.

Environment variables for the Mac side:

- `CURSOR_OPEN_VSCODE_FLAGS`: extra flags for VS Code CLIs, for example `-n`.
- `CURSOR_OPEN_JB_REMOTE`: `toolbox` (default) or `gateway`.
- `CURSOR_OPEN_APP_DIRS`: colon-separated list of application folders to search.

## Security

The watcher never runs commands sent by the server. A request line is `editor|path`. The Mac validates the editor name against `editors.conf`, requires an absolute path without control characters, and validates the host name. Anything else is logged as rejected and dropped.

Requests are written to `~/.cursor-open/requests` on the server, with the directory at mode 700. The file is truncated when it passes 64 KB.

## Test

On the server:

```bash
~/ide-ssh-open/test.sh
```

The suite covers URL encoding, the editor link forms, input validation, the server command (including git-root and menu modes), and an end-to-end run of the watcher with stubbed `ssh` and `cursor`. It needs `setsid` and GNU `stat`, so run it on Linux.

## Troubleshooting

- Nothing opens: check `~/.local/state/cursor-open/cursor-open.log` on the Mac, then `launchctl print gui/$(id -u)/dev.cursor-open.watch`.
- `rejected request`: the line failed validation. Check the path and editor name.
- Cursor opens an empty window: the first connection to a host installs the Cursor remote server, which can take a few seconds.
- The watcher reconnects after a dropped SSH connection and skips the old backlog (`tail -n0`), so a reconnect does not reopen old requests.

## Acknowledgements

Thanks to [alex-devdone](https://github.com/alex-devdone) for the inspiration behind this tool. The [herdr-cursor-open](https://github.com/alex-devdone/herdr-cursor-open) herdr plugin showed that opening a remote pane's directory in Cursor over Remote-SSH was possible. This project is an independent implementation and shares no code with it.

## License

[MIT](LICENSE)
