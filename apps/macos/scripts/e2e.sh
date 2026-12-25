#!/usr/bin/env bash
# Drives a real connect, switch and disconnect through the debug app and the
# `peony` command. The app runs in a temp home and finds its VPN clients only in
# a temp folder of stand-ins (PEONY_TOOLS_DIR, debug builds only), so no real
# tunnel is touched. Nothing outside the two temp folders is written except one
# preferences file, ~/Library/Preferences/PeonyE2E.plist, which is deleted on exit.
# macOS's Control Center also records the test app's menu bar item under trackedApplications in
# ~/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter.plist;
# that entry is replaced on each run and never removed, and this script can't prevent it.
set -euo pipefail
cd "$(dirname "$0")/.."

command -v jq >/dev/null || { echo "e2e: jq is needed to read the replies." >&2; exit 1; }

export SDKROOT="${SDKROOT:-$(scripts/sdk.sh)}"
swift build --product Peony
swift build --product peony-cli
bin="$(swift build --show-bin-path)"

# Short on purpose: the control socket path must stay under 104 bytes, and $TMPDIR is too long.
home="$(mktemp -d /tmp/peony-e2e.XXXXXX)"
tools="$(mktemp -d /tmp/peony-e2e-tools.XXXXXX)"
app=""
late=""
alpha=""

# The process with this PID is still the test app, not something that took the PID after it exited.
is_test_app() { [[ "$(ps -o comm= -p "$app" 2>/dev/null)" == *PeonyE2E ]]; }

cleanup() {
  # A second Ctrl-C must not cut this short and leave the app or the temp folders behind.
  trap '' INT TERM
  set +e
  # Before the app goes: a client that outlives it would run `open -g -b app.peony.Peony` and start the installed Peony.
  for pid in $late $alpha; do
    kill "$pid" 2>/dev/null
    wait "$pid" 2>/dev/null
  done
  if [[ -n "$app" ]]; then
    is_test_app && kill "$app" 2>/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
      is_test_app || break
      sleep 0.25
    done
    is_test_app && kill -9 "$app" 2>/dev/null
    wait "$app" 2>/dev/null
  fi
  defaults delete PeonyE2E 2>/dev/null || true
  # `defaults delete` empties the domain but leaves a zero-key plist behind.
  rm -f "$HOME/Library/Preferences/PeonyE2E.plist"
  rm -rf "$home" "$tools"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# One `case` per argument, so a scenario that needs a new behaviour adds one line.
cat > "$tools/tailscale" <<'EOF'
#!/bin/bash
dir="${0%/*}"
echo "tailscale $*" >> "$dir/calls.log"
state="$dir/tailscale.state"
case "$*" in
  "status --json")
    # While tailscale.hang exists, status waits like a client whose service is wedged.
    [[ -e "$dir/tailscale.hang" ]] && sleep 30
    printf '{"BackendState":"%s","Self":{"TailscaleIPs":["100.64.0.1"]}}\n' "$(cat "$state")" ;;
  "up")
    [[ -e "$dir/tailscale.slow" ]] && sleep 2
    echo Running > "$state" ;;
  "down") echo Stopped > "$state" ;;
  *) exit 1 ;;
esac
EOF

cat > "$tools/netbird" <<'EOF'
#!/bin/bash
dir="${0%/*}"
echo "netbird $1" >> "$dir/calls.log"
state="$dir/netbird.state"
answers="$dir/netbird.answers"
case "$*" in
  "status --json")
    # Each call takes the next line of netbird.answers, "<management.connected> <daemonStatus>", and the
    # last line stays. "-" leaves daemonStatus out, like an older NetBird. "fail" gives no answer. With
    # "held" as a third field, the answer waits for netbird.let-go.
    if [[ -s "$answers" ]]; then
      read -r connected daemon held < "$answers"
      [[ "$(wc -l < "$answers")" -le 1 ]] || sed -i '' 1d "$answers"
    else
      connected="$(cat "$state")"
      [[ "$connected" == true ]] && daemon=Connected || daemon=Idle
    fi
    [[ -z "$held" ]] || touch "$dir/netbird.holding"
    # Peony gives up on an answer after 5 s, so a held one never has to wait longer.
    for _ in $(seq 60); do
      [[ -n "$held" && ! -e "$dir/netbird.let-go" ]] || break
      sleep 0.1
    done
    [[ "$connected" != fail ]] || exit 1
    [[ "$daemon" == - ]] && daemon="" || daemon="\"daemonStatus\":\"$daemon\","
    [[ "$connected" == true ]] && ip=100.92.0.2/16 || ip=""
    printf '{%s"management":{"connected":%s},"netbirdIp":"%s"}\n' "$daemon" "$connected" "$ip" ;;
  "up"|"up --no-browser")
    if [[ -e "$dir/netbird.expired" ]]; then
      if [[ "$*" == "up" ]]; then
        touch "$dir/browser.opened"
      else
        printf 'Use this URL to '
        sleep 0.05
        printf 'log in:\n\nhttps://login.invalid/private-code\n'
        sleep 10
      fi
      exit 1
    fi
    # A slow `up` can return after the user has already picked another VPN.
    held=""
    for _ in $(seq 200); do
      [[ -e "$dir/netbird.hold" ]] || break
      held=1
      sleep 0.1
    done
    [[ -z "$held" ]] || sleep 0.5
    rm -f "$answers"
    [[ ! -e "$dir/netbird.answers-after-up" ]] || mv "$dir/netbird.answers-after-up" "$answers"
    echo true > "$state" ;;
  "down") rm -f "$dir/netbird.hold" "$answers"; echo false > "$state" ;;
  *) exit 1 ;;
