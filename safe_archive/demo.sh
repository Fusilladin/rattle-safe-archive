#!/bin/bash
# Copyright 2026 Fusilladin
# SPDX-License-Identifier: Apache-2.0
# demo.sh PROGRAM: the transcript in README.md, with exit codes. It uses only files that it makes in a new folder under /tmp.
bin=$(realpath "$1"); w=$(mktemp -d /tmp/safe-archive-demo-XXXXXX) && cd "$w" || exit 1
safe-archive() { echo "\$ safe-archive $*"; "$bin" "$@" 2>&1; echo "exit $?"; }
echo "first draft" > notes.txt; echo "a list" > list.txt
safe-archive notes.txt list.txt --reason old-drafts
echo "second draft" > notes.txt
safe-archive notes.txt --reason old-drafts
echo '$ cat notes.txt'; cat notes.txt
safe-archive typo.txt --reason old-drafts
