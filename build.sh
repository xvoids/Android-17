#!/usr/bin/env bash
# Build an offline installation kit in a new directory. No device access.
set -euo pipefail

usage() {
    cat <<'HELP'
Usage: ./build.sh [--source | --release] [--output NEW_DIRECTORY] [--color]
  --color    Force terminal colors even when NO_COLOR is set.
  --source   Compile kernel, Wi-Fi, AOSP system and vendor on Linux x86-64.
  --release  Assemble the pinned release on Apple Silicon or Linux x86-64.
Default: source on Linux, release on macOS. Default output: ./K518-result-<timestamp>-<pid>.
All scratch files and output stay under the current working directory.
JOBS, SYNC_JOBS, DOWNLOAD_JOBS control parallel jobs. See README for prerequisites.
HELP
}
launch=$(pwd -P)
export TMPDIR="$launch" TMP="$launch" TEMP="$launch"
export PYTHONDONTWRITEBYTECODE=1
root=$(cd "$(dirname "$0")" && pwd -P)
host=$(uname -s)/$(uname -m)
force_color=0
mode=auto
output=
while (( $# )); do
    case "$1" in
        --color) force_color=1 ;;
        --help|-h) usage; exit 0 ;;
        --release|--source) [[ $mode == auto ]] || { usage >&2; exit 2; }; mode=${1#--} ;;
        --output) shift; output=${1:?--output needs a new directory name} ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done
