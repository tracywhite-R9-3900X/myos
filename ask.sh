cat >/box.cil <<"END"
; Programs in the Arch box (container_t) may use a file in memory that the desktop hands them: the picture formats of the graphics card and
; the keyboard layout. Every window gets those two. "open" is not here on purpose: a box can only use what it is given, never go and get it.
(typeattributeset cil_gen_require container_t)
(typeattributeset cil_gen_require user_tmp_t)
(allow container_t user_tmp_t (file (getattr map read write)))
END
dnf5 -yq install setools-console >/dev/null 2>&1; rpm -q setools-console selinux-policy container-selinux
p=$(ls /etc/selinux/targeted/policy/policy.*); echo "$p"; cat /etc/selinux/semanage.conf | grep -v "^#" | grep .
echo "== before"; sesearch -A -s container_t -t user_tmp_t -c file "$p"; sesearch --dontaudit -s container_t -t user_tmp_t -c file "$p"
echo "== for contrast"; sesearch -A -s container_t -t user_tmp_t "$p"; sesearch -A -s container_t -c fd "$p" | head -20
echo "== the X and graphics parts"; sesearch -A -s container_t -t dri_device_t "$p"; getsebool -a 2>/dev/null | grep container; seinfo -b "$p" | grep -i contain
time semodule --noreload --install /box.cil; echo "code $?"; semodule --list-modules | grep myos
echo "== after"; sesearch -A -s container_t -t user_tmp_t -c file "$p"
ls -la /etc/selinux/targeted/policy/ /var/lib/selinux 2>&1 | head; find / -xdev -newer /box.cil -type f -size +0 2>/dev/null | grep -v "^/proc\|^/var/cache\|^/var/lib/dnf\|/rpm" | head -40; du -sh /etc/selinux/targeted
grep -rn "selinux" /usr/libexec/rechunk 2>/dev/null | head -3
