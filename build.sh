#!/usr/bin/env bash
# wannapizza Connect IQ build script
#
# Usage:
#   ./build.sh                 # build for default device (fenix5) -> bin/wannapizza.prg
#   ./build.sh <device>        # build for given device, e.g. ./build.sh edge530
#   ./build.sh products        # set manifest products = all downloaded devices that support datafields,
#                              #   minus the ones listed in excluded-devices.txt
#   ./build.sh all             # build every product in manifest.xml -> bin/<device>/wannapizza.prg
#   ./build.sh export          # build the store package -> bin/wannapizza.iq
#   ./build.sh run [device]    # build, then run in the simulator
#
# Environment overrides:
#   CIQ_SDK  path to Connect IQ SDK (default: from ~/.Garmin/ConnectIQ/current-sdk.cfg)
#   CIQ_KEY  developer key (default: ~/.Garmin/ConnectIQ/developer_key.der)
set -euo pipefail

cd "$(dirname "$0")"

CIQ_HOME="$HOME/.Garmin/ConnectIQ"
CIQ_SDK="${CIQ_SDK:-$(cat "$CIQ_HOME/current-sdk.cfg" 2>/dev/null | tr -d '\n')}"
CIQ_KEY="${CIQ_KEY:-$CIQ_HOME/developer_key.der}"
MONKEYC="$CIQ_SDK/bin/monkeyc"
APP=wannapizza

[ -x "$MONKEYC" ] || { echo "monkeyc not found (CIQ_SDK=$CIQ_SDK)"; exit 1; }
[ -f "$CIQ_KEY" ] || { echo "developer key not found: $CIQ_KEY"; exit 1; }

products() { grep -o '<iq:product id="[^"]*"' manifest.xml | sed 's/.*id="//;s/"//'; }

build_one() {
    local dev="$1" out="$2"
    mkdir -p "$(dirname "$out")"
    "$MONKEYC" -f monkey.jungle -d "$dev" -o "$out" -y "$CIQ_KEY" -w
}

cmd="${1:-fenix5}"
case "$cmd" in
    products)
        # Rewrite <iq:products> in manifest.xml with every downloaded device
        # whose compiler.json lists the "datafield" app type.
        python3 -I - "$CIQ_HOME/Devices" manifest.xml excluded-devices.txt <<'PY'
import json, os, re, sys
devdir, manifest, exfile = sys.argv[1], sys.argv[2], sys.argv[3]
excluded = set()
if os.path.isfile(exfile):
    for line in open(exfile):
        line = line.split("#", 1)[0].strip()
        if line:
            excluded.add(line)
ids = []
skipped = []
for d in sorted(os.listdir(devdir)):
    f = os.path.join(devdir, d, "compiler.json")
    if not os.path.isfile(f):
        continue
    c = json.load(open(f))
    if any(a.get("type") == "datafield" for a in c.get("appTypes", [])):
        dev = c.get("deviceId", d)
        (skipped if dev in excluded else ids).append(dev)
s = open(manifest).read()
block = "<iq:products>\n" + "".join(f'            <iq:product id="{i}"/>\n' for i in ids) + "        </iq:products>"
s = re.sub(r"<iq:products>.*?</iq:products>", block, s, flags=re.S)
open(manifest, "w").write(s)
print(f"{len(ids)} datafield-capable devices written to {manifest}"
      + (f" ({len(skipped)} excluded by {exfile}: {' '.join(skipped)})" if skipped else ""))
PY
        ;;
    all)
        fail=()
        for dev in $(products); do
            echo "=== $dev ==="
            build_one "$dev" "bin/$dev/$APP.prg" || fail+=("$dev")
        done
        if [ ${#fail[@]} -gt 0 ]; then echo "FAILED: ${fail[*]}"; exit 1; fi
        echo "All products built."
        ;;
    export)
        mkdir -p bin
        "$MONKEYC" -f monkey.jungle -e -r -o "bin/$APP.iq" -y "$CIQ_KEY" -w
        ;;
    run)
        dev="${2:-fenix5}"
        build_one "$dev" "bin/$APP.prg"
        pgrep -f "$CIQ_SDK/bin/simulator" >/dev/null || { "$CIQ_SDK/bin/connectiq" & sleep 5; }
        "$CIQ_SDK/bin/monkeydo" "bin/$APP.prg" "$dev"
        ;;
    *)
        build_one "$cmd" "bin/$APP.prg"
        ;;
esac
