#!/bin/bash
# Standalone bootstrap for the source build of the installed TEST profile.
set -euo pipefail
host_exec_check() {
    local parent=$1 probe_dir pid status=0 i
    probe_dir=$(mktemp -d "$parent/.exec-check.XXXXXXXX") || return 1
    if ! printf 'int main(void){return 0;}\n' | /usr/bin/clang -x c - -o "$probe_dir/probe" > "$probe_dir/build.log" 2>&1; then
        cat "$probe_dir/build.log" >&2
        status=1
    else
        "$probe_dir/probe" > "$probe_dir/run.log" 2>&1 &
        pid=$!
        for ((i=0; i<20; i++)); do
            kill -0 "$pid" 2>/dev/null || break
            sleep 1
        done
        if kill -0 "$pid" 2>/dev/null; then
            kill "$pid" 2>/dev/null || :
            wait "$pid" 2>/dev/null || :
            echo 'Нативная программа не запустилась за 20 секунд на рабочем томе. Проверьте системное окно macOS или выберите локальный том.' >&2
            status=1
        elif ! wait "$pid"; then
            cat "$probe_dir/run.log" >&2
            echo 'Ошибка запуска нативной программы на рабочем томе.' >&2
            status=1
        fi
    fi
    [[ ! -e $probe_dir/probe ]] || unlink "$probe_dir/probe" || status=1
    [[ ! -e $probe_dir/run.log ]] || unlink "$probe_dir/run.log" || status=1
    unlink "$probe_dir/build.log" || status=1
    rmdir "$probe_dir" || status=1
    return "$status"
}
detach_work_image() {
    local path=$1 attempt
    case "$path" in "$mnt"|"$source_mount") ;; *) echo 'Недопустимый путь тома сборки' >&2; return 1;; esac
    for ((attempt=0; attempt<3; attempt++)); do
        if hdiutil detach "$path"; then return 0; fi
        sleep 1
    done
    echo 'Том сборки занят после завершения проверки; повторное принудительное отключение.' >&2
    hdiutil detach -force "$path"
}
ref=
color=0
[[ -t 1 && -z ${NO_COLOR:-} ]] && color=1
launch_args=("$@")
check_only=0
while (( $# )); do
case $1 in
    --color) color=1 ;;
    --check-only) check_only=1 ;;
    --help|-h) echo 'Usage: ./build-test-macos.sh [--color] [--check-only]   Native source build of K518 TEST on Apple Silicon.'; exit ;;
    *) echo "Неизвестный аргумент: $1" >&2; exit 2 ;;
esac
shift
done
case ${K518_SOURCE_KIT_CANDIDATE:-0} in
    0|1) ;;
    *) echo 'Недопустимое значение K518_SOURCE_KIT_CANDIDATE' >&2; exit 2 ;;
esac
launch=$(pwd -P)
[[ $(uname -sm) == 'Darwin arm64' ]] || { echo 'Требуется macOS ARM64.' >&2; exit 1; }
case "$launch" in *[[:space:]]*) echo 'AOSP требует каталог запуска без пробелов.' >&2; exit 1;; esac
# Serialize reuse and cleanup of interrupted downloads in this launch directory.
if [[ ${K518_LAUNCH_LOCK_HELD:-} != "$launch" ]]; then
    lock="$launch/.k518-build.lock"
    [[ ! -L $lock && ( ! -e $lock || -f $lock ) ]] || exit 1
    export K518_LAUNCH_LOCK_HELD="$launch"
    exec /usr/bin/lockf -t 0 "$lock" /bin/bash "$0" ${launch_args[@]+"${launch_args[@]}"}
