#!/usr/bin/env bash
# Tries weekly.sh with pretend versions of every age. Needs nothing from outside.
set -euo pipefail
here=$(dirname "$(realpath "$0")") work=$(mktemp -d) failed=0 count=0
trap 'rm -rf "$work"' EXIT
cat >"$work/skopeo" <<'SH'
#!/usr/bin/env bash
name=${*: -1}; [[ "$name" == docker://ghcr.io/me/myos:* ]] || exit 1; cat "$PRETEND/${name##*:}"
SH
cat >"$work/gh" <<'SH'
#!/usr/bin/env bash
case "$1 $2" in
    "run list") while [[ "$1" != --workflow ]]; do shift; done; cat "$PRETEND/$2" 2>/dev/null || echo '[]' ;;
    "workflow run") echo "$3" >>"$PRETEND/started" ;;
esac
SH
chmod +x "$work/skopeo" "$work/gh"
version() { # name, age in days, what is in it
    printf '{"created": "%s", "rootfs": {"diff_ids": %s}}' "$(date -u -d "$2 days ago 1 hour ago" +%Y-%m-%dT%H:%M:%S.123456789Z)" "$3" >"$work/$1"
}
run() { # workflow, how many hours ago, status, how it ended, what started it
    printf '[{"createdAt": "%s", "status": "%s", "conclusion": "%s", "event": "%s"}]' "$(date -u -d "$2 hours ago" +%Y-%m-%dT%H:%M:%SZ)" "$3" "${4:-}" "${5:-push}" >"$work/$1"
}
try() { # what, age and contents of normal, nvidia and nvidia-lts, the last run (or -), what should start, status, [now]
    version latest "$2" '["a","b"]'; version nvidia "$3" "$4"; version nvidia-lts "$5" "$6"; rm -f "$work/started" "$work"/*.yml
    # shellcheck disable=SC2086 # several words
    [[ "$7" == - ]] || run $7
    local status=0 started; count=$((count + 1))
    PATH="$work:$PATH" PRETEND=$work GITHUB_REPOSITORY=Me/myos "$here/weekly.sh" ${10:+"${10}"} >"$work/said" 2>&1 || status=$?
    started=$(paste -sd' ' "$work/started" 2>/dev/null || true)
    [[ "$started" == "$8" && "$status" == "$9" ]] || { failed=1; echo "WRONG: $1. Started \"$started\", status $status."; cat "$work/said"; }
}
good='["a","b","x"]' other='["a","c","x"]'
try "all new"                                     0 0 "$good" 0 "$good" - "" 0
try "four days old"                               4 4 "$good" 4 "$good" - "" 0
try "six days old"                                6 6 "$good" 6 "$good" - "" 0
try "a week old"                                  7 7 "$good" 7 "$good" - build.yml 0
try "a week old, but one is being made"           7 7 "$good" 7 "$good" "build.yml 1 in_progress" "" 0
try "a week old, failed an hour ago"              7 7 "$good" 7 "$good" "build.yml 1 completed failure" "" 0
try "a week old, a stranger sent a change"        7 7 "$good" 7 "$good" "build.yml 1 completed success pull_request" build.yml 0
try "a week old, failed yesterday"                8 8 "$good" 8 "$good" "build.yml 22 completed failure" build.yml 0
try "a week old, a run hangs since yesterday"     8 8 "$good" 8 "$good" "build.yml 30 queued" build.yml 0
try "built just now, NVIDIA did not follow"       0 7 "$other" 7 "$other" "build.yml 2 completed success" nvidia.yml 0
try "built just now, no driver yet"               0 7 "$other" 7 "$other" "nvidia.yml 2 completed failure" "" 0
try "built just now, NVIDIA was skipped"          0 7 "$other" 7 "$other" "nvidia.yml 2 completed skipped" nvidia.yml 0
try "new, by hand"                                0 0 "$good" 0 "$good" - build.yml 0 now
try "by hand while one is being made"             0 0 "$good" 0 "$good" "nvidia.yml 1 in_progress" "" 0 now
try "by hand after one that failed"               7 7 "$good" 7 "$good" "build.yml 1 completed failure" build.yml 0 now
try "no driver for the new kernel yet"            2 9 "$other" 9 "$other" - nvidia.yml 0
try "only one of the two is behind"               2 2 "$good" 9 "$other" - nvidia.yml 0
try "NVIDIA is behind, and being made"            2 9 "$other" 9 "$other" "nvidia.yml 1 queued" "" 0
try "the driver does not come at all"             3 10 "$other" 10 "$other" - nvidia.yml 1
try "an old one with NVIDIA, but the newest"      4 12 "$good" 12 "$good" - "" 0
try "nothing came for ten days"                   10 10 "$good" 10 "$good" - build.yml 1
try "nothing for ten days, tried an hour ago"     10 10 "$good" 10 "$good" "build.yml 1 completed failure" "" 0
try "nothing in it"                               1 1 '[]' 1 "$good" - nvidia.yml 0
((!failed)) || exit 1
# The server does not answer, or with something else: that is an error, never "nothing to do".
broken() {
    count=$((count + 1)); rm -f "$work/started"
    ! PATH="$work:$PATH" PRETEND=$work GITHUB_REPOSITORY=Me/myos "$here/weekly.sh" >"$work/said" 2>&1 && [[ ! -e "$work/started" ]] ||
        { echo "WRONG: not noticed: $1"; cat "$work/said"; exit 1; }
}
version latest 1 '["a"]'; version nvidia 1 '["a"]'; echo '{}' >"$work/nvidia-lts"; broken "a version without a date"
rm "$work/nvidia-lts"; broken "no answer about one version"
rm "$work/latest"; broken "no answer at all"
echo "ok: $count cases"
