# smartmontools
dnf -q repoquery --latest-limit=1 --qf '%{name} %{installsize}\n' smartmontools pipewire-utils wf-recorder 2>/dev/null; dnf install --assumeno --setopt=install_weak_deps=False smartmontools 2>&1 | tail -15; command -v rpm-ostree dnf dnf5 pkcon; ls -la /usr/bin/rpm-ostree
