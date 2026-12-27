k=$(ls /usr/lib/modules | head -n 1)
echo "## packages"; rpm -qa | grep -iE 'firmware|microcode|ucode' | sort
ls -d /usr/lib/firmware/{amd-ucode,intel-ucode} ; ls /usr/lib/firmware/amd-ucode /usr/lib/firmware/intel-ucode | wc -l
echo "## in the shop"; dnf5 -q repoquery --available '*firmware*' '*ucode*' 'microcode*' --qf '%{name} %{installsize} %{summary}\n' | sort -u
mkdir /tmp/l; for p in $(dnf5 -q repoquery --available '*firmware*' --qf '%{name}\n' | sort -u); do rpm -q $p >/dev/null 2>&1 || dnf5 -q repoquery --available -l $p | grep /usr/lib/firmware/ | sed "s|^/usr/lib/firmware/||; s|\.\(xz\|zst\)$||; s|$| $p|"; done | sort -u >/tmp/l/files
wc -l /tmp/l/files
echo "## drivers with missing files: missing/all, driver, an example, the package that has it"
find /usr/lib/modules/$k/kernel -name '*.ko*' | sort | while read -r m; do
  all=0 gone=0 ex= pk=
  while read -r f; do [ -n "$f" ] || continue; all=$((all+1)); compgen -G "/usr/lib/firmware/$f*" >/dev/null && continue; gone=$((gone+1)); [ -n "$ex" ] || ex=$f; q=$(grep -m1 -F "$f " /tmp/l/files | cut -d' ' -f2); [ -z "$q" ] || { pk=$q; ex=$f; }; done < <(modinfo -F firmware "$m")
  [ $gone = 0 ] || echo "$gone/$all ${m#*/kernel/} $ex [${pk:-nowhere}]"
done
echo "## loaded without saying so"; for f in cirrus ti/tas2781 tas2563 INT8866RCA2.bin aw88395 aw87390 intel/dsp_fw_release.bin intel/avs intel/catpt intel/sof-ace-tplg intel/ish intel/vsc intel/ipu amd/sof qca ath11k ath12k ti-connectivity mrvl nxp cypress brcm rtl_nic rtl_bt mediatek intel/ibt; do echo "$f: here $(ls -d /usr/lib/firmware/$f* 2>/dev/null | wc -l), shop: $(grep -m1 "^$f" /tmp/l/files | cut -d' ' -f2)"; done
