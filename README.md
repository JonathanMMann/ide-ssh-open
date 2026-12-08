# ide-ssh-open

Open a remote project in a local IDE from an SSH session. Choose an editor such as Cursor, VS Code, IntelliJ IDEA, or PyCharm.

Run `cursor-open` on the server. A watcher on the client follows the request file over SSH and launches the editor with the remote project path.

```text
Server shell → request file → SSH watcher on client → local IDE
```

The server command works in SSH sessions started through OpenSSH, iTerm2, Windows Terminal, or PuTTY, as well as remote tmux and herdr panes. The client is the computer running the watcher and the IDE.

## Requirements

| Component | Requirements |
| --- | --- |
| Server | A Unix-like system with a POSIX shell, `tail -F`, and standard command-line utilities. Git is used by the optional worktree-root mode. |
| Client watcher | A POSIX shell, OpenSSH, `awk`, `mktemp`, and `mkfifo`. SSH authentication must work without an interactive prompt. |
| macOS editor launch | VS Code-family editors can be found through their CLI or application bundle. JetBrains links are opened through the macOS `open` command. The installer also configures a LaunchAgent. |
| Linux editor launch | A VS Code-family editor CLI, such as `cursor` or `code`, on `PATH`, with support for Remote SSH folder URIs. Start the watcher manually or through your own service manager. |

The selected editor needs its SSH remote-development support configured. The watcher and editor must be able to use the same SSH host alias. The current JetBrains launcher uses macOS `open`. A native Windows watcher and installer are outside the current implementation.

## Install

Clone the repository on the server and the client. Keep each checkout in place because the installed commands are symlinks into it.

```sh
git clone https://github.com/jonathanmmann/ide-ssh-open.git
cd ide-ssh-open
```

On the server, install the request command.

```sh
./install.sh server
```

On the client, check SSH access and register the host. `devbox` is an example alias from your SSH configuration.

```sh
ssh -o BatchMode=yes devbox true
./install.sh mac devbox
```

The client installer is currently named `mac`. It links all three commands into `~/.local/bin` and saves the host aliases in `~/.config/cursor-open/hosts`. You can register several hosts in one invocation.

```sh
./install.sh mac devbox buildbox
```

On macOS, it installs and starts the LaunchAgent `dev.cursor-open.watch`. On Linux, start the watcher in a client terminal and leave it running.

```sh
cursor-open-watch
```

Add `~/.local/bin` to `PATH` on both machines. `PREFIX` can override the directory where the installer places command symlinks.

## Examples

Run these commands on the server, from a directory you want to open.

```sh
cursor-open                         # current directory in the default editor
cursor-open -e code ~/projects/api   # a project in VS Code
cursor-open -e idea -r               # enclosing Git worktree in IntelliJ IDEA
cursor-open -m ~/projects/site       # choose an editor from the menu
```

The default editor is Cursor. Use `-e` to select another editor, or configure the client default below.

| Editor | Request example |
| --- | --- |
| Cursor | `cursor-open -e cursor ~/projects/app` |
| VS Code | `cursor-open -e code ~/projects/app` |
| IntelliJ IDEA | `cursor-open -e idea ~/projects/app` |
| PyCharm | `cursor-open -e pycharm ~/projects/app` |

The editor table also includes VS Code Insiders, VSCodium, Windsurf, WebStorm, PhpStorm, GoLand, CLion, RubyMine, Rider, DataGrip, and RustRover. Use `cursor-open -l` to list the configured names.

Additional commands help inspect requests and test the client launcher.

```sh
# On the server, print a request without writing it.
cursor-open -n -e code ~/projects/app

# On the client, open a remote directory directly.
cursor-open-launch code devbox /srv/projects/app

# On the client, show the launch command without executing it.
cursor-open-launch -n idea devbox /srv/projects/app
```

With no path argument, the server uses `$HERDR_ACTIVE_PANE_CWD` when set, then `$PWD`. Paths are resolved on the server. Passing a file opens its parent directory. `-r` uses the enclosing Git worktree root when one is available.

## Configuration

Configuration files live in `~/.config/cursor-open` by default.

| File | Purpose |
| --- | --- |
| `hosts` | Client-side SSH aliases, one per line. Blank lines and lines beginning with `#` are ignored. |
| `editor` | Client-side default editor name for requests with no explicit editor. |
| `menu` | Server-side editor names for `cursor-open -m`, separated by whitespace. The default is `cursor code idea`. |
| `editors.conf` | Additional editor definitions. Entries override built-in rows with the same name on that machine. |

For example, set VS Code as the client default.

```sh
mkdir -p ~/.config/cursor-open
printf 'code\n' > ~/.config/cursor-open/editor
```

An explicit `-e` or a server-side `CURSOR_OPEN_EDITOR` value is sent with the request. Otherwise the client watcher chooses `CURSOR_OPEN_EDITOR`, then its `editor` file, then `cursor`.

