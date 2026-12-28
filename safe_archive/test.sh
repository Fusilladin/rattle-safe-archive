#!/bin/bash
# Copyright 2026 Fusilladin
# SPDX-License-Identifier: Apache-2.0
# test.sh PROGRAM: behaviour tests, on files that it makes itself in a new folder under /tmp. Run it through tools/sandbox.sh.
set -uo pipefail
bin=$(realpath "$1"); w=$(mktemp -d /tmp/safe-archive-test-XXXXXX) && cd "$w" || exit 1; fails=0; n=0
echo "program: $(sha256sum < "$bin" | cut -d" " -f1)"
check() { n=$((n+1)); if eval "$2"; then echo "ok   $1"; else echo "FAIL $1   [$2]"; fails=$((fails+1)); fi; }
run() { out=$("$bin" "$@" 2>"$w/err"); rc=$?; err=$(cat "$w/err"); }
d=$(date -u +%Y%m%d); a=_archive/$d-old
echo one > a.txt; run a.txt --reason old
check "moves a file" '[ $rc = 0 ] && [ ! -e a.txt ] && [ "$(cat $a/a.txt)" = one ]'
check "says where it went" '[ "$out" = "archived $a/a.txt" ]'
echo two > a.txt; run a.txt --reason old
check "existing target: refuses" '[ $rc = 1 ] && [[ $err = *"already in the archive"* ]]'
check "existing target: both files untouched" '[ "$(cat a.txt)" = two ] && [ "$(cat $a/a.txt)" = one ]'
run missing.txt --reason other
check "missing file: refuses" '[ $rc = 1 ] && [[ $err = *"no such file"* ]]'
check "missing file: makes no folder" '[ ! -e _archive/$d-other ]'
mkdir -p sub/deep; echo x > sub/deep/x; echo y > "sub/y z"; run sub/deep/x "sub/y z" "$w/a.txt" --reason many
check "several files, each beside itself" '[ $rc = 0 ] && [ -e sub/deep/_archive/$d-many/x ] && [ -e "sub/_archive/$d-many/y z" ] && [ -e _archive/$d-many/a.txt ]'
echo 1 > p; echo 3 > r; run p nothere r --reason stop
check "stops at the first failure, and says so" '[ $rc = 1 ] && [ ! -e p ] && [ -e r ] && [[ $err = *"stopped here"* ]]'
run r --reason one; check "one file: no such note" '[ $rc = 0 ]'; run nothere --reason one; check "one failed file: no such note" '[[ $err != *"stopped here"* ]]'
mkdir -p other/_archive; echo keep > other/f; err=$(bwrap --dev-bind / / --tmpfs "$w/other/_archive" "$bin" other/f --reason drive 2>&1); rc=$?
check "other drive: refuses, file untouched" '[ $rc = 1 ] && [[ $err = *"another drive"* ]] && [ "$(cat other/f)" = keep ]'
mkdir linked elsewhere; ln -s ../elsewhere linked/_archive; echo keep > linked/f; run linked/f --reason link
check "linked _archive: refuses, file untouched" '[ $rc = 1 ] && [[ $err = *"is a link"* ]] && [ "$(cat linked/f)" = keep ] && [ -z "$(find elsewhere -mindepth 1)" ]'
mkdir -p inner/_archive; ln -s ../../elsewhere inner/_archive/$d-link; echo keep > inner/f; run inner/f --reason link
check "linked dated folder: refuses, file untouched" '[ $rc = 1 ] && [[ $err = *"is a link"* ]] && [ "$(cat inner/f)" = keep ] && [ -z "$(find elsewhere -mindepth 1)" ]'
mkdir locked; echo z > locked/z; chmod 0 locked; run locked/z --reason r; chmod 755 locked
check "no permission: says so, file untouched" '[ $rc = 1 ] && [[ $err = *"look at it"* ]] && [ "$(cat locked/z)" = z ]'
ln -s /nowhere dangling; run dangling --reason link
check "moves a link itself" '[ $rc = 0 ] && [ -L _archive/$d-link/dangling ]'
mkdir folder; echo in > folder/in; run folder --reason dir
check "moves a folder" '[ $rc = 0 ] && [ "$(cat _archive/$d-dir/folder/in)" = in ]'
# Exactly what changes in a folder, and nothing beside it.
tree() { find . -mindepth 1 | sort | tr '\n' ' '; }
mkdir quiet; cd quiet; echo a > a.txt; echo n > neighbour.txt; before=$(tree)
run typo.txt --reason r; check "failed run: nothing moved, no folder made" '[ $rc = 1 ] && [ "$(tree)" = "$before" ]'
run a.txt typo.txt neighbour.txt --reason r
check "stopped run: only the files before the failure moved" '[ $rc = 1 ] && [ "$(tree)" = "./_archive ./_archive/$d-r ./_archive/$d-r/a.txt ./neighbour.txt " ]'
run neighbour.txt --reason s
check "good run: only its own folders are made" '[ $rc = 0 ] && [ "$(tree)" = "./_archive ./_archive/$d-r ./_archive/$d-r/a.txt ./_archive/$d-s ./_archive/$d-s/neighbour.txt " ]'
cd "$w"
echo q > q
for bad in ". --reason r" ".. --reason r" "sub/ --reason r" "sub/.. --reason r" "/ --reason r"; do run $bad; check "refuses name: $bad" '[ $rc = 1 ] && [[ $err = *"not a file"* ]]'; done
for bad in "" "q" "q --reason" "--reason r" "q --reason a/b" "q --reason ../up" "q --why r"; do run $bad; check "usage error: '$bad'" '[ $rc = 2 ] && [ -e q ]'; done
run q --reason ""; check "usage error: empty reason" '[ $rc = 2 ] && [ -e q ]'
run "$(printf 'n%.0s' {1..5000})" --reason r; check "path too long: refuses" '[ $rc = 1 ] && [[ $err = *"too long"* ]]'
mkdir ro; echo z > ro/z; chmod a-w ro; run ro/z --reason r; chmod u+w ro
check "read-only folder: refuses" '[ $rc = 1 ] && [ "$(cat ro/z)" = z ]'
printf 'w' > $'we\xffird\n'; run $'we\xffird\n' --reason b; check "any bytes in a name" '[ $rc = 0 ] && [ -e "_archive/$d-b/"$'"'"'we\xffird\n'"'"' ]'
echo "$((n-fails)) of $n passed in $w"; [ $fails = 0 ]
