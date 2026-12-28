#!/usr/bin/env bash
# Makes this machine refuse versions of the OS that are not signed with one of our keys. The rule is for our own project only, everything
# else stays as it was. Used by the image build, by the machines that build on a published version, and by the tests.
# Usage: trust.sh KEYS [NAME.pub]
#   KEYS is a folder that has to stay where it is: *.pub, any one of them is enough, and "repository", the name this is about.
#   With NAME.pub only that key counts. GitHub's machines have older tools, which cannot be given a choice.
set -euo pipefail
umask 022 # every program on this machine has to be able to read the rules
keys=$(realpath "$1") repository=$(<"$1/repository")
[[ "$repository" =~ ^[a-z0-9.:/_-]+$ ]] || { echo "Not a name: $repository" >&2; exit 1; }
shopt -s nullglob; files=("$keys"/*.pub); [[ -z "${2:-}" ]] || files=("$keys/$2")
((${#files[@]})) || { echo "No keys in $keys" >&2; exit 1; }
for file in "${files[@]}"; do openssl pkey -pubin -in "$file" -noout; done

policy=/etc/containers/policy.json old=/etc/containers/policy.json
[[ -s "$old" ]] || old=/usr/share/containers/policy.json
new=$(jq --arg name "$repository" --args '
    .transports.docker[$name] = [{type: "sigstoreSigned", signedIdentity: {type: "matchRepository"}}
        + (if ($ARGS.positional | length) == 1 then {keyPath: $ARGS.positional[0]} else {keyPaths: $ARGS.positional} end)]' "${files[@]}" <"$old")
[[ -n "$new" ]]
printf '%s\n' "$new" >"$policy"; chmod 644 "$policy"
# The signature lies next to the image, on the same server.
mkdir -p /etc/containers/registries.d
printf 'docker:\n  %s:\n    use-sigstore-attachments: true\n' "$repository" >/etc/containers/registries.d/myos.yaml
chmod 755 /etc/containers/registries.d; chmod 644 /etc/containers/registries.d/myos.yaml
echo "Only versions of $repository that are signed with ${files[*]##*/} are accepted."
