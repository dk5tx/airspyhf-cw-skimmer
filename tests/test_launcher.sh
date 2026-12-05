#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests src/skim with a fake SoapySDRUtil and a fake openskimmer (no hardware needed).
set -u
HERE=$(cd "$(dirname "$0")" && pwd); SRC=$HERE/../src
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
A=$T/bin/airspyhf-cw-skimmer
mkdir -p "$A/skim.d" "$A/openskimmer/.venv/bin" "$A/openskimmer/openskimmer" "$T/stub"
echo 'p.add_argument("--cq-only", action="store_true")' >"$A/openskimmer/openskimmer/main.py"   # patched
cp "$SRC/skim" "$A/skim"; cp "$SRC/bands.conf" "$A/skim.d/"
printf 'rx1\taaaaaaaaaaaaaaaa\t3.34\nrx2\tbbbbbbbbbbbbbbbb\t-\n' >"$A/skim.d/devices.conf"
printf 'MY_CALL=TE5T\n' >"$A/skim.d/skim.conf"
ln -s airspyhf-cw-skimmer/skim "$T/bin/skim"      # like the installer: a link in bin
ln -s skim "$T/bin/skim-40m"
cat >"$A/openskimmer/.venv/bin/openskimmer" <<'X'
#!/bin/sh
echo "ARGS: $*"; echo "RANGE=$SKIM_RANGE_KHZ EXCL=$SKIM_EXCLUDE_KHZ"
X
chmod +x "$A/skim" "$A/openskimmer/.venv/bin/openskimmer"
plug() { printf '#!/bin/sh\nfor s in %s; do printf "  serial = %%s\\n" $s; done\n' "$*" >"$T/stub/SoapySDRUtil"; chmod +x "$T/stub/SoapySDRUtil"; }
export PATH=$T/stub:$PATH
fails=0
expect() { # description, expected-rc, pattern, args...
  local d=$1 rc=$2 pat=$3; shift 3
  local out; out=$("$T/bin/skim" "$@" 2>&1); local r=$?
  if [ "$r" = "$rc" ] && grep -q -- "$pat" <<<"$out"; then echo "ok    $d"; else echo "FAIL  $d (rc=$r)"; echo "$out" | sed 's/^/      /'; fails=$((fails+1)); fi
}
plug aaaaaaaaaaaaaaaa
expect "named receiver, normal"        0 "band-offset 7030000=-23" 40m rx1
expect "no name, single receiver"      0 "serial=aaaaaaaaaaaaaaaa:7030000/192000" 40m
expect "contest window"                0 "RANGE=7000-7100 EXCL=7047-7051.5,7074-7082" 40m rx1 contest
expect "contest falls back to normal"  0 "RANGE=144000-144150" 2m contest
expect "160 m contest window"          0 "RANGE=1810-1910 EXCL=1840-1843" 160m rx1 contest
expect "extra options pass through"    0 "--workers process" 40m rx1 --workers process
expect "callsign from skim.conf"       0 "my-call TE5T" 40m rx1
expect "cq passes --cq-only"           0 "max-channels 250 --cq-only --workers process" 40m rx1 contest cq --workers process
expect "cq shown in status line"       0 "40m contest cq-only" 40m rx1 contest cq
echo 'unpatched' >"$A/openskimmer/openskimmer/main.py"
expect "cq without patch stops"        1 "needs the cq-only patch" 40m rx1 cq
expect "no cq, no patch needed"        0 "max-channels 250$" 40m rx1
echo 'p.add_argument("--cq-only", action="store_true")' >"$A/openskimmer/openskimmer/main.py"
expect "receiver not attached"         1 "not attached" 40m rx2
expect "no name/grid/qth: not passed"  0 "--patterns patt3ch.lst --max-channels 250$" 40m rx1
out=$(SKIM_OP_NAME=Ulf SKIM_GRID=JO41JW SKIM_QTH=Detmold "$T/bin/skim" 40m rx1 2>&1)
if grep -q -- "--op-name Ulf --grid JO41JW --qth Detmold" <<<"$out"; then echo "ok    name, locator, qth from environment"; else echo "FAIL  name, locator, qth from environment"; echo "$out" | sed 's/^/      /'; fails=$((fails+1)); fi
printf 'MY_CALL=TE5T\nOP_NAME=Conf\nGRID=JO42GA\n' >"$A/skim.d/skim.conf"
out=$("$T/bin/skim" 40m rx1 --grid JO41JW 2>&1)
if grep -q -- "--op-name Conf --grid JO42GA .*--grid JO41JW" <<<"$out" && ! grep -q -- "--qth" <<<"$out"; then echo "ok    skim.conf values, command line wins (last)"; else echo "FAIL  skim.conf values, command line wins"; echo "$out" | sed 's/^/      /'; fails=$((fails+1)); fi
printf 'MY_CALL=TE5T\n' >"$A/skim.d/skim.conf"
"$T/bin/skim-40m" rx1 >/dev/null 2>&1 && echo "ok    skim-40m symlink" || { echo "FAIL  skim-40m symlink"; fails=$((fails+1)); }
plug bbbbbbbbbbbbbbbb
expect "uncalibrated receiver warns"   0 "not calibrated" 2m rx2
expect "offset 0 when uncalibrated"    0 "band-offset 144075000=0" 2m rx2
plug aaaaaaaaaaaaaaaa bbbbbbbbbbbbbbbb
expect "two attached, no name"         1 "several HF+" 40m
plug cccccccccccccccc
expect "unregistered receiver"         0 "unregistered" 40m
expect "add registers it"              0 "added rx3" add rx3
grep -q 'rx3.cccccccccccccccc' "$A/skim.d/devices.conf" && echo "ok    devices.conf updated" || { echo "FAIL  devices.conf not updated"; fails=$((fails+1)); }
expect "add refuses reserved name"     1 "reserved" add 40m dddddddddddddddd
expect "add refuses cq as a name"      1 "reserved" add cq dddddddddddddddd
plug ""
expect "nothing attached"              1 "no Airspy HF+" 40m
printf 'MY_CALL=N0CALL\n' >"$A/skim.d/skim.conf"; plug aaaaaaaaaaaaaaaa
expect "refuses N0CALL"                1 "no callsign" 40m rx1
out=$(SKIM_CALL=SK1M "$T/bin/skim" 40m rx1 2>&1); grep -q "my-call SK1M" <<<"$out" && echo "ok    SKIM_CALL override" || { echo "FAIL  SKIM_CALL override"; fails=$((fails+1)); }
exit $((fails ? 1 : 0))
