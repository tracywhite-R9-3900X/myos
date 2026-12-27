# version: nvidia
f=/usr/share/doc/nvidia-driver
grep -n -i -A14 "UseKernelSuspendNotifiers" $f/README.txt $f/html/powermanagement.html | sed 's/<[^>]*>//g' | head -120
echo ---- ; modinfo nvidia | grep -i -E "notifier|preserve|S0ix"
echo ---- ; rpm -ql nvidia-driver nvidia-driver-common nvidia-kmod-common | grep -i -E "suspend|resume|sleep|modprobe|systemd" 
echo ---- ; rpm -q --changelog nvidia-driver nvidia-kmod-common | grep -i -E -B2 "suspend|notifier" | head -40
echo ---- greeter; rpm -ql dux-greeter | head -40; which dms-greeter dux-greeter; ls -la /usr/share/quickshell 2>/dev/null
rpm -ql dux-greeter | grep -c poexports
