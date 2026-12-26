#!/usr/bin/env bash
# The desktop shell and login screen. Not in Fedora, so they come from the project's own COPR
# (Dux Modular Shell, formerly DankMaterialShell, github.com/duxlabs-dev/dux-shell).
# These repos may ONLY supply the packages named here: a compromised COPR cannot replace glibc.
set -euo pipefail

add_copr() { # owner project allowed-packages
    local id="copr:copr.fedorainfracloud.org:$1:$2"
    dnf5 -y copr enable "$1/$2"
    dnf5 -y config-manager setopt "$id.includepkgs=$3"
}

dnf5 -y install dnf5-plugins
add_copr duxlabs dux-repo 'dux-qt-runtime,dux-greeter,matugen'
add_copr duxlabs dms 'dms,dms-cli'

dnf5 -y install --setopt=install_weak_deps=False dms dux-qt-runtime dux-greeter matugen

# Nothing may be installed from them later by accident.
rm -f /etc/yum.repos.d/_copr*duxlabs*
