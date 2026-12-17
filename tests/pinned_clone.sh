#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
source "$ROOT/wrt_core/modules/lib/network.sh"
source "$ROOT/wrt_core/modules/repo.sh"
export NETWORK_RETRY_MAX=1 NETWORK_RETRY_DELAY=0
BASE_PATH="$ROOT/wrt_core"

git init -q -b main "$WORK/origin"
printf 'pinned\n' >"$WORK/origin/pinned.txt"
git -C "$WORK/origin" add pinned.txt
git -C "$WORK/origin" -c user.name=QA -c user.email=qa@example.invalid commit -qm pinned
PINNED=$(git -C "$WORK/origin" rev-parse HEAD)
printf 'tip\n' >"$WORK/origin/tip.txt"
git -C "$WORK/origin" add tip.txt
git -C "$WORK/origin" -c user.name=QA -c user.email=qa@example.invalid commit -qm tip
[[ $(git -C "$WORK/origin" rev-parse HEAD) != "$PINNED" ]]

REPO_URL="file://$WORK/origin"
REPO_BRANCH=main
COMMIT_HASH="$PINNED"
BUILD_DIR="$WORK/build-pinned"

# Branch tip has moved past the pinned commit; clone must still land exactly on it.
clone_repo >"$WORK/clone.log" 2>&1
[[ $(git -C "$BUILD_DIR" rev-parse HEAD) == "$PINNED" ]]
[[ -f "$BUILD_DIR/pinned.txt" ]]
[[ ! -e "$BUILD_DIR/tip.txt" ]]
echo "PASS: pinned clone fetches COMMIT_HASH when branch tip has advanced"

# Reset must restore the pinned tree without needing origin/<branch> refs.
printf 'dirty\n' >>"$BUILD_DIR/pinned.txt"
touch "$BUILD_DIR/untracked"
reset_feeds_conf >"$WORK/reset.log" 2>&1
git -C "$BUILD_DIR" diff --exit-code -- pinned.txt
[[ ! -e "$BUILD_DIR/untracked" ]]
[[ $(git -C "$BUILD_DIR" rev-parse HEAD) == "$PINNED" ]]
echo "PASS: pinned reset restores tree and removes untracked files"
