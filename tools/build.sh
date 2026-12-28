#!/bin/bash
# Copyright 2026 Fusilladin
# SPDX-License-Identifier: Apache-2.0
# Adapted from Rattle, Copyright 2026 Anthropic PBC; modified.
# Does with the compiler alone what Rattle's Bazel rules do (bazel/proofs.bzl, logic.bzl). Run it through sandbox.sh.
#   setup           check the logic and prove the standard library (once, several minutes)
#   prove CRATE     full proof and verified executable: .work/checked/CRATE/CRATE
#   trial CRATE [--only PREFIX]   quick recheck, gives no verdict
# Output that is replaced moves to .work/checked/_old-*, which you can delete.
set -euo pipefail
B=$(realpath "$(dirname "$0")/.."); O=$B/.work/checked; S=${RATTLE:?run this through tools/sandbox.sh}/rattle; R=$S/build/rattle
C=${CRATES:-$B}; W=${CRATES_OUT:-$O}  # another folder of crates, and of their output, for mutants.sh
cd "$S"; LIBS=(core os access heap global alloc std); THREADS=${THREADS:-$(n=$(nproc); echo $((n < 12 ? n : 12)))}
compiler_logic="antt/lib:std antt/lib/native:native antt/port/collections:collections antt/port/seplogic:seplogic logic/semantics/integers:RattleIntegers logic/semantics/trees:RattleTrees logic/semantics/ieee:RattleIeee logic/semantics/language:RattleLanguage logic/guarantees/typecheck:RattleTypeCheck logic/semantics/memory:RattleMemory logic/semantics/denotation:RattleDenotation logic/semantics/machine:RattleMachine logic/guarantees:RattleGuarantees logic/linux/inputs:RattleLinuxInputs logic/assembly:RattleAssembly logic/routines:RattleRoutines"
stated_logic="build/call-table:RattleCallTable logic/linux/calls:RattleLinux logic/assertions:RattleAssertions logic/triples:RattleTriples logic/ownership:RattleOwnership logic/specs:RattleSpecs logic/linux/signatures:RattleLinuxSignatures logic/descriptions:RattleDescriptions logic/generated:RattleGenerated logic/sep:RattleSep logic/types:RattleTypes logic/contracts:RattleContracts logic/statements:RattleStatements logic/coroutines:RattleCoroutines logic/typing:RattleTyping logic/futures:RattleFutures logic/glue:RattleGlue antt/lib/reals:reals logic/floats:RattleFloats logic/foreign:RattleForeign logic/swapping:RattleSwapping"
rest_logic="antt/lib/native-text:text logic/checker:RattleChecker logic/linux/descriptors:RattleLinuxDescriptors logic/reordering:RattleReordering"
linux_logic="logic/linux/host:RattleLinuxHost"
# A verdict counts only if each step began with an empty cache folder and its own output (docs/THREAT_MODEL_DETAILS.md).
set_aside() { local f old; for f; do [ -e "$f" ] || continue; old=${old:-$(mktemp -d "$O/_old-XXXXXX")}; mv "$f" "$old/"; done; }
fresh() { set_aside "$1" "$1".*; }
# What the library's proofs were made from: the compiler, the sources, and how this script calls it.
stamp() { { sha256sum < "$R"; find -L antt/lib antt/port logic library build/call-table -type f -print0 | sort -z | xargs -0 sha256sum
  declare -p LIBS compiler_logic stated_logic rest_logic linux_logic; declare -f hashes roots own deps depth unproved antt_files inputs library setup; } | sha256sum | cut -d' ' -f1; }
is_done() { [ "$(cat "$1" 2>/dev/null)" = "$STAMP" ]; }
say() { echo "$(date +%T) $*"; }
hashes() { local it f; for it in $1; do f=${it%:*}/src; bash bazel/hash_library.sh "${it#*:}" "$f" $(find -L "$f" -name '*.antt' -printf '%P\n' | sort); done; }
roots() { local it; for it in $1; do printf -- '--logic\n%s=%s\n' "${it#*:}" "${it%:*}/src"; done; }
own() { mapfile -t OWN < <(echo --logic-hashes; echo "$O/logic.hashes"; roots "$compiler_logic $stated_logic $rest_logic"); }
deps() { case $1 in core) ;; os|global) echo core;; access) echo core os;; heap) echo core access os;; alloc) echo core global;; *) echo core access alloc global heap os;; esac; }
depth() { case $1 in core) echo 2;; os) echo 1;; access) echo 0;; heap) echo 4;; alloc) echo 6;; std) echo 9;; esac; }
unproved() { sed -n '/unproved = \[/,/\]/p' "library/$1/BUILD.bazel" | grep -o '"[^"]*"' | tr -d '"' | sed 's/^/--unproved-module\n/'; }
antt_files() { local f; [ -d "$2" ] || return 0; find -L "$2" -name '*.antt' 2>/dev/null | sort | while read -r f; do printf -- '%s\n%s=%s\n' "$1" "$3${f#"$2"/}" "$f"; done; }
inputs() { # interfaces, codegen interfaces if constants need them, contracts of everything below
  local d; for d in $(deps "$1"); do echo --interface; echo "$O/lib/$d.rti"; done
  case $1 in heap|alloc|std) for d in $(deps "$1"); do echo --codegen-interface; echo "$O/lib/$d.rtc"; done;; esac
  for d in $(deps "$1"); do echo --contracts; echo "$O/lib/$d.contracts"; done; }