fi
unset K518_LAUNCH_LOCK_HELD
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
export XDG_CACHE_HOME="$work/cache" CLANG_MODULE_CACHE_PATH="$work/clang-cache"
export K518_EXPERIMENTAL_RUST_NO_PYTHON=1 K518_EXPERIMENTAL_C11_TEXT_PROCESSOR=1 K518_EXPERIMENTAL_C11_APEX=1
export HOMEBREW_NO_AUTO_UPDATE=1 GH_NO_UPDATE_NOTIFIER=1 GIT_TERMINAL_PROMPT=0
# The network can reset long HTTP/2 streams in both gh and Git.
export GODEBUG="${GODEBUG:+$GODEBUG,}http2client=0"
git_cfg_index=${GIT_CONFIG_COUNT:-0}
[[ $git_cfg_index =~ ^[0-9]+$ ]] || exit 2
export "GIT_CONFIG_KEY_$git_cfg_index=http.version" "GIT_CONFIG_VALUE_$git_cfg_index=HTTP/1.1"
export GIT_CONFIG_COUNT=$((git_cfg_index + 1))
export MACBUILD_JOBS=${MACBUILD_JOBS:-$(sysctl -n hw.ncpu)}
touch "$result/build.log"
stage=0
run_start=$SECONDS
start=$SECONDS
next() {
    if (( stage )); then echo "Этап $stage/8 завершён за $((SECONDS-start)) с"; fi
    stage=$((stage+1))
    start=$SECONDS
    echo "[$stage/8] $1"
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
check_kit_layout() (
    [[ $# == 2 ]] || exit 2
    root=$2
    cd "$1"
    for spec in 'resource.img 32768 32768 RSCE' 'boot.img 114688 65536 ANDROID!' \
                'system.img 737280 1900544 erofs' 'vendor1-prefix.img 5554176 458752 ext4'; do
        read -r name loader sectors format < <(printf '%s\n' "$spec")
        image="images/$name"
        [[ -f $image && ! -L $image && $(stat -f %z "$image") == "$((sectors * 512))" ]] || { echo "Invalid image size or Loader range: $image" >&2; exit 1; }
        [[ $(awk -v path="\"$image\"," '$1 == "{" path {gsub(/[^0-9]/,"",$2); gsub(/[^0-9]/,"",$3); print $2, $3}' "$root/loader/k518-restore.c") == "$loader $sectors" ]] || { echo "Invalid image size or Loader range: $image" >&2; exit 1; }
        start=$((loader + 8192))
        end=$((start + sectors))
        ((end <= 30535680 && (end <= 2646016 || start >= 4939776) && end <= 6041600)) || { echo "Invalid image size or Loader range: $image" >&2; exit 1; }
        case $format in
            RSCE|ANDROID!) [[ $(head -c "${#format}" "$image") == "$format" ]] || { echo "Invalid image header: $image" >&2; exit 1; } ;;
            erofs) [[ $(od -An -tx1 -j1024 -N4 "$image" | tr -d '[:space:]') == e2e1f5e0 ]] || { echo "Invalid image header: $image" >&2; exit 1; } ;;
            ext4) [[ $(od -An -tx1 -j1080 -N2 "$image" | tr -d '[:space:]') == 53ef ]] || { echo "Invalid image header: $image" >&2; exit 1; } ;;
        esac
        printf '%s %s Linux LBA [%d, %d) OK\n' "$name" "$format" "$start" "$end"
    done
)

