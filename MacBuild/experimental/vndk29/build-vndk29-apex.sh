#!/bin/bash
set -euo pipefail

if [[ $# != 8 ]]; then
    echo "Usage: $0 AOSP HOST_OUT SOONG_OUT COMPILER_RT_OUT AVB_PEM APK_CERT APK_PK8 OUTPUT_APEX" >&2
    exit 2
fi
here=$(cd "$(dirname "$0")" && pwd -P)
output_dir=$(cd "$(dirname "$8")" && pwd -P)
output="$output_dir/$(basename "$8")"
[[ ! -e $output && ! -L $output ]]
work=$(mktemp -d "$output_dir/.vndk29-build.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
export TMPDIR="$work" PYTHONDONTWRITEBYTECODE=1
python3 "$here/stage-vndk29-payload.py" \
    "$here/q-vndk29-payload-metadata.json" "$3" "$2/bin/conv_apex_manifest" "$work/payload" \
    --target-manifest "$here/q-vndk29-build-targets.tsv" --compiler-rt "$4"
bash "$here/pack-vndk29-apex.sh" "$1" "$2" "$work/payload" "$5" "$6" "$7" "$output"
