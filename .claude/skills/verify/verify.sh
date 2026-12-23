#!/usr/bin/env bash
# Driver for the Nonstop verification skill. Usage: verify.sh <command> [arguments]
#   doctor                 read-only health report of the simulator, the build and the app
#   launch [app args...]   build, install and start the app; wait until Home has loaded
#   shot <name>            save a screenshot of the simulator to the run folder
#   logs                   save the app log of this run to the run folder
#   test <id> [<id>...]    run UI tests, e.g. NonstopUITests/SettingsUITests/testSignInButtonVisibleWhenSignedOut
#   cleanup                stop what this run started and release the lock; evidence stays
set -euo pipefail

ROOT="$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)"
WORKSPACE="$ROOT/Nonstop.xcworkspace"
SIM_NAME="$(cd "$ROOT" && just --evaluate sim)"
DERIVED="$(cd "$ROOT" && just --evaluate derived)"
BUILT_APP="$DERIVED/Build/Products/Debug-iphonesimulator/Nonstop.app"
BUNDLE_ID="com.pehban.nonstop"
VERIFY_ROOT="${NONSTOP_VERIFY_DIR:-$HOME/DevTemp/nonstop/verify}"
LOCK="$VERIFY_ROOT/lock"
CURRENT="$VERIFY_ROOT/current"
READY_TIMEOUT_SECONDS="${NONSTOP_VERIFY_READY_TIMEOUT:-60}"

say() { printf '%s\n' "$*"; }
die() { printf 'FAIL %s\n' "$*" >&2; exit 1; }

device_line() {
    local lines
    lines="$(xcrun simctl list devices available | grep -E "^ +$SIM_NAME \(" || true)"
    { printf '%s\n' "$lines" | grep -F "(Booted)" || printf '%s\n' "$lines"; } | head -1
}
udid() { device_line | grep -oE '[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}' | head -1; }
is_booted() { device_line | grep -qF "(Booted)"; }
app_pid() {
    xcrun simctl spawn "$1" launchctl list 2>/dev/null \
        | awk -v id="UIKitApplication:$BUNDLE_ID" 'index($3, id) == 1 && $1 != "-" { print $1; exit }'
}
installed_app() { xcrun simctl get_app_container "$1" "$BUNDLE_ID" app 2>/dev/null || true; }
main_binary() { if [ -f "$1/Nonstop.debug.dylib" ]; then say "$1/Nonstop.debug.dylib"; else say "$1/Nonstop"; fi; }
other_xcodebuild() { pgrep -fl "xcodebuild.*Nonstop.xcworkspace" | grep -v " $$ " || true; }

run_dir() {
    [ -f "$CURRENT" ] || die "no run: start one with 'verify.sh launch' or 'verify.sh test <id>'"
    cat "$CURRENT"
}
lock_owner() { [ -f "$LOCK/run" ] && cat "$LOCK/run" || true; }
start_run() {
    mkdir -p "$VERIFY_ROOT/runs"
    if ! mkdir "$LOCK" 2>/dev/null; then
        local owner; owner="$(lock_owner)"
        die "the simulator is in use by run $owner. Run 'verify.sh cleanup' if that run is yours and finished."
    fi
    local dir="$VERIFY_ROOT/runs/$(date -u +%Y%m%dT%H%M%SZ)-$$"
    mkdir -p "$dir/shots" "$dir/logs"
    say "$dir" > "$LOCK/run"
    say "$dir" > "$CURRENT"
    date '+%Y-%m-%d %H:%M:%S' > "$dir/started"
    git -C "$ROOT" rev-parse --short HEAD > "$dir/commit"
    git -C "$ROOT" status --short > "$dir/worktree-status"
    say "$dir"
}
ensure_run() {
    if [ -d "$LOCK" ] && [ -f "$CURRENT" ] && [ "$(lock_owner)" = "$(cat "$CURRENT")" ]; then cat "$CURRENT"; else start_run; fi
}
ensure_booted() {
    local id="$1" dir="$2"
    if ! is_booted; then
        xcrun simctl boot "$id"
        xcrun simctl bootstatus "$id" >/dev/null
        touch "$dir/booted-by-this-run"
    fi
}

cmd_doctor() {
    local failed=0 id app built installed newer
    id="$(udid)"
    if [ -z "$id" ]; then say "FAIL simulator: no available device named '$SIM_NAME' (set NONSTOP_SIM)"; exit 1; fi
    if is_booted; then say "ok   simulator: $SIM_NAME $id is booted"; else say "WARN simulator: $SIM_NAME $id is not booted ('launch' boots it)"; fi
    if [ -d "$BUILT_APP" ]; then
        say "ok   build: $BUILT_APP ($(date -r "$(main_binary "$BUILT_APP")" '+%Y-%m-%d %H:%M'))"
        newer="$(find "$ROOT/NonstopIOS/Sources" "$ROOT/NonstopApp/Sources" "$ROOT/NonstopApp/NonstopApp" -name '*.swift' -newer "$(main_binary "$BUILT_APP")" 2>/dev/null | head -3)"
        if [ -n "$newer" ]; then say "WARN build: sources are newer than the build, e.g. $(say "$newer" | head -1 | sed "s|$ROOT/||")"; fi
    else
        say "WARN build: no simulator build at $BUILT_APP ('launch' makes it)"
    fi
    if is_booted; then
        installed="$(installed_app "$id")"
        if [ -z "$installed" ]; then
            say "WARN app: $BUNDLE_ID is not installed ('launch' installs it)"
        elif [ -d "$BUILT_APP" ] && cmp -s "$(main_binary "$BUILT_APP")" "$(main_binary "$installed")"; then
            say "ok   app: the installed app is the current build"
        else
            say "WARN app: the installed app is not the current build ('launch' installs the build)"
        fi
        app="$(app_pid "$id")"
        if [ -n "$app" ]; then say "ok   process: $BUNDLE_ID runs with pid $app"; else say "ok   process: $BUNDLE_ID does not run"; fi
        built="$(xcrun simctl spawn "$id" log show --last 15m --style compact \
            --predicate "subsystem == \"$BUNDLE_ID\" AND category == \"Home\" AND eventMessage CONTAINS \"load complete\"" 2>/dev/null | grep -F "load complete" | tail -1 || true)"
        if [ -n "$built" ]; then say "ok   home: ${built##*] }"; else say "ok   home: no Home load in the last 15 minutes"; fi
    fi
    if [ -d "$LOCK" ]; then say "WARN lock: run $(lock_owner) holds the simulator"; else say "ok   lock: free"; fi
    if [ -n "$(other_xcodebuild)" ]; then say "FAIL xcodebuild: another build or test uses this workspace now"; failed=1; fi
    say "ok   commit: $(git -C "$ROOT" rev-parse --short HEAD) with $(git -C "$ROOT" status --short | wc -l | tr -d ' ') changed files"
    exit "$failed"
}

