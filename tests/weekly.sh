#!/usr/bin/env bash
# Starts a new version when the last one is old. Fedora repairs security holes every day, but that only reaches PCs with a new version of ours.
# The two with NVIDIA's driver are started by the last step of that build. When they could not (the driver for a new kernel often comes a day later), this starts
# them again. It asks the published versions themselves, because a run that says "success" may have published nothing.
# Ends with an error when something is too old although it was tried: GitHub then sends the owner an email.
# Usage: weekly.sh [now]     Needs GITHUB_REPOSITORY, and GH_TOKEN with the right to start workflows. "now" does not look at the age.
set -euo pipefail
shopt -s inherit_errexit
new=7 late=10 # days
about() { skopeo inspect --retry-times 3 --config "docker://ghcr.io/${GITHUB_REPOSITORY,,}:$1"; }
age() { local made; made=$(jq -er .created <<<"$1"); made=$(date -d "$made" +%s); echo $((($(date +%s) - made) / 86400)); }
# What was tried in the last 20 hours, good or bad. No run takes longer than that, so one that hangs is forgotten. Not the pull requests of
# strangers: they publish nothing, and their branch can also be called main.
tries() {
    local all; all=$(gh run list -R "$GITHUB_REPOSITORY" --workflow "$1" --branch main --limit 40 --json status,conclusion,createdAt,event)
    jq -ce --arg since "$(date -u -d '20 hours ago' +%Y-%m-%dT%H:%M:%SZ)" '[.[] | select(.createdAt > $since and .conclusion != "skipped" and .event != "pull_request")]' <<<"$all"
}
running() { jq -e 'any(.[]; .status != "completed")' <<<"$1" >/dev/null; }
begin() { echo "Starting: $1"; started=$1; gh workflow run "$1" -R "$GITHUB_REPOSITORY" --ref main; }

# One per line: when two are on one line, bash only notices that the last one failed.
normal=$(about latest)
days=$(age "$normal")
behind=() old=()
echo "The normal version is $days days old."
((days < late)) || old+=("The normal version is $days days old.")
for version in nvidia nvidia-lts; do
    this=$(about "$version")
    days_this=$(age "$this")
    # An NVIDIA version is the normal one with something on top.
    if jq -en --argjson a "$normal" --argjson b "$this" '$a.rootfs.diff_ids as $a | ($a | length > 0) and $b.rootfs.diff_ids[:($a | length)] == $a' >/dev/null; then
        echo "The version \"$version\" was made from it."
    else
        echo "The version \"$version\" was made from an older one, $days_this days ago."
        behind+=("$version")
        ((days_this < late)) || old+=("The version \"$version\" is $days_this days old.")
    fi
done

build=$(tries build.yml)
nvidia=$(tries nvidia.yml)
started="" now=${1:-}
if running "$build" || running "$nvidia"; then echo "One is being made right now."
elif [[ "$now" == now ]] || { ((days >= new)) && [[ "$build" == "[]" ]]; }; then begin build.yml
elif ((${#behind[@]})) && [[ "$nvidia" == "[]" ]]; then begin nvidia.yml
elif ((days >= new || ${#behind[@]})); then echo "The last try was less than a day ago. Waiting."
else echo "Nothing to do."; fi

# Only together with a new try, so there is one email a day and not four.
((${#old[@]} == 0)) || [[ -z "$started" ]] || { printf '::error::%s PCs get no security fixes. Look at the last runs that failed.\n' "${old[@]}"; exit 1; }