library() {
  local c=$1 k=library/$1 dp=() in un specs proofs names
  [ -z "$(depth "$c")" ] || dp=(--max-type-depth "$(depth "$c")")
  mapfile -t in < <(inputs "$c"); mapfile -t un < <(unproved "$c")
  mapfile -t specs < <(antt_files --antt $k/specs ""; antt_files --antt $k/lemmas Lemmas/; [ ! -f $k/proofs/Impls.antt ] || printf -- '--antt\n../proofs/Impls.antt=%s\n' $k/proofs/Impls.antt; antt_files --antt $k/proofs/Impls ../proofs/Impls/)
  mapfile -t proofs < <(antt_files --antt $k/proofs "")
  names=$(deps "$c" | tr ' ' ,); names=${names:+$names,}$c
  fresh "$O/lib/$c.contracts"; fresh "$O/lib/$c.theorem"
  say "$c contracts"; "$R" contracts --crate-name "$c" --library-crates "$names" --output "$O/lib/$c.contracts" --threads $THREADS "${OWN[@]}" --checked-logic "$O/logic" "${dp[@]}" "${in[@]}" "${specs[@]}" --untracked $k/src/lib.rt
  say "$c theorem"; "$R" theorem --crate-name "$c" --library-crates "$c" --output "$O/lib/$c.theorem" --threads $THREADS "${OWN[@]}" --checked-logic "$O/logic" "${dp[@]}" "${in[@]}" --contracts "$O/lib/$c.contracts" "${un[@]}" "${proofs[@]}" --sliced --untracked $k/src/lib.rt
}
setup() {
  local c d words changed=; mkdir -p "$O/lib"; STAMP=$(stamp)
  hashes "$compiler_logic $stated_logic $rest_logic" > "$O/logic.hashes"; { cat "$O/logic.hashes"; hashes "$linux_logic"; } > "$O/linux.hashes"
  own; mapfile -t linux < <(roots "$linux_logic")
  is_done "$O/logic.done" || { say "logic"; changed=1; set_aside "$O/logic"; mkdir -p "$O/logic"; "$R" logic --crate-name checked_logic --output "$O/logic" --threads $THREADS "${OWN[@]}"; echo "$STAMP" > "$O/logic.done"; }
  [ -z "$changed" ] && is_done "$O/linux.done" || { say "linux logic"; changed=1; set_aside "$O/linux"; cp -RL "$O/logic" "$O/linux"; chmod -R u+w "$O/linux"
    "$R" logic --crate-name checked_linux_logic --output "$O/linux" --threads $THREADS --logic-hashes "$O/linux.hashes" "${OWN[@]:2}" "${linux[@]}"; echo "$STAMP" > "$O/linux.done"; }
  for c in "${LIBS[@]}"; do
    say "$c interface"; words=(); for d in $(deps "$c"); do words+=(--interface "$O/lib/$d.rti" --codegen-interface "$O/lib/$d.rtc"); done
    "$R" interface --crate-name "$c" --library-crates "$c" --output "$O/lib/$c.rti" --codegen-output "$O/lib/$c.rtc" "${words[@]}" library/$c/src/lib.rt
  done
  for c in "${LIBS[@]}"; do
    [ -z "$changed" ] && is_done "$O/lib/$c.done" || { changed=1; library "$c"; echo "$STAMP" > "$O/lib/$c.done"; }
  done
  say "setup done"
}
theorem() { # CRATE [trial options]
  local c=$1 d in specs proofs root; shift; root=$C/$c/src/main.rt; [ -f "$root" ] || root=$C/$c/src/lib.rt; mkdir -p "$W/$c"; own
  in=(--interface "$O/lib/core.rti" --interface "$O/lib/std.rti"); for d in "${LIBS[@]}"; do in+=(--contracts "$O/lib/$d.contracts"); done; mapfile -t specs < <(antt_files --spec "$C/$c/specs" ""); mapfile -t proofs < <(antt_files --antt "$C/$c/proofs" "")
  "$R" theorem --crate-name "$c" --threads $THREADS "${OWN[@]}" --checked-logic "$O/logic" "${in[@]}" --untracked "${specs[@]}" "${proofs[@]}" "$@" "$root"
}
case ${1:-} in
  setup) setup;;
  trial) c=$2; shift 2; theorem "$c" --trial --output "$W/$c/trial" "$@"; echo "$c passes its trial. Only prove gives a verdict.";;
  prove) c=$2; fresh "$W/$c/$c"; STAMP=$(stamp)  # a refused proof leaves no earlier program behind
    for d in logic linux "${LIBS[@]/#/lib/}"; do d=$O/$d.done; is_done "$d" || { echo "$d is not of this compiler and library: run setup" >&2; exit 1; }; done
    mapfile -t linux < <(roots "$linux_logic"); say "$c theorem"; theorem "$c" --output "$W/$c/$c.theorem"
    say "$c verdict"; thms=("${LIBS[@]/#/"$O/lib/"}"); thms=("${thms[@]/%/.theorem}"); "$R" verdict --crate-name "$c" --output "$W/$c/$c" --threads $THREADS --logic-hashes "$O/linux.hashes" "${OWN[@]:2}" "${linux[@]}" --checked-logic "$O/linux" "${thms[@]}" "$W/$c/$c.theorem"
    chmod +x "$W/$c/$c"; say "$c PROVED";;
  *) echo "usage: build.sh setup | trial CRATE | prove CRATE" >&2; exit 2;;
esac
