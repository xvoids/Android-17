#!/bin/bash
# Generate the ARM API 29 LLNDK stubs used by the K518 VNDK graph.
set -euo pipefail
if [[ $# != 10 || $1 != --arch || $2 != arm || $3 != --api ||
      $4 != 29 || $5 != --api-map || $7 != --vndk ]]; then
    echo "Usage: $0 --arch arm --api 29 --api-map JSON --vndk MAP STUB VERSION" >&2
    exit 2
fi
work=$(mktemp -d "$(dirname "$9")/.llndk.XXXXXXXX")
trap 'find "$work" -depth -delete' EXIT
jq -er 'to_entries[] | [.key,.value] | @tsv' "$6" > "$work/api"
: > "$work/stub"
: > "$work/version"
LC_ALL=C awk -v stub="$work/stub" -v script="$work/version" '
    function trim(s) { sub(/^[[:space:]]+/,"",s); sub(/[[:space:]]+$/,"",s); return s }
    function fail(msg) { print FILENAME ":" FNR ": " msg > "/dev/stderr"; failed=1; exit 1 }
    function api(s) {
        if (s ~ /^[0-9]+$/) return s+0
        if (s == "current") return 10000
        if (s in levels) return levels[s]
        fail("unknown API level " s)
    }
    function tags(text,   a,n,i,k,v,anyarch,arm,apex,vndk,intro,armintro,values) {
        n=split(trim(text),a,/[[:space:]]+/)
        intro=0; armintro=-1; versioned=1; weak=0; variable=0; platform=0
        for(i=1;i<=n;i++) {
            k=a[i]
            if(k ~ /^(arm|arm64|x86|x86_64|mips|mips64)$/) { anyarch=1; if(k=="arm") arm=1 }
            if(k=="apex") apex=1
            if(k=="vndk") vndk=1
            if(k=="platform-only") platform=1
            if(k=="future") intro=10000
            if(k=="weak") weak=1
            if(k=="var") variable=1
            if(k ~ /^(introduced(-[^=]+)?|versioned)=/) {
                split(k,values,"=")
                v=api(values[2])
                if(values[1]=="introduced") intro=v
                if(values[1]=="introduced-arm") armintro=v
                if(values[1]=="versioned") versioned=(v<=29)
            }
        }
        if(armintro>=0 && intro!=10000) intro=armintro
        return (!anyarch || arm) && (!apex || vndk) && intro<=29
    }
    NR==FNR { levels[$1]=$2; next }
    {
        line=$0
        comment=""
        idx=index(line,"#")
        if(idx) { comment=substr(line,idx+1); line=substr(line,1,idx-1) }
        line=trim(line)
        if(line=="") next
        if(section=="") {
            if(line !~ /^[A-Za-z0-9_]+[[:space:]]*\{$/) fail("expected version block")
            section=trim(substr(line,1,index(line,"{")-1))
            keep=tags(comment) && !platform && section !~ /(_PRIVATE|_PLATFORM)$/
            sectionVersioned=versioned
            count=0; hasVersioned=0; visible=1; cpp=0
            next
        }
        if(line ~ /^}/) {
            if(line !~ /;$/) fail("expected semicolon")
            if(cpp) { cpp=0; next }
            base=trim(substr(line,2,length(line)-2))
            if(hasVersioned && sectionVersioned) printf "%s {\n    global:\n",section > script
            for(i=1;i<=count;i++) {
                if(hasVersioned && sectionVersioned && versions[i]) printf "        %s;\n",names[i] > script
                print declarations[i] > stub
            }
            if(hasVersioned && sectionVersioned) printf "}%s;\n",(base!="" ? " " base : "") > script
            section=""
            next
        }
        if(line ~ /^extern "C\+\+"[[:space:]]*\{$/) { cpp=1; next }
        if(cpp) next
        if(line=="local:") { visible=0; next }
        if(line=="global:") { visible=1; next }
        if(!visible) next
        if(line !~ /^[A-Za-z_][A-Za-z0-9_]*;$/) fail("unexpected symbol " line)
        if(!tags(comment) || !keep) next
        name=substr(line,1,length(line)-1)
        if(seen[name]++) fail("duplicate symbol " name)
        names[++count]=name
        versions[count]=versioned
        if(versioned) hasVersioned=1
        declarations[count]=(weak ? "__attribute__((weak)) " : "") (variable ? "int " name " = 0;" : "void " name "() {}")
    }
    END { if(!failed && section!="") fail("unterminated version block") }
' "$work/api" "$8"
mv "$work/stub" "$9"
mv "$work/version" "${10}"
