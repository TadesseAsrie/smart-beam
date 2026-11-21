#!/usr/bin/env bash
# auto-branches.sh
# Splits your current uncommitted changes into N branches (default 20).
# For each branch: create branch -> add files -> commit -> push.
#
# Run from the repo root (folder containing .git), e.g. in Git Bash:
#   cd /c/Users/HP/Desktop/APP/smart-beam
#   bash auto-branches.sh --dry-run     # preview only
#   bash auto-branches.sh               # do it
#
# Options: --branches N   --prefix NAME   --remote NAME   --dry-run

set -euo pipefail

BRANCHES=20
PREFIX="feature/smartbeam-part"
REMOTE="origin"
DRY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --branches) BRANCHES="$2"; shift 2 ;;
    --prefix)   PREFIX="$2";   shift 2 ;;
    --remote)   REMOTE="$2";   shift 2 ;;
    --dry-run)  DRY=1;         shift ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

[[ -d .git ]] || { echo "Run this from the repo root (no .git here)."; exit 1; }

# Brand-new repo with no commits yet? Create an empty initial commit so branches have a base.
if ! git rev-parse --verify HEAD >/dev/null 2>&1; then
  BASE=$(git symbolic-ref --short HEAD)
  echo "No commits yet on '$BASE' - creating an empty initial commit."
  if [[ $DRY -eq 0 ]]; then
    git reset -q 2>/dev/null || true   # unstage everything (files stay on disk)
    git commit --allow-empty -m "chore: initial commit" >/dev/null
    git push -u "$REMOTE" "$BASE" || echo "Warning: could not push $BASE"
  fi
else
  BASE=$(git rev-parse --abbrev-ref HEAD)
  [[ $DRY -eq 0 ]] && git reset -q   # unstage anything already staged
fi
echo "Base branch: $BASE"

# Collect changed + untracked files (NUL-separated, safe for spaces)
FILES=()
while IFS= read -r -d '' entry; do
  status="${entry:0:2}"
  path="${entry:3}"
  FILES+=("$path")
  # With -z, a rename/copy is followed by an extra NUL field (the old path): skip it
  if [[ "$status" == R* || "$status" == C* ]]; then
    IFS= read -r -d '' _old || true
  fi
done < <(git status --porcelain=v1 -z -uall)

TOTAL=${#FILES[@]}
[[ $TOTAL -gt 0 ]] || { echo "No changes found."; exit 1; }

if [[ $TOTAL -lt $BRANCHES ]]; then
  echo "Only $TOTAL changed files; reducing branches to $TOTAL."
  BRANCHES=$TOTAL
fi

for ((n=1; n<=BRANCHES; n++)); do
  NAME=$(printf "%s-%02d" "$PREFIX" "$n")
  SET=()
  for ((i=n-1; i<TOTAL; i+=BRANCHES)); do SET+=("${FILES[$i]}"); done
  echo
  echo "[$n/$BRANCHES] $NAME (${#SET[@]} files)"

  if [[ $DRY -eq 1 ]]; then
    printf '   %s\n' "${SET[@]}"
    continue
  fi

  git checkout "$BASE" >/dev/null 2>&1
  git checkout -B "$NAME" >/dev/null 2>&1      # uncommitted changes carry over
  for f in "${SET[@]}"; do git add -A -- "$f"; done
  git commit -m "feat: smart-beam update part $(printf '%02d' "$n") of $BRANCHES" >/dev/null
  git push -u "$REMOTE" "$NAME"
done

if [[ $DRY -eq 0 ]]; then
  # Switching back to the base would remove the committed files from your folder,
  # so build a local (not pushed) branch that merges all parts to restore everything.
  ALL="${PREFIX}-all"
  git checkout -B "$ALL" "$BASE" >/dev/null 2>&1
  for ((n=1; n<=BRANCHES; n++)); do
    git merge --no-edit "$(printf "%s-%02d" "$PREFIX" "$n")" >/dev/null
  done
  echo
  echo "Done. Pushed $BRANCHES branches (prefix '$PREFIX')."
  echo "You are now on local branch '$ALL' with all your changes restored (not pushed)."
fi