CO_CONF_DIR=${CURSOR_OPEN_CONFIG:-$HOME/.config/cursor-open}
CO_STATE_DIR=${CURSOR_OPEN_STATE:-$HOME/.local/state/cursor-open}
CO_REQ_DIR=.cursor-open
CO_REQ_FILE=$CO_REQ_DIR/requests
CO_APP_DIRS=${CURSOR_OPEN_APP_DIRS:-/Applications:$HOME/Applications:$HOME/Applications/JetBrains Toolbox}

co_die() {
  printf 'cursor-open: %s\n' "$*" >&2
  exit 1
}

co_log() {
  mkdir -p "$CO_STATE_DIR"
  printf '%s %s\n' "$(date '+%F %T')" "$*" >>"$CO_STATE_DIR/cursor-open.log"
}

co_exec() {
  if [ -n "${CO_DRY:-}" ]; then
    printf '%s\n' "$*"
    return 0
  fi
  exec "$@"
}

co_valid_editor() {
  case $1 in
    '' | *[!a-z0-9-]*) return 1 ;;
  esac
  return 0
}

co_valid_host() {
  case $1 in
    '' | -* | *[!A-Za-z0-9._@:-]*) return 1 ;;
  esac
  return 0
}

co_valid_path() {
  case $1 in
    "/"*) ;;
    *) return 1 ;;
  esac
  [ "$(printf '%s' "$1" | LC_ALL=C tr -d '[:cntrl:]')" = "$1" ]
}

co_urlenc() {
  S=$1 K=${2-/} LC_ALL=C awk 'BEGIN {
    for (i = 1; i < 256; i++) enc[sprintf("%c", i)] = sprintf("%%%02X", i)
    s = ENVIRON["S"]
    keep = ENVIRON["K"]
    n = length(s)
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1)
      if (c ~ /[A-Za-z0-9._~-]/ || (keep != "" && index(keep, c))) out = out c
      else out = out enc[c]
    }
    print out
  }'
}

co_editor_row() {
  for f in "$CO_CONF_DIR/editors.conf" "$CO_ROOT/editors.conf"; do
    [ -r "$f" ] || continue
    row=$(awk -F'|' -v n="$1" '$1 == n { print; exit }' "$f")
    if [ -n "$row" ]; then
      printf '%s\n' "$row"
      return 0
    fi
  done
  return 1
}

co_editor_names() {
  for f in "$CO_CONF_DIR/editors.conf" "$CO_ROOT/editors.conf"; do
    [ -r "$f" ] && awk -F'|' 'NF { print $1 }' "$f"
  done | awk '!seen[$0]++'
}

co_default_editor() {
  if [ -n "${CURSOR_OPEN_EDITOR:-}" ]; then
    printf '%s\n' "$CURSOR_OPEN_EDITOR"
  elif [ -s "$CO_CONF_DIR/editor" ]; then
    awk 'NF { print $1; exit }' "$CO_CONF_DIR/editor"
  else
    printf 'cursor\n'
  fi
}

co_find_cli() (
  c=$(command -v "$1" 2>/dev/null || true)
  if [ -n "$c" ] && [ -x "$c" ]; then
    printf '%s\n' "$c"
    exit 0
  fi
  IFS=:
  for d in $CO_APP_DIRS; do
    c="$d/$2.app/Contents/Resources/app/bin/$1"
    if [ -x "$c" ]; then
      printf '%s\n' "$c"
      exit 0
    fi
  done
  exit 1
)

co_find_app() (
  IFS=';'
  for prefix in $1; do
    IFS=:
    for d in $CO_APP_DIRS; do
      for a in "$d/$prefix"*.app; do
        if [ -d "$a" ]; then
          printf '%s\n' "$a"
          exit 0
        fi
      done
    done
    IFS=';'
  done
  exit 1
)

co_ssh_field() {
  ssh -G "$1" 2>/dev/null | awk -v k="$2" '$1 == k { print $2; exit }'
}

co_jb_ide_path() {
  ssh -o BatchMode=yes -o ConnectTimeout=15 -o ClearAllForwardings=yes "$1" '
for d in "$HOME/.cache/JetBrains/RemoteDev/dist/"* "$HOME/.cache/JetBrains/RemoteDev/userProvidedDist/"*; do
  if [ -x "$d/bin/remote-dev-server.sh" ]; then
    printf %s "$d"
    exit 0
  fi
done
exit 1
'
}
