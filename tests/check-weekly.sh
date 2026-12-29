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
    "run list") while [[ "$1" != --workflow ]]; do shift; done; [[ "$2" != "$RUNNING" ]] || echo in_progress ;;
    "workflow run") echo "$3" >>"$PRETEND/started" ;;
esac
SH
chmod +x "$work/skopeo" "$work/gh"
version() { # name, age in days, what is in it
    printf '{"created": "%s", "rootfs": {"diff_ids": %s}}' "$(date -u -d "$2 days ago 1 hour ago" +%Y-%m-%dT%H:%M:%S.123456789Z)" "$3" >"$work/$1"
}
try() { # what, age and contents of normal, nvidia and nvidia-lts, what runs, what should start, status, [now]
    version latest "$2" '["a","b"]'; version nvidia "$3" "$4"; version nvidia-lts "$5" "$6"; rm -f "$work/started"
    local status=0 started; count=$((count + 1))
    PATH="$work:$PATH" PRETEND=$work RUNNING=$7 GITHUB_REPOSITORY=Me/myos "$here/weekly.sh" ${10:+"${10}"} >"$work/said" 2>&1 || status=$?
    started=$(paste -sd' ' "$work/started" 2>/dev/null || true)
    [[ "$started" == "$8" && "$status" == "$9" ]] || { failed=1; echo "WRONG: $1. Started \"$started\", status $status."; cat "$work/said"; }
}
good='["a","b","x"]' other='["a","c","x"]'
try "all new"                                     0 0 "$good" 0 "$good" - "" 0
try "four days old"                               4 4 "$good" 4 "$good" - "" 0
try "five days old"                               5 5 "$good" 5 "$good" - build.yml 0
try "a week old"                                  7 7 "$good" 7 "$good" - build.yml 0
try "a week old, but one is being made"           7 7 "$good" 7 "$good" build.yml "" 0
try "new, by hand"                                0 0 "$good" 0 "$good" - build.yml 0 now
try "by hand while one is being made"             0 0 "$good" 0 "$good" nvidia.yml "" 0 now
try "no driver for the new kernel yet"            2 9 "$other" 9 "$other" - nvidia.yml 0
try "only one of the two is behind"               2 2 "$good" 9 "$other" - nvidia.yml 0
try "NVIDIA is behind, and being made"            2 9 "$other" 9 "$other" nvidia.yml "" 0
try "the driver does not come at all"             3 10 "$other" 10 "$other" - nvidia.yml 1
try "an old one with NVIDIA, but the newest"      4 12 "$good" 12 "$good" - "" 0
try "nothing came for ten days"                   10 10 "$good" 10 "$good" - build.yml 1
try "nothing in it"                               1 1 '[]' 1 "$good" - nvidia.yml 0
((!failed)) || exit 1
# The server does not answer, or with something else: that is an error, never "nothing to do".
broken() {
    count=$((count + 1)); rm -f "$work/started"
    ! PATH="$work:$PATH" PRETEND=$work RUNNING=- GITHUB_REPOSITORY=Me/myos "$here/weekly.sh" >"$work/said" 2>&1 && [[ ! -e "$work/started" ]] ||
        { echo "WRONG: not noticed: $1"; cat "$work/said"; exit 1; }
}
version latest 1 '["a"]'; version nvidia 1 '["a"]'; echo '{}' >"$work/nvidia-lts"; broken "a version without a date"
rm "$work/nvidia-lts"; broken "no answer about one version"
rm "$work/latest"; broken "no answer at all"
echo "ok: $count cases"