if [[ $mode == auto ]]; then
    case "$host" in Darwin/*) mode=release ;; *) mode=source ;; esac
fi
output=${output:-"$PWD/K518-result-$(date +%Y%m%d-%H%M%S)-$$"}
# Resolve symlinks before creating even the parent of a nested output path.
output=$(python3 -IB -c '
from pathlib import Path
import sys
base, dest = Path.cwd(), Path(sys.argv[1]).resolve()
if base not in dest.parents:
    sys.exit("--output должен находиться внутри каталога запуска")
print(dest)
' "$output")
mkdir -p "$(dirname "$output")"
mkdir -- "$output" || exit 1
output=$(cd "$output" && pwd -P)
log=$output/build.log
touch "$log"
work=
stage=0
total=6
start=$SECONDS
stage_start=$SECONDS
next() {
    if (( stage )); then printf 'Этап %d/%d завершён за %d с\n' "$stage" "$total" "$((SECONDS-stage_start))"; fi
    stage=$((stage+1))
    stage_start=$SECONDS
    printf '\n[%d/%d] %s\n' "$stage" "$total" "$1"
}
soong_diagnostics() {
    local dir=$work/aosp/out
    if [[ -s $dir/error.log ]]; then
        printf '\n--- Soong error.log ---\n'
        cat "$dir/error.log"
    fi
    if [[ -s $dir/verbose.log.gz ]]; then
        printf '\n--- Дополнительная диагностика Soong ---\n'
        gzip -dc "$dir/verbose.log.gz" |
            awk 'tolower($0) ~ /(^|[ :])(warning|error|fatal error):/ {print}'
    fi
}
cleanup() {
    if [[ -n $work ]]; then rm -rf -- "$work"; fi
}
finish() {
    local rc=$?
    trap - EXIT
    if (( rc )); then
        printf 'Остановка на этапе %d/%d через %d с, код %d. Журнал: %s\n' "$stage" "$total" "$((SECONDS-stage_start))" "$rc" "$log" >&2
        if [[ $mode == source && -n $work ]]; then
            soong_diagnostics || echo 'Журнал Soong доступен частично' >&2
        fi
        rm -rf -- "$output/.kit.partial"
        cleanup || printf 'Не удалось очистить %s\n' "$work" >&2
    fi
    exit "$rc"
}
kit_inside() {
    mkdir -p "$kit/tools"
    cp loader/{rkdeveloptool,libusb-1.0.0.dylib,LICENSE-libusb,LICENSE-rkdeveloptool.txt} "$kit/tools/"
    if [[ $host == Darwin/arm64 ]]; then
        test -x "$kit/tools/k518-restore"
    else
        cp loader/k518-restore.c "$kit/tools/"
    fi
}
raw_image() {
    local input=$1
    if [[ $(od -An -tx1 -N4 "$input" | tr -d ' \n') == 3aff26ed ]]; then
        "${guard[@]}" "$hostbin/simg2img" "$input" "$work/$2.raw"
        RAW=$work/$2.raw
    else
        RAW=$input
    fi
}
build() {
    trap finish EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    printf 'K518 Android 17 | %s | режим %s | журнал %s\n' "$host" "$mode" "$log"
    next 'Проверка среды и создание чистого рабочего каталога'
    case "$host:$mode" in
        Darwin/arm64:release|Linux/x86_64:release|Linux/x86_64:source) ;;
        *) echo "Режим $mode не поддерживается на $host"; return 2 ;;
    esac
    local cmds=(git gh python3 zstd shasum)
    if [[ $host == Darwin/arm64 ]]; then cmds+=(cc); fi
    if [[ $mode == source ]]; then
        cmds+=(repo make arm-linux-gnueabihf-gcc modinfo genrb curl mkfs.erofs fsck.erofs rsync e2fsck unshare)
        if (( EUID )); then cmds+=(sudo); fi
    fi
    local cmd
    for cmd in "${cmds[@]}"; do command -v "$cmd" || { echo "Требуется $cmd"; return 1; }; done
    work=$(mktemp -d "$launch/.k518-build.XXXXXXXX")
    export TMPDIR=$work/tmp TMP=$work/tmp TEMP=$work/tmp
    export XDG_CACHE_HOME=$work/cache XDG_STATE_HOME=$work/state
    export CLANG_MODULE_CACHE_PATH=$work/clang-cache
    export GH_NO_UPDATE_NOTIFIER=1 GOCACHE=$work/go-cache
    mkdir "$TMPDIR" "$XDG_CACHE_HOME" "$XDG_STATE_HOME"
    local guard privileged_guard
    if [[ $host == Darwin/arm64 ]]; then
        guard=(/usr/bin/sandbox-exec -D "WORK=$work" -p
            '(version 1)(allow default)(deny file-write*)(allow file-write* (subpath (param "WORK")) (literal "/dev/null") (literal "/dev/tty"))')
    else
        command -v bwrap || { echo 'Требуется bwrap (bubblewrap)'; return 1; }
        guard=(bwrap --ro-bind / / --dev /dev --proc /proc --bind "$work" "$work" --)
        # Image verification and packing use kernel loop devices in a private mount namespace.
        privileged_guard=(bwrap --cap-add ALL --ro-bind / / --dev-bind /dev /dev
            --proc /proc --bind "$work" "$work" --)
    fi
    printf 'Папка запуска: %s\nРабочая папка: %s\n' "$launch" "$work"
    "${guard[@]}" gh auth status --hostname github.com >/dev/null || { echo 'Проверьте gh auth login и доступ к xvoids/Android-17'; return 1; }
    if [[ $mode == source ]]; then
        # repo normally stores its downloaded signing keyring under ~/.repoconfig.
        export REPO_CONFIG_DIR=$work/repo-config
        mkdir "$REPO_CONFIG_DIR"
        [[ $work != *[[:space:]]* ]] || { echo 'Для AOSP нужен рабочий путь без пробелов'; return 1; }
        export JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:+$JAVA_TOOL_OPTIONS }-Djava.io.tmpdir=$TMPDIR -Djava.util.prefs.userRoot=$work/java-prefs"
        export ANDROID_USER_HOME=$work/android-user CCACHE_DIR=$work/ccache
        touch "$work/CaseTest"
        [[ ! -e "$work/casetest" ]] || { echo 'Для AOSP нужна ФС с учётом регистра'; return 1; }
    fi
    local revision
    if [[ -e "$root/.git" && -x "$root/tools/assemble" && -f "$root/default.xml" ]]; then
        revision=$(git -C "$root" rev-parse HEAD)
        "${guard[@]}" git clone --quiet --no-checkout --no-hardlinks "$root" "$work/port"
    else
        # Pin the complete set of build inputs used by the standalone launcher.
        revision=e731fec49cb5fba276f49fc26aa7d281cc53719c
        echo "Скачиваю файлы сборки xvoids/Android-17 ($revision)"
        "${guard[@]}" git init -q "$work/port"
        "${guard[@]}" git -C "$work/port" -c credential.helper= \
            -c 'credential.https://github.com.helper=!gh auth git-credential' \
            fetch --depth=1 --no-tags https://github.com/xvoids/Android-17.git "$revision"
    fi
    "${guard[@]}" git -C "$work/port" checkout -q --detach "$revision"
    echo "Порт Android-17: $(git -C "$work/port" rev-parse HEAD)"
    cd "$work/port"
    local kit=$PWD/out hostbin product RAW
    local elevate=()
    if (( EUID )); then elevate=(sudo); fi
    next 'Загрузка и проверка закреплённых компонентов'
    if [[ $mode == release ]]; then
        "${guard[@]}" tools/fetch --progress --asset system.img.zst --asset vendor.img.zst --asset resource.img.zst --asset zImage.zst
    else
        "${guard[@]}" tools/fetch --progress --asset linux-source.tar.zst --asset resource.img.zst
    fi
    next 'Сборка ядра и модулей либо упаковка принятого релиза'
    if [[ $mode == source ]]; then
        K518_BUILD_RADIO=1 "${guard[@]}" kernel/rebuild.sh "$work"
    else
        "${guard[@]}" tools/assemble
    fi
    next 'Подготовка четырёх образов разделов'
    if [[ $mode == source ]]; then
        export NINJA_STATUS='[%f/%t %p] '
        "${guard[@]}" tools/aosp-build "$work/aosp"
        soong_diagnostics
        product=$work/aosp/out/target/product/generic
        hostbin=$work/aosp/out/host/linux-x86/bin
        mkdir -p "$kit/images"
        raw_image "$product/system.img" system
        "${elevate[@]}" env TMPDIR="$TMPDIR" TMP="$TMP" TEMP="$TEMP" "${privileged_guard[@]}" system/pack "$RAW" "$kit/radio" "$kit/images/system.img"
        raw_image "$product/vendor.img" vendor
        "${guard[@]}" vendor/pack "$RAW" "$kit/images/vendor1-prefix.img"
        "${guard[@]}" zstd -d .cache/resource.img.zst -o "$kit/images/resource.img"
        "${guard[@]}" python3 tools/boot.py "$kit/zImage" "$kit/images/boot.img"
    fi
    kit_inside
    next 'Проверка разметки, целостности и комплекта'
    if [[ $mode == source ]]; then
        "${elevate[@]}" env TMPDIR="$TMPDIR" TMP="$TMP" TEMP="$TEMP" "${privileged_guard[@]}" tools/check-k518-images "$kit/images/system.img" "$kit/images/vendor1-prefix.img" \
            "$hostbin/checkvintf" --property ro.product.first_api_level=25 --kernel "5.10.275:$PWD/kernel/config"
        (cd "$kit" && grep -E 'images/(boot|resource)\.img$' ../images.sha256 | sha256sum -c - && sha256sum images/*.img > SHA256SUMS)
    fi
    (cd "$kit" && shasum -a 256 -c SHA256SUMS)
    next 'Сохранение комплекта и удаление временных файлов'
    # Stage next to the log for atomic publication even across filesystems.
    local pending=$output/.kit.partial
    mkdir "$pending"
    cp -R "$kit/images" "$kit/tools" "$kit/SHA256SUMS" "$pending/"
    (cd "$pending" && shasum -a 256 -c SHA256SUMS)
    cd "$output"
    cleanup
    work=
    mv "$pending" "$output/kit"
    printf 'Этап %d/%d завершён за %d с\nГотово за %d с. Комплект: %s/kit\n' "$stage" "$total" "$((SECONDS-stage_start))" "$((SECONDS-start))" "$output"
}
render_console() {
    python3 -IB -c '
import os
import re
import sys

colors = sys.argv[1] == "1" or not os.environ.get("NO_COLOR")
error = re.compile(r"\b(error|fatal|failed|failure|panic|exception)\b|\w+Error:|Traceback \(most recent", re.I)
stage = re.compile(r"^\[\d+/6\] ")
progress_visible = False
for raw in sys.stdin.buffer:
    line = raw.rstrip(b"\n").decode("utf-8", "replace")
    progress = line.startswith("Загрузка [")
    if progress:
        # Keep the counter on one row even if the asset name is very long.
        width = (os.get_terminal_size().columns or 80) if sys.stdout.isatty() else 80
        line = line[:max(1, width - 1)]
    if progress_visible:
        sys.stdout.write("\r\033[2K" if progress else "\n")
    if stage.match(line):
        color = "95"
    elif line.startswith(("Остановка на этапе", "Требуется ", "Не удалось ")) or error.search(line):
        color = "91"
    elif line.startswith(("Этап ", "Готово за ")) or line.endswith(": OK"):
        color = "92"
    else:
        color = "37"
    if colors and line:
        line = f"\033[{color}m{line}\033[0m"
    sys.stdout.write(line)
    if not progress:
        sys.stdout.write("\n")
    sys.stdout.flush()
    progress_visible = progress
if progress_visible:
    print()
' "$force_color"
}
# The pipeline waits for tee to flush the complete stdout/stderr transcript.
if [[ -t 1 || $force_color == 1 ]] && command -v python3 >/dev/null; then
    build 2>&1 | tee "$log" | render_console
else
    build 2>&1 | tee "$log"
fi
