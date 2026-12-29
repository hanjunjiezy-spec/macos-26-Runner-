#!/usr/bin/env bash
set -euo pipefail

bundle=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
mkdir -p "${1:?Usage: bash prepare-sources.sh BUILD_WORKSPACE}"
workspace=$(cd "$1" && pwd)
core="$workspace/UniXNU"
device="$workspace/UniXNU-sheng"
nativemetal="$workspace/NativeMetal"
uefi="$workspace/uefi-sheng"

checkout() {
    local path=$1 name=$2 revision=$3
    if [[ ! -e "$path/.git" ]]; then
        if [[ -e "$path" ]]; then
            printf 'Expected a dedicated Git checkout at %s\n' "$path" >&2
            exit 1
        fi
        git init -q "$path"
        git -C "$path" remote add origin "https://github.com/UniXNU/$name.git"
        git -C "$path" fetch --depth 1 origin "$revision"
        git -C "$path" switch -q --detach FETCH_HEAD
    fi
    if [[ $(git -C "$path" rev-parse HEAD) != "$revision" ]]; then
        printf 'Expected %s at %s\n' "$revision" "$path" >&2
        exit 1
    fi
}

queue_patch() {
    local repo=$1 patch="$bundle/patches/$2"
    if git -C "$repo" apply -R --check "$patch" 2>/dev/null; then
        printf 'Already applied %s\n' "$2"
    else
        git -C "$repo" apply --check "$patch"
        patch_repos[patch_count]="$repo"
        patches[patch_count]="$patch"
        patch_count=$((patch_count + 1))
    fi
}

# Exact UniXNU-sheng v1.1.1 pinned revisions
checkout "$core" UniXNU 8d507acef18c003e276199af3a72edecf27fa881
checkout "$device" UniXNU-sheng 989cd27e39b52b74dad43d1f2b20541111d936ca
checkout "$nativemetal" NativeMetal 46e522aa14d1ee44737b507b442fb0204e431352
checkout "$uefi" uefi-sheng f8cd5789f33614fabee0901fbb512b050efbaa58

git -C "$core" submodule update --init --recursive --depth 1
git -C "$device" submodule update --init --recursive --depth 1

ufs="$device/drivers/ShengUfs"
if [[ $(git -C "$ufs" rev-parse HEAD) != d9cdb02ce0f9a601224612cbbc791dc71c101801 ]]; then
    printf 'Unexpected ShengUfs revision: %s\n' "$(git -C "$ufs" rev-parse HEAD)" >&2
    exit 1
fi

patch_repos=()
patches=()
patch_count=0
queue_patch "$core" core.patch
queue_patch "$device" device.patch
queue_patch "$ufs" sheng-ufs.patch
for ((index = 0; index < patch_count; index++)); do
    git -C "${patch_repos[index]}" apply "${patches[index]}"
    printf 'Applied %s\n' "${patches[index]}"
done
