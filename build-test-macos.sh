#!/bin/bash
# Standalone bootstrap for the source build of the installed TEST profile.
set -euo pipefail
ref=
color=0
[[ -t 1 && -z ${NO_COLOR:-} ]] && color=1
case ${1:-} in
    --color) color=1; shift ;;
    --help|-h) echo 'Usage: ./build-test-macos.sh [--color]   Native source build of K518 TEST on Apple Silicon.'; exit ;;
esac
[[ $# == 0 ]] || exit 2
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
bootstrap_gh() {
    local metadata="$work/gh-release.json" archive="$work/gh.zip"
    local tag count i name size digest url expected found=0
    local guard=(/usr/bin/sandbox-exec -D "WORK=$work" -p '(version 1)(allow default)(deny file-write*)(allow file-write* (subpath (param "WORK")) (literal "/dev/null") (literal "/dev/tty"))')
    "${guard[@]}" /usr/bin/curl -fsSL --retry 3 https://api.github.com/repos/cli/cli/releases/latest -o "$metadata"
    tag=$(/usr/bin/plutil -extract tag_name raw -o - "$metadata")
    count=$(/usr/bin/plutil -extract assets raw -o - "$metadata")
    [[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ && $count =~ ^[0-9]+$ ]] || return 1
    expected="gh_${tag#v}_macOS_arm64.zip"
    for ((i=0; i<count; i++)); do
        name=$(/usr/bin/plutil -extract "assets.$i.name" raw -o - "$metadata")
        [[ $name == "$expected" ]] || continue
        found=$((found+1))
        size=$(/usr/bin/plutil -extract "assets.$i.size" raw -o - "$metadata")
        digest=$(/usr/bin/plutil -extract "assets.$i.digest" raw -o - "$metadata")
        url=$(/usr/bin/plutil -extract "assets.$i.browser_download_url" raw -o - "$metadata")
    done
    [[ $found == 1 && $size =~ ^[0-9]+$ && $digest =~ ^sha256:[0-9a-f]{64}$ && $url == "https://github.com/cli/cli/releases/download/$tag/$expected" ]] || {
        echo 'Не найден проверяемый пакет GitHub CLI для macOS ARM64' >&2; return 1;
    }
    echo "Загрузка GitHub CLI: $tag ($size байт)"
    "${guard[@]}" /usr/bin/curl -fL --retry 3 --progress-bar "$url" -o "$archive"
    [[ $(wc -c < "$archive" | tr -d ' ') == "$size" && $(shasum -a 256 "$archive" | cut -d ' ' -f 1) == "${digest#sha256:}" ]] || {
        echo 'Ошибка проверки пакета GitHub CLI' >&2; return 1;
    }
    mkdir "$work/bootstrap-bin"
    "${guard[@]}" /usr/bin/unzip -p "$archive" "gh_${tag#v}_macOS_arm64/bin/gh" > "$work/bootstrap-bin/gh"
    chmod 755 "$work/bootstrap-bin/gh"
    lipo -verify_arch arm64 "$work/bootstrap-bin/gh"
    export PATH="$work/bootstrap-bin:$PATH"
    rm "$metadata" "$archive"
    echo 'GitHub CLI подготовлен в рабочей папке.'
}
build() {
    trap finish EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    next 'Подготовка локального тома и проверка инструментов'
    if ! command -v gh >/dev/null; then bootstrap_gh; fi
    for tool in gh git xcrun; do
        command -v "$tool" || { echo "Требуется $tool" >&2; exit 1; }
    done
    # An explicit branch is useful for validating a proposed build without
    # changing the default source branch. Both resolve to the current commit.
    local source_branch=${K518_SOURCE_BRANCH:-source/k518-native-ssd}
    [[ $source_branch =~ ^[A-Za-z0-9._/-]+$ && $source_branch != *..* && $source_branch != -* ]] || {
        echo 'Недопустимое имя ветки исходников' >&2; exit 1;
    }
    ref=$(gh api "repos/xvoids/Android-17/commits/${source_branch//\//%2F}" --jq .sha)
    [[ $ref =~ ^[0-9a-f]{40}$ ]] || { echo 'Не удалось определить текущую ревизию исходников' >&2; exit 1; }
    echo "Ревизия порта K518: $ref"
    hdiutil create -type SPARSEBUNDLE -size 450g -fs "Case-sensitive APFS" -volname K518Build "$work/build.sparsebundle"
    hdiutil attach -nobrowse -owners on -mountpoint "$mnt" "$work/build.sparsebundle"
    # Keep nested tool scratch on APFS when the image is hosted on SMB.
    mkdir "$mnt/tmp"
    export TMPDIR="$mnt/tmp" TMP="$mnt/tmp" TEMP="$mnt/tmp"
    local guard=(/usr/bin/sandbox-exec -D "WORK=$work" -p '(version 1)(allow default)(deny file-write*)(allow file-write* (subpath (param "WORK")) (literal "/dev/null") (literal "/dev/tty"))')
    if ! command -v python3 >/dev/null || ! python3 -IB -c 'import tarfile; assert hasattr(tarfile, "data_filter")' 2>/dev/null; then
        mkdir "$mnt/bootstrap-python"
        "${guard[@]}" gh api -H 'Accept: application/vnd.github.raw+json' "repos/xvoids/Android-17/contents/MacBuild/fetch-macos-python?ref=$ref" > "$mnt/fetch-macos-python"
        "${guard[@]}" bash "$mnt/fetch-macos-python" "$mnt/bootstrap-python"
        export PATH="$mnt/bootstrap-python/python/bin:$PATH"
    fi
    python3 -IB -c 'import tarfile; assert hasattr(tarfile, "data_filter")'
    next 'Скачивание исходников Android и конфигурации TEST'
    (
        "${guard[@]}" git init -q "$port"
        "${guard[@]}" git -C "$port" -c credential.helper= -c 'credential.https://github.com.helper=!gh auth git-credential' fetch --progress --no-tags --depth=1 https://github.com/xvoids/Android-17.git "$ref"
        "${guard[@]}" git -C "$port" checkout -q --detach FETCH_HEAD
        test "$(git -C "$port" rev-parse HEAD)" = "$ref"
    ) &
    port_pid=$!
    mkdir "$work/download" "$source_mount" "$mnt/kernel" "$mnt/image-tools"
    "${guard[@]}" gh api -H 'Accept: application/vnd.github.raw+json' "repos/xvoids/Android-17/contents/MacBuild/fetch-verified-source-kit?ref=$ref" > "$work/fetch-source-kit"
    case ${K518_SOURCE_KIT_CANDIDATE:-0} in
        0) "${guard[@]}" bash "$work/fetch-source-kit" "$work/download" "$ref" ;;
        1)
            echo 'ДИАГНОСТИКА: сборка из неподтверждённого кандидата; установка не проверена.' >&2
            echo 'Диагностическая сборка из неподтверждённого комплекта исходников. Не считать установочным выпуском.' > "$result/TEST-ONLY.txt"
            "${guard[@]}" bash "$work/fetch-source-kit" "$work/download" "$ref" --candidate
            ;;
        *) echo 'Недопустимое значение K518_SOURCE_KIT_CANDIDATE' >&2; exit 1 ;;
    esac
    wait "$port_pid"
    port_pid=
    hdiutil attach -nobrowse -owners on -shadow "$work/source.shadow" -mountpoint "$source_mount" "$work/download/platform.dmg"
    mkdir "$mnt/client-source-build"
    "${guard[@]}" "$port/MacBuild/prepare-tablet-client-source" "$mnt/client-source-build"
    export K518_SOURCE_TABLET_CLIENT_DIR="$mnt/client-source-build"
    "${guard[@]}" bash "$source_mount/apply-platform-overlays" "$port" "$aosp" true
    for required in device/tcn/k518/test-tablet/Android.bp device/tcn/k518/thermal/thermal.cpp device/tcn/k518/test-uart/Android.bp build/soong/soong_ui.bash; do
        test -s "$aosp/$required"
    done
    if [[ ${K518_SOURCE_KIT_CANDIDATE:-0} == 1 ]]; then
        "${guard[@]}" "$port/MacBuild/check-source-input-policy" "$aosp" --diagnostic
    else
        "${guard[@]}" "$port/MacBuild/check-source-input-policy" "$aosp"
    fi
    echo "K518_SOURCES_READY elapsed_stage2_seconds=$((SECONDS-start))"
    next 'Компиляция ядра, модулей Wi-Fi и упаковка boot'
    mkdir "$mnt/cross-gcc"
    "${guard[@]}" "$port/MacBuild/fetch-macos-toolchains" "$mnt/cross-gcc"
    export PATH="$mnt/cross-gcc/bin:$PATH"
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
    "${guard[@]}" "$port/MacBuild/build-native-rust" "$mnt/rust" "$aosp"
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
if not volume.is_mount() or scratch.is_symlink() or not (scratch / ("rustc-" + sys.argv[2] + "-src")).is_dir():
    sys.exit("Ошибка проверки временного каталога Rust")
