#!/usr/bin/env bash
# Linux TEST checkpoints. A successful component is never an installable release.
set -euo pipefail
invoked_ms=$(date +%s%3N)
umask 077
if [[ $# == 1 ]]; then
    if [[ -f $1/reports/budget.tsv && ! -L $1 ]] &&
       awk 'END{exit !($1=="kit" && $6!=0)}' "$1/reports/budget.tsv"; then
        set -- "$1" resume-kit
    elif [[ -d $1-components && ! -e $1-results && ! -L $1 ]] &&
         { [[ -f $1/reports/shard-store.active || -f $1/run/platform17/out/.k518-scratch ||
              -f $1/reports/interrupted-ninja.json ]] ||
           awk 'END{exit !($1=="save" && $6==125)}' "$1/reports/budget.tsv"; }; then
        set -- "$1" resume-graph
    elif [[ -d $1-components && -d $1-results && ! -L $1 ]]; then
        set -- "$1" resume-graph
    elif [[ -d $1-interim && -d $1-results && ! -e $1-components && ! -L $1 ]]; then
        set -- "$1" resume-q
    else
        set -- "$1" compact
    fi
fi
[[ $# == 2 && $(uname -sm) == 'Linux x86_64' ]] || {
    echo 'Usage: build-test-linux.sh WORK [compact|cached|repack] or WORK {prepare|host|inputs|icu-sources|check-icu|boot|mobile|client|runtime|kit|catalog|graph|thin|overlay|measure|hosts|gcc|plan|inventory|definitions|modules|stage|check|soong|generators|versioner|qstrict|qnative|qdry|qobjects|qmanifest|qhost|qsdk|gki|soong-inputs|link-inputs|header-inputs|header-merge|npu-inputs|npu-merge|resource-inputs|resource-merge|declared-inputs|declared-merge|wear-inputs|sdk-api|sdk-jars|qpayload|qpack|contents|qlibs|qlink|qcompile|mng|policy|bootstrap|tree|platform-host|config|sepolicy|interfaces|api|extra-api|local-signing|cmake|sources|coverage|glob-report|include-report|expand|expand-images|system-host|system-image|vendor-prefix|check-images|final-kit|package|continue-images|recover-images|images|platform|report|refresh-results|save|retire-kit|retire-q-objects|retire-build|retire-mobile|retire-restored|resume-inputs|compact|resume|all}' >&2
    exit 2
}
# Hold unlinked RAM descriptors in this same process only through the input passes.
unset K518_KERNEL_CACHE K518_Q_CACHE
if [[ ( $2 == compact || $2 == cached || $2 == resume-kit ) && -z ${K518_SEGMENT_FDS:-} ]]; then
    exec python3 -B "$(dirname "$0")/tools/k518_segment_cache.py" "$@"
fi
use_component_cache=0
repack=0
if [[ $2 == repack ]]; then
    use_component_cache=1
    repack=1
fi
if [[ $2 == cached ]]; then
    use_component_cache=1
    set -- "$1" compact
fi
case $2 in
    compact|all|prepare|repack)
        [[ -n $1 && ! -L $1 ]] || exit 2
        if [[ -e $1 && ( ! -d $1 || -n $(find "$1" -mindepth 1 -maxdepth 1 -print -quit) ) ]]; then
            echo "Expected an empty new build directory: $1" >&2
            exit 2
        fi
        case "$(realpath -m "$1")/" in
            "$(realpath "$(dirname "$0")")/"*) echo 'Keep work outside checkout' >&2; exit 2 ;;
        esac ;;
esac
mkdir -p -- "$1"
work=$(realpath "$1")
[[ $work != / && $work != *[[:space:]]* ]]
cd "$(dirname "$0")"
exec 9>"$work/.linux-build.lock"
if [[ $2 == repack || $2 == resume-kit || $2 == refresh-results || $2 == icu-sources || $2 == check-icu || $2 == rescue-export || $2 == resume-graph || $2 == resume-q || $2 == package || $2 == final-kit || $2 == prepare || $2 == recover-images || $2 == images || $2 == continue-images || $2 == resume-inputs || $2 == retire-restored || $2 == retire-mobile || $2 == expand-images || $2 == compact || $2 == all || $2 == resume || $2 == save || $2 == retire-kit || $2 == retire-q-objects || $2 == retire-build || $2 == inputs || $2 == host || $2 == mobile ]]; then
    flock -n 9
else
    flock -sn 9
fi
# Explicit all keeps the ~21 GB archive and expands missing sources.
# Preserve a caller-provided budget and the existing compact default.
if [[ $2 == all && ! -v K518_BUDGET_GIB ]]; then export K518_BUDGET_GIB=150; fi
export CCACHE_DISABLE=1 USE_CCACHE=false JOBS=${JOBS:-4}
export PATH="$work/native-tools/cmake/data/bin:$work/native-tools/bin:$PATH"
run() {
    local name=$1
    shift
    if [[ $name == images ]]; then
        if [[ -f $work/reports/stage-inputs.sha256 ]]; then
            run stage-verify tools/linux-compact-outputs "$work" --verify || return $?
        fi
        if [[ -f $work/shard-store.py ]]; then
            run abi-tools tools/linux-abi-tools "$work" || return $?
        fi
        run test-board tools/linux-test-board "$work" || return $?
        run timezone tools/linux-timezone "$work" || return $?
    fi
    exec 8>"$work/.$name.lock"
    flock -n 8
    tools/linux-budget-run "$work" "$name" -- "$@" 2>&1 | tee -a "$work/reports/$name.log"
}
mkdir -p "$work/reports"
tree=$work/run
platform_inputs() {
    local group key fd
    for key in modules cmake sources policy; do
        awk -v stage="$key" '$1==stage{ok=$6==0}END{exit !ok}' "$work/reports/budget.tsv"
    done
    for group in header declared; do
        if ! awk -v stage="$group-inputs" '$1==stage{ok=$6==0}END{exit !ok}' "$work/reports/budget.tsv"; then
            step "$group-inputs"
        fi
        step "$group-merge"
    done
    if [[ -n ${K518_SEGMENT_FDS:-} ]]; then
        for fd in $K518_SEGMENT_FDS; do exec {fd}>&-; done
        unset K518_SEGMENT_FDS
    fi
    if [[ ${K518_STAGED:-} == 1 ]]; then
        run dedupe-inputs tools/linux-dedupe-inputs "$work"
    fi
    step sources
    step coverage
}
step() (
    case $1 in
        report) tools/linux-report "$work" ;;
        retire-kit) run retire-kit env PYTHONPATH="$work/apfs-lib" tools/linux-retire-kit "$work" ;;
        resume-inputs) tools/linux-resume-inputs "$work" | tee -a "$work/reports/resume-inputs.log" ;;
        retire-restored) run retire-restored tools/linux-retire-restored "$work" ;;
        retire-mobile) tools/linux-retire-mobile "$work" | tee -a "$work/reports/retire-mobile.log" ;;
        retire-q-objects) run retire-q-objects tools/linux-retire-q-objects "$work" ;;
        retire-build) run retire-build tools/linux-retire-build "$work" ;;
        refresh-results)
            old=$work-results
            [[ $(realpath -e "$old") == "$old" && ! -e $work-kit ]]
            (cd "$old" && sha256sum --quiet -c SHA256SUMS)
            cmp "$old/reports/linux/build-script.commit" "$work/reports/build-script.commit"
            journal=$old/reports/linux/budget.tsv
            cmp -n "$(stat -c %s "$journal")" "$journal" "$work/reports/budget.tsv"
            prior=$(mktemp -d "$work/.failed-graph.XXXXXXXX")
            git rev-parse HEAD >> "$work/reports/resumed-with.txt"
            pending=$(mktemp -d "$work.refresh.XXXXXXXX")
            step save "$pending/new"
            cmp "$old/boot-subset/SHA256SUMS" "$pending/new/boot-subset/SHA256SUMS"
            mv -T "$old" "$prior/results"
            if ! mv -T "$pending/new" "$old"; then
                mv -T "$prior/results" "$old"
                exit 1
            fi
            rmdir "$pending" ;;
        save)
            dest=${2:-$work-results}
            tools/linux-report "$work"
            run save tools/linux-save-results "$work" "$dest"
            tools/linux-report "$work"
            cp "$work/reports/"{budget.tsv,timing.md,save.log} "$dest/reports/linux/"
            (cd "$dest"
             find . -type f ! -path ./SHA256SUMS -print0 | LC_ALL=C sort -z | xargs -0 sha256sum > SHA256SUMS
             sha256sum --quiet -c SHA256SUMS) ;;
        prepare)
            run native-host tools/linux-native-host "$work"
            run preflight tools/linux-preflight "$work"
            git rev-parse HEAD > "$work/reports/build-script.commit" ;;
        host) run host tools/linux-debian-host "$work/host-deb" ;;
        inputs|boot)
            if [[ -f $work/host-deb/env ]]; then source "$work/host-deb/env"; fi
            if [[ $1 == inputs ]]; then
                run inputs tools/test-linux "$tree"
            elif ((use_component_cache)); then
                run boot tools/linux-component-cache build "$work" kernel
            else
                run boot tools/test-linux-boot "$tree"
            fi ;;
        mobile) run mobile-host tools/linux-client-host "$work/mobile" ;;
        thin)
            run clang-host tools/linux-clang-probe "$work/clang-r584948b"
            run thin tools/linux-thin-probe "$work" ;;
        client|runtime)
            source "$work/mobile/env"
            if [[ $1 == client ]]; then
                run client tools/linux-client-check "$tree" --build
            else
                run runtime tools/linux-vndk-inputs "$tree"
            fi ;;
        kit) run kit tools/linux-source-kit "$work" ;;
        catalog)
            run apfs-host tools/linux-apfs-host "$work/apfs-lib"
            run catalog env PYTHONPATH="$work/apfs-lib" tools/linux-kit-catalog "$work" ;;
        definitions) run definitions env PYTHONPATH="$work/apfs-lib" tools/linux-kit-stage "$work" --definitions ;;
        modules) run modules tools/linux-platform-modules "$work" ;;
        inventory) run inventory env PYTHONPATH="$work/apfs-lib" tools/linux-kit-inventory "$work" ;;
        gcc)
            run gcc-hosts env PYTHONPATH="$work/apfs-lib" tools/linux-kit-hosts "$work" --gcc
            run gcc-stage env PYTHONPATH="$work/apfs-lib" tools/linux-kit-stage "$work" --gcc ;;
        check)
            exec 6>"$work/.gcc-stage.lock"
            flock -n 6
            awk '$1=="gcc-stage"{ok=$6==0}END{exit !ok}' "$work/reports/budget.tsv"
            exec 7>"$work/.stage.lock"
            flock -n 7
            awk 'NR>1 && $1=="stage"{ok=$6==0}END{exit !ok}' "$work/reports/budget.tsv"
            run check tools/linux-snapshot-check "$work" ;;
        qstrict|qnative|qdry)
            source "$work/mobile/env"
            if [[ $1 == qstrict ]]; then
                if run q-graph tools/linux-q-soong "$tree" --strict-graph; then
                    exit 0
                else
                    rc=$?
                fi
                if [[ $rc == 1 ]] && grep -Fq 'failed to find dex jar path for module' "$work/reports/q-graph.log"; then
                    run q-java-audit tools/linux-q-java-audit "$work" || echo 'Q Java source audit incomplete' >&2
                fi
                exit "$rc"
            elif [[ $1 == qnative ]]; then
                run q-graph-native tools/linux-q-soong "$tree" --native-graph
                sed -n 's@^graph destination \([^ ]*\)/\(native-graph\.[[:alnum:]]*\).*@\2@p' "$work/reports/q-graph-native.log" | tail -1 > "$work/reports/native-dir"
            else
                read -r graph < "$work/reports/native-dir"
                [[ $graph =~ ^native-graph\.[[:alnum:]]{8}$ ]]
                dest=$tree/soong-linux/$graph/host/linux-x86/bin
                mkdir -p "$dest"
                for name in hidl-gen aidl-cpp sbox; do
                    file=$tree/q-generators/bin-$name/$name
                    if [[ -x $file ]]; then
                        if [[ -e $dest/$name ]]; then cmp "$file" "$dest/$name"; else ln "$file" "$dest/$name"; fi
                    fi
                done
                run q-graph-dry tools/linux-q-soong "$tree" --dry-run "$graph"
            fi ;;
        contents) run apex-contents tools/linux-apex-contents "$work" ;;
        qpack) run q-pack tools/linux-q-pack "$work" ;;
        qpayload) run q-payload tools/linux-q-payload "$work" ;;
        qhost) run q-apex-host tools/linux-apex-host "$work" ;;
        sdk-jars) run sdk-jars env PYTHONPATH="$work/apfs-lib" python3 tools/k518_sdk_jars.py "$work" ;;
        sdk-api) run sdk-api env PYTHONPATH="$work/apfs-lib" tools/linux-kit-signapk "$work" --api ;;
        wear-inputs) run wear-inputs env PYTHONPATH="$work/apfs-lib" tools/linux-kit-signapk "$work" --wear ;;
        npu-inputs) run npu-inputs env PYTHONPATH="$work/apfs-lib" tools/linux-kit-signapk "$work" --npu ;;
        npu-merge) run npu-merge tools/linux-header-merge "$work" --npu ;;
        resource-inputs) run resource-inputs env PYTHONPATH="$work/apfs-lib" tools/linux-kit-signapk "$work" --resources ;;
        resource-merge) run resource-merge tools/linux-header-merge "$work" --resources ;;
        declared-inputs) run declared-inputs env PYTHONPATH="$work/apfs-lib" tools/linux-kit-signapk "$work" --declared ;;
        declared-merge) run declared-merge tools/linux-header-merge "$work" --declared ;;
        header-merge) run header-merge tools/linux-header-merge "$work" ;;
        header-inputs) run header-inputs env PYTHONPATH="$work/apfs-lib" tools/linux-kit-signapk "$work" --headers ;;
        link-inputs) run link-inputs env PYTHONPATH="$work/apfs-lib" tools/linux-kit-signapk "$work" --links ;;
        soong-inputs) run soong-inputs env PYTHONPATH="$work/apfs-lib" tools/linux-kit-signapk "$work" --soong-inputs ;;
        gki) run gki env PYTHONPATH="$work/apfs-lib" tools/linux-kit-signapk "$work" --gki ;;
        qsdk) run q-sdk env PYTHONPATH="$work/apfs-lib" tools/linux-kit-signapk "$work" ;;
        qmanifest) run q-manifest tools/linux-apex-manifest "$work" ;;
        qobjects) run q-shared-objects tools/linux-q-shared "$work" objects ;;
        qlink) run q-shared-link tools/linux-q-shared "$work" link ;;
        qcompile|qlibs)
            exec 7>"$work/.q-ninja.lock"
            flock -n 7
            if [[ $1 == qlibs ]]; then
                run q-libs tools/linux-q-compile "$work" --runtime-inputs
            elif ((use_component_cache)); then
                run q-compile tools/linux-component-cache build "$work" vndk29
            else
                run q-compile tools/linux-q-compile "$work"
            fi ;;
        versioner) run q-versioner tools/linux-q-versioner "$work" ;;
        generators) run generators tools/linux-q-generators "$work" ;;
        soong) run q-soong tools/linux-q-soong "$tree" ;;
        stage) run stage env PYTHONPATH="$work/apfs-lib" tools/linux-kit-stage "$work" ;;
        hosts) run hosts env PYTHONPATH="$work/apfs-lib" tools/linux-kit-hosts "$work" ;;
        measure) run measure env PYTHONPATH="$work/apfs-lib" tools/linux-kit-measure "$work" ;;
        overlay)
            if [[ -f $work/host-deb/env ]]; then source "$work/host-deb/env"; fi
            command -v xmllint >/dev/null
            source "$work/mobile/env"
            client=$(sed -n 's/^K518_SOURCE_TABLET_CLIENT_DIR=//p' "$work/reports/client.log" | tail -1)
            [[ $client == "$tree"/client-build.* && -s $client/tabletSetup ]]
            probe=$(mktemp -d "$work/overlay.XXXXXXXX")
            if ((repack)); then
                run extract-overlay tools/linux-repack-overlay "$work" "$probe/tree"
            else
                run extract-overlay env PYTHONPATH="$work/apfs-lib" tools/linux-overlay-probe "$tree" "$probe/tree" "$work/parts"
            fi
            run overlay env K518_SOURCE_TABLET_CLIENT_DIR="$client" tools/linux-overlay "$tree" "$probe/tree" "$probe/stage"
            printf "%s\n" "$probe" >"$work/reports/overlay-dir"
            echo "Probe: $probe"
            run boot-layout tools/linux-check-layout "$work" --boot-only ;;
        mng)
            source "$work/mobile/env"
            source "$work/host-deb/env"
            run mng env JDK21="$JAVA_HOME" tools/linux-mng-probe "$work" ;;
        policy)
            read -r probe <"$work/reports/overlay-dir"
            [[ $probe == "$work"/overlay.* && -d $probe/tree ]]
            client=$(sed -n 's/^K518_SOURCE_TABLET_CLIENT_DIR=//p' "$work/reports/client.log" | tail -1)
            [[ $client == "$tree"/client-build.* && -s $client/tabletSetup ]]
            if ((repack)) || awk '$1=="q-pack"{ok=$6==0}END{exit !ok}' "$work/reports/budget.tsv"; then
                read -r payload < "$work/reports/q-payload-dir"
                [[ $payload == "$tree"/q-payload.* ]]
                (cd "$payload" && sha256sum -c apex.sha256)
                export K518_SOURCE_VNDK29_APEX=$payload/com.android.vndk.v29.apex
                board=$probe/tree/device/tcn/k518
                [[ $(realpath -e "$board") == "$board" ]]
                tmp=$(mktemp "$board/.vndk.XXXXXXXX")
                cp "$K518_SOURCE_VNDK29_APEX" "$tmp"
                chmod 0644 "$tmp"
                mv -T "$tmp" "$board/com.android.vndk.v29.apex"
                if ((repack)); then run base-verify tools/linux-base-cache bind "$work"; fi
            else
                unset K518_SOURCE_VNDK29_APEX
            fi
            run policy env K518_SOURCE_TABLET_CLIENT_DIR="$client" "$probe/stage/port/MacBuild/check-source-input-policy" "$probe/tree" ;;
        plan)
            read -r probe <"$work/reports/overlay-dir"
            [[ $probe == "$work"/overlay.* && -d $probe/tree ]]
            run plan env PYTHONPATH="$work/apfs-lib" tools/linux-kit-plan "$work" "$probe" ;;
        bootstrap) run bootstrap tools/linux-platform-bootstrap "$work" ;;
        tree) run platform-tree tools/linux-platform-tree "$work" ;;
        system-host) run system-host tools/linux-system-host "$work" ;;
        system-image) run system-image tools/linux-system-image "$work" ;;
        vendor-prefix) run vendor-prefix tools/linux-vendor-prefix "$work" ;;
        check-images)
            if run check-images tools/linux-check-images "$work"; then
                tail -1 "$work/reports/VINTF.txt"
            else
                rc=$?
                tail -8 "$work/reports/VINTF.txt" >&2 || true
                exit "$rc"
            fi ;;
        final-kit) run final-kit tools/linux-final-kit "$work" ;;
        package)
            for stage in system-host system-image vendor-prefix check-images; do
                step "$stage"
            done
            if (( ${2:-0} )); then
                echo 'Earlier Q validation failed. Image diagnostics retained, no installation kit.' >&2
                exit "$2"
            fi
            step final-kit ;;
        images|recover-images)
            trap 'tools/linux-report "$work" >/dev/null || true' EXIT
            if [[ -f $work/shard-store.py ]]; then
                run included-sources tools/linux-included-sources "$work"
                run bindgen-clang tools/linux-bindgen-clang "$work"
            fi
            action=$1
            attempts=0
            while :; do
                if [[ $action == images ]]; then
                    if run images tools/linux-platform-images "$work"; then exit 0; else rc=$?; fi
                    [[ $rc == 1 ]] || exit "$rc"
                fi
                # Only a failed command with an actual Soong missing-path report
                # may request new inputs. Never loop on an unchanged tree.
                awk '$1=="images"{ok=$6==1 && $12=="command"} END{exit !ok}' "$work/reports/budget.tsv" || exit 1
                (( attempts < 3 )) || exit 1
                run repair-before tools/linux-image-recovery "$work" before || exit 1
                step sources || exit 1
                run repair-after tools/linux-image-recovery "$work" after || exit 1
                action=images
                attempts=$((attempts+1))
            done ;;
        platform-host) run platform-host tools/linux-platform-host "$work" ;;
        config) run platform-config tools/linux-platform-config "$work" ;;
        glob-report) run glob-report tools/linux-glob-report "$work" ;;
        include-report) run include-report tools/linux-header-report "$work" ;;
        coverage) run coverage tools/linux-platform-coverage "$work" ;;
        continue-images)
            trap 'tools/linux-report "$work" >/dev/null || true' EXIT
            platform_inputs
            step images ;;
        expand-images)
            trap 'tools/linux-report "$work" || true' EXIT
            for key in check policy platform-tree platform-interfaces modules cmake; do
                awk -v stage="$key" '$1==stage{ok=$6==0}END{exit !ok}' "$work/reports/budget.tsv"
            done
            step coverage
            step expand
            run verify-expanded tools/linux-verify-expanded "$work"
            step wear-inputs
            step coverage
            step images ;;
        expand) run expand env PYTHONPATH="$work/apfs-lib" tools/linux-platform-expand "$work" ;;
        sepolicy) run platform-sepolicy tools/linux-platform-sepolicy "$work" ;;
        api) run platform-api env PYTHONPATH="$work/apfs-lib" tools/linux-kit-signapk "$work" --platform-api ;;
        extra-api) run extra-api tools/linux-platform-api-extra "$work" ;;
        local-signing) run local-signing tools/linux-platform-signing "$work" ;;
        check-icu) run check-icu tools/linux-check-icu "$work" ;;
        icu-sources) run icu-sources tools/linux-icu-sources "$work" ;;
        sources) run sources tools/linux-platform-sources "$work" ;;
        cmake) run cmake tools/linux-platform-cmake "$work" ;;
        interfaces) run platform-interfaces tools/linux-platform-interfaces "$work" ;;
        platform) run platform tools/linux-graph-budget "$tree" --tree "$work/snapshot" ;;
        graph) run graph tools/linux-graph-budget "$tree" ;;
        *) echo "Unknown stage: $1" >&2; exit 2 ;;
    esac
)
# Only resume a *completed* checkpoint from this same private working tree.
# The build script itself remains outside WORK. Never trust a checkout from another run.
complete() {
    local stage=$1
    [[ -s $work/reports/budget.tsv ]] || return 1
    awk -v name="$stage" '$1==name {seen=1; rc=$6} END {exit !(seen && rc==0)}' "$work/reports/budget.tsv" || return 1
    case $stage in
        host) [[ -s $work/host-deb/env ]] ;;
        inputs) [[ -s $tree/reports/TEST-inputs.txt && -d $tree/kernel ]] ;;
        boot) (cd "$tree/boot-subset" && sha256sum --quiet -c SHA256SUMS) ;;
        mobile-host) [[ -s $work/mobile/env && -d $work/mobile/sdk && -d $work/mobile/jdk17 ]] ;;
        client)
            local path
            path=$(sed -n 's/^K518_SOURCE_TABLET_CLIENT_DIR=//p' "$work/reports/client.log" | tail -1)
            [[ $path == "$tree"/client-build.* ]] && (cd "$path" && sha256sum --quiet -c tabletSetup.sha256) ;;
        q-graph-native)
            local graph
            read -r graph < "$work/reports/native-dir"
            [[ $graph =~ ^native-graph\.[[:alnum:]]{8}$ && -s $tree/soong-linux/$graph/graph.ninja ]] ;;
        runtime) [[ -s $tree/q-targets/k518-runtime-arm/libclang_rt.builtins-arm-android.a ]] ;;
        kit|policy|plan|stage) return 1 ;;
        overlay) [[ -s $work/reports/overlay-dir ]] ;;
        hosts) [[ -s $work/reports/linux-host-files.tsv ]] ;;
        measure) [[ -s $work/reports/graph-resolved.tsv ]] ;;
        inventory) [[ -s $work/reports/inventory.tsv.gz ]] ;;
        *) return 1 ;;
    esac
}
split_graph() (
    set -eo pipefail
    cmp "$work/shard-store.py" tools/linux-shard-store || exit 1
    (cd "$work-components" && sha256sum --quiet -c SHA256SUMS) || exit 1
    cmp "$work-components/reports/linux/build-script.commit" "$work/reports/build-script.commit" || exit 1
    tools/linux-recover-shards "$work" --verify-local || exit 1
    tools/linux-compact-outputs "$work" --split 2>&1 | tee -a "$work/reports/compact-outputs.log"
)
finish_build() {
    local rc=$?
    local next_stage=0
    trap - EXIT
    set +e
    if [[ -s $work/reports/budget.tsv && ! -e $work-results && ! -L $work-results ]] &&
       awk '$1=="boot"{boot=$6==0} $1=="mng"{mng=$6==0} $1=="kit"{kit=$6==0} END{exit !(boot && mng && kit)}' "$work/reports/budget.tsv"; then
        if (( rc == 125 )) && [[ -s $tree/platform17/out/k518-stages.tsv ]] &&
           [[ $(tail -2 "$tree/platform17/out/k518-stages.tsv" | head -1 | cut -f1) == platform-ninja ]] &&
           awk '$1=="images"{disk=$6==125 && $12=="disk-limit"} END{exit !disk}' "$work/reports/budget.tsv"; then
            if [[ -d $work-components ]] && split_graph; then
                (set -e; step vendor-prefix) && next_stage=1
            else
                (set -e; step vendor-prefix) || echo "Vendor component check failed" >&2
            fi
        fi
        (set -e; step save)
        local saved=$?
        if ((next_stage && saved==0)); then
            echo 'Continuing with the verified stage inputs'
            exec 8>&- 9>&-
            export K518_AUTO_SPLIT_PID=$BASHPID
            exec ./build-test-linux.sh "$work"
        fi
        if (( saved && !rc )); then rc=$saved; fi
    fi
    if [[ -s $work/reports/budget.tsv ]]; then
        tools/linux-report "$work" || rc=1
    fi
    if ((rc == 0)) && [[ -d $work-kit && -d $work-interim && -d $work-components ]]; then
        exec 8>&-
        tools/linux-clean-work "$work" --apply --lock-fd 9 || rc=$?
    fi
    echo "TEST exit=$rc elapsed_ms=$(($(date +%s%3N)-invoked_ms))"
    exit "$rc"
}
resume_q() {
    local graph key
    for key in "$work-interim" "$work-results"; do
        [[ -d $key && ! -L $key && -f $key/SHA256SUMS ]]
        (cd "$key" && sha256sum --quiet -c SHA256SUMS)
        cmp "$key/reports/linux/build-script.commit" "$work/reports/build-script.commit"
        cmp "$key/boot-subset/SHA256SUMS" "$tree/boot-subset/SHA256SUMS"
    done
    complete boot
    complete q-graph-native
    for key in retire-kit q-libs q-shared-link; do
        awk -v key="$key" '$1==key{ok=$6==0} END{exit !ok}' "$work/reports/budget.tsv"
    done
    awk '$1=="q-compile"{failed=$6!=0} $1=="retire-q-objects"{late=1} END{exit !(failed && !late)}' "$work/reports/budget.tsv"
    read -r graph <"$work/reports/native-dir"
    (cd "$tree/soong-linux/$graph" && sha256sum --quiet -c "$work-results/reports/graph.sha256")
    (cd "$tree/q-shared" && sha256sum --quiet -c payload.sha256)
    cmp "$tree/q-shared/payload.sha256" "$work-results/components/q-shared/payload.sha256"
    cmp "$work/reports/budget.tsv" "$work-results/reports/linux/budget.tsv"
    local saved
    saved=$(mktemp -d "$work/.failed-q.XXXXXXXX")
    mv -T "$work-results" "$saved/results"
    git rev-parse HEAD >> "$work/reports/resumed-with.txt"
    echo 'Verified prior exports and Ninja graph. Resuming VNDK compilation.'
}
main() {
    unset K518_STAGED
    if ((repack)); then
        for suffix in kit components interim results; do
            [[ ! -e $work-$suffix && ! -L $work-$suffix ]]
        done
        [[ -s tools/test-inputs/linux-component-cache.json ]] || {
            echo 'No pinned Android base. Use cached or compact.' >&2
            exit 1
        }
        trap 'tools/linux-report "$work" >/dev/null || true' EXIT
        for stage in prepare host inputs boot mobile client; do step "$stage"; done
        run platform-restore tools/linux-base-cache restore "$work"
        for stage in overlay mng policy system-host; do step "$stage"; done
        run apex-contents tools/linux-repack-apex "$work"
        for stage in system-image vendor-prefix check-images; do step "$stage"; done
        run final-kit tools/linux-final-kit "$work" --repack
        trap - EXIT
        exec 8>&-
        tools/linux-repack-export "$work"
        echo "Repacked and verified TEST kit $work-kit total_ms=$(($(date +%s%3N)-invoked_ms))"
        return
    fi
    if [[ $1 == resume-graph && ! -e $work-results && ! -L $work-results &&
          $(tail -1 "$tree/platform17/out/k518-stages.tsv" | cut -f1) != end-* &&
          ( -f $work/reports/shard-store.active || -f $tree/platform17/out/.k518-scratch ||
            -f $work/reports/interrupted-ninja.json ) ]]; then
        local strict
        strict=$(awk '$1=="q-graph"{rc=$6} END{print rc}' "$work/reports/budget.tsv")
        [[ $strict == 0 && ! -e $work-kit ]]
        [[ $(tail -1 "$tree/platform17/out/k518-stages.tsv" | cut -f1) =~ ^(ninja-host|ninja-vendor|ninja-plan|platform-ninja)$ ]]
        (cd "$work-components"; sha256sum --quiet -c SHA256SUMS)
        cmp "$work-components/reports/linux/build-script.commit" "$work/reports/build-script.commit"
        cmp "$work/shard-store.py" tools/linux-shard-store
        cmp "$work/staged-graph.py" tools/linux-staged-graph
        (cd "$tree/platform17"; sha256sum --quiet -c "$work/reports/included-sources.sha256")
        if [[ -f $work/reports/shard-store.active ]]; then
            run recover-shards tools/linux-recover-shards "$work" --recover
        else
            run recover-shards tools/linux-recover-shards "$work" --verify-local
            run recover-scratch tools/linux-recover-scratch "$work"
        fi
        trap finish_build EXIT
        git rev-parse HEAD >> "$work/reports/resumed-with.txt"
        run bindgen-clang tools/linux-bindgen-clang "$work"
        run images tools/linux-platform-images "$work" --resume-ninja
        run retire-platform tools/linux-retire-platform "$work"
        step package "$strict"
        exit 0
    fi
    if [[ $1 == rescue-export || ( $1 == resume-graph && ! -e $work-results/SHA256SUMS ) ]]; then
        [[ $(realpath -m "$work-results") == "$work-results" && ! -e $work-results/SHA256SUMS && ! -L $work-results/SHA256SUMS ]]
        awk '$1=="images"{disk=$6==125 && $12=="disk-limit"} END{exit !(disk && $1=="save" && $6==125)}' "$work/reports/budget.tsv"
        if [[ -e $work-results ]]; then
            cmp "$work-results/reports/linux/build-script.commit" "$work/reports/build-script.commit"
        fi
        split_graph
        tools/linux-export-room "$work"
        if [[ -e $work-results ]]; then
            local interrupted
            interrupted=$(mktemp -d "$work/.partial-export.XXXXXXXX")
            mv -T "$work-results" "$interrupted/results"
        fi
        step vendor-prefix
        step save
        if [[ $1 == rescue-export ]]; then return; fi
    fi
    if [[ $1 == resume-graph ]]; then
        tools/linux-check-graph-resume "$work"
        local prior strict disk_stop=0
        if [[ $(tail -2 "$tree/platform17/out/k518-stages.tsv" | head -1 | cut -f1) == platform-ninja ]] &&
           awk '$1=="images"{disk=$6==125 && $12=="disk-limit"} END{exit !disk}' "$work/reports/budget.tsv"; then
            if [[ -s $work/reports/stage-inputs.sha256 ]]; then
                tools/linux-share-exports "$work" --checkpoint 2>&1 | tee -a "$work/reports/compact-outputs.log"
            fi
            if tools/linux-budget-run "$work" --check-space; then :; else
                [[ $? == 125 ]] || exit 1
                split_graph
            fi
            tools/linux-budget-run "$work" --record-space
            if [[ ! -s $work-results/components/android17/vendor1-prefix.img ]] ||
               ! grep -q '^Verified TEST vendor entries 20$' "$work/reports/vendor-prefix.log"; then
                disk_stop=1
            fi
        fi
        strict=$(awk '$1=="q-graph"{rc=$6} END{print rc}' "$work/reports/budget.tsv")
        [[ $strict =~ ^[0-9]+$ ]]
        prior=$(mktemp -d "$work/.failed-graph.XXXXXXXX")
        mv -T "$work-results" "$prior/results"
        trap finish_build EXIT
        if [[ -n ${K518_RETRY_COMMITS:-} ]]; then
            while read -r rev; do
                [[ $rev =~ ^[0-9a-f]{40}$ ]]
                printf '%s\n' "$rev" >> "$work/reports/resumed-with.txt"
            done <<< "$K518_RETRY_COMMITS"
            unset K518_RETRY_COMMITS
        fi
        # A graph split restarts this script in the same process, without
        # beginning a new controller measurement or changing the recipe.
        if [[ ${K518_AUTO_SPLIT_PID:-} == "$BASHPID" ]]; then
            local receipt=$work/reports/build-script.commit
            if [[ -s $work/reports/resumed-with.txt ]]; then receipt=$work/reports/resumed-with.txt; fi
            [[ $(tail -1 "$receipt") == "$(git rev-parse HEAD)" ]]
        else
            git rev-parse HEAD >> "$work/reports/resumed-with.txt"
        fi
        unset K518_AUTO_SPLIT_PID
        run share-exports tools/linux-share-exports "$work"
        if ((disk_stop)); then step vendor-prefix; fi
        if awk '$1=="images"{ok=$6=="0"} END{exit !ok}' "$work/reports/budget.tsv"; then
            # linux-check-graph-resume verified the completed system package.
            step vendor-prefix
            step check-images
            step final-kit
            exit 0
        fi
        if [[ ! -e $work/shard-store.py ]]; then
            run shard-prepare tools/linux-shard-prepare "$work" rebuild
        fi
        if [[ $(tail -2 "$tree/platform17/out/k518-stages.tsv" | cut -f1) == $'platform-ninja\nend-2' ]]; then
            run images tools/linux-finalize-metrics "$work"
        elif grep -Fq 'could not resolve android.icu.text.Bidi' "$tree/platform17/out/error.log"; then
            [[ -f $work/reports/rebuild-authorized ]] || (set -C; sha256sum "$work/reports/images.log" | cut -d' ' -f1 > "$work/reports/rebuild-authorized")
            run restore-graph env PYTHONPATH="$work/apfs-lib" tools/linux-restore-graph "$work" --restore
            step coverage
            step images
        elif grep -Eq $'^(ninja-host|ninja-plan)\t' "$tree/platform17/out/k518-stages.tsv"; then
            local -a scope=()
            if grep -Eq $'^(ninja-vendor|ninja-plan)\t' "$tree/platform17/out/k518-stages.tsv"; then scope=(--resume); fi
            run included-sources tools/linux-included-sources "$work" "${scope[@]}"
            run bindgen-clang tools/linux-bindgen-clang "$work"
            if grep -Eq '^Command depended on "system/core/(libprocessgroup/rust|init/libprefetch/prefetch)/src/.+\.rs", which was not listed as an input$' "$tree/platform17/out/error.log"; then
                run rust-graph tools/linux-rust-graph "$work"
            fi
            tools/linux-compact-outputs "$work" --before-resume 2>&1 | tee -a "$work/reports/compact-outputs.log"
            run images tools/linux-platform-images "$work" --resume-ninja
        else
            step sources
            step coverage
            step images
        fi
        if [[ -f $work/shard-store.py ]]; then
            run retire-platform tools/linux-retire-platform "$work"
        fi
        step package "$strict"
        exit 0
    fi
    local retained=0
    if [[ $1 == resume-kit ]]; then
        grep -Fxq 'ninja_tmpfs=OK' "$work/reports/preflight.txt"
        awk 'NR>1 && $1!="kit"{seq=seq" "$1; if ($6!=0) bad=1}
             END{exit !(seq==" native-host preflight host inputs boot mobile-host client runtime q-soong" &&
                        !bad && $1=="kit" && $6!=0)}' "$work/reports/budget.tsv"
        for key in host inputs boot mobile-host client runtime; do complete "$key"; done
        (cd "$tree/soong-linux"; sha256sum --quiet -c generator.sha256)
        grep -Fxq "$(cat "$tree/soong-linux/generator.sha256")" "$work/reports/q-soong.log"
        [[ -x $work/native-tools/bin/ninja && -x $tree/soong-linux/soong_build ]]
        retained=1
        set -- compact
    fi
    if [[ $1 == compact || $1 == resume-q ]]; then export K518_STAGED=1; fi
    if [[ $1 == resume-q || $1 == compact || $1 == all || $1 == resume ]]; then
        export K518_Q_GRAPH_MIB=${K518_Q_GRAPH_MIB:-16384} K518_Q_JOBS=${K518_Q_JOBS:-4}
        if [[ $1 != resume && $1 != resume-q ]]; then
            [[ ! -e $work-components && ! -L $work-components && ! -e $work-interim && ! -L $work-interim && ! -e $work-results && ! -L $work-results ]]
        fi
        [[ ! -e $work-kit && ! -L $work-kit ]]
        trap finish_build EXIT
        local -a qsteps=(qlibs qlink)
        if [[ $1 == resume-q ]]; then
            resume_q
            qsteps=()
            set -- compact
        else
            local -a initial=(host inputs boot mobile client runtime soong)
            if ((retained)); then
                git rev-parse HEAD >> "$work/reports/resumed-with.txt"
                echo "Verified compact checkpoints through Q Soong. Retrying source kit."
                initial=()
            elif [[ $1 != resume || ! -x $work/native-tools/bin/ninja ]]; then
                step prepare
            fi
            for stage in "${initial[@]}" kit catalog graph thin generators versioner overlay mng hosts measure gcc plan inventory definitions sdk-api api gki soong-inputs link-inputs stage check qnative qdry qobjects qmanifest qhost qsdk; do
                key=$stage
                if [[ $stage == qnative ]]; then key=q-graph-native; fi
                if [[ $stage == mobile ]]; then key=mobile-host; fi
                if [[ $1 == resume ]] && complete "$key"; then
                    echo "Retaining completed stage $stage"
                    continue
                fi
                step "$stage"
            done
            run retain-aapt tools/linux-retain-aapt "$work"
            if [[ $1 == compact ]]; then
                step save
                step retire-kit
                mv -Tn "$work-results" "$work-interim"
                [[ ! -e $work-results ]]
            else
                step sdk-jars
            fi
        fi
        # Keep each independent diagnostic and propagate any failure. A
        # subshell with errexit runs each step even when another check fails.
        local status=0 rc
        for stage in "${qsteps[@]}" qcompile qpayload qpack contents qstrict policy; do
            set +e
            (set -e; step "$stage")
            rc=$?
            set -e
            if ((rc && !status)); then status=$rc; fi
        done
        # qstrict is an independent diagnostic. Keep its failure in the
        # final status, while requiring successful native and platform inputs.
        for key in q-compile q-pack apex-contents policy; do
            awk -v stage="$key" '$1==stage{ok=$6==0}END{exit !ok}' "$work/reports/budget.tsv"
        done
        if [[ $1 == compact ]]; then
            step save
            step retire-q-objects
            step retire-build
            step retire-mobile
            mv -Tn "$work-results" "$work-components"
            [[ ! -e $work-results ]]
            run retire-q-tree tools/linux-retire-q-tree "$work"
            run share-exports tools/linux-share-exports "$work"
        fi
        for stage in bootstrap platform-host tree config sepolicy interfaces modules extra-api local-signing cmake icu-sources sources; do
            step "$stage"
        done
        if [[ $1 == all ]]; then
            step expand-images
        else
            # Close the cache in the parent shell before generating the graph.
            platform_inputs
            step images
            if [[ -f $work/shard-store.py ]]; then
                run retire-platform tools/linux-retire-platform "$work"
            fi
        fi
        step package "$status"
        echo "TEST kit checked: $work-kit"
        exit 0
    fi
    step "$1"
}
main "$2"
