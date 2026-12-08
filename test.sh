#!/bin/sh
set -u

root=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

export HOME=$tmp/home
export CURSOR_OPEN_CONFIG=$HOME/.config/cursor-open
export CURSOR_OPEN_STATE=$HOME/.local/state/cursor-open
export CURSOR_OPEN_APP_DIRS=$tmp/apps
export PATH=$tmp/bin:/usr/bin:/bin
unset CURSOR_OPEN_EDITOR CURSOR_OPEN_MENU CURSOR_OPEN_DRY CURSOR_OPEN_JB_REMOTE HERDR_ACTIVE_PANE_CWD

cli=$tmp/apps/Cursor.app/Contents/Resources/app/bin/cursor
idedir=$HOME/.cache/JetBrains/RemoteDev/dist/ide1

mkdir -p "$tmp/bin" "$CURSOR_OPEN_CONFIG" "$(dirname "$cli")" "$tmp/apps/IntelliJ IDEA Ultimate.app" "$idedir/bin"
cp "$root/test/stubs/ssh" "$tmp/bin/ssh"
cp "$root/test/stubs/cursor" "$cli"
cp "$root/test/stubs/remote-dev-server.sh" "$idedir/bin/remote-dev-server.sh"
chmod +x "$tmp/bin/ssh" "$cli" "$idedir/bin/remote-dev-server.sh"

fails=0
check() {
  if [ "$2" = "$3" ]; then
    printf 'ok   %s\n' "$1"
  else
    printf 'FAIL %s\n  want: %s\n  got:  %s\n' "$1" "$2" "$3"
    fails=$((fails + 1))
  fi
}

launch() { "$root/bin/cursor-open-launch" -n "$@" 2>&1; }
emit() { "$root/bin/cursor-open" "$@" 2>&1; }

CO_ROOT=$root
. "$root/lib/common.sh"

check urlenc "/a%20b/%C3%BC%3Fx%23" "$(co_urlenc '/a b/ü?x#')"
check urlenc-nokeep "%2Fa" "$(co_urlenc '/a' '')"

check vscode-remote \
  "$cli --classic --folder-uri vscode-remote://ssh-remote+box/srv/wt%20one" \
  "$(launch cursor box '/srv/wt one')"
check vscode-flags \
  "$cli -n --folder-uri vscode-remote://ssh-remote+box/srv/x" \
  "$(CURSOR_OPEN_VSCODE_FLAGS=-n launch cursor box /srv/x)"
check vscode-scheme-fallback \
  "open vscode://vscode-remote/ssh-remote+box/srv/x" \
  "$(launch code box /srv/x)"
check vscode-local "$cli --classic /srv/x" "$(launch cursor - /srv/x)"
check jb-toolbox \
  "open jetbrains://gateway/ssh/environment?h=box&u=tester&p=2222&launchIde=true&ideHint=IU&projectHint=/srv/wt%20one" \
  "$(launch idea box '/srv/wt one')"
check jb-gateway \
  "open jetbrains-gateway://connect#type=ssh&host=box&port=2222&user=tester&idePath=$(co_urlenc "$idedir")&projectPath=/srv/x&deploy=false" \
  "$(CURSOR_OPEN_JB_REMOTE=gateway launch idea box /srv/x)"
check jb-local "open -a $tmp/apps/IntelliJ IDEA Ultimate.app /srv/x" "$(launch idea - /srv/x)"
check jb-hint-pycharm \
  "open jetbrains://gateway/ssh/environment?h=box&u=tester&p=2222&launchIde=true&ideHint=PY&projectHint=/srv/x" \
  "$(launch pycharm box /srv/x)"
check reject-host "cursor-open: invalid host" "$(launch cursor -rf /srv/x)"
check reject-path "cursor-open: path must be absolute and printable" "$(launch cursor box rel/x)"
check reject-editor "cursor-open: unknown editor: nope" "$(launch nope box /srv/x)"
check reject-editor-name "cursor-open: invalid editor name" "$(launch 'a b' box /srv/x)"

mkdir -p "$tmp/repo/sub"
git -C "$tmp/repo" init -q
real=$(cd "$tmp/repo" && pwd -P)
check emit-dry "|$real/sub" "$(cd "$tmp/repo/sub" && emit -n)"
check emit-gitroot "idea|$real" "$(cd "$tmp/repo/sub" && emit -n -r -e idea)"
check emit-arg "cursor|$real/sub" "$(emit -n -e cursor "$tmp/repo/sub")"
check emit-herdr-env "|$real/sub" "$(HERDR_ACTIVE_PANE_CWD=$tmp/repo/sub emit -n)"
check emit-nongit-r "|$tmp" "$(cd "$tmp" && emit -n -r)"
check emit-bad-editor "cursor-open: unknown editor: nope (see -l)" "$(emit -n -e nope /)"
check emit-menu "idea|$real" "$(printf '3\n' | "$root/bin/cursor-open" -m -n "$tmp/repo" 2>/dev/null)"
check emit-list-has-idea "idea" "$(emit -l | grep -x idea)"

