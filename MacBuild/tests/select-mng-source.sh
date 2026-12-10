#!/bin/bash
# Offline selection checks; all test files stay in the supplied empty directory.
set -euo pipefail
[[ $# == 1 && -d $1 && ! -L $1 && -z $(ls -A "$1") ]] || { echo 'Usage: select-mng-source.sh EMPTY_DIRECTORY' >&2; exit 2; }
work=$(cd "$1" && pwd -P)
selector=$(cd "$(dirname "$0")/.." && pwd -P)/select-mng-source
cat > "$work/gh" <<'EOF'
#!/bin/bash
case "$*" in
  *releases/tags/*target_commitish*) if [[ ${MOCK_MISMATCH:-0} == 1 ]]; then printf '%040d\n' 0; else printf '0123456789abcdef0123456789abcdef01234567\n'; fi ;;
  *releases/tags/*) printf 'SHA256SUMS\tsha256:%064d\n' 0; [[ ${MOCK_MISSING:-0} == 1 ]] || printf 'system-r18.img.zst\tsha256:%064d\n' 0 ;;
  *releases\?per_page=*) printf 'k518-a17-mng-r9-test\tfalse\nk518-a17-mng-r18-test\t%s\nk518-a17-mng-r16-test\tfalse\n' "${MOCK_DRAFT:-true}" ;;
  *commits/k518-a17-mng-r18-test*) printf '0123456789abcdef0123456789abcdef01234567\n' ;;
  *) exit 5 ;;
esac
EOF
chmod +x "$work/gh"
export PATH="$work:$PATH"
if "$selector" > "$work/out" 2> "$work/err"; then echo 'Draft was accepted' >&2; exit 1; fi
grep -q 'r18.*публикуется' "$work/err"
if MOCK_DRAFT=false MOCK_MISSING=1 "$selector" > "$work/out" 2> "$work/err"; then echo 'Missing image was accepted' >&2; exit 1; fi
grep -q 'не содержит' "$work/err"
if MOCK_DRAFT=false MOCK_MISMATCH=1 "$selector" > "$work/out" 2> "$work/err"; then echo 'Mismatched tag was accepted' >&2; exit 1; fi
grep -q 'не подтверждены' "$work/err"
result=$(MOCK_DRAFT=false "$selector" 2> "$work/err")
[[ $result == 0123456789abcdef0123456789abcdef01234567 ]] || exit 1
echo 'SELECT_MNG_SOURCE_TESTS_OK'
