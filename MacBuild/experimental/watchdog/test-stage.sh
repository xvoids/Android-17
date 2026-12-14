set -eu
d=$(mktemp -d ./stage.XXXXXXXX)
trap 'rm -r "$d"' EXIT
p=/opt/homebrew/opt/openssl@3
mkdir -m700 "$d/state"
clang -DMNG_HOST_TEST -DROOT="\"$d/state\"" -DTRUST="\"$1\"" -I"$p/include" -L"$p/lib" manager.c -lcrypto -o "$d/manager"
cp "$2" "$d/bad"
printf x >>"$d/bad"
"$d/manager" stage-ota "$d/bad" "$3" && exit 1 || test $? = 65
test ! -e "$d/state/ota-inbox"
"$d/manager" stage-ota "$2" "$3"
cmp "$2" "$d/state/ota-inbox/pending.zip"
"$d/manager" stage-ota "$2" "$3" && exit 1 || test $? = 75
echo PASS