emit -e idea "$tmp/repo" >/dev/null
check emit-writes "idea|$real" "$(cat "$HOME/.cursor-open/requests")"
check emit-dir-mode "700" "$(stat -c %a "$HOME/.cursor-open" 2>/dev/null || stat -f %Lp "$HOME/.cursor-open")"

mv "$HOME/.cursor-open/requests" "$tmp/saved-requests"
mkdir "$HOME/.cursor-open/requests"
status=0
output=$(emit "$tmp/repo") || status=$?
check emit-write-failure-status "1" "$status"
case $output in
  *'requested '*) check emit-write-failure-message "no success message" "$output" ;;
  *) check emit-write-failure-message "no success message" "no success message" ;;
esac
rmdir "$HOME/.cursor-open/requests"
mv "$tmp/saved-requests" "$HOME/.cursor-open/requests"

: >"$HOME/.cursor-open/requests"
printf 'cursor\n' >"$CURSOR_OPEN_CONFIG/editor"
printf 'testhost\n' >"$CURSOR_OPEN_CONFIG/hosts"

CURSOR_OPEN_DRY=1 setsid "$root/bin/cursor-open-watch" >/dev/null 2>&1 &
wpid=$!
sleep 1
emit -e idea "$tmp/repo" >/dev/null
emit "$tmp/repo/sub" >/dev/null
printf 'rm|-rf /\n' >>"$HOME/.cursor-open/requests"
printf 'cursor|relative\n' >>"$HOME/.cursor-open/requests"
sleep 2
kill -TERM "$wpid" 2>/dev/null
wait "$wpid" 2>/dev/null
check watch-stop-children "" "$(ps -o pid= -g "$wpid" 2>/dev/null | tr -d '[:space:]')"
check watch-cleanup-pipes "" "$(find "$CURSOR_OPEN_STATE" -name 'follow.*' -print)"

log=$CURSOR_OPEN_STATE/cursor-open.log
check watch-idea "1" "$(grep -c 'ideHint=IU' "$log")"
check watch-default-editor "1" "$(grep -c "ssh-remote+testhost$real/sub" "$log")"
check watch-rejects-bad-editor "1" "$(grep -c 'rejected request: rm|-rf /' "$log")"
check watch-rejects-relative "1" "$(grep -c 'rejected request: cursor|relative' "$log")"

special="$tmp/checkout & < > | \\ @HOME@"
mkdir -p "$special/integrations"
cp "$root/install.sh" "$special/install.sh"
cp -R "$root/bin" "$special/bin"
cp "$root/integrations/dev.cursor-open.watch.plist" "$special/integrations/"
printf '#!/bin/sh\nprintf "Darwin\\n"\n' >"$tmp/bin/uname"
printf '#!/bin/sh\nexit 0\n' >"$tmp/bin/launchctl"
chmod +x "$tmp/bin/uname" "$tmp/bin/launchctl"
status=0
"$special/install.sh" mac testhost >"$tmp/install-output" 2>&1 || status=$?
check install-special-path-status "0" "$status"
plist=$HOME/Library/LaunchAgents/dev.cursor-open.watch.plist
expected="$tmp/checkout &amp; &lt; &gt; | \\ @HOME@/bin/cursor-open-watch"
check install-special-path-value "    <string>$expected</string>" "$(grep -F "$expected" "$plist")"
cp "$plist" "$tmp/saved.plist"
rm "$special/integrations/dev.cursor-open.watch.plist"
status=0
"$special/install.sh" mac testhost >"$tmp/install-output" 2>&1 || status=$?
check install-failed-template-status "2" "$status"
check install-failed-template-preserves-plist "$(cat "$tmp/saved.plist")" "$(cat "$plist")"
check install-cleanup-tempfiles "" "$(find "$HOME/Library/LaunchAgents" -name '*.plist.*' -print)"
rm "$tmp/bin/uname" "$tmp/bin/launchctl"

if [ "$fails" -eq 0 ]; then
  printf '\nall passed\n'
else
  printf '\n%s failed\n' "$fails"
  exit 1
fi