log_line_since() {
    xcrun simctl spawn "$1" log show --start "$2" --style compact \
        --predicate "subsystem == \"$BUNDLE_ID\" AND category == \"$3\" AND eventMessage CONTAINS \"$4\"" 2>/dev/null | grep -F "$4" | tail -1 || true
}
starts_on_home() {
    local tab; tab="$(grep -E '^--uitesting-initial-tab=' "$1/launch-arguments" | tail -1 | cut -d= -f2 || true)"
    [ -z "$tab" ] || [ "$tab" = "home" ]
}
wait_until_ready() {
    local id="$1" dir="$2" started deadline line
    started="$(cat "$dir/launched")"
    deadline=$(( $(date +%s) + READY_TIMEOUT_SECONDS ))
    while [ "$(date +%s)" -lt "$deadline" ]; do
        [ -n "$(app_pid "$id")" ] || die "the app stopped during start. Run 'verify.sh logs' and read the log."
        if starts_on_home "$dir"; then
            line="$(log_line_since "$id" "$started" Home "load complete")"
            if [ -n "$line" ]; then say "ready: Home ${line##*] }"; return 0; fi
        else
            line="$(log_line_since "$id" "$started" RootView "MainTabView")"
            if [ -n "$line" ]; then say "ready: the tab bar is on screen. Home loads when its tab opens."; return 0; fi
        fi
        sleep 2
    done
    die "the app runs, but it was not ready in ${READY_TIMEOUT_SECONDS}s. Run 'verify.sh logs' and 'verify.sh shot stuck'."
}

cmd_launch() {
    local dir id
    [ -z "$(other_xcodebuild)" ] || die "another xcodebuild uses this workspace"
    dir="$(start_run)"
    id="$(udid)"; [ -n "$id" ] || die "no available device named '$SIM_NAME'"
    xcodebuild build -workspace "$WORKSPACE" -scheme Nonstop -destination "id=$id" -derivedDataPath "$DERIVED" CODE_SIGN_IDENTITY=- -quiet \
        > "$dir/logs/build.log" 2>&1 || die "build failed: see $dir/logs/build.log"
    ensure_booted "$id" "$dir"
    xcrun simctl install "$id" "$BUILT_APP"
    date '+%Y-%m-%d %H:%M:%S' > "$dir/launched"
    printf '%s\n' "$@" > "$dir/launch-arguments"
    xcrun simctl launch --terminate-running-process "$id" "$BUNDLE_ID" "$@" | awk '{ print $NF }' > "$dir/app.pid"
    wait_until_ready "$id" "$dir"
    say "run: $dir"
}

