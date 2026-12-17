#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname -- "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp" XDG_STATE_HOME="$tmp/state" NON_INTERACTIVE=true
source scripts/lib/common.sh
source scripts/lib/deploy.sh
src=$tmp/src
dst="$tmp/shell tree"
mkdir "$src" "$dst"
echo old > "$dst/old file"
echo new > "$src/new"
DRY_RUN=true
preview_tree "$src" "$dst"
[[ ${deletion_plans[$dst]} == "old file" ]]
sync_tree "$src" "$dst"
[[ -e "$dst/old file" && ! -e $dst/new ]]
DRY_RUN=false
if (preview_tree "$src" "$dst"); then exit 1; fi
[[ -e "$dst/old file" ]]
touch "$dst/late"
if (sync_tree "$src" "$dst"); then exit 1; fi
[[ -e "$dst/late" ]]
mkdir "$tmp/spaces"
touch "$tmp/spaces/   "
[[ $(deletions "$src" "$tmp/spaces") == "   " ]]
if (preview_tree "$src" "$tmp/spaces"); then exit 1; fi
[[ -e "$tmp/spaces/   " ]]
new_backup
save_target "$dst" config/shell
save_target "$tmp/added" bin/added
touch "$tmp/added"
echo changed > "$dst/old file"
restore_targets
[[ $(<"$dst/old file") == old && ! -e "$tmp/added" ]]
[[ $(<"$BACKUP_DIR/failed/config/shell/old file") == changed ]]
mkdir "$tmp/empty"
preview_tree "$src" "$tmp/empty"
sync_tree "$src" "$tmp/empty"
cmp "$src/new" "$tmp/empty/new"

# Only exercise Git in a disposable fixture with no remote.
ROOT=$tmp/repo
branch=local-test
git init -q -b "$branch" "$ROOT"
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.org
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.org
git -C "$ROOT" commit -qm initial --allow-empty
local_rev=$(git -C "$ROOT" rev-parse HEAD)
git -C "$ROOT" commit -qm update --allow-empty
remote_rev=$(git -C "$ROOT" rev-parse HEAD)
restore_revision
[[ $(git -C "$ROOT" rev-parse HEAD) == "$local_rev" ]]
git -C "$ROOT" switch -qc other "$remote_rev"
if restore_revision; then exit 1; fi
[[ $(git -C "$ROOT" rev-parse HEAD) == "$remote_rev" ]]
echo DEPLOY_CHECK_PASS
