#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests the RWM window logic of src/skim-cal (no hardware): "skim-cal --plan MINUTE SECOND [WAIT]".
set -u
HERE=$(cd "$(dirname "$0")" && pwd); CAL=$HERE/../src/skim-cal
fails=0
chk() { # minute second wait expected
  local got; got=$(bash "$CAL" --plan "$1" "$2" "$3")
  if [ "$got" = "$4" ]; then echo "ok    :$1:$2 wait=$3 -> $got"; else echo "FAIL  :$1:$2 wait=$3 -> '$got', expected '$4'"; fails=$((fails+1)); fi
}
chk 00 00 0 now        # start of the carrier window
chk 03 30 0 now
chk 06 59 0 now        # last second that still fits the 50 s recording before :08
chk 07 00 0 wwv        # too late for this window, next is 23 min away
chk 07 00 1 "wait 1380"
chk 08 05 0 wwv        # transmitter off
chk 15 00 0 wwv        # 1 Hz pulses
chk 15 00 1 "wait 900"
chk 27 00 0 "wait 180" # window less than 3 min away: wait for it
chk 26 59 0 wwv        # 4 min away
chk 28 30 0 "wait 90"
chk 29 50 0 "wait 10"
chk 30 00 0 now        # second window of the hour
chk 35 00 0 now
chk 37 00 0 wwv
chk 45 00 1 "wait 900"
chk 59 50 0 "wait 10"
chk 08 00 0 wwv        # leading zero in the minute must not be read as octal
chk 09 00 0 wwv
[ $fails = 0 ] && echo "ok    skim-cal window logic" || exit 1
