#!/usr/bin/env bash
# Shared by the installer and the local update transaction.
declare -A deletion_plans=()
declare -a saved_paths=() saved_labels=()

deletions() {
    local source=$1 target=$2 result
    [[ -d $source && ! -L $source && ! -L $target ]] || return 1
    [[ -d $target ]] || return 0
    result=$(LC_ALL=C rsync -a --delete --dry-run --itemize-changes --out-format='%i|%n' -- "$source/" "$target/") || return 1
    sed -n 's/^\*deleting *|//p' <<< "$result"
}

preview_tree() {
    local plan name
    plan=$(deletions "$1" "$2") || die "Silme önizlemesi başarısız: $2"
    deletion_plans[$2]=$plan
    [[ -n $plan ]] || return 0
    warn "Silinecek yollar ($2):"
    while IFS= read -r name; do printf '  %q\n' "$name" >&2; done <<< "$plan"
    [[ $DRY_RUN == true ]] && return 0
    if [[ ! -t 0 ]] || ! confirm "Listelenen yollar silinsin mi?" no; then
        die "Silme onayı yok. Kurulum durduruldu."
    fi
}

sync_tree() {
    local plan limit=0
    plan=$(deletions "$1" "$2") || die "Silme planı okunamadı: $2"
    [[ $plan == "${deletion_plans[$2]}" ]] || die "Silme planı değişti: $2"
    if [[ -n $plan ]]; then
        limit=$(wc -l <<< "$plan")
    fi
    run rsync -a --delete --max-delete="$limit" -- "$1/" "$2/"
}

save_target() {
    local path=$1 label=$2
    [[ ! -L $path ]] || die "Sembolik bağlantı üzerine kurulum durduruldu: $path"
    backup_item "$path" "$label"
    saved_paths+=("$path")
    saved_labels+=("$label")
}

restore_targets() {
    local i path label
    warn "Kurulum geri alınıyor. Yedek: $BACKUP_DIR"
    for ((i=${#saved_paths[@]}-1; i>=0; i--)); do
        path=${saved_paths[i]}
        label=${saved_labels[i]}
        if [[ -e $path || -L $path ]]; then
            mkdir -p "$BACKUP_DIR/failed/$(dirname -- "$label")" &&
                mv -T -- "$path" "$BACKUP_DIR/failed/$label" || { warn "Taşınamadı: $path"; continue; }
        fi
        if [[ -e $BACKUP_DIR/$label || -L $BACKUP_DIR/$label ]]; then
            cp -a -- "$BACKUP_DIR/$label" "$path" || warn "Elle geri yükleyin: $path"
        fi
    done
}

restore_revision() {
    local current
    current=$(git -C "$ROOT" rev-parse HEAD) || return 1
    [[ $current != "$local_rev" ]] || return 0
    if [[ $current == "$remote_rev" && $(git -C "$ROOT" branch --show-current) == "$branch" ]]; then
        git -C "$ROOT" reset --keep "$local_rev" && return 0
    fi
    warn "Çalışma ağacı değişti. Önceki commit: $local_rev"
    return 1
}
