#!/usr/bin/env bash
# Signs a version that is already on the server and gives it the name that PCs follow. Before that, the version is fetched with the rules that
# PCs have. So a version without a good signature never gets that name. Runs on a machine of its own, which has never run anything of a build:
# only this step may see the key.
# Usage: sign.sh PROJECT DATED-NAME DIGEST NAME     such as ghcr.io/me/myos 20261228-abc1234 sha256:... latest
#        sign.sh check                              is the key there, and is it one that PCs trust?
# Needs root (it sets the rules of this machine), and the private key in $SIGNING_KEY.
set -euo pipefail
here=$(dirname "$(realpath "$0")") tls=${TLS_VERIFY:-true}
keys=$(realpath "${KEYS:-$here/../system_files/usr/share/myos/keys}")
stop() { echo "::error::$*"; exit 1; }
shopt -s nullglob; known=("$keys"/*.pub)
work=$(mktemp -d); chmod 700 "$work"; trap 'rm -rf "$work"' EXIT
copy() { skopeo copy -q --src-tls-verify="$tls" --dest-tls-verify="$tls" --preserve-digests "$@"; }

if [[ "$1" != check ]]; then
    project=$1 dated=$2 digest=$3 name=$4
    [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || stop "Not a version: $digest"
    [[ "$project" == "$(<"$keys/repository")" ]] || stop "PCs look for $(<"$keys/repository"), not for $project."
fi
if ((${#known[@]} == 0)); then
    echo "::notice::There are no keys yet, so nothing is signed."
    [[ "$1" == check ]] || copy "docker://$project@$digest" "docker://$project:$name"
    exit
fi

[[ -n "${SIGNING_KEY:-}" ]] || stop "The signing key is missing. PCs would refuse this version, so it is not published."
umask 077
# Pasting can lose line breaks or the first and last line. What is between them is the key itself.
inside=${SIGNING_KEY#*-----BEGIN PRIVATE KEY-----}; inside=${inside%%-----END*}
if ! tr -d '[:space:]' <<<"$inside" | base64 -d 2>/dev/null | openssl pkcs8 -topk8 -nocrypt -inform DER -outform DER -out "$work/key.der" 2>/dev/null; then
    # Says what kind of thing it is, and nothing of what is in it.
    case "$SIGNING_KEY" in
        *"PUBLIC KEY"*) stop "The signing key cannot be read. What was saved is an open key, the part from step 3. It has to be the one from step 2." ;;
        *"PRIVATE KEY"*) stop "The signing key cannot be read. It starts like the right one, but a part of it is missing." ;;
        *) stop "The signing key cannot be read. What was saved is no key at all." ;;
    esac
fi
public=$(openssl pkey -inform DER -in "$work/key.der" -pubout) trusted=""
for file in "${known[@]}"; do [[ "$(openssl pkey -pubin -in "$file" -pubout)" != "$public" ]] || trusted=${file##*/}; done
[[ -n "$trusted" ]] || stop "The signing key is none of those that PCs trust."
echo "The signing key belongs to $trusted."
# The backup key lives on a USB stick and nowhere else, or one break-in costs both. BACKUP_KEY=yes is for the day when the first one is lost.
if [[ "$trusted" == *backup* && ${#known[@]} -gt 1 && "${BACKUP_KEY:-}" != yes ]]; then
    stop "This is the backup key. It belongs on the USB stick only. Save the key from step 2 here instead."
fi
[[ "$1" != check ]] || exit 0

openssl rand -hex 32 >"$work/password"
python3 -I "$here/wrap-key.py" "$work/password" <"$work/key.der" >"$work/key"
rm "$work/key.der"
# The signature goes next to the image, on the same server. The image itself is there already. Before it is signed, no rule can like it.
mkdir -p "$work/registries.d"
printf 'docker:\n  %s:\n    use-sigstore-attachments: true\n' "$project" >"$work/registries.d/myos.yaml"
skopeo --insecure-policy --registries.d "$work/registries.d" copy -q --src-tls-verify="$tls" --dest-tls-verify="$tls" --preserve-digests \
    --sign-by-sigstore-private-key "$work/key" --sign-passphrase-file "$work/password" "docker://$project@$digest" "docker://$project:$dated"
rm "$work/key" "$work/password"

"$here/trust.sh" "$keys" "$trusted"
copy "docker://$project@$digest" "docker://$project:$name"
[[ "$(skopeo inspect --no-tags --tls-verify="$tls" --format '{{.Digest}}' "docker://$project:$name")" == "$digest" ]] || stop "The server does not give out what was signed."
echo "Published $project:$name, signed: $digest"
