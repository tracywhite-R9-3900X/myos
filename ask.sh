ls -la /usr/share/X11/xkb/rules/evdev.xml; for l in pt de es fr en; do LANG=${l}_XX.UTF-8 python3 -I - <<'PY'
import gettext,os
l=os.environ["LANG"][:2]; t=gettext.translation("xkeyboard-config",languages=[l],fallback=True).gettext
print(l,[t(x) for x in ("German","English (US)","Portuguese","Portuguese (no dead keys)","French","Spanish (Latin American)","English (US, intl., with dead keys)","German (Austria)")])
PY
done; pkaction --action-id org.freedesktop.locale1.set-keyboard --verbose | tail -4
