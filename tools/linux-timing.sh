# Source from Bash 5 on Linux. All durations use the same persistent run origin.
timing_init() {
    report_dir=$1
    mkdir -p "$report_dir"
    if [[ ! -s $report_dir/start-ms ]]; then
        printf '%s\n' "$started_ms" > "$report_dir/start-ms"
    fi
    read -r run_ms < "$report_dir/start-ms"
    [[ $run_ms =~ ^[0-9]+$ ]]
    stage_ms=$started_ms
    stage_name=$2
    trap 'stage_end "$?"' EXIT
}
stage_end() {
    local rc=$1 now
    now=$(date +%s%3N)
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$stage_name" "$stage_ms" "$now" \
        "$((now-stage_ms))" "$((now-run_ms))" "$rc" >> "$report_dir/stages.tsv"
    printf 'stage=%s duration_ms=%s elapsed_ms=%s exit=%s\n' \
        "$stage_name" "$((now-stage_ms))" "$((now-run_ms))" "$rc" >&2
    stage_ms=$now
}
next_stage() {
    stage_end 0
    stage_name=$1
}
