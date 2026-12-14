set -eu
echo "e2ea8399fcffe1ea5d593cd1a36f2e70e5bf1426d74135fce65e53afe019316f  old" | sha256sum -c -
test ! -e sys
python3 pack.py
cp old sys; truncate -s $((234334*4096)) sys
sha256sum sys >&2
dump.erofs -s sys >&2
mkfs.erofs --all-root --incremental=data -Eforce-inode-extended -T 1796072400 -zlz4hc,9 -x0 --tar=f -b4096 sys < add.tar >&2
stat -c%s sys >&2
dump.erofs -s sys >&2
fsck.erofs --extract sys >&2
test "$(stat -c%s sys)" -le 973078528
truncate -s 973078528 sys
python3 root.py
fsck.erofs --extract sys
echo "0ae6b41a10d3e354f4b77cdb1d30844573a7c151f3d9d700e3679f9f916ec06e  sys" | sha256sum -c -
