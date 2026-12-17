#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck source=scripts/lib/common.sh
source "$ROOT/scripts/lib/common.sh"
# shellcheck source=scripts/lib/deploy.sh
source "$ROOT/scripts/lib/deploy.sh"

DRY_RUN=false
CHECK_ONLY=false
NON_INTERACTIVE=false
requested_branch=

while (($#)); do
    case $1 in
        --dry-run) DRY_RUN=true ;;
        --check) CHECK_ONLY=true ;;
        --branch) shift; requested_branch=${1:?Dal adı eksik} ;;
        --non-interactive) NON_INTERACTIVE=true ;;
        -h|--help)
            printf 'Kullanım: ./update.sh [--branch DAL] [--check] [--dry-run] [--non-interactive]\n'
            exit 0
            ;;
        *) die "Bilinmeyen seçenek: $1" ;;
    esac
    shift
done
export DRY_RUN NON_INTERACTIVE

git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "Güncelleme için Git deposu gerekiyor."
[[ -z $(git -C "$ROOT" status --porcelain) ]] || die "Depoda kaydedilmemiş değişiklikler var; güncellemeden önce commit/stash yapın."
branch=$(git -C "$ROOT" branch --show-current)
[[ -n $branch ]] || die "Detached HEAD güncellenemez."
remote=$(git -C "$ROOT" config --get "branch.$branch.remote" || echo origin)
merge_ref=$(git -C "$ROOT" config --get "branch.$branch.merge" || echo "refs/heads/$branch")
target=${requested_branch:-${merge_ref#refs/heads/}}
git check-ref-format "refs/heads/$target" || die "Geçersiz dal: $target"
log "Yeni sürüm denetleniyor: $remote/$target"
git -C "$ROOT" fetch --no-tags -- "$remote" "refs/heads/$target" ||
    die "$remote/$target alınamadı. İzlenen dalı veya --branch seçimini kontrol edin."
local_rev=$(git -C "$ROOT" rev-parse HEAD)
remote_rev=$(git -C "$ROOT" rev-parse --verify 'FETCH_HEAD^{commit}')

if [[ $local_rev == "$remote_rev" ]]; then
    log "Zaten güncel."
    exit 0
fi
if ! git -C "$ROOT" merge-base --is-ancestor "$local_rev" "$remote_rev"; then
    die "Yerel ve uzak geçmiş ayrılmış; otomatik güncelleme güvenli değil."
fi

printf 'Yeni commitler:\n'
git -C "$ROOT" --no-pager log --oneline --decorate "$local_rev..$remote_rev"
[[ $CHECK_ONLY == true ]] && exit 0

if [[ $DRY_RUN == true ]]; then
    log "Fast-forward, test ve yeniden kurulum yapılacak"
    exit 0
fi

apply_update() {
    # Parse the whole transaction before Git replaces the running script.
    local -a args=(--no-packages --config-mode merge)
    if [[ $NON_INTERACTIVE == true ]]; then args+=(--non-interactive); fi
    trap 'status=$?; if ((status)); then restore_revision || true; fi; exit "$status"' EXIT
    git -C "$ROOT" merge --ff-only "$remote_rev"
    "$ROOT/tests/smoke.sh"
    ATOM_SHELL_UPDATING=1 "$ROOT/install.sh" "${args[@]}"
    trap - EXIT
}
apply_update
