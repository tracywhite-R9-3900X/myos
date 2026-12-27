rpm -qa | grep -i -E "dux|dms|quickshell" ; rpm -ql dux-qt-runtime | head -30; for p in $(rpm -qa | grep -i -E "dux|dms|quickshell"); do rpm -ql $p | while read -r f; do [ -f "$f" ] && grep -lq QS_DISABLE_DMABUF "$f" && echo "HAS $f"; done; done
systemctl cat run-myos-desktop.mount | head -20
mkdir -p /tmp/g; cd /tmp/g; chown nobody: /tmp/g; setpriv --reuid=nobody --regid=nobody --clear-groups env HOME=/tmp/g XDG_RUNTIME_DIR=/tmp/g timeout 20 dms-greeter --command nothing --cache-dir /tmp/g; echo "answer $?"; find /tmp/g -maxdepth 4 | head; du -sh /tmp/g; find /tmp/g -name shell.qml
true
