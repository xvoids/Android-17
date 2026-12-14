#!/bin/bash
set -euo pipefail

if [[ $# != 7 ]]; then
    echo "Usage: $0 AOSP HOST_OUT PAYLOAD_TREE AVB_PEM APK_CERT APK_PK8 OUTPUT_APEX" >&2
    exit 2
fi
platform=$(realpath "$1")
host=$(realpath "$2")
payload=$(realpath "$3")
avb_key=$(realpath "$4")
apk_cert=$(realpath "$5")
apk_key=$(realpath "$6")
output_dir=$(cd "$(dirname "$7")" && pwd -P)
output="$output_dir/$(basename "$7")"
[[ ! -e $output && ! -L $output ]]
[[ $(uname -m) == arm64 && $(uname -s) == Darwin ]]
[[ -d $payload/lib && -d $payload/etc && -f $payload/apex_manifest.pb ]]

work=$(mktemp -d "$output_dir/.vndk29-apex.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
export TMPDIR="$work" PYTHONDONTWRITEBYTECODE=1
bin="$host/bin"
java="$platform/prebuilts/jdk/jdk21/darwin-arm64/bin/java"
mkdir "$work/content"
cp -R "$payload/lib" "$payload/etc" "$work/content/"
(
    cd "$work/content"
    printf '/ 0 0 0755\n/apex_manifest.pb 0 0 0644\n'
    find lib etc -type d | LC_ALL=C sort | sed 's@^@/@;s/$/ 0 0 0755/'
    find lib etc -type f | LC_ALL=C sort | sed 's@^@/@;s/$/ 0 0 0644/'
) > "$work/fs_config"
cd "$platform"
"$bin/avbtool" extract_public_key --key "$avb_key" --output "$work/apex.avbpubkey"
"$bin/apexer" --apexer_tool_path "$bin" --payload_fs_type ext4 \
    --manifest "$payload/apex_manifest.pb" \
    --file_contexts "$platform/system/sepolicy/apex/com.android.vndk-file_contexts" \
    --canned_fs_config "$work/fs_config" --key "$avb_key" --pubkey "$work/apex.avbpubkey" \
    --min_sdk_version 29 --target_sdk_version 29 "$work/content" "$work/unsigned.apex"
"$java" -Djava.library.path="$host/lib64" -jar "$host/framework/signapk.jar" \
    -a 4096 "$apk_cert" "$apk_key" "$work/unsigned.apex" "$work/signed.apex"
"$bin/zipalign" -c 4096 "$work/signed.apex"
unzip -p "$work/signed.apex" apex_payload.img > "$work/apex_payload.img"
"$bin/avbtool" verify_image --image "$work/apex_payload.img" --key "$avb_key"
mv -n "$work/signed.apex" "$output"
test ! -e "$work/signed.apex"
