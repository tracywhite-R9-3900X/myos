for f in Arial Helvetica "Times New Roman" "Courier New" Calibri Cambria "Segoe UI" Verdana Georgia Tahoma "Comic Sans MS" Impact sans-serif serif monospace system-ui emoji; do echo "$f -> $(fc-match "$f" family)"; done
rpm -qa '*font*' --qf '%{name} %{size}\n' | sort
dnf -q repoquery --latest-limit=1 --qf '%{name} %{installsize}\n' liberation-sans-fonts liberation-serif-fonts liberation-mono-fonts google-carlito-fonts google-crosextra-caladea-fonts google-noto-serif-vf-fonts gelasio-fonts dejavu-sans-fonts 2>/dev/null
