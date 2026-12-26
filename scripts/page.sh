#!/bin/bash
# usage: page.sh HOST FOLDER SECONDS [QUERY]   opens a page from tests, such as tests/Security, in Safari on a device reached over SSH, then prints WebKit's processes, new crash reports and what the page found
# The device needs icli, or a tool of your own named tsumugi-open that takes an app's identifier and an address. Safari is closed first. Give each run its own PORT if the last one may still be open.
set -uo pipefail
cd "$(dirname "$0")/.."
host=$1 folder=$2 seconds=$3 query=${4:-}
export PORT=${PORT:-8787}
mkdir -p build
report=build/report-$host.txt

python3 scripts/serve.py "$report" "$folder" & server=$!
ssh -N -o ControlMaster=no -o ControlPath=none -o ExitOnForwardFailure=yes -R "127.0.0.1:$PORT:127.0.0.1:$PORT" "$host" & tunnel=$!
trap 'kill $server $tunnel 2>/dev/null' EXIT
sleep 1.5

ssh "$host" "ADDRESS='http://localhost:$PORT/?$query' SECONDS_OPEN=$seconds bash -s" <<'DEVICE'
PATH=$PATH:/usr/local/bin
root=
[ -d /rootfs/var ] && root=/rootfs
crashes=$root/var/mobile/Library/Logs/CrashReporter

if command -v icli >/dev/null; then
    export ICLI_LEASE=$(icli lease acquire --owner tsumugi 2>/dev/null | sed -n 's/.*"token" *: *"\([^"]*\)".*/\1/p')
    [ -n "$ICLI_LEASE" ] || { echo "something else is using this device"; exit 1; }
    trap 'icli lease release >/dev/null 2>&1' EXIT
fi

killall -9 MobileSafari 2>/dev/null
touch /tmp/tsumugi-start
sleep 1

if command -v icli >/dev/null; then
    icli unlock >/dev/null 2>&1
    icli url open "$ADDRESS" >/dev/null 2>&1
else
    tsumugi-open com.apple.mobilesafari "$ADDRESS"
fi
sleep "$SECONDS_OPEN"

"$(command -v $root/bin/ps || command -v ps)" -axo pid=,command= | grep -E "MobileSafari|apple.WebKit" | grep -v grep | cut -c1-140
find $crashes -maxdepth 1 -name '*.ips*' -newer /tmp/tsumugi-start
DEVICE

echo "== report"
cat "$report"