esac
EOF

chmod +x "$tools/tailscale" "$tools/netbird"
echo Stopped > "$tools/tailscale.state"
echo false > "$tools/netbird.state"
: > "$tools/calls.log"

# Only a Tailscale and a NetBird profile: the app adopts a running tunnel of a kind it has a profile for.
mkdir -p "$home/Library/Application Support/Peony"
cat > "$home/Library/Application Support/Peony/profiles.json" <<'EOF'
[
  {"destinations": [], "id": "00000000-0000-0000-0000-0000000000A1",
   "kind": {"tailscale": {}}, "name": "Alpha"},
  {"destinations": [], "id": "00000000-0000-0000-0000-0000000000B2",
   "kind": {"netBird": {"_0": {"managementURL": ""}}}, "name": "Beta"}
]
EOF

# Without CFFIXED_USER_HOME this would talk to the installed Peony.
peony() { CFFIXED_USER_HOME="$home" "$bin/peony-cli" "$@"; }

# Preferences ignore CFFIXED_USER_HOME and are named after the executable. Under its own name the app would
# read and write the debug domain `Peony` (including globalShortcuts), so run a copy under a name of its own.
cp "$bin/Peony" "$tools/PeonyE2E"
defaults delete PeonyE2E 2>/dev/null || true
CFFIXED_USER_HOME="$home" PEONY_TOOLS_DIR="$tools" "$tools/PeonyE2E" > "$home/app.log" 2>&1 &
app=$!

# connect and disconnect open the installed Peony when nothing answers, so send nothing but status until it does.
ready=""
for _ in $(seq 120); do
  if peony status --json >/dev/null 2>&1; then ready=1; break; fi
  kill -0 "$app" 2>/dev/null || break
  sleep 0.25
done
if [[ -z "$ready" ]]; then
  socket="$home/Library/Application Support/Peony/control.sock"
  echo "e2e: the debug app never answered on $socket (${#socket} bytes). Its output:" >&2
  cat "$home/app.log" >&2
  exit 1
fi

code=0
seen=""
failures=0

# connect and disconnect open the installed Peony when nothing answers, so never send one once the test app is gone.
require_test_app() {
  if ! kill -0 "$app" 2>/dev/null; then
    echo "e2e: the test app (pid $app) is gone, so nothing more is sent: connect would open the installed Peony. Its output:" >&2
    cat "$home/app.log" >&2
    exit 1
  fi
}

not_available() {
  echo "e2e: Peony isn't available (peony $* exited 3), so the run stops here. The app's output:" >&2
  cat "$home/app.log" >&2
  exit 1
}

drive() {
  require_test_app
  code=0
  seen="$(peony "$@" --json 2>&1)" || code=$?
  [[ "$code" != 3 ]] || not_available "$@"
}

