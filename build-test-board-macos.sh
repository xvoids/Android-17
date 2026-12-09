#!/bin/bash
# Rebuild the board resource inside TEST kernel build 17 (a component of boot).
set -euo pipefail
color=0
[[ -t 1 && -z ${NO_COLOR:-} ]] && color=1
case ${1:-} in --color) color=1; shift;; --help|-h) echo 'Usage: ./build-test-board-macos.sh [--color]'; exit;; esac
[[ $# == 0 ]] || exit 2
launch=$(pwd -P)
out=$(mktemp -d "$launch/K518-board-result.XXXXXXXX")
work=$(mktemp -d "$out/.work.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir "$work/tmp"
export TMPDIR="$work/tmp" TMP="$work/tmp" TEMP="$work/tmp" GH_NO_UPDATE_NOTIFIER=1
export CLANG_MODULE_CACHE_PATH="$work/clang-cache" PYTHONDONTWRITEBYTECODE=1
guard=(/usr/bin/sandbox-exec -D "WORK=$work" -p '(version 1)(allow default)(deny file-write*)(allow file-write* (subpath (param "WORK")) (literal "/dev/null") (literal "/dev/tty"))')
stage=0
mark() {
    if (( stage )); then echo "Этап $stage/3 завершён за $((SECONDS-start)) с"; fi
    stage=$((stage+1))
    start=$SECONDS
    echo "[$stage/3] $1"
}
build() {
    mark 'Загрузка закреплённых исходников платы K518'
    [[ $(uname -sm) == 'Darwin arm64' ]]
    local ref=f378a77d0fb765568ffb28aa89684abfed6e0be0
    "${guard[@]}" git init -q "$work/port"
    cd "$work/port"
    "${guard[@]}" git -c credential.helper= -c 'credential.https://github.com.helper=!gh auth git-credential' fetch --progress --no-tags --depth=1 https://github.com/xvoids/Android-17.git "$ref"
    "${guard[@]}" git checkout -q --detach "$ref"
    test "$(git rev-parse HEAD)" = "$ref"
    mark 'Сборка описания оборудования и наложение правок MPP и RGA'
    "${guard[@]}" bash board/rebuild
    mark 'Упаковка и сверка с boot, считанным на TEST'
    "${guard[@]}" python3 -IB - <<'PY'
from pathlib import Path
import struct
resource = bytearray(Path("boot/second.bin").read_bytes())
entry = 512
assert resource[:4] == b"RSCE" and resource[entry:entry+18] == b"ENTRrk-kernel.dtb\0"
sector, old_size = struct.unpack_from("<II", resource, entry + 260)
offset = sector * 512
dtb = Path("out/board/k518-rga.dtb").read_bytes()
assert len(dtb) <= old_size and offset + old_size <= len(resource)
resource[offset:offset+old_size] = dtb.ljust(old_size, b"\0")
struct.pack_into("<I", resource, entry + 264, len(dtb))
Path("out/board/second.bin").write_bytes(resource)
PY
    (cd out/board && echo '8208d90639ee712eef704664f03748636d9a112d23986b8a64fe31d037167b7d  second.bin' | shasum -a 256 -c -)
    cp out/board/{k518-rga.dtb,second.bin} "$out/"
    echo "Этап 3/3 завершён за $((SECONDS-start)) с"
    echo "Готов компонент boot: $out"
}
(build) 2>&1 | tee "$out/build.log" | awk -v color="$color" '{c=37; if ($0 ~ /^\[[1-3]\/3\]/) c=95; if ($0 ~ /завершён|: OK$|^Готов/) c=92; if (tolower($0) ~ /fatal:|error:|failed/) c=91; if(color) printf "\033[%dm%s\033[0m\n",c,$0; else print; fflush()}'
