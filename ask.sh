for f in /usr/lib/bootupd/grub2-static/*.cfg /usr/lib/bootupd/grub2-static/configs.d/*; do echo "### $f"; cat "$f"; done
rpm -q bootupd grub2-efi-x64 grub2-pc greenboot; find /usr/lib/bootupd /usr/lib/efi -maxdepth 6 | head -50
strings -a $(find /usr/lib/efi /usr/lib/bootupd -name grubx64.efi | head -1) | grep -i -E "countdown|timeout|menu_hidden|auto_hide|boot_success|keystatus" | sort -u | head -40
