#!/bin/bash
# Standalone bootstrap for the source build of the installed TEST profile.
set -euo pipefail
ref=587fda1e95e9a8b3b94313b5fd1f609995ad1104
color=0
[[ -t 1 && -z ${NO_COLOR:-} ]] && color=1
sources_only=0
for option in "$@"; do
    case "$option" in
        --color) color=1 ;;
        --sources-only) sources_only=1 ;;
        --help|-h) echo 'Usage: ./build-test-macos.sh [--color] [--sources-only]'; exit ;;
        *) echo "Unknown option: $option" >&2; exit 2 ;;
    esac
done
launch=$(pwd -P)
[[ $(uname -sm) == 'Darwin arm64' ]] || { echo 'Требуется macOS ARM64.' >&2; exit 1; }
case "$launch" in *[[:space:]]*) echo 'AOSP требует каталог запуска без пробелов.' >&2; exit 1;; esac
result=$(mktemp -d "$launch/K518-source-result.XXXXXXXX")
# Keep Unix socket paths within the Darwin limit for Repo and multiprocessing.
work=$(mktemp -d "$launch/.w.XXXXXXXX")
mnt="$work/mnt"
port="$mnt/port"
source_mount="$work/source"
aosp="$source_mount/platform"
port_pid=
mkdir "$mnt" "$work/tmp"
export TMPDIR="$work/tmp" TMP="$work/tmp" TEMP="$work/tmp"
export XDG_CACHE_HOME="$work/cache" CLANG_MODULE_CACHE_PATH="$work/clang-cache" PYTHONDONTWRITEBYTECODE=1
export HOMEBREW_NO_AUTO_UPDATE=1 GH_NO_UPDATE_NOTIFIER=1 GIT_TERMINAL_PROMPT=0
export MACBUILD_JOBS=${MACBUILD_JOBS:-$(sysctl -n hw.ncpu)}
touch "$result/build.log"
stage=0
start=$SECONDS
next() {
    if (( stage )); then echo "Этап $stage/7 завершён за $((SECONDS-start)) с"; fi
    stage=$((stage+1))
    start=$SECONDS
    echo "[$stage/7] $1"
}
download_source_kit() {
    python3 -IB -u - "$work/download" "$ref" <<'DOWNLOAD'
import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

destination = Path(sys.argv[1])
destination.mkdir()
repository = "repos/xvoids/Android-17"
selector = "k518-verified-" + sys.argv[2] + ".sha256"

def api(*args):
    return subprocess.check_output(["gh", "api", *args])

pages = json.loads(api("--paginate", "--slurp", repository + "/releases?per_page=100"))
matches = [release for page in pages for release in page
           if not release["draft"] and release["tag_name"].startswith("k518-source-kit-")
           and any(asset["name"] == selector for asset in release["assets"])]
if not matches:
    sys.exit("No published K518 source kit verified for this port")
release = max(matches, key=lambda x: (x["published_at"], x["id"]))
print("Комплект исходников:", release["tag_name"])
assets = {a["name"]: a for a in release["assets"] if a["state"] == "uploaded"}
binary = ["-H", "Accept: application/octet-stream"]
manifest = api(*binary, repository + "/releases/assets/" + str(assets[selector]["id"]))
if "sha256:" + hashlib.sha256(manifest).hexdigest() != assets[selector]["digest"]:
    sys.exit("Invalid source-kit manifest digest")
items = {}
for line in manifest.decode("ascii").splitlines():
    digest, name = line.split()
    if not re.fullmatch(r"platform(?:\.dmg|\.\d+\.dmgpart)", name) or name in items:
        sys.exit("Invalid source-kit segment name")
    if assets[name]["digest"] != "sha256:" + digest:
        sys.exit("Source-kit manifest disagrees with release asset " + name)
    items[name] = digest
if "platform.dmg" not in items:
    sys.exit("Missing platform.dmg")

def fetch(name):
    asset = assets[name]
    path = destination / name
    endpoint = repository + "/releases/assets/" + str(asset["id"])
    for attempt in range(3):
        try:
            sha = hashlib.sha256()
            with path.open("wb") as target, subprocess.Popen(
                ["gh", "api", *binary, endpoint], stdout=subprocess.PIPE
            ) as child:
                while chunk := child.stdout.read(4 << 20):
                    target.write(chunk)
                    sha.update(chunk)
                if child.wait() or target.tell() != asset["size"] or sha.hexdigest() != items[name]:
                    raise OSError("Incomplete or corrupt download: " + name)
                target.flush()
                os.fsync(target.fileno())
            return asset["size"]
        except OSError:
            if attempt == 2:
                raise
            time.sleep(2 ** attempt)

total = sum(assets[n]["size"] for n in items)
done = 0
with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
    jobs = [pool.submit(fetch, name) for name in items]
    for job in concurrent.futures.as_completed(jobs):
        done += job.result()
        print(f"{100 * done // total}% — получено и проверено {done}/{total} байт")
DOWNLOAD
}
build() {
    trap finish EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    next 'Подготовка локального тома и проверка инструментов'
    for tool in gh git xcrun python3 dtc arm-none-eabi-gcc zig gpg cmake ninja brew; do
        command -v "$tool" || { echo "Требуется $tool" >&2; exit 1; }
    done
    hdiutil create -type SPARSEBUNDLE -size 450g -fs "Case-sensitive APFS" -volname K518Build "$work/build.sparsebundle"
    hdiutil attach -nobrowse -owners on -mountpoint "$mnt" "$work/build.sparsebundle"
    # Keep nested tool scratch on APFS when the image is hosted on SMB.
    mkdir "$mnt/tmp"
    export TMPDIR="$mnt/tmp" TMP="$mnt/tmp" TEMP="$mnt/tmp"
    local guard=(/usr/bin/sandbox-exec -D "WORK=$work" -p '(version 1)(allow default)(deny file-write*)(allow file-write* (subpath (param "WORK")) (literal "/dev/null") (literal "/dev/tty"))')
    next 'Скачивание исходников Android и конфигурации TEST'
    (
        "${guard[@]}" git init -q "$port"
        "${guard[@]}" git -C "$port" -c credential.helper= -c 'credential.https://github.com.helper=!gh auth git-credential' fetch --progress --no-tags --depth=1 https://github.com/xvoids/Android-17.git "$ref"
        "${guard[@]}" git -C "$port" checkout -q --detach FETCH_HEAD
        test "$(git -C "$port" rev-parse HEAD)" = "$ref"
    ) &
    port_pid=$!
    download_source_kit
    wait "$port_pid"
    port_pid=
    mkdir "$source_mount" "$mnt/kernel" "$mnt/image-tools"
    hdiutil attach -nobrowse -owners on -shadow "$work/source.shadow" -mountpoint "$source_mount" "$work/download/platform.dmg"
    "${guard[@]}" bash "$source_mount/apply-platform-overlays" "$port" "$aosp" true
    for required in device/tcn/k518/test-tablet/tabletSetup device/tcn/k518/thermal/thermal.cpp device/tcn/k518/test-uart/Android.bp build/soong/soong_ui.bash; do
        test -s "$aosp/$required"
    done
    echo "K518_SOURCES_READY elapsed_stage2_seconds=$((SECONDS-start))"
    if (( sources_only )); then return 0; fi
    next 'Компиляция ядра, модулей Wi-Fi и упаковка boot'
    "${guard[@]}" "$port/MacBuild/build-test-boot" "$mnt/kernel" "$mnt/boot" "$aosp"
    # The verified boot output and the config are the only kernel-stage inputs to packaging.
    cp "$mnt/kernel/out/.config" "$mnt/boot/kernel.config"
    cmp "$mnt/kernel/out/.config" "$mnt/boot/kernel.config"
    rm -rf -- "$mnt/kernel"
    rm -f -- "$port/.cache/linux-source.tar.zst" "$port/.cache/parts/"linux-source.tar.zst.part[0-9][0-9][0-9]
    echo 'Удалены рабочее дерево ядра, исходный архив и его скачанные части.'
    next 'Подготовка файловых систем и сборочных инструментов Darwin ARM64'
    "${guard[@]}" "$port/MacBuild/build-image-tools" "$aosp" "$mnt/image-tools"
    "${guard[@]}" "$port/MacBuild/macbuild" setup "$aosp"
    "${guard[@]}" "$port/MacBuild/apply-k518-host-patches" "$aosp"
    "${guard[@]}" git -C "$aosp" apply --reverse --check "$port/MacBuild/darwin-link-thin.patch"
    echo 'Включены тонкие архивы LLVM для локальной линковки библиотек C/C++ хоста и Android.'
    "${guard[@]}" "$port/MacBuild/prepare-k518-test-graph" "$aosp"
    next 'Компиляция Rust для ARM64 и Android ARMv7'
    "${guard[@]}" "$port/MacBuild/build-native-rust" "$mnt/rust"
    "${guard[@]}" env K518_DISCARD_DOWNLOADS=1 "$port/MacBuild/build-armv7-rust" "$mnt/rust" "$aosp"
    "${guard[@]}" "$port/MacBuild/install-native-rust" "$mnt/rust" "$aosp"
    "${guard[@]}" "$port/MacBuild/setup-rustfmt" "$aosp" "$mnt/rust/downloads"
    "${guard[@]}" "$port/MacBuild/setup-rust-asan" "$aosp"
    # Stage 5 installed a private copy of the compiler and both target libraries.
    # Release its bulky bootstrap and LLVM objects before compiling the platform.
    "${guard[@]}" python3 -IB -c 'from pathlib import Path
import shutil
import sys

volume = Path(sys.argv[1])
scratch = volume / "rust"
if not volume.is_mount() or scratch.is_symlink() or not (scratch / "rustc-1.93.1-src").is_dir():
    sys.exit("Ошибка проверки временного каталога Rust")
shutil.rmtree(scratch)' "$mnt"
    next 'Компиляция платформы Android, system и vendor'
    "${guard[@]}" "$port/system/timezone/build" "$aosp"
    "${guard[@]}" env K518_MACBUILD_WORKSPACE_GUARDED=1 "$port/MacBuild/macbuild" test-images "$aosp"
    python3 -IB -c 'import os
import sys
from pathlib import Path

counts = {"darwin": 0, "android": 0}
for directory, _, files in os.walk(sys.argv[1]):
    path = Path(directory)
    if path.name != "thin-link":
        continue
    for name in files:
        if name.endswith(".a"):
            with (path / name).open("rb") as archive:
                if archive.read(8) != b"!<thin>\n":
                    sys.exit(f"Ошибка формата архива {path / name}")
            target = path.parent.name.split("_", 1)[0]
            if target in counts:
                counts[target] += 1
print("Проверены тонкие архивы:", counts)
if not all(counts.values()):
    sys.exit("Отсутствуют тонкие архивы хоста или Android")' "$aosp/out-macbuild/soong/.intermediates"
    next 'Упаковка четырёх разделов, проверка VINTF и контрольных сумм'
    "${guard[@]}" "$port/MacBuild/pack-test-kit" "$aosp" "$aosp/out-macbuild/target/product/generic" "$mnt/boot" \
        "$mnt/boot/kernel.config" "$mnt/image-tools/bin" "$mnt/kit"
    cp -R "$mnt/kit" "$work/publish"
    (cd "$work/publish" && ./tools/k518-restore --check)
    mv "$work/publish" "$result/kit"
    echo "Этап $stage/7 завершён за $((SECONDS-start)) с"
}
finish() {
    local rc=$?
    trap - EXIT
    if ((rc)); then
        echo "Ошибка на этапе $stage/7 через $((SECONDS-start)) с, код $rc" >&2
    fi
    # Ninja may put compiler diagnostics only in its compressed verbose log,
    # including on a successful run. Preserve them before detaching the volume.
    local log
    for log in "$aosp"/out-macbuild/error*.log; do
        [[ ! -s $log ]] || cat "$log" || rc=1
    done
    for log in "$aosp"/out-macbuild/verbose.log*.gz; do
        [[ -s $log ]] || continue
        if ! gzip -dc "$log" | awk 'tolower($0) ~ /(^|[ :])(warning|error|fatal error)(:|\[)/'; then
            echo "Ошибка чтения журнала $log" >&2
            cp "$log" "$result/" || echo "Ошибка сохранения журнала $log" >&2
            rc=1
        fi
    done
    cd "$launch"
    if [[ -n $port_pid ]]; then wait "$port_pid" || :; fi
    if [[ -d $source_mount && $(stat -f %d "$source_mount") != "$(stat -f %d "$work")" ]]; then
        hdiutil detach "$source_mount" || exit 1
    fi
    if [[ $(stat -f %d "$mnt") != "$(stat -f %d "$work")" ]]; then
        hdiutil detach "$mnt" || { echo "Не удалось отключить $mnt"; exit 1; }
    fi
    python3 -IB -c 'import shutil,sys;shutil.rmtree(sys.argv[1])' "$work" || exit 1
    [[ ! -e $work ]] || exit 1
    echo "Временные исходники, загрузки и объекты этой сборки удалены."
    echo "Журнал: $result/build.log"
    if ((rc == 0 && ! sources_only)); then echo "Готово: $result/kit"; fi
    exit "$rc"
}
build 2>&1 | python3 -IB -u -c 'import os, sys
while chunk := os.read(0, 65536):
    sys.stdout.buffer.write(chunk.replace(b"\r", b"\n"))' | tee "$result/build.log" | awk -v color="$color" '
{ if ($0 ~ /^\[2\/7\]/) downloading=1; else if ($0 ~ /^Этап 2\/7 /) downloading=0;
  if (downloading && match($0, /[0-9]+%/)) {
    n=substr($0,RSTART,RLENGTH-1)+0; bar=""; for(i=0;i<20;i++) bar=bar (i<int(n/5)?"#":"-");
    $0="[" bar "] " $0
  }
  c=37; if ($0 ~ /^\[[1-7]\/7\]/) c=95; else if ($0 ~ /^Этап |^Готово:|: OK$/) c=92; else if (tolower($0) ~ /ошибка|требуется|error:|failed|fatal:/) c=91;
  if (color) printf "\033[%dm%s\033[0m\n",c,$0; else print; fflush() }'
