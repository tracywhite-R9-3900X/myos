rpm -qf /usr/bin/passwd; ls -l /usr/bin/passwd; cat /etc/pam.d/passwd; echo ---; cat /etc/pam.d/system-auth; echo ---; grep -v '^#' /etc/security/pwquality.conf; ls /etc/security/pwquality.conf.d
rpm -q libicu tzdata iso-codes python3-pexpect; ls /usr/lib64/libicu*; ls -la /usr/share/zoneinfo/zone*.tab /usr/share/zoneinfo/iso3166.tab
timedatectl list-timezones | wc -l
cat > /tmp/icu.py <<'PY'
import ctypes, ctypes.util, glob, re
i18n=sorted(glob.glob("/usr/lib64/libicui18n.so.*"))[0]; ver=re.search(r"so\.(\d+)",i18n).group(1)
uc=ctypes.CDLL(i18n.replace("i18n","uc")); ui=ctypes.CDLL(i18n)
def u(s): b=s.encode("utf-16-le")+b"\0\0"; return ctypes.create_string_buffer(b,len(b))
def country(cc,lang):
    out=ctypes.create_string_buffer(400); e=ctypes.c_int(0); n=getattr(uc,"uloc_getDisplayCountry_"+ver)(("_"+cc).encode(),lang.encode(),out,200,ctypes.byref(e)); return out.raw[:n*2].decode("utf-16-le")
f=getattr(ui,"udat_open_"+ver); f.restype=ctypes.c_void_p
g=getattr(ui,"udat_format_"+ver); g.argtypes=[ctypes.c_void_p,ctypes.c_double,ctypes.c_void_p,ctypes.c_int32,ctypes.c_void_p,ctypes.c_void_p]
def city(zone,lang):
    e=ctypes.c_int(0); z=u(zone); p=u("VVV"); d=f(-2,-2,lang.encode(),z,-1,p,-1,ctypes.byref(e)); out=ctypes.create_string_buffer(400); n=g(d,0.0,out,200,None,ctypes.byref(e)); return out.raw[:n*2].decode("utf-16-le"),e.value
for z,c in (("Europe/Lisbon","PT"),("Atlantic/Azores","PT"),("America/New_York","US"),("Europe/London","GB"),("Asia/Tokyo","JP"),("America/Sao_Paulo","BR"),("America/Indiana/Knox","US"),("Asia/Calcutta","IN"),("Asia/Kolkata","IN"),("Europe/Kyiv","UA")):
    print(z,[(city(z,l),country(c,l)) for l in ("en","pt_PT","es","fr","de")])
PY
python3 /tmp/icu.py
useradd -m tt; echo 'tt:first-Password9' | chpasswd
cat > /tmp/pw.py <<'PY'
import os, pty, sys, time, select
def go(old,new):
    pid,fd=pty.fork()
    if pid==0:
        os.setgid(1000) if os.getuid()==0 else None; os.initgroups("tt",1000); os.setuid(1000)
        os.environ["LC_ALL"]="C"; os.execv("/usr/bin/passwd",["passwd"])
    seen=b""
    ans=[old,new,new]; i=0; end=time.time()+20
    while time.time()<end:
        r,_,_=select.select([fd],[],[],1)
        if r:
            try: d=os.read(fd,1000)
            except OSError: break
            if not d: break
            seen+=d; print(repr(d))
            if d.rstrip().endswith(b"assword:") and i<3: time.sleep(.2); os.write(fd,(ans[i]+"\n").encode()); i+=1
            elif d.rstrip().endswith(b"assword:"): os.close(fd); break
    print("exit",os.waitstatus_to_exitcode(os.waitpid(pid,0)[1]))
import subprocess
for o,n in (("wrong","Another-Good7x"),("first-Password9","short"),("first-Password9","password123"),("first-Password9","first-Password9"),("first-Password9","casa azul pequena")):
    print("===",o,n); go(o,n)
PY
id tt; python3 /tmp/pw.py