shutil.rmtree(scratch)' "$mnt" "$("$port/MacBuild/aosp-rust-version" "$aosp")"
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
        hdiutil detach "$source_mount" || { echo "Не удалось отключить $source_mount"; exit 1; }
    fi
    if [[ $(stat -f %d "$mnt") != "$(stat -f %d "$work")" ]]; then
        hdiutil detach "$mnt" || { echo "Не удалось отключить $mnt"; exit 1; }
    fi
    if ((rc == 0)); then
        # The private Python may have lived on the now-detached volume.
        # Restrict deletion to the mktemp directory created in the launch folder.
        case "$work" in "$launch"/.w.????????) ;; *) echo 'Недопустимый рабочий каталог' >&2; exit 1 ;; esac
        [[ -d $work && ! -L $work ]] || { echo 'Рабочий каталог недоступен или является ссылкой' >&2; exit 1; }
        /bin/rm -rf -- "$work" || exit 1
        [[ ! -e $work ]] || exit 1
        echo "Временные исходники, загрузки и объекты этой сборки удалены."
    else
        echo "Рабочий каталог сохранён для диагностики: $work"
    fi
    echo "Журнал: $result/build.log"
    if ((rc == 0)); then echo "Готово: $result/kit"; fi
    exit "$rc"
}
# Stream each chunk immediately, including carriage-return progress updates.
# This is built inside the workspace before the build and removed with it.
developer=$(/usr/bin/xcode-select -p)
if [[ -x "$developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang" ]]; then
    stream_cc="$developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang"
    stream_sdk="$developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