cmd_shot() {
    [ $# -eq 1 ] || die "usage: verify.sh shot <name>"
    local dir count file; dir="$(run_dir)"
    count="$(find "$dir/shots" -name '*.png' | wc -l | tr -d ' ')"
    file="$dir/shots/$(printf '%02d' $((count + 1)))-$1.png"
    xcrun simctl io "$(udid)" screenshot "$file" >/dev/null 2>&1
    say "$file"
}

cmd_logs() {
    local dir file; dir="$(run_dir)"
    file="$dir/logs/app-$(date +%H%M%S).log"
    xcrun simctl spawn "$(udid)" log show --start "$(cat "$dir/started")" --style compact \
        --predicate "subsystem == \"$BUNDLE_ID\" AND NOT (category IN {\"Auth\", \"Credentials\"})" > "$file" 2>/dev/null
    say "$file ($(wc -l < "$file" | tr -d ' ') lines; the Auth and Credentials categories are left out)"
}

cmd_test() {
    [ $# -ge 1 ] || die "usage: verify.sh test NonstopUITests/<Suite>[/<testMethod>] ..."
    [ -z "$(other_xcodebuild)" ] || die "another xcodebuild uses this workspace"
    local dir id count bundle status=0 only=()
    dir="$(ensure_run)"
    id="$(udid)"; [ -n "$id" ] || die "no available device named '$SIM_NAME'"
    ensure_booted "$id" "$dir"
    for test_id in "$@"; do only+=("-only-testing:$test_id"); done
    count="$(find "$dir" -maxdepth 1 -name 'test-*.xcresult' | wc -l | tr -d ' ')"
    bundle="$dir/test-$((count + 1)).xcresult"
    xcodebuild test -workspace "$WORKSPACE" -scheme Nonstop -destination "id=$id" -derivedDataPath "$DERIVED" \
        "${only[@]}" -resultBundlePath "$bundle" CODE_SIGN_IDENTITY=- > "$dir/logs/test-$((count + 1)).log" 2>&1 || status=$?
    grep -E "Test Case .* (passed|failed|skipped)|TEST SUCCEEDED|TEST FAILED|TEST EXECUTE|error:" "$dir/logs/test-$((count + 1)).log" | tail -40 || true
    if [ -d "$bundle" ]; then
        xcrun xcresulttool export attachments --path "$bundle" --output-path "$dir/test-$((count + 1))-attachments" >/dev/null 2>&1 || true
        xcrun xcresulttool export diagnostics --path "$bundle" --output-path "$dir/test-$((count + 1))-diagnostics" >/dev/null 2>&1 || true
    fi
    say "result bundle: $bundle"
    say "run: $dir"
    exit "$status"
}

cmd_cleanup() {
    [ -f "$CURRENT" ] || { say "nothing to clean"; exit 0; }
    local dir id started current
    dir="$(cat "$CURRENT")"
    id="$(udid)"
    if [ -f "$dir/app.pid" ] && [ -n "$id" ] && is_booted; then
        started="$(cat "$dir/app.pid")"; current="$(app_pid "$id")"
        if [ -n "$current" ] && [ "$current" = "$started" ]; then xcrun simctl terminate "$id" "$BUNDLE_ID"; say "stopped the app (pid $started)"; fi
    fi
    if [ -f "$dir/booted-by-this-run" ] && [ -n "$id" ] && is_booted; then xcrun simctl shutdown "$id"; say "shut down the simulator that this run booted"; fi
    if [ "$(lock_owner)" = "$dir" ]; then rm -rf "$LOCK"; fi
    rm -f "$CURRENT"
    say "evidence stays in: $dir"
}

command="${1:-}"; [ $# -gt 0 ] && shift
case "$command" in
    doctor) cmd_doctor "$@" ;;
    launch) cmd_launch "$@" ;;
    shot) cmd_shot "$@" ;;
    logs) cmd_logs "$@" ;;
    test) cmd_test "$@" ;;
    cleanup) cmd_cleanup "$@" ;;
    *) sed -n '2,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
