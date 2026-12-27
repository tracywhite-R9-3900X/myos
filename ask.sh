# version: nvidia-lts
rpm -qa | grep -i -E "^egl|wayland" | sort; ls -la /usr/share/egl/egl_external_platform.d /usr/share/glvnd/egl_vendor.d; head -20 /usr/share/egl/egl_external_platform.d/*
ls -la /usr/lib64/libnvidia-egl* /usr/lib64/gbm
grep -n -i -A6 "wayland2\|egl-wayland" /usr/share/doc/nvidia-driver/NVIDIA_Changelog | head -60
dnf5 repoquery --available egl-wayland egl-wayland2 2>/dev/null | tail -5; rpm -q --changelog egl-wayland | head -30; rpm -q --changelog egl-wayland2 | head -20
true