| Environment variable | Purpose |
| --- | --- |
| `CURSOR_OPEN_EDITOR` | Default editor name on the machine running the command or watcher. |
| `CURSOR_OPEN_MENU` | Server-side menu choices, overriding the `menu` file. |
| `CURSOR_OPEN_CONFIG` | Configuration directory override. |
| `CURSOR_OPEN_STATE` | Client state and log directory override. |
| `CURSOR_OPEN_VSCODE_FLAGS` | Extra whitespace-separated CLI flags for VS Code-family editors, such as `-n`. Cursor uses `--classic` when this value is empty. |
| `CURSOR_OPEN_JB_REMOTE` | JetBrains link mode, either `toolbox` (default) or `gateway`. Gateway mode requires an installed backend on the server. |
| `CURSOR_OPEN_APP_DIRS` | Colon-separated directories to search for macOS application bundles. |

Environment overrides must be present in the client watcher process to affect launches it performs.

Each editor definition uses this format.

```text
name|kind|app-or-cli|scheme|JetBrains-hint
```

Supported kinds are `vscode` and `jetbrains`. VS Code-family editors receive a `vscode-remote://ssh-remote+HOST/PATH` folder URI. JetBrains editors receive a Toolbox or Gateway link. If a custom editor name will be sent explicitly by the server, add its definition on both machines.

## Key bindings

The integration snippets are installed separately.

- For tmux, copy the bindings from `integrations/tmux.conf` into `~/.tmux.conf` and reload with `tmux source-file ~/.tmux.conf`. `prefix E` opens the worktree root, and `prefix Ctrl-e` opens the editor menu.
- For herdr, add the entries from `integrations/herdr.toml` to `~/.config/herdr/config.toml` and run `herdr server reload-config`. `prefix+shift+e` opens the focused pane's worktree root, and `prefix+ctrl+e` opens the menu.

## Request handling and security

The client initiates the SSH connection. Each request contains an editor name and an absolute path, separated by `|`. The launcher checks the editor against the client editor table, validates the host, rejects paths with control characters, and URL-encodes paths for editor links.

Treat registered servers and local editor definitions as trusted. Anyone able to write requests as the remote account can ask the client to open a project from that server. Follow the selected IDE's workspace-trust prompts when opening unfamiliar code.

Requests are stored in `~/.cursor-open/requests` on the server. The request command sets the directory to mode `700` and truncates the file before appending when it exceeds 64 KiB. The watcher follows new requests and skips existing contents when it connects or reconnects. Requests written while it is disconnected can be missed.

Client logs are stored in `~/.local/state/cursor-open/cursor-open.log` and include host aliases and project paths. Keep runtime files and local configuration out of the repository.

## Troubleshooting

- If nothing opens, verify `ssh -o BatchMode=yes devbox true` from the client and inspect `~/.local/state/cursor-open/cursor-open.log`.
- On Linux, check that the watcher is running and that the selected editor CLI is on its `PATH`.
- On macOS, inspect the LaunchAgent with `launchctl print gui/$(id -u)/dev.cursor-open.watch`. Its output is recorded in `~/.local/state/cursor-open/launchd.log`.
- For a rejected request, check the editor name and absolute path. The editor must be known on the client.
- If an editor opens an empty window, try `cursor-open-launch` directly and inspect the editor's Remote SSH logs. A first connection may install its remote backend.
- After a dropped SSH connection, the watcher retries after five seconds. Send another request after it reconnects.

## Development

| Path | Purpose |
| --- | --- |
| `bin/cursor-open` | Server-side request command. |
| `bin/cursor-open-watch` | Client-side SSH watcher. |
| `bin/cursor-open-launch` | Client-side editor launcher. |
| `lib/common.sh` | Validation, URL encoding, configuration, and editor lookup. |
| `editors.conf` | Built-in editor definitions. |
| `integrations/` | tmux and herdr bindings, plus the macOS LaunchAgent template. |
| `install.sh` | Symlink installation and client host registration. |
| `test.sh`, `test/stubs/` | Tests and simulated SSH/editor commands. |

Run the test suite from the checkout on Linux. It uses `setsid`, `ps`, and standard command-line utilities, and supplies stubs for SSH, editors, and macOS service commands.

```sh
./test.sh
```

The suite covers URL encoding, editor links, validation, request-write failures, watcher dispatch and cleanup, and plist generation with special characters in paths. Live editor launches and platform service integration need testing on the target client.

## Acknowledgements

Thanks to [alex-devdone](https://github.com/alex-devdone) for the inspiration behind this tool. The [herdr-cursor-open](https://github.com/alex-devdone/herdr-cursor-open) herdr plugin showed that opening a remote pane's directory in Cursor over Remote-SSH was possible. This project is an independent implementation and shares no code with it.

## License

[MIT](LICENSE)
