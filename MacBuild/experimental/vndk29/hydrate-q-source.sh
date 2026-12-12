#!/bin/bash
# Materialize missing, tracked inputs from a Git source checkout, preserving edits.
set -euo pipefail
repo=$(cd "$1" && pwd -P)
shift
work=$(mktemp -d "$repo/.source-inputs.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
cd "$repo"
git ls-tree -rz HEAD -- "$@" | perl -0ne '
    /\A[0-7]+ blob ([a-f0-9]+)\t(.+)\x00\z/s or next;
    my ($id,$path)=($1,$2);
    next if -e $path || -l $path;
    print "$id\t$path\0";
' > "$work/missing"
if [[ -s "$work/missing" ]]; then
    perl -0ne 'print "$1\n" if /\A([^\t]+)/ && !$seen{$1}++' "$work/missing" |
        git fetch --quiet --no-tags --no-write-fetch-head --stdin origin
    perl -0pe 's/\A[^\t]+\t//' "$work/missing" > "$work/paths"
    git --literal-pathspecs restore --ignore-skip-worktree-bits --source HEAD --worktree --pathspec-file-nul --pathspec-from-file="$work/paths"
    perl -0ne 'END { print "$. tracked files restored\n" }' "$work/paths"
fi
