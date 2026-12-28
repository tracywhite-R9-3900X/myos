#!/usr/bin/env bash
# Signs pretend versions with throwaway keys on a pretend server, and tries to get versions past the rules that PCs have.
# Usage: check-signing.sh SERVER     such as localhost:5000. Needs root: it changes the rules of this machine and puts them back.
set -uo pipefail
cd "$(dirname "$0")/.." || exit; server=$1 project=$1/check/myos work=$(mktemp -d) failed=0
rules=(/etc/containers/policy.json /etc/containers/registries.d/myos.yaml)
for file in "${rules[@]}"; do [[ ! -e "$file" ]] || cp "$file" "$work/${file##*/}"; done
back() { for file in "${rules[@]}"; do if [[ -e "$work/${file##*/}" ]]; then cp "$work/${file##*/}" "$file"; else rm -f "$file"; fi; done; rm -rf "$work"; }
trap back EXIT
check() { local name=$1; shift; if "$@" >"$work/said" 2>&1; then echo "✅ $name"; else echo "❌ $name"; sed 's/^/    /' "$work/said" | tail -5; failed=1; fi; }
refused() { ! "$@" >"$work/answer" 2>&1 && grep -iE "rejected|signature|key|trust" "$work/answer"; }

new_key() { openssl ecparam -name prime256v1 -genkey -noout | openssl pkcs8 -topk8 -nocrypt; }
mkdir "$work/keys"; echo "$project" >"$work/keys/repository"
for name in current backup stranger; do new_key >"$work/$name"; done
for name in current backup; do openssl pkey -in "$work/$name" -pubout -out "$work/keys/$name.pub"; done

pretend() { # name: a small image with this text in it, unsigned on the server. Says its digest.
    python3 -I - "$work/$1" "$1" <<'PY' && skopeo copy -q --dest-tls-verify=false "dir:$work/$1" "docker://$project:$1" >&2 && skopeo inspect --no-tags --tls-verify=false --format '{{.Digest}}' "docker://$project:$1"
import gzip, hashlib, io, json, os, sys, tarfile
folder, text = sys.argv[1], sys.argv[2].encode()
os.mkdir(folder)
def put(data):
    name = hashlib.sha256(data).hexdigest()
    open(f"{folder}/{name}", "wb").write(data)
    return {"digest": f"sha256:{name}", "size": len(data)}
tar = io.BytesIO()
with tarfile.open(fileobj=tar, mode="w") as t:
    info = tarfile.TarInfo("text"); info.size = len(text); t.addfile(info, io.BytesIO(text))
config = {"architecture": "amd64", "os": "linux", "config": {}, "rootfs": {"type": "layers", "diff_ids": ["sha256:" + hashlib.sha256(tar.getvalue()).hexdigest()]}}
media = "application/vnd.oci.image."
manifest = {"schemaVersion": 2, "mediaType": media + "manifest.v1+json", "config": {"mediaType": media + "config.v1+json", **put(json.dumps(config).encode())},
            "layers": [{"mediaType": media + "layer.v1.tar+gzip", **put(gzip.compress(tar.getvalue(), mtime=0))}]}
open(f"{folder}/manifest.json", "w").write(json.dumps(manifest)); open(f"{folder}/version", "w").write("Directory Transport Version: 1.1\n")
PY
}
sign() { KEYS="$work/keys" TLS_VERIFY=false SIGNING_KEY=$(cat "$work/$1" 2>/dev/null) signing/sign.sh "$project" "$2" "$3" "$4"; }
fetch() { rm -rf "$work/got"; skopeo copy -q --src-tls-verify=false "docker://$project:$1" "dir:$work/got"; }
gives() { [[ "$(skopeo inspect --no-tags --tls-verify=false --format '{{.Digest}}' "docker://$project:$1")" == "$2" ]]; }

one=$(pretend one) two=$(pretend two) three=$(pretend three)
check "A version gets signed and its name" sign current one "$one" latest
check "A PC takes it" fetch latest
check "It is the right one" gives latest "$one"
check "An unsigned version is refused" refused fetch two
check "Without the key, nothing is published" refused sign nothing two "$two" latest
check "With a stranger's key, nothing is published" refused sign stranger two "$two" latest
check "PCs still get the version before" gives latest "$one"

# Someone who can write to the server but does not have our key: signs with an own key, and moves the name.
mkdir "$work/evil"; echo "$project" >"$work/evil/repository"; openssl pkey -in "$work/stranger" -pubout -out "$work/evil/stranger.pub"
key_check() { KEYS="$work/keys" SIGNING_KEY=$1 signing/sign.sh check; }
check "A key that lost its line breaks while pasting still works" key_check "$(tr '\n' ' ' <"$work/current")"
check "Half a key does not" bash -c "! KEYS='$work/keys' SIGNING_KEY='$(head -n 2 "$work/current")' signing/sign.sh check"
check "A stranger signs a version and gives it our name" env KEYS="$work/evil" TLS_VERIFY=false SIGNING_KEY="$(cat "$work/stranger")" signing/sign.sh "$project" three "$three" latest
signing/trust.sh "$work/keys" current.pub >/dev/null
check "The name points to it now" gives latest "$three"
check "A PC refuses it" refused fetch latest

check "The backup key is not used by mistake" refused sign backup two "$two" latest
on_purpose() { BACKUP_KEY=yes sign backup "$@"; }
check "The backup key works alone, for the day it is needed" on_purpose two "$two" latest
check "It is the right one" gives latest "$two"
check "A PC that only knows the backup key takes it" fetch latest
signing/trust.sh "$work/keys" current.pub >/dev/null
check "Signed with the backup key only: refused by a PC that does not know that one" refused fetch latest
other() { skopeo copy -q --dest-tls-verify=false "dir:$work/two" "docker://$server/other/thing:1" && rm -rf "$work/got" && skopeo copy -q --src-tls-verify=false "docker://$server/other/thing:1" "dir:$work/got"; }
check "Everything else can be fetched as before" other
check "Every program can read the rules" bash -c '[[ "$(stat -c %a /etc/containers/policy.json /etc/containers/registries.d /etc/containers/registries.d/myos.yaml | xargs)" == "644 755 644" ]]'
exit "$failed"
