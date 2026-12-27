#!/bin/bash
# version: latest
find / -xdev -name "pt.json" 2>/dev/null; rpm -ql dms-greeter dux-greeter 2>/dev/null | head -30; ls -la /usr/share/quickshell/ /usr/share/quickshell/*/translations/poexports 2>/dev/null | head -30
grep -rn "dms-greeter\|dux-greeter" /etc/greetd/config.toml; ls -la /usr/bin/*greeter*
