mkdir -p /tmp/g; chown nobody: /tmp/g; for i in 1 2; do setpriv --reuid=nobody --regid=nobody --clear-groups env HOME=/tmp/g XDG_RUNTIME_DIR=/tmp/g bash -c 'time timeout 20 dms-greeter --command nothing --cache-dir /tmp/g' 2>&1 | grep real; done
cd /tmp/g/.cache/dms-greeter-shell/*/ && ls -la . translations translations/poexports DCommon/translations/poexports 2>&1 | head -90; cat .dankrev; id greeter; ls -laZ /var/cache/dms-greeter 2>/dev/null; cat /usr/lib/tmpfiles.d/dms-greeter.conf; systemctl cat greetd | head -40
python3 -c "
import json,sys
for f in ('translations/poexports/pt.json','DCommon/translations/poexports/pt.json'):
    d=json.load(open(f))
    print(f, sum(len(v) for v in d.values())); [print('   ',k,'=',x) for v in list(d.values())[:60] for k,x in list(v.items())[:3]]" | head -80
true