# reply <exit code> [jq filter]: the last reply exited with that code and its JSON satisfies the filter.
reply() {
  [[ "$code" == "$1" ]] || return 1
  [[ $# -lt 2 ]] || jq -e "$2" >/dev/null <<<"$seen"
}

called() { grep -c -x -- "$1" "$tools/calls.log" || true; }

# The first line of calls.log equal to $1 comes before the first equal to $2.
called_before() {
  awk -v a="$1" -v b="$2" '$0 == a && !x { x = NR } $0 == b && !y { y = NR } END { exit !(x && y && x < y) }' "$tools/calls.log"
}

check() {
  local what="$1"
  shift
  if "$@"; then
    echo "ok $what"
  else
    echo "FAIL $what (exit $code)"
    sed 's/^/     /' <<<"$seen"
    failures=$((failures + 1))
  fi
}

# The gate: send connect and disconnect only to an app that is off and holds exactly the two test VPNs.
# If CFFIXED_USER_HOME stopped redirecting the socket or the VPN list, this would be the installed Peony.
only_the_test_app='.tunnel.state == "off" and ([.vpns[].id] == ["00000000-0000-0000-0000-0000000000A1","00000000-0000-0000-0000-0000000000B2"])'
drive status
if ! reply 0 "$only_the_test_app"; then
  echo "e2e: the app on the socket isn't the test app, so nothing else is sent. status exited $code and said:" >&2
  sed 's/^/     /' <<<"$seen" >&2
  exit 1
fi
check "the tunnel starts off" reply 0 "$only_the_test_app"

drive connect Alpha
check "connecting Alpha turns Tailscale on" \
  reply 0 '.outcome == "done" and .tunnel.state == "on" and .tunnel.vpn.name == "Alpha" and .tunnel.address == "100.64.0.1"'

drive connect Beta
check "connecting Beta switches to NetBird" \
  reply 0 '.outcome == "done" and .tunnel.state == "on" and .tunnel.vpn.name == "Beta" and .tunnel.address == "100.92.0.2"'

switched_off_first() {
  called_before "tailscale down" "netbird up" && [[ "$(<"$tools/tailscale.state")" == Stopped ]]
}
check "the switch turned Tailscale off before NetBird came up" switched_off_first

drive connect Beta
repeat_left_it_alone() {
  reply 0 '.outcome == "done"' && [[ "$(called "netbird up")" == 1 ]]
}
check "connecting Beta again doesn't restart NetBird" repeat_left_it_alone

drive disconnect
disconnected() {
  reply 0 '.tunnel.state == "off"' && [[ "$(<"$tools/netbird.state")" == false ]]
}
check "disconnect turns NetBird off" disconnected

touch "$tools/netbird.expired"
drive connect Beta --timeout 5
needs_sign_in() {
  [[ ! -e "$tools/browser.opened" && "$seen" != *private-code* ]] &&
    reply 1 '.tunnel.state == "failed" and (.tunnel.failure.message | contains("Sign In"))'
}
check "NetBird asks for sign-in in Peony without opening a browser or exposing the login URL" needs_sign_in
rm -f "$tools/netbird.expired"
drive connect Beta
check "NetBird reconnects with a valid session" reply 0 '.tunnel.address == "100.92.0.2"'
drive disconnect
check "disconnect after reconnect turns NetBird off" disconnected

drive connect Nope
check "an unknown name exits 4" reply 4

# Tailscale's status never answers. The connect must fail on its own, well before the reply's 20 s timeout.
touch "$tools/tailscale.hang"
started=$SECONDS
drive connect Alpha --timeout 20
elapsed=$((SECONDS - started))
rm -f "$tools/tailscale.hang"
failed_quickly() {
  reply 1 '.tunnel.state == "failed"' && (( elapsed < 12 ))
}
check "a Tailscale status that never answers fails the connect within 12 s" failed_quickly

drive disconnect
check "disconnect after the unanswered status leaves the tunnel off" reply 0 '.tunnel.state == "off"'

# Both clients are slow, so NetBird's `up` returns while Alpha is still connecting.
# Both clients start directly, not through `peony`: through the function $! would be a subshell, and killing it leaves peony-cli running.
touch "$tools/netbird.hold" "$tools/tailscale.slow"
ups="$(called "netbird up")"
require_test_app
CFFIXED_USER_HOME="$home" "$bin/peony-cli" connect Beta --timeout 15 --json > "$home/late.json" 2>&1 &
late=$!
for _ in $(seq 100); do
  [[ "$(called "netbird up")" -gt "$ups" ]] && break
  kill -0 "$late" 2>/dev/null || break
  sleep 0.1
done

# `peony connect` only looks once its own connect has finished, so a failure shown in between is
# visible to the panel and `peony status` alone.
require_test_app
CFFIXED_USER_HOME="$home" "$bin/peony-cli" connect Alpha --timeout 15 --json > "$home/alpha.json" 2>&1 &
alpha=$!
failed_meanwhile=""
while kill -0 "$alpha" 2>/dev/null; do
  drive status
  reply 0 '.tunnel.state == "failed"' && failed_meanwhile="$seen"
  sleep 0.1
done

alpha_code=0
wait "$alpha" || alpha_code=$?
alpha=""
late_code=0
wait "$late" || late_code=$?
late=""
rm -f "$tools/netbird.hold" "$tools/tailscale.slow"

code=$alpha_code
seen="$(<"$home/alpha.json")"
[[ "$code" != 3 ]] || not_available connect Alpha
check "picking Alpha while NetBird is still connecting leaves Alpha on" \
  reply 0 '.outcome == "done" and .tunnel.state == "on" and .tunnel.vpn.name == "Alpha"'
check "only Tailscale is running after the interrupted switch" \
  test "$(<"$tools/tailscale.state")/$(<"$tools/netbird.state")" = "Running/false"

code=0
seen="$failed_meanwhile"
check "Alpha never shows a failure while it connects" [ -z "$failed_meanwhile" ]

code=$late_code
seen="$(<"$home/late.json")"
[[ "$code" != 3 ]] || not_available connect Beta
check "the replaced connect to Beta is interrupted by the other request" reply 6

drive disconnect
check "disconnect after the late NetBird returned turns everything off" \
  reply 0 '.tunnel.state == "off"'

# What NetBird answers from now on, one argument for each status call. The last one stays.
# Moved into place, because Peony may be asking meanwhile and an empty file reads as connected.
netbird_answers() {
  printf '%s\n' "$@" > "$tools/netbird.answers-next"
  mv "$tools/netbird.answers-next" "$tools/netbird.answers"
}

# replay interfaces|sleep|wake: macOS reports that event to the test app.
replay() {
  require_test_app
  echo "$1" > "$tools/system-event"
  kill -USR1 "$app"
  for _ in $(seq 50); do
    [[ -e "$tools/system-event" ]] || return 0
    sleep 0.1
  done
  echo "e2e: the test app never took the $1 event." >&2
  exit 1
}

status_calls() { grep -c "^$client status" "$tools/calls.log" || true; }
other_calls() { grep -v "^$client status" "$tools/calls.log"; }

# begin_on <VPN> <its client>: connects, and remembers what the clients had been asked by then.
begin_on() {
  client="$2"
  drive connect "$1"
  check "$1 is on before the next event" reply 0 '.outcome == "done" and .tunnel.state == "on"'
  statuses="$(status_calls)"
  commands="$(other_calls)"
  rm -f "$tools/netbird.holding" "$tools/netbird.let-go"
}

# How often Peony asked the client for its status since begin_on, and whether it asked for nothing else.
looks() { echo $(( $(status_calls) - statuses )); }
ran_nothing() { [[ "$(other_calls)" == "$commands" ]]; }

# Follows the tunnel until it is no longer on. The limit is for a loaded Mac, where one look can take seconds.
wait_until_not_on() {
  local end=$((SECONDS + 90))
  while (( SECONDS < end )); do
    drive status
    reply 0 '.tunnel.state == "on"' || return 0
    sleep 0.1
  done
}

# Follows the tunnel until the client has been asked $1 times and its last answer has had time to show.
# Stops early, with the reply in $seen, if the tunnel is ever not on.
watch_looks() {
  local end=$((SECONDS + 60)) spare=5
  while (( SECONDS < end && spare > 0 )); do
    drive status
    reply 0 '.tunnel.state == "on"' || return 0
    (( $(looks) < $1 )) || spare=$((spare - 1))
    sleep 0.1
  done
}

# Returns once the client holds an answer. let_go lets it answer.
wait_for_held_look() {
  local end=$((SECONDS + 60))
  while (( SECONDS < end )); do
    [[ ! -e "$tools/netbird.holding" ]] || return 0
    sleep 0.1
  done
  echo "e2e: Peony never asked NetBird." >&2
  exit 1
}
let_go() { touch "$tools/netbird.let-go"; }

still_on() { reply 0 '.tunnel.state == "on"' && (( $(looks) >= $1 )) && ran_nothing; }
# Peony looks again after 1 s, so a second look would have come by now.
looked_once() { sleep 2; [[ "$(looks)" == 1 ]]; }
still_on_netbird() { still_on "$1" && reply 0 '.tunnel.address == "100.92.0.2"'; }
signed_out() {
  reply 0 '.tunnel.state == "failed" and (.tunnel.failure.message | contains("signed you out") and contains("Sign In"))' && ran_nothing
}
off_after() { reply 0 '.tunnel.state == "off"' && [[ "$(looks)" == "$1" ]] && ran_nothing; }

begin_on Beta netbird
netbird_answers "false Connected" "false Connecting" "false SessionExpired" "false NeedsLogin"
replay interfaces
wait_until_not_on
check "a NetBird sign-in that expires while on asks for Sign In" signed_out
drive connect Beta
check "NetBird connects again after its sign-in expired" \
  reply 0 '.outcome == "done" and .tunnel.state == "on" and .tunnel.address == "100.92.0.2"'

begin_on Beta netbird
netbird_answers "false Connected" "false Connecting" "true Connected"
replay interfaces
watch_looks 3
check "NetBird stays on while it reconnects by itself" still_on_netbird 3

begin_on Beta netbird
netbird_answers "fail" "fail" "true Connected"
replay interfaces
watch_looks 3
check "NetBird that doesn't answer for a moment stays on" still_on_netbird 3

# DaemonFollowTests covers more looks than Peony gives a daemon that says nothing new.
begin_on Beta netbird
netbird_answers "false Connecting"
replay interfaces
watch_looks 14
check "NetBird stays on while it takes long to reconnect" still_on_netbird 14
netbird_answers "false NeedsLogin"
wait_until_not_on
check "a NetBird sign-in that expired during a long reconnect asks for Sign In" signed_out

begin_on Beta netbird
netbird_answers "false Connecting"
replay interfaces
watch_looks 2
check "NetBird is on while Peony waits for it to reconnect" still_on_netbird 2
drive disconnect
# The connect takes the first answer. A look left over from before would take the second and keep looking.
printf '%s\n' "true Connected" "false Connecting" > "$tools/netbird.answers-after-up"
begin_on Beta netbird
sleep 3
drive status
left_alone() { still_on_netbird 0 && [[ "$(looks)" == 0 ]]; }
check "disconnecting ends the wait, so the next connection is left alone" left_alone

begin_on Beta netbird
replay sleep
netbird_answers "false Idle"
replay interfaces
watch_looks 1
check "NetBird that turned itself off for sleep still shows on" still_on_netbird 1
check "Peony asks NetBird once while the Mac is asleep" looked_once
netbird_answers "false Idle" "false Connecting" "true Connected"
replay wake
watch_looks 4
check "NetBird that comes back after sleep stayed on" still_on_netbird 4

# Idle for longer than Peony waits while awake, with the interface change that a wake brings.
begin_on Beta netbird
replay sleep
netbird_answers "false Idle"
replay interfaces
watch_looks 1
idle=()
for _ in $(seq 12); do idle+=("false Idle"); done
netbird_answers "${idle[@]}" "false Connecting" "false NeedsLogin"
replay wake
replay interfaces
wait_until_not_on
check "a NetBird sign-in that expired during sleep asks for Sign In" signed_out

# The wake comes while the first look is out, and ends the wait that would take the first Idle as final.
begin_on Beta netbird
netbird_answers "false Connecting held" "false Idle" "false Idle" "false Connecting" "true Connected"
replay interfaces
wait_for_held_look
replay wake
let_go
watch_looks 5
check "NetBird that comes back stayed on after a wake while Peony was asking" still_on_netbird 5

begin_on Beta netbird
netbird_answers "false -"
replay interfaces
wait_until_not_on
check "an older NetBird that isn't connected is off at once" off_after 1

begin_on Beta netbird
netbird_answers "false Idle"
replay interfaces
wait_until_not_on
check "NetBird turned off elsewhere is off at once" off_after 1

# The second change comes while the first look is out, so the "connected" it brings back is too old to trust.
begin_on Beta netbird
netbird_answers "true Connected held" "false Idle"
replay interfaces
wait_for_held_look
replay interfaces
sleep 1.5 # Peony waits 0.5 s for the interfaces to settle.
let_go
wait_until_not_on
check "NetBird turned off while Peony was asking is off" off_after 2

begin_on Alpha tailscale
replay sleep
echo Stopped > "$tools/tailscale.state"
replay interfaces
watch_looks 1
check "Tailscale that stopped for sleep still shows on" still_on 1
check "Peony asks Tailscale once while the Mac is asleep" looked_once
echo Running > "$tools/tailscale.state"
replay wake
watch_looks 2
check "Tailscale that comes back after sleep stayed on" still_on 2

begin_on Alpha tailscale
echo NeedsLogin > "$tools/tailscale.state"
replay interfaces
wait_until_not_on
check "Tailscale that is signed out while on is off" off_after 1

if (( failures > 0 )); then
  echo "e2e: $failures checks failed. The stand-ins were called with:" >&2
  sed 's/^/     /' "$tools/calls.log" >&2
  exit 1
fi
echo "e2e: all checks passed"
