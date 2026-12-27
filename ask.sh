dnf5 -y install --setopt=install_weak_deps=False pipewire-utils 2>&1 | tail -15; rpm -q --qf '%{NAME} %{SIZE} %{LICENSE}\n' pipewire-utils; rpm -ql pipewire-utils | grep bin/
echo; grep -A14 'NetworkManager.network-control\|enable-disable-wifi\|enable-disable-network"' /usr/share/polkit-1/actions/org.freedesktop.NetworkManager.policy | grep -E "action id|allow_"; cat /usr/share/polkit-1/rules.d/org.freedesktop.NetworkManager.rules
grep -A12 -i "rollback" /usr/share/polkit-1/actions/org.projectatomic.rpmostree1.policy | grep -E "action id|allow_"; wpctl list -h; wpctl reset -h | head
true
