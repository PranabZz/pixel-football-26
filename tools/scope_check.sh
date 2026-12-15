#!/usr/bin/env bash
# Usage: tools/scope_check.sh <mode>     e.g.  tools/scope_check.sh stadium
# Fails (exit 1) if the working tree changed any file outside the mode's allow-list since the last commit.
# Setup once:  git init && git add -A && git commit -m baseline        (commit before each agent session)
set -e
mode="$1"; [ -z "$mode" ] && { echo "usage: $0 <mode>"; grep -E '^[a-z]+:' scopes.conf | cut -d: -f1 | tr '\n' ' '; echo; exit 2; }
[ "$mode" = "free" ] && { echo "scope lock lifted (MODE: free) - invariants in CLAUDE.md still apply"; exit 0; }
allowed=$(grep -E "^$mode:" scopes.conf | cut -d: -f2-)
[ -z "$allowed" ] && { echo "unknown mode '$mode'"; exit 2; }
always="tests/ docs/ README.md"
bad=0
for f in $(git status --porcelain | awk '{print $NF}'); do
  ok=0
  for a in $allowed $always; do case "$f" in "$a"*) ok=1;; esac; done
  [ $ok -eq 0 ] && { echo "OUT OF SCOPE: $f"; bad=1; }
done
[ $bad -eq 0 ] && echo "scope ok ($mode)" || { echo "-> revert those files:  git checkout -- <file>"; exit 1; }
