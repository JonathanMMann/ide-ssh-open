#!/bin/sh
set -eu

root=$(cd "$(dirname "$0")" && pwd)
bindir=${PREFIX:-$HOME/.local/bin}
conf=${CURSOR_OPEN_CONFIG:-$HOME/.config/cursor-open}
label=dev.cursor-open.watch

usage() {
  cat <<'EOF'
usage: install.sh server
       install.sh mac HOST [HOST ...]

server  link cursor-open into ~/.local/bin on the machine you work on
mac     link all commands, save HOSTs (ssh aliases of your servers) and,
        on macOS, install and start a LaunchAgent that runs the watcher
EOF
}

link() {
  mkdir -p "$bindir"
  ln -sf "$root/bin/$1" "$bindir/$1"
}

mode=${1:-}
[ -n "$mode" ] && shift

case $mode in
  server)
    link cursor-open
    printf 'linked cursor-open into %s\n' "$bindir"
    ;;
  mac)
    [ "$#" -gt 0 ] || { usage >&2; exit 2; }
    link cursor-open
    link cursor-open-launch
    link cursor-open-watch
    mkdir -p "$conf" "$HOME/.local/state/cursor-open"
    for h in "$@"; do
      grep -qxF "$h" "$conf/hosts" 2>/dev/null || printf '%s\n' "$h" >>"$conf/hosts"
    done
    printf 'hosts: %s\n' "$(tr '\n' ' ' <"$conf/hosts")"
    if [ "$(uname)" = Darwin ]; then
      plist=$HOME/Library/LaunchAgents/$label.plist
      mkdir -p "$HOME/Library/LaunchAgents"
      plist_tmp=$(mktemp "$plist.XXXXXX")
      trap 'rm -f "$plist_tmp"' EXIT
      CO_INSTALL_ROOT=$root CO_INSTALL_HOME=$HOME awk '
        function xml_escape(value) {
          gsub(/&/, "\\&amp;", value)
          gsub(/</, "\\&lt;", value)
          gsub(/>/, "\\&gt;", value)
          return value
        }
        BEGIN {
          root = xml_escape(ENVIRON["CO_INSTALL_ROOT"])
          home = xml_escape(ENVIRON["CO_INSTALL_HOME"])
        }
        {
          line = $0
          while (match(line, /@(ROOT|HOME)@/)) {
            token = substr(line, RSTART, RLENGTH)
            printf "%s%s", substr(line, 1, RSTART - 1), token == "@ROOT@" ? root : home
            line = substr(line, RSTART + RLENGTH)
          }
          print line
        }
      ' "$root/integrations/$label.plist" >"$plist_tmp"
      mv -f "$plist_tmp" "$plist"
      launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
      launchctl bootstrap "gui/$(id -u)" "$plist"
      printf 'watcher running as LaunchAgent %s\n' "$label"
    else
      printf 'not macOS: start the watcher with cursor-open-watch\n'
    fi
    ;;
  *)
    usage >&2
    exit 2
    ;;
esac
