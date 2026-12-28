#!/usr/bin/env bash
# Uploads a finished version under a name with a date, which no PC follows, and writes its number into the file "uploaded".
# The server can stop answering in the middle, without an error (2026-12-28: 33 minutes, until the whole job was ended). So each try has a
# time limit. What has arrived already is not sent again.
# Usage: upload.sh IMAGE TARGET:NAME     Needs root, and a login to the server.
set -uo pipefail
for try in 1 2 3 4; do
    if timeout --kill-after=20 "${LIMIT:-360}" podman push -q --digestfile uploaded "$1" "$2" && grep -qxE 'sha256:[0-9a-f]{64}' uploaded; then chmod 644 uploaded; exit 0; fi
    echo "::warning::Try $try: the upload did not get through."; sleep "${WAIT:-15}"
done
echo "::error::Not uploaded: $2"; exit 1
