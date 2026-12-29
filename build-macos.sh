#!/usr/bin/env bash
set -euo pipefail

if [[ $(uname -s) != Darwin ]]; then
    printf 'The macOS build requires Xcode, hdiutil, diskutil and aea on macOS.\n' >&2
    exit 1
fi

bundle=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
workspace=${1:?Usage: bash build-macos.sh BUILD_WORKSPACE}
ram_target=${SHENG_RAM_GB:-12gb}

python3 -c 'import sys; sys.exit(sys.version_info < (3, 11))'
xcodebuild -version
for tool in aea hdiutil diskutil dtc fdtget fdtput mformat mcopy ipsw; do
    command -v "$tool" >/dev/null || { printf 'Missing build tool: %s\n' "$tool" >&2; exit 1; }
done

if [[ -z ${UNIXNU_UNIQUE_CHIP_ID:-} ]]; then
    read -rsp 'Platform seed (hex from fastboot getvar cpuid): ' UNIXNU_UNIQUE_CHIP_ID
    printf '\n'
fi
if [[ ! $UNIXNU_UNIQUE_CHIP_ID =~ ^[a-fA-F0-9]{8,16}$ || $UNIXNU_UNIQUE_CHIP_ID =~ ^0+$ ]]; then
    printf 'Platform seed must be 8-16 nonzero hex digits.\n' >&2
    exit 1
fi
export UNIXNU_UNIQUE_CHIP_ID

bash "$bundle/prepare-sources.sh" "$workspace"
workspace=$(cd "$workspace" && pwd)
export UNIXNU_ROOT="$workspace/UniXNU"
export NATIVE_METAL_DIR="$workspace/NativeMetal"
export UNIXNU_NATIVEMETAL_DIR="$workspace/NativeMetal"

cd "$workspace/UniXNU"
target=out/sheng/macos-27.3-26C5035r/sheng_macos
if [[ ! -f $target/runtime/data.dbr && -z ${UNIXNU_LAB_PASSWORD:-} ]]; then
    read -rsp 'Initial macOS administrator password: ' UNIXNU_LAB_PASSWORD
    printf '\n'
    export UNIXNU_LAB_PASSWORD
fi

if [[ -z ${CLANG_BIN:-} ]]; then
    llvm=$(brew --prefix llvm)
    lld=$(brew --prefix lld)
    mkdir -p .cache/uefi-toolchain
    for tool in clang llvm-lib llvm-rc llvm-nm llvm-objcopy; do
        ln -sfn "$llvm/bin/$tool" ".cache/uefi-toolchain/$tool"
    done
    ln -sfn "$lld/bin/lld-link" ".cache/uefi-toolchain/lld-link"
    export CLANG_BIN="$PWD/.cache/uefi-toolchain/"
fi

./unixnu defconfig sheng_macos_defconfig -D ../UniXNU-sheng --os macos-27
./unixnu fetch --os macos-27
python3 ../UniXNU-sheng/scripts/prepare-macos-install.py
../UniXNU-sheng/scripts/package.sh \
    --os macos \
    --page-size 16k \
    --ram "$ram_target" \
    --gpu-backend native \
    --unixnu "$workspace/UniXNU" \
    --uefi "$workspace/uefi-sheng" \
    --init-data

boot_img="$target/boot/boot-${ram_target}.img"
if [[ ! -f $boot_img ]]; then
    boot_img="$target/boot/boot.img"
fi

python3 - "$target" "$boot_img" <<'PY'
import json
import sys
from pathlib import Path

target = Path(sys.argv[1])
boot_img = Path(sys.argv[2])
record = target / 'tree/build/sheng-source-storage/NativeUfs.command.json'
command = json.loads(record.read_text())
if '-DUNIXNU_SHENG_ROOT_PARTITION="unixnu"' not in command:
    raise SystemExit('Refusing to package a boot image without the unixnu GPT target')
if not 0 < boot_img.stat().st_size <= 201326592:
    raise SystemExit(f'{boot_img} exceeds the 192 MiB boot partition limit')
print(f'Verified NativeUfs target=unixnu and {boot_img.name} ({boot_img.stat().st_size} bytes)')
PY

objects=()
for window in OS SystemOS App; do
    vroot="$target/tree/build/verified-root-$window/hashes.bin"
    if [[ -f $vroot ]]; then
        objects+=(--object "$window.vroot=$vroot")
    fi
done
./unixnu build userdata -D ../UniXNU-sheng --os macos-27 "${objects[@]}"

python3 - "$target/userdata/unixnu-root.json" <<'PY'
import json
import sys
from pathlib import Path

meta = json.loads(Path(sys.argv[1]).read_text())
assert meta['target_partition'] == 'unixnu', meta
assert meta['userdata_bytes'] == 161061273600, meta
assert meta['storage_required_bytes'] <= meta['userdata_bytes'], meta
print(f"Verified unixnu-root.img: root={meta['image_bytes']} required={meta['storage_required_bytes']} cap={meta['userdata_bytes']}")
PY

printf 'Boot image: %s/%s\n' "$PWD" "$boot_img"
printf 'Root image: %s/%s/userdata/unixnu-root.img\n' "$PWD" "$target"