# The profile is applied over a previously verified base. Its output needs its own qualification.
profile_ref=57e567bdb31fd5e848e6e9717058a026b622b662
profile_sha=ecbe55b04072673058e95980f881796d38a405f661275a987fc21ea6fe77848e
verified_base=9a183fe8ba211df9de10805f9fe3976a53efc299
fetch_commit() {
    local repo=$1 commit=$2 dir=$3
    git init -q "$dir"
    git -C "$dir" -c credential.helper= -c 'credential.https://github.com.helper=!gh auth git-credential' fetch -q --depth=1 --no-tags "https://github.com/$repo.git" "$commit"
    [[ $(git -C "$dir" rev-parse FETCH_HEAD) == "$commit" ]] || { echo "Проверка входов не пройдена, строка $LINENO" >&2; return 1; }
}
verify_release() {
    local tag=$1 sums=$2
    gh api "repos/xvoids/Android-17/releases/tags/$tag" --jq 'select(.draft==false) | .assets[] | select(.state=="uploaded") | [.name,.digest,.size] | @tsv' > "$work/assets.tsv"
    awk 'NR==FNR {hash[$1]=$2; bytes[$1]=$3; next}
         NF!=2 || hash[$2]!="sha256:"$1 || bytes[$2]<=0 || seen[$2]++ {print "Invalid asset: "$2; bad=1}
         {n++; total+=bytes[$2]}
         END {if(!n||bad)exit 1; printf "%d assets, %.0f bytes (GitHub SHA-256 metadata)\n",n,total}' "$work/assets.tsv" "$sums"
}
verify_profile() {
    local p="$work/inputs" tag payload base overlay build_id installer mng rev name
    [[ "$ref" == "$verified_base" && "$mng_ref" == c16db4e2af34b27afdffe38fe3bea816c13ba2d2 ]] || {
        echo 'Для выбранного порта или MNG требуется обновить профиль TEST v5.' >&2; return 1; }
    echo 'TEST v5 • проверка GitHub и подписанного моста'
    fetch_commit xvoids/Android-17_Priv "$profile_ref" "$p"
    git -C "$p" archive FETCH_HEAD profile | tar -xf - -C "$p"
    echo "$profile_sha  $p/profile/SHA256SUMS" | shasum -a 256 -c -
    bash "$p/profile/verify"
    fetch_commit xvoids/Android-17 "$ref" "$work/base"
    git -C "$work/base" checkout -q --detach FETCH_HEAD
    git -C "$work/base" apply --check "$p/profile/port.patch"
    grep -Fq '{"recovery", 188416, 65536}' "$work/base/board/early-init/geometry.h"
    cp "$p/profile/SHA256SUMS" "$result/TEST-inputs.sha256"
    local kitsha=5cb1bf087aeddd0877027c525437cb231aa9bc2557e4ccd7b6d31c9b2d5b7843
    gh api -H 'Accept: application/octet-stream' repos/xvoids/Android-17/releases/assets/875207525 > "$work/platform.sha256"
    echo "$kitsha  $work/platform.sha256" | shasum -a 256 -c -
    verify_release k518-source-kit-c02-lzma "$work/platform.sha256"
    grep '  linux-source.tar.zst.part' "$work/base/parts.sha256" > "$work/linux.sha256"
    verify_release k518-a17-build16-r1 "$work/linux.sha256"
    IFS=$'\t' read -r mng tag payload base overlay build_id installer < <("$work/base/MacBuild/select-mng-installer-inputs" "$mng_ref")
    [[ "$mng" == "$mng_ref" ]] || { echo "Проверка входов не пройдена, строка $LINENO" >&2; return 1; }
    for rev in "$payload" "$base" "$overlay"; do
        [[ $(gh api "repos/xvoids/Tablet_client/commits/$rev" --jq .sha) == "$rev" ]] || { echo "Проверка входов не пройдена, строка $LINENO" >&2; return 1; }
    done
    [[ $(gh api "repos/xvoids/Tablet_client/commits/$tag" --jq .sha) == "$payload" ]] || { echo "Проверка входов не пройдена, строка $LINENO" >&2; return 1; }
    gh api "repos/xvoids/Tablet_client/releases/tags/$tag" --jq 'select(.draft==false) | .assets[] | select(.state=="uploaded") | [.name,.digest] | @tsv' > "$work/client.tsv"
    for name in tabletSetup manifest.bin manifest.sig anchor.der; do
        awk -v file="$name" '$1==file && $2~/^sha256:/ {n++} END{exit n!=1}' "$work/client.tsv"
    done
    # The upstream signed package and the installer rebuilt for MNG differ.
    local source_sha=472e1c9bfcccebbb5dce1009578d4b763f5346a28d69e51ed2a2a9b6e534bd8c
    [[ $(awk '$1=="tabletSetup"{print $2}' "$work/client.tsv") == "sha256:$source_sha" ]] || {
        echo 'Изменился исходный пакет Tablet Client' >&2; return 1; }
    echo "Ожидаемый SHA-256 после сборки установщика MNG: $installer"
    local uart=acced4385c7afc5f0ccde7b19c53c0211e893346
    [[ $(gh api "repos/xvoids/UART-PTY-Bridge/commits/$uart" --jq .sha) == "$uart" ]] || { echo "Проверка входов не пройдена, строка $LINENO" >&2; return 1; }
    {
        printf 'port=%s\nmng=%s\nprofile=%s\nuart=%s\nclient=%s\n' "$ref" "$mng_ref" "$profile_ref" "$uart" "$payload"
        printf 'installer_base=%s\nbootstrap=%s\nbuild_id=%s\nrebuilt_sha256=%s\n' "$base" "$overlay" "$build_id" "$installer"
        cat "$work/client.tsv" "$work/platform.sha256" "$work/linux.sha256" "$p/profile/SHA256SUMS"
    } > "$result/TEST-inputs.txt"
    local source
    for source in lwfinger/rtw88/f1dd7c3a5b87478ab23c3dbb1f8f0d6b82f3f71c TinkerBoard-Android/rockchip-android-hardware-realtek/4186ab6687e85043c725b7f6a5c40cd38cebbd9b TinkerBoard-Android/rockchip-android-rk-hardware-rockchip-audio/997bbe87ff092f54fd0e271bb8fe75fd39833237; do
        [[ $(gh api "repos/${source%/*}/commits/${source##*/}" --jq .sha) == "${source##*/}" ]] || {
            echo "Недоступны исходники $source" >&2; return 1; }
        echo "github=$source" >> "$result/TEST-inputs.txt"
    done
    local extra=b9da5d02951e9e025be54b83bf94ac33a7ac75d0
    fetch_commit xvoids/Android-17 "$extra" "$work/addons"
    git -C "$work/addons" archive FETCH_HEAD tools/test-inputs | tar -xf - -C "$work"
    local kit="$work/tools/test-inputs"
    echo "VNDK 29 и аппаратное видео TEST • проверка GitHub"
    bash "$kit/fetch" "$work/base"
    {
        echo "test_inputs=$extra"
        cat "$kit/clearkey.sha256" "$kit/assets.sha256" "$kit/video.sha256" "$kit/inventory"
    } >> "$result/TEST-inputs.txt"
    if ((check_only)); then
        local probe="$work/probe" board="$work/probe/device/tcn/k518"
        mkdir -p "$board"
        cp "$work/base/aosp/device/tcn/k518/vendor.mk" "$board/"
        git -C "$work/base" apply "$p/profile/port.patch"
        bash "$kit/install" "$work/base"
        bash "$kit/video" "$probe"
        [[ $(grep -c '^PRODUCT_PACKAGES += k518-video-' "$board/vendor.mk") == 10 ]]
        (cd "$board/rkvideo" && shasum -a 256 -c "$kit/video.sha256")
        bash "$work/base/MacBuild/experimental/vndk29/fetch-r18-vndk29-signing.sh" "$work" >/dev/null
    fi
    echo 'TEST v5 • профиль и метаданные исходников проверены. Компиляция и VINTF не выполнялись.'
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
    if [[ -z ${K518_SOURCE_BRANCH:-} && ${K518_SOURCE_KIT_CANDIDATE:-0} == 0 ]]; then
        # A verified marker pairs the source kit with its tested port.
        local query='.[] | select(.draft == false and (.tag_name | startswith("k518-source-kit-"))) | .published_at as $published | .assets[] | select(.state == "uploaded" and (.name | test("^k518-build-verified-[0-9a-f]{40}[.]sha256$"))) | [$published,.created_at,.name] | @tsv'
        ref=$(gh api 'repos/xvoids/Android-17/releases?per_page=100' --paginate --jq "$query" |
            LC_ALL=C sort -r | awk 'NR==1 {print substr($3,21,40)}')
    else
        local source_branch=${K518_SOURCE_BRANCH:-source/k518-native-ssd}
        [[ $source_branch =~ ^[A-Za-z0-9._/-]+$ && $source_branch != *..* && $source_branch != -* ]] || {
            echo 'Недопустимое имя ветки исходников' >&2; exit 1;
        }
        ref=$(gh api "repos/xvoids/Android-17/commits/${source_branch//\//%2F}" --jq .sha)
    fi
    [[ $ref =~ ^[0-9a-f]{40}$ ]] || { echo 'Не удалось определить текущую ревизию исходников' >&2; exit 1; }
    echo "Ревизия порта K518: $ref"
    case ${K518_STAGE_EMMC_CID_POLICY:-0} in
        0) ;;
        1)
            if ! gh api "repos/xvoids/Android-17/contents/MacBuild/experimental/k518-emmc-cid.cil?ref=$ref" --jq .sha >/dev/null 2>&1; then
                echo "Порт $ref не поддерживает диагностическую политику CID." >&2
                exit 1
            fi
            ;;
        *) echo 'Некорректный K518_STAGE_EMMC_CID_POLICY' >&2; exit 2 ;;
    esac

    local mng_ref
    gh api -H 'Accept: application/vnd.github.raw+json' \
        "repos/xvoids/Android-17/contents/MacBuild/select-mng-source?ref=$ref" > "$work/select-mng-source"
    mng_ref=$(/bin/bash "$work/select-mng-source")
    [[ $mng_ref =~ ^[0-9a-f]{40}$ ]] || exit 1
    if [[ $ref == 9a183fe8ba211df9de10805f9fe3976a53efc299 ]]; then
        [[ $mng_ref == c16db4e2af34b27afdffe38fe3bea816c13ba2d2 ]] || {
            echo "Для проверенного порта пока нет преобразования политики MNG $mng_ref." >&2
            exit 1
        }
    else
        gh api -H 'Accept: application/vnd.github.raw+json' \
            "repos/xvoids/Android-17/contents/MacBuild/mng-policy-inputs.tsv?ref=$ref" > "$work/mng-policy-inputs.tsv"
        awk -F '\t' -v ref="$mng_ref" '$1 == ref && NF == 6 { count++ } END { exit (count != 1) }' "$work/mng-policy-inputs.tsv" || {
            echo "Для порта $ref нет проверенного преобразования политики MNG $mng_ref." >&2
            exit 1
        }
    fi
    echo "Совместимая ревизия MNG: $mng_ref"

    verify_profile
    echo 'Только для TEST. Требуются проверка прав SELinux для MNG и проверка на планшете.' > "$result/TEST-ONLY.txt"
    local available_kib minimum_kib
    minimum_kib=${K518_MIN_FREE_KIB:-125829120}
    [[ $minimum_kib =~ ^[1-9][0-9]{0,11}$ ]] || { echo 'Некорректный K518_MIN_FREE_KIB' >&2; exit 2; }
    available_kib=$(df -kP "$launch" | awk 'END {print $4}')
    [[ $available_kib =~ ^[0-9]+$ && $available_kib -ge $minimum_kib ]] || {
        if ((check_only)); then
            echo "Входы проверены. Для сборки мало места: $available_kib КиБ из $minimum_kib." >&2
        else
            echo "Недостаточно места: доступно ${available_kib:-0} КиБ, требуется $minimum_kib КиБ." >&2
            exit 1
        fi
    }
    if ((check_only)); then
        local marker="k518-build-verified-$ref.sha256" selected
        selected=$(gh api 'repos/xvoids/Android-17/releases?per_page=100' --paginate \
            --jq ".[] | select(.draft == false and (.tag_name | startswith(\"k518-source-kit-\"))) | select(any(.assets[]; .name == \"$marker\" and .state == \"uploaded\")) | [.published_at,.tag_name] | @tsv" |
            LC_ALL=C sort -r | awk 'NR==1 {print $2}')
        [[ -n $selected ]] || { echo "Для $ref нет проверенного комплекта исходников." >&2; exit 1; }
        echo "Проверенный комплект исходников: $selected"
        exit 0
    fi
    hdiutil create -type SPARSEBUNDLE -size 450g -fs "Case-sensitive APFS" -volname K518Build "$work/build.sparsebundle"
    hdiutil attach -nobrowse -owners on -mountpoint "$mnt" "$work/build.sparsebundle"
    # Keep nested tool scratch on APFS when the image is hosted on SMB.
    mkdir "$mnt/tmp"
    export TMPDIR="$mnt/tmp" TMP="$mnt/tmp" TEMP="$mnt/tmp"
    host_exec_check "$mnt/tmp" || { echo 'Сборка остановлена до загрузки: проверьте возможность запуска программ на выбранном томе.' >&2; exit 1; }
    echo 'Нативные программы запускаются на рабочем томе.'
    local guard=(/usr/bin/sandbox-exec -D "WORK=$work" -p '(version 1)(allow default)(deny file-write*)(allow file-write* (subpath (param "WORK")) (literal "/dev/null") (literal "/dev/tty"))(deny process-exec (regex #".*/[Pp]ython[^/]*$"))')
    echo 'Проверка TEST от исходников до упаковки. Запись на планшет не выполняется.'
    next 'Скачивание исходников Android и конфигурации TEST'
    (
        "${guard[@]}" git init -q "$port"
        "${guard[@]}" git -C "$port" fetch --no-tags --depth=1 "file://$work/base" "$ref"
        "${guard[@]}" git -C "$port" checkout -q --detach FETCH_HEAD
        test "$(git -C "$port" rev-parse HEAD)" = "$ref"
    ) &
    port_pid=$!
    mkdir "$work/download" "$source_mount" "$mnt/kernel" "$mnt/image-tools"
    "${guard[@]}" gh api -H 'Accept: application/vnd.github.raw+json' "repos/xvoids/Android-17/contents/MacBuild/fetch-verified-source-kit?ref=$ref" > "$work/fetch-source-kit"
    case ${K518_SOURCE_KIT_CANDIDATE:-0} in
        0)
            # Only reuse bytes from interrupted runs below the launch directory.
            # The verified fetcher checks the release manifest, size and digest again.
            "${guard[@]}" /bin/bash -c '
                gh() {
                    local name size digest asset prior file id
                    if [[ $1 == api && ${4:-} == repos/xvoids/Android-17/releases/assets/* && -f $K518_QUEUE ]]; then
                        asset=${4##*/}
                        while read -r name size digest id; do
                            [[ $id == "$asset" && $name == platform.* && $name != */* ]] || continue
                            for prior in "$PWD"/.w.????????; do
                                file="$prior/download/$name"
                                [[ $prior != "$K518_CURRENT" && ! -L $prior && ! -L $prior/download && -f $file && ! -L $file ]] || continue
                                [[ $(stat -f %z "$file") == "$size" ]] || continue
                                [[ $(shasum -a 256 "$file" | cut -d " " -f1) == "$digest" ]] || continue
                                echo "Повторное использование проверенной части $name" >&2
                                cat "$file"
                                return $?
                            done
                        done < "$K518_QUEUE"
                    fi
                    command gh "$@"
                }
                K518_CURRENT=$1
                K518_QUEUE=$1/download/queue.tsv
                source "$1/fetch-source-kit" "$1/download" "$2"
            ' bash "$work" "$ref" | tee "$work/source-kit.log"
            ;;
        1)
            echo 'ДИАГНОСТИКА: сборка из неподтверждённого кандидата; установка не проверена.' >&2
            echo 'Диагностическая сборка из неподтверждённого комплекта исходников. Не считать установочным выпуском.' > "$result/TEST-ONLY.txt"
            "${guard[@]}" bash "$work/fetch-source-kit" "$work/download" "$ref" --candidate | tee "$work/source-kit.log"
            ;;
        *) echo 'Недопустимое значение K518_SOURCE_KIT_CANDIDATE' >&2; exit 1 ;;
    esac
    wait "$port_pid"
    port_pid=
    cp -R "$work/inputs/profile" "$port/profile"
    git -C "$port" apply "$port/profile/port.patch"
    mv "$work/tools/test-inputs" "$port/test-inputs"
    bash "$port/test-inputs/install" "$port"
    # Every split image part has already been checked against the GitHub
    # SHA-256 manifest. Avoid hdiutil's redundant, single-threaded image CRC.
    hdiutil attach -noverify -nobrowse -owners on -shadow "$work/source.shadow" -mountpoint "$source_mount" "$work/download/platform.dmg"
    mkdir "$mnt/client-source-build"
    if [[ -n ${K518_DIAGNOSTIC_TABLET_CLIENT_DIR:-} ]]; then
        [[ ${K518_SOURCE_KIT_CANDIDATE:-0} == 1 ]] || { echo 'Повторное использование клиента разрешено только для диагностики.' >&2; exit 1; }
        "${guard[@]}" "$port/MacBuild/reuse-test-tablet-client" "$K518_DIAGNOSTIC_TABLET_CLIENT_DIR" "$mnt/client-source-build"
    else
        "${guard[@]}" "$port/MacBuild/prepare-tablet-client-source" "$mnt/client-source-build"
    fi
    [[ -s "$mnt/client-source-build/mng-commit" &&
       $(cat "$mnt/client-source-build/mng-commit") == "$mng_ref" ]] || {
        echo "Ревизия MNG изменилась после предварительной проверки. Повторите запуск." >&2
        exit 1
    }
    export K518_SOURCE_TABLET_CLIENT_DIR="$mnt/client-source-build"
    "${guard[@]}" "$port/MacBuild/apply-platform-overlays" "$port" "$aosp" true
    [[ -s "$aosp/device/tcn/k518/test-tablet/mng-commit" &&
       $(cat "$aosp/device/tcn/k518/test-tablet/mng-commit") == "$mng_ref" ]] || {
        echo "Исходники платформы не совпадают с проверенной ревизией MNG." >&2
        exit 1
    }
    for required in device/tcn/k518/test-tablet/Android.bp device/tcn/k518/thermal/thermal.cpp device/tcn/k518/test-uart/Android.bp build/soong/soong_ui.bash; do
        test -s "$aosp/$required"
    done
    local vendor_sources="$port/MacBuild/experimental/vndk29"
    "${guard[@]}" git -C "$aosp" apply --check "$vendor_sources/q-k518-native-vendor-product.patch"
    "${guard[@]}" git -C "$aosp" apply --check -p2 "$vendor_sources/q-k518-audio-manifest.patch"
    "${guard[@]}" bash "$vendor_sources/prepare-realtek-wifi-hal.sh" "$aosp/device/tcn/k518/realtek-wifi-hal"
    "${guard[@]}" bash "$vendor_sources/prepare-rk3288-audio.sh" "$aosp"
    "${guard[@]}" git -C "$aosp" apply "$vendor_sources/q-k518-native-vendor-product.patch"
    "${guard[@]}" git -C "$aosp" apply -p2 "$vendor_sources/q-k518-audio-manifest.patch"
    "${guard[@]}" git -C "$aosp" apply "$port/MacBuild/experimental/k518-external-camera.patch"
    "${guard[@]}" bash "$port/profile/prepare" "$aosp"
    "${guard[@]}" bash "$port/test-inputs/video" "$aosp"
    # The board placeholder is replaced and checked strictly before systemimage.
    "${guard[@]}" "$port/MacBuild/check-source-input-policy" "$aosp" --diagnostic
    echo "K518_SOURCES_READY elapsed_stage2_seconds=$((SECONDS-start))"
    # Recheck shared storage after the source download. The verified run
    # consumed about 80 GiB beyond the source archive.
    local compile_min_kib=${K518_MIN_COMPILE_FREE_KIB:-83886080}
    [[ $compile_min_kib =~ ^[1-9][0-9]{0,11}$ ]] || { echo 'Некорректный K518_MIN_COMPILE_FREE_KIB' >&2; exit 2; }
    available_kib=$(df -kP "$launch" | awk 'END {print $4}')
    [[ $available_kib =~ ^[0-9]+$ && $available_kib -ge $compile_min_kib ]] || {
        echo "Недостаточно места после скачивания: доступно ${available_kib:-0} КиБ, требуется $compile_min_kib КиБ." >&2
        exit 1
    }
    next 'Компиляция ядра, модулей Wi-Fi и упаковка boot'
    mkdir "$mnt/cross-gcc"
    # Keep the verified port immutable. Retry only GHCR bottle GETs that
    # write to a file, never a streamed response or a non-idempotent request.
    mkdir "$work/network-bin"
    cat > "$work/network-bin/curl" <<'CURL'
#!/bin/bash
set -u
args=("$@")
if [[ ${1:-} == --fail && ${2:-} == --location && ${3:-} == --show-error &&
      ${4:-} == --progress-bar && ${5:-} == --retry && ${6:-} == 3 &&
      ${7:-} == --config && ${9:-} == https://ghcr.io/v2/homebrew/core/*/blobs/sha256:* &&
      ${10:-} == -o && $# == 11 ]]; then
    /usr/bin/curl "${args[@]}" && exit 0
    rc=$?
    case $rc in
        16|18|28|52|55|56|92)
            echo "Обрыв загрузки пакета (curl $rc). Повтор по HTTP/1.1." >&2
            exec /usr/bin/curl --http1.1 --retry-all-errors "${args[@]}" ;;
        *) exit "$rc" ;;
    esac
fi
exec /usr/bin/curl "$@"
CURL
    chmod 700 "$work/network-bin/curl"
    export PATH="$work/network-bin:$PATH"
    "${guard[@]}" "$port/MacBuild/fetch-macos-toolchains" "$mnt/cross-gcc"
    export PATH="$mnt/cross-gcc/bin:$PATH"
    "${guard[@]}" "$port/MacBuild/build-test-boot" "$mnt/kernel" "$mnt/boot" "$aosp"
    "${guard[@]}" bash "$port/profile/dex" "$aosp" "$mnt/client-source-build"
    # The verified boot output and the config are the only kernel-stage inputs to packaging.
    cp "$mnt/kernel/out/.config" "$mnt/boot/kernel.config"
    cmp "$mnt/kernel/out/.config" "$mnt/boot/kernel.config"
    rm -rf -- "$mnt/kernel"
    rm -f -- "$port/.cache/linux-source.tar.zst" "$port/.cache/parts/"linux-source.tar.zst.part[0-9][0-9][0-9]
    echo 'Удалены рабочее дерево ядра, исходный архив и его скачанные части.'
    next 'Подготовка файловых систем и сборочных инструментов Darwin ARM64'
    "${guard[@]}" "$port/MacBuild/build-image-tools" "$aosp" "$mnt/image-tools"
    mkdir "$mnt/ninja-source-build"
    "${guard[@]}" "$port/MacBuild/build-native-ninja" "$mnt/ninja-source-build"
    local ninja_dir="$aosp/prebuilts/build-tools/darwin-x86/bin"
    local ninja_candidate="$ninja_dir/ninja.source-candidate"
    [[ -d $ninja_dir && ! -e $ninja_candidate && ! -L $ninja_candidate ]] || {
        echo 'Недопустимый путь кандидата Ninja' >&2; exit 1;
    }
    cp "$mnt/ninja-source-build/build/ninja" "$ninja_candidate"
    if ! "${guard[@]}" "$ninja_candidate" --version; then
        echo 'Нативный Ninja не запускается в каталоге сборки; проверьте политику macOS.' >&2
        exit 1
    fi
    if [[ -e $ninja_dir/ninja || -L $ninja_dir/ninja ]]; then
        cp -P "$ninja_dir/ninja" "$mnt/ninja-previous"
    fi
    mv "$ninja_candidate" "$ninja_dir/ninja"
    "${guard[@]}" "$port/MacBuild/macbuild" setup "$aosp"
    "${guard[@]}" "$port/MacBuild/apply-k518-host-patches" "$aosp"
    "${guard[@]}" git -C "$aosp" apply --reverse --check "$port/MacBuild/darwin-link-thin.patch"
    echo 'Включены тонкие архивы LLVM для локальной линковки библиотек C/C++ хоста и Android.'
    "${guard[@]}" "$port/MacBuild/prepare-k518-test-graph" "$aosp"
    next 'Компиляция Rust для ARM64 и Android ARMv7'
    "${guard[@]}" env K518_MACBUILD_WORKSPACE_GUARDED=1 "$port/MacBuild/build-native-rust" "$mnt/rust" "$aosp"
    "${guard[@]}" env K518_MACBUILD_WORKSPACE_GUARDED=1 K518_DISCARD_DOWNLOADS=1 "$port/MacBuild/build-armv7-rust" "$mnt/rust" "$aosp"
    "${guard[@]}" "$port/MacBuild/install-native-rust" "$mnt/rust" "$aosp"
    "${guard[@]}" "$port/MacBuild/setup-rustfmt" "$aosp" "$mnt/rust/downloads"
    "${guard[@]}" "$port/MacBuild/setup-rust-asan" "$aosp"
    # Stage 5 installed a private copy of the compiler and both target libraries.
    # Release its bulky bootstrap and LLVM objects before compiling the platform.
    "${guard[@]}" "$port/MacBuild/clean-rust-scratch" "$mnt" "$("$port/MacBuild/aosp-rust-version" "$aosp")"
    next 'Подготовка платформы и сборка инструментов APEX для Mac'
    mkdir "$mnt/sqlite-jdbc"
    "${guard[@]}" "$port/MacBuild/prepare-sqlite-jdbc-arm64" "$aosp" "$aosp/prebuilts/jdk/jdk21/darwin-arm64" "$mnt/sqlite-jdbc"
    mkdir "$mnt/icu"
    "${guard[@]}" "$port/MacBuild/prepare-private-icu" "$aosp" "$mnt/icu"
    export K518_GENRB
    K518_GENRB=$(cat "$mnt/icu/genrb-path")
    "${guard[@]}" env JAVA_TOOL_OPTIONS="-XX:-UsePerfData -Djava.io.tmpdir=$mnt/tmp" "$port/system/timezone/build" "$aosp"
    "${guard[@]}" env K518_MACBUILD_WORKSPACE_GUARDED=1 "$port/MacBuild/macbuild" vndk-host-tools "$aosp"
    next 'Сборка VNDK 29, system и vendor для K518'
    "${guard[@]}" bash "$port/MacBuild/build-test-vndk29" "$aosp" "$mnt/vndk29"
    rm -rf -- "$port/test-inputs/db"
    export K518_SOURCE_VNDK29_APEX="$mnt/vndk29/com.android.vndk.v29.apex"
    local board_apex="$aosp/device/tcn/k518/com.android.vndk.v29.apex"
    [[ -f $board_apex && ! -L $board_apex ]] || exit 1
    cp "$K518_SOURCE_VNDK29_APEX" "$board_apex.new"
    mv -f "$board_apex.new" "$board_apex"
    "${guard[@]}" "$port/MacBuild/check-source-input-policy" "$aosp"
    "${guard[@]}" env K518_MACBUILD_WORKSPACE_GUARDED=1 "$port/MacBuild/macbuild" test-images "$aosp"
    cmp "$K518_SOURCE_VNDK29_APEX" "$aosp/out-macbuild/target/product/generic/system/system_ext/apex/com.android.vndk.v29.apex"
    "${guard[@]}" "$port/MacBuild/check-thin-archives" "$aosp/out-macbuild/soong/.intermediates" "$work/thin-archives.list"
    next 'Упаковка TEST и recovery, проверка VINTF и контрольных сумм'
    "${guard[@]}" "$port/MacBuild/pack-test-kit" "$aosp" "$aosp/out-macbuild/target/product/generic" "$mnt/boot" \
        "$mnt/boot/kernel.config" "$mnt/image-tools/bin" "$mnt/kit" "$mnt/vndk29/com.android.vndk.v29.apex"
    cp -R "$mnt/kit" "$work/publish"
    check_kit_layout "$work/publish" "$port"
    cp "$result/TEST-inputs.txt" "$work/publish/reports/"
    echo "Recovery SHA-256 проверен. Хранится отдельно, обычная команда Loader его не записывает." >> "$result/TEST-ONLY.txt"
    cmp "$port/profile/recovery.img" "$work/publish/images/recovery.img"
    cp "$result/TEST-ONLY.txt" "$work/publish/TEST-ONLY.txt"
    {
        printf 'port_commit=%s\n' "$ref"
        printf 'host_arch=%s\n' "$(uname -m)"
        awk '/^SOURCE_KIT / { print; count++ } END { if (count != 1) exit 1 }' "$work/source-kit.log"
    } > "$work/publish/reports/native-build.txt"
    (cd "$work/publish" &&
        shasum -a 256 TEST-ONLY.txt reports/native-build.txt reports/TEST-inputs.txt >> SHA256SUMS &&
        ./tools/k518-restore --check)
    mv "$work/publish" "$result/kit"
    echo "Этап $stage/8 завершён за $((SECONDS-start)) с"
    # Darwin Bash 3.2 skips EXIT when a pipeline function returns normally.
    exit 0
}
# Only remove downloads from a run that marked itself stopped after detaching.
clean_old_downloads() {
    local prior
    for prior in "$launch"/.w.????????; do
        [[ $prior != "$work" && -d $prior && ! -L $prior &&
           -f $prior/.k518-download-stopped && ! -L $prior/.k518-download-stopped &&
           -d $prior/download && ! -L $prior/download ]] || continue
        [[ $(cat "$prior/.k518-download-stopped") == "$prior" ]] || continue
        [[ $(stat -f %d "$prior") == "$(stat -f %d "$prior/download")" ]] || continue
        /usr/bin/find "$prior/download" -xdev -depth -delete || return 1
        unlink "$prior/.k518-download-stopped" || return 1
        echo "Удалены загрузки прерванной попытки: $prior/download"
    done
}

finish() {
    local rc=$?
    trap - EXIT
    if ((rc)); then
        echo "Ошибка на этапе $stage/8 через $((SECONDS-start)) с, код $rc" >&2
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
    local cleanup_start=$SECONDS
    cd "$launch"
    if [[ -n $port_pid ]]; then wait "$port_pid" || :; fi
    if [[ -d $source_mount && $(stat -f %d "$source_mount") != "$(stat -f %d "$work")" ]]; then
        detach_work_image "$source_mount" || { echo "Не удалось отключить $source_mount"; exit 1; }
    fi
    if [[ $(stat -f %d "$mnt") != "$(stat -f %d "$work")" ]]; then
        detach_work_image "$mnt" || { echo "Не удалось отключить $mnt"; exit 1; }
    fi
    if ((rc == 0 || check_only == 1)); then
        # Restrict deletion to the mktemp directory created in the launch folder.
        case "$work" in "$launch"/.w.????????) ;; *) echo 'Недопустимый рабочий каталог' >&2; exit 1 ;; esac
        [[ -d $work && ! -L $work ]] || { echo 'Рабочий каталог недоступен или является ссылкой' >&2; exit 1; }
        if ((rc == 0 && check_only == 0)); then clean_old_downloads || exit 1; fi
        /bin/rm -rf -- "$work" || exit 1
        [[ ! -e $work ]] || exit 1
        echo "Временные исходники, загрузки и объекты этой сборки удалены."
    else
        if [[ -d $work/download && ! -L $work/download ]]; then
            printf '%s\n' "$work" > "$work/.k518-download-stopped"
        fi
        echo "Рабочий каталог сохранён для диагностики: $work"
    fi
    echo "Очистка заняла $((SECONDS-cleanup_start)) с. Общее время $((SECONDS-run_start)) с."
    echo "Журнал: $result/build.log"
    if ((rc == 0 && check_only == 0)); then echo "Готово: $result/kit"; fi
    exit "$rc"
}
# Darwin tr's unbuffered mode preserves live progress and runs from the system
# volume, including when the build workspace itself is on an SMB share.
build 2>&1 | /usr/bin/tr -u '\r' '\n' | tee -a "$result/build.log" | awk -v color="$color" '
{ if ($0 ~ /^\[2\/8\]/) downloading=1; else if ($0 ~ /^Этап 2\/8 /) downloading=0;
  if (downloading && match($0, /[0-9]+([.][0-9]+)?%/)) {
    n=substr($0,RSTART,RLENGTH-1)+0; bar=""; for(i=0;i<20;i++) bar=bar (i<int(n/5)?"#":"-");
    $0="[" bar "] " $0
  }
  c=37; if ($0 ~ /^\[[1-8]\/8\]/) c=95; else if ($0 ~ /^Этап |^Готово:|: OK$/) c=92; else if (tolower($0) ~ /ошибка|требуется|нет полного проверенного комплекта|error:|failed|fatal:/) c=91;
  if (color) printf "\033[%dm%s\033[0m\n",c,$0; else print; fflush() }'
