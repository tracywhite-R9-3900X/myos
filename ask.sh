#!/bin/bash
# version: latest, 2
systemctl cat ldconfig.service | head -40; stat -c '%n %y' /usr /etc /etc/.updated /var/.updated /etc/ld.so.cache 2>&1; systemctl is-enabled ldconfig.service; ls /usr/lib/bootc/install /usr/lib/ostree 2>/dev/null
grep -rl "ConditionNeedsUpdate" /usr/lib/systemd/system | xargs -n1 basename
time ldconfig -p | head -1; for d in 1; do cp /etc/ld.so.cache /tmp/a; time ldconfig -X -C /tmp/b; cmp /tmp/a /tmp/b && echo the same; done
