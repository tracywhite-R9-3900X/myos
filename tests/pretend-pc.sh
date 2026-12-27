#!/usr/bin/env bash
# A pretend Windows PC with one shared folder, on port 4455, for everyone and without a password.
# Usage: pretend-pc.sh FOLDER_TO_SHARE FOLDER_FOR_ITS_OWN_FILES
set -euo pipefail
share=$(realpath "$1") own=$(realpath "$2")
cat >"$own/smb.conf" <<CONF
[global]
smb ports = 4455
security = user
map to guest = Bad User
guest account = $(id -un)
load printers = no
disable spoolss = yes
log file = $own/smbd.log
pid directory = $own
lock directory = $own
state directory = $own
cache directory = $own
private dir = $own
ncalrpc dir = $own/rpc
[photos]
path = $share
guest ok = yes
CONF
# With a pipe as its input, smbd takes that for the one and only visitor.
exec smbd --foreground --no-process-group --configfile="$own/smb.conf" </dev/null
