#!/bin/bash
# Copyright 2026 Fusilladin
# SPDX-License-Identifier: Apache-2.0
# Does everything: proves the library (once), proves the archiver, runs its tests, and tries the sabotaged copies.
set -euo pipefail
for tool in bwrap python3 git; do command -v "$tool" > /dev/null || { echo "$tool is missing: see README.md" >&2; exit 1; }; done
B=$(realpath "$(dirname "$0")"); run=tools/sandbox.sh
PIN=3237c1496bb7566637d2bacf51c67d8c984d4e56
export RATTLE=$(realpath -m "${RATTLE:-$B/../rattle}"); cd "$B"
have=$(git -c safe.directory="$RATTLE" -C "$RATTLE" rev-parse HEAD 2>/dev/null || echo unknown)
[ "$have" = "$PIN" ] || echo "note: Rattle is at $have, but this was written for $PIN" >&2
$run tools/build.sh setup
$run tools/build.sh prove safe_archive
$run safe_archive/test.sh .work/checked/safe_archive/safe_archive
$run safe_archive/mutants.sh
echo "all checks passed: .work/checked/safe_archive/safe_archive"