else
    stream_cc="$developer/usr/bin/clang"
    stream_sdk="$developer/SDKs/MacOSX.sdk"
fi
printf '%s\n' '#include <unistd.h>' '#include <errno.h>' \
    'int main(void){char b[4096];ssize_t n,i,w;while((n=read(0,b,sizeof b))>0){for(i=0;i<n;i++)if(b[i]==13)b[i]=10;for(i=0;i<n;i+=w){w=write(1,b+i,n-i);if(w<0){if(errno==EINTR){w=0;continue;}return 1;}}}return n<0;}' |
    /usr/bin/sandbox-exec -D "WORK=$work" -p '(version 1)(allow default)(deny file-write*)(allow file-write* (subpath (param "WORK")) (literal "/dev/null") (literal "/dev/tty"))' \
    "$stream_cc" -isysroot "$stream_sdk" -x c - -o "$work/stream" 2>&1 | tee -a "$result/build.log"
build 2>&1 | "$work/stream" | tee -a "$result/build.log" | awk -v color="$color" '
{ if ($0 ~ /^\[2\/7\]/) downloading=1; else if ($0 ~ /^Этап 2\/7 /) downloading=0;
  if (downloading && match($0, /[0-9]+%/)) {
    n=substr($0,RSTART,RLENGTH-1)+0; bar=""; for(i=0;i<20;i++) bar=bar (i<int(n/5)?"#":"-");
    $0="[" bar "] " $0
  }
  c=37; if ($0 ~ /^\[[1-7]\/7\]/) c=95; else if ($0 ~ /^Этап |^Готово:|: OK$/) c=92; else if (tolower($0) ~ /ошибка|требуется|нет полного проверенного комплекта|error:|failed|fatal:/) c=91;
  if (color) printf "\033[%dm%s\033[0m\n",c,$0; else print; fflush() }'
