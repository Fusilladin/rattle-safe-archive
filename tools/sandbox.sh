#!/bin/bash
# Copyright 2026 Fusilladin
# SPDX-License-Identifier: Apache-2.0
# The memory setting is adapted from Rattle, Copyright 2026 Anthropic PBC; modified.
# sandbox.sh COMMAND ARGS...: runs a command with no network and the home folders hidden. Rattle and this repository are
# read-only; only .work/ can be written. Needs bubblewrap. RATTLE is the checkout of anthropics/rattle, by default beside
# this repository.
set -euo pipefail
B=$(realpath "$(dirname "$0")/.."); RATTLE=$(realpath -m "${RATTLE:-$B/../rattle}")
[ -x "$RATTLE/rattle/build/rattle" ] || { echo "no Rattle compiler at $RATTLE/rattle/build/rattle: see README.md, or set RATTLE" >&2; exit 1; }
mkdir -p "$B/.work/checked" "$B/.work/tmp"
exec nice bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /home --tmpfs /root --tmpfs /run --bind "$B/.work/tmp" /tmp \
  --ro-bind "$RATTLE" "$RATTLE" --ro-bind "$B" "$B" --bind "$B/.work/checked" "$B/.work/checked" \
  --unshare-net --unshare-pid --die-with-parent --clearenv --setenv HOME /tmp --setenv TERM dumb --setenv LC_ALL C.UTF-8 \
  --setenv PATH /usr/bin:/bin --setenv RATTLE "$RATTLE" ${THREADS:+--setenv THREADS "$THREADS"} \
  --setenv GLIBC_TUNABLES glibc.malloc.top_pad=67108864:glibc.malloc.hugetlb=1:glibc.malloc.tcache_count=1000 \
  --chdir "$B" "$@"
