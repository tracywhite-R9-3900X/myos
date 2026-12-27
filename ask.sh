echo "## start"
echo "# what Fedora's own desktops have and we do not"
rpm -qa --qf '%{name}\n' | sort -u >/tmp/have
dnf5 -q group list --available --hidden 2>/dev/null | awk '{print $1}' | sort -u | tr '\n' ' '; echo
for g in hardware-support standard core networkmanager-submodules multimedia base-graphical workstation-product gnome-desktop printing guest-desktop-agents input-methods fonts; do
  echo "# $g"; dnf5 -q group info --hidden "$g" 2>/dev/null | sed -n 's/^\(Mandatory packages\|Default packages\|                    \) *: *//p' | sort -u | comm -23 - /tmp/have | tr '\n' ' '; echo
done
echo "# weak dependencies of what we have that did not come along"
rpm -qa --qf '[%{RECOMMENDS}\t%{NAME}\n]' | grep -v '^(none)' | sort -u | while IFS=$'\t' read -r w by; do case "$w" in "("*) continue;; esac; rpm -q --whatprovides "$w" >/dev/null 2>&1 || echo "$w ($by)"; done | sort -u | head -170
