#!/usr/bin/env bash
# get-tools.sh PACKAGES... : installs what the tests need on GitHub's machine. Its server for packages sometimes just stops
# answering. Without a limit, the whole test then waits for nothing until its time is up.
set -uo pipefail
for try in 1 2 3; do
    ((try == 1)) || { echo "::warning::Getting the test tools again, try $try"; sudo dpkg --configure -a; sleep 5; }
    sudo timeout -k 10 "${LIMIT:-240}" apt-get update -q &&
        sudo timeout -k 10 "${LIMIT:-240}" apt-get install -qy --no-install-recommends "$@" && exit 0
done
exit 1
