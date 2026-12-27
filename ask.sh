cd /tmp; dnf -y -q install glycin-thumbnailer 2>&1 | tail -2; rpm -qa | grep -i glycin; base64 -d >praia.avif <<E
AAAAIGZ0eXBhdmlmAAAAAGF2aWZtaWYxbWlhZk1BMUIAAAD5bWV0YQAAAAAAAAAvaGRscgAAAAAAAAAAcGljdAAAAAAAAAAAAAAAAFBpY3R1cmVIYW5kbGVyAAAAAA5waXRtAAAAAAABAAAAHmlsb2MAAAAARAAAAQABAAAAAQAAASEAAAA2AAAAKGlpbmYAAAAAAAEA
AAAaaW5mZQIAAAAAAQAAYXYwMUNvbG9yAAAAAGppcHJwAAAAS2lwY28AAAAUaXNwZQAAAAAAAAZAAAADhAAAABBwaXhpAAAAAAMICAgAAAAMYXYxQ4EIDAAAAAATY29scm5jbHgAAgACAAIAAAAAF2lwbWEAAAAAAAAAAQABBAECgwQAAAA+bWRhdAoHGipx/wfYBDIr
EgAAABQAABAMgKk+lAl41CaOL0vvCXyqXvgGzjF5/z7aKosMjq0an2ZGgA==
E
mkdir -p /tmp/t; cp praia.avif t/; curl -fsSL -o t/ex.avif https://raw.githubusercontent.com/strukturag/libheif/master/examples/example.avif; chown -R nobody t; for f in praia ex; do for size in 3840 256; do setpriv --reuid=nobody --regid=nobody --clear-groups env HOME=/tmp/t timeout 30 glycin-thumbnailer --input file:///tmp/t/$f.avif --output /tmp/t/$f-$size.png --size $size; echo "$f $size $?"; done; done; ls -la t; dnf -q repoquery --list glycin-thumbnailer | head; cat /usr/share/thumbnailers/*glycin* | head -8
