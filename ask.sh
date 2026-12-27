for f in serif sans-serif monospace "Times New Roman" Georgia Garamond Arial Helvetica Verdana Tahoma "Trebuchet MS" "Courier New" Consolas Calibri Cambria "Comic Sans MS" Impact "Segoe UI" system-ui cursive fantasy; do printf '%-18s ' "$f"; fc-match "$f"; done
fc-list | grep -i -E "nimbus|serif|roman" | cut -c1-120 | head -30
rpm -qa | grep -i -E "font|urw" | sort | tr '\n' ' '; echo
rpm -q --whatrequires urw-base35-fonts urw-base35-fonts-common 2>/dev/null | head
dnf5 -y install --assumeno --setopt=install_weak_deps=False default-fonts-core-serif 2>&1 | grep -E "^ |Total|size" | head -12
dnf5 -y install --assumeno --setopt=install_weak_deps=False google-noto-serif-vf-fonts 2>&1 | grep -E "^ |Total|size" | head -12
ls /usr/share/fonts | tr '\n' ' '
