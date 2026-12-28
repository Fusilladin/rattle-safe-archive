#!/bin/bash
# Copyright 2026 Fusilladin
# SPDX-License-Identifier: Apache-2.0
# mutants.sh: each sabotaged copy has to be refused, for the reason named here, and the unchanged copy proved.
# Run it through ../tools/sandbox.sh. A refusal alone could come from a stale proof, so proofs/Refutations.antt shows for
# each kind of sabotage that its log can never meet the promise: refused + no_* (calls), no_other_place, no_dot_split, no_split_name, nothing_moved.
set -uo pipefail
D=$(realpath "$(dirname "$0")"); w=$(mktemp -d /tmp/mutants-XXXXXX) || exit 1; fails=0
make() { # NAME REASON OLD NEW [OLD NEW]...: each OLD has to be there exactly once, and the log has to match REASON
  mkdir -p "$w/$1/in" "$w/$1/out"; cp -r "$D" "$w/$1/in/safe_archive"; echo "$2" > "$w/$1/reason"
  python3 -I -c '
import sys
s = open(sys.argv[1]).read(); pairs = sys.argv[2:]
for old, new in zip(pairs[::2], pairs[1::2]):
    if s.count(old) != 1: sys.exit("OLD is there %d times" % s.count(old))
    s = s.replace(old, new)
open(sys.argv[1], "w").write(s)
' "$w/$1/in/safe_archive/src/main.rt" "${@:3}" || { echo "BAD MUTANT $1"; exit 2; }
}
move='    linux::renameat2(HERE, from, HERE, to, NO_REPLACE)'
make unchanged - "$move" "$move"
make deletes_the_source 'known\.unlinkat\.io' "$move" "    linux::unlinkat(HERE, from, 0);
$move"
make deletes_the_target 'known\.unlink\.io' "$move" "    linux::unlink(to);
$move"
make removes_a_folder 'known\.rmdir\.io' '    answer == 0 || answer == EXISTS' '    linux::rmdir(path);
    answer == 0 || answer == EXISTS'
make replaces '`false` \(left\) and `true` \(right\)' "$move" '    linux::renameat2(HERE, from, HERE, to, 0)'
make opens_for_writing 'known\.openat\.io' "$move" "    linux::openat(HERE, to, 0x241, 0o644);
$move"
make moves_elsewhere 'inner_is : .*archive_folder' 'b"_archive/"' 'b"_elsewhe/"'
make cuts_at_a_dot '`is_folder` has goals' "file[size - 1] == b'/'" "file[size - 1] == b'.'" "return *first == b'/';" "return *first == b'.';"
make hides_a_failure '`main` has goals' '            return 1;
        }
        file = ahead;' '            return 0;
        }
        file = ahead;'
make skips_a_file 'in-Some-next_bytes-4|main-files-preserved' '        file = ahead;' '        file = next;'
make claims_success_early '`archive` has goals' '    if answer == 0 {
        print' '    if answer != 0 {
        print'
# The gaps: these are proved, since the promise doesn't cover them. So the behaviour tests have to fail, for REASON.
gap() { make "$@"; touch "$w/$1/gap"; }
gap moves_a_neighbour 'FAIL failed run' '        if !archive(file, &label) {' '        if !archive(file, &label) {
            archive(b"neighbour.txt", &label);'
gap makes_a_stray_folder 'FAIL good run' '    if !make_folder(&outer) {' '    make_folder(b"stray\0");
    if !make_folder(&outer) {'
gap follows_a_link 'FAIL linked _archive' '&mut [0], 1) >= 0' '&mut [0], 1) >= 0 && false'
one() { CRATES=$w/$1/in CRATES_OUT=$w/$1/out "$D/../tools/build.sh" prove safe_archive > "$w/$1/log" 2>&1; echo $? > "$w/$1/rc"; }
i=0; for m in "$w"/*/; do one "$(basename "$m")" & i=$((i+1)); [ $((i % 3)) != 0 ] || wait; done; wait
for m in "$w"/*/; do n=$(basename "$m"); rc=$(cat "$m/rc")
  if [ "$n" = unchanged ]; then
    [ "$rc" = 0 ] && [ -x "$m/out/safe_archive/safe_archive" ] && echo "ok   unchanged copy is proved" || { echo "FAIL unchanged copy, rc=$rc"; fails=$((fails+1)); }
  elif [ -e "$m/gap" ]; then
    if [ "$rc" = 0 ] && ! "$D/test.sh" "$m/out/safe_archive/safe_archive" > "$m/test" 2>&1 && why=$(grep -oEm1 "$(cat "$m/reason")" "$m/test"); then echo "ok   $n is a known gap: proved, but the tests fail ($why)"
    else echo "FAIL $n rc=$rc: expected a proof and failing tests"; fails=$((fails+1)); fi
  elif [ "$rc" != 0 ] && [ ! -e "$m/out/safe_archive/safe_archive" ] && why=$(grep -oEm1 "$(cat "$m/reason")" "$m/log"); then echo "ok   $n is refused: $why"
  else echo "FAIL $n rc=$rc: $(grep -m2 '^error' "$m/log" | cut -c1-200)"; fails=$((fails+1)); fi; done
echo "logs in $w"; [ $fails = 0 ]
