#!/bin/bash
# Offline control-flow test; compiler and platform tools are deliberately mocked.
set -euo pipefail
[[ $# == 1 && -d $1 && ! -L $1 && -z $(ls -A "$1") ]] || exit 2
t=$(cd "$1" && pwd -P)
here=$(cd "$(dirname "$0")/.." && pwd -P)
mkdir -p "$t/repo/src" "$t/repo/buildTools" "$t/mongoose" "$t/sdk" "$t/jdk/bin" "$t/ndk/toolchains/llvm/prebuilt/darwin-x86_64/bin" "$t/payloads" "$t/bin" "$t/out" "$t/bad"
git -C "$t/repo" init -q
printf 'base\n' > "$t/repo/src/bootstrap.c"
cat > "$t/repo/buildTools/buildSetupVerifier.sh" <<'EOF'
#!/bin/bash
printf jar > "$TABLET_SETUP_BUILD_DIR/setupVerifier.jar"
EOF
git -C "$t/repo" add .
git -C "$t/repo" -c user.name=test -c user.email=test@example.invalid commit -qm base
base=$(git -C "$t/repo" rev-parse HEAD)
printf 'overlay\n' > "$t/repo/src/bootstrap.c"
git -C "$t/repo" add src/bootstrap.c
git -C "$t/repo" -c user.name=test -c user.email=test@example.invalid commit -qm overlay
overlay=$(git -C "$t/repo" rev-parse HEAD)
cat > "$t/bin/uname" <<'EOF'
#!/bin/bash
printf 'Darwin arm64\n'
EOF
cat > "$t/bin/lipo" <<'EOF'
#!/bin/bash
exit 0
EOF
cat > "$t/bin/cmake" <<'EOF'
#!/bin/bash
if [[ $1 == --build ]]; then
    printf executable > "$2/tabletSetup"
else
    printf '%s\n' "$@" > "$K518_FIXTURE_ARGS"
fi
EOF
chmod +x "$t/bin/"*
for path in "$t/jdk/bin/java" "$t/jdk/bin/javac" "$t/ndk/toolchains/llvm/prebuilt/darwin-x86_64/bin/clang" "$t/ndk/toolchains/llvm/prebuilt/darwin-x86_64/bin/llvm-strip"; do printf '#!/bin/bash\nexit 0\n' > "$path"; chmod +x "$path"; done
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out "$t/private.pem" 2>/dev/null
openssl pkey -in "$t/private.pem" -pubout -outform DER -out "$t/anchor.der" 2>/dev/null
printf 'TBLBND1\n' > "$t/manifest"
dd if=/dev/zero bs=32 count=1 >> "$t/manifest" 2>/dev/null
for i in 1 2 3 4; do
    printf 'fixture-%s' "$i" > "$t/payloads/payload-$i"
    size=$(wc -c < "$t/payloads/payload-$i" | tr -d ' ')
    printf '%08x%08x' "$i" "$size" | xxd -r -p >> "$t/manifest"
    shasum -a 256 "$t/payloads/payload-$i" | cut -d ' ' -f1 | xxd -r -p >> "$t/manifest"
done
openssl dgst -sha256 -sign "$t/private.pem" -out "$t/signature" "$t/manifest"
export PATH="$t/bin:$PATH" K518_BUILD_TOOLS_VERSION=37.0.0 K518_FIXTURE_ARGS="$t/args"
"$here/build-tablet-installer" "$t/repo" "$t/mongoose" "$t/sdk" "$t/jdk" "$t/ndk" "$t/payloads" "$t/manifest" "$t/signature" "$t/anchor.der" "$t/out" "$base" "$overlay"
grep -Fx -- '-DANDROID_PLATFORM=android-28' "$t/args"
grep -Fx -- '-DTABLET_BUILD_TOOLS=ON' "$t/args"
cmp "$t/repo/src/bootstrap.c" "$t/out/installer-source/source/src/bootstrap.c"
printf corrupted > "$t/payloads/payload-2"
if "$here/build-tablet-installer" "$t/repo" "$t/mongoose" "$t/sdk" "$t/jdk" "$t/ndk" "$t/payloads" "$t/manifest" "$t/signature" "$t/anchor.der" "$t/bad" "$base" "$overlay"; then
    echo 'Corrupt payload accepted' >&2; exit 1
fi
echo 'Fixture passed; this did not compile or validate an Android installer.'
