cd /tmp; dnf -y -q install libavif-tools >/dev/null 2>&1; base64 -d >praia.avif <<E
AAAAIGZ0eXBhdmlmAAAAAGF2aWZtaWYxbWlhZk1BMUIAAAD5bWV0YQAAAAAAAAAvaGRscgAAAAAAAAAAcGljdAAAAAAAAAAAAAAAAFBpY3R1cmVIYW5kbGVyAAAAAA5waXRtAAAAAAABAAAAHmlsb2MAAAAARAAAAQABAAAAAQAAASEAAAA2AAAAKGlpbmYAAAAAAAEA
AAAaaW5mZQIAAAAAAQAAYXYwMUNvbG9yAAAAAGppcHJwAAAAS2lwY28AAAAUaXNwZQAAAAAAAAZAAAADhAAAABBwaXhpAAAAAAMICAgAAAAMYXYxQ4EIDAAAAAATY29scm5jbHgAAgACAAIAAAAAF2lwbWEAAAAAAAAAAQABBAECgwQAAAA+bWRhdAoHGipx/wfYBDIr
EgAAABQAABAMgKk+lAl41CaOL0vvCXyqXvgGzjF5/z7aKosMjq0an2ZGgA==
E
ls -la praia.avif; avifdec --info praia.avif 2>&1 | head -20; gio info -a standard::content-type praia.avif | tail -1; glycin-thumbnailer --help 2>&1 | head; useradd t; cp praia.avif /home/t/; curl -fsSL -o /home/t/ex.avif https://raw.githubusercontent.com/strukturag/libheif/master/examples/example.avif; chown -R t /home/t; for f in praia ex; do setpriv --reuid=t --regid=t --clear-groups env HOME=/home/t timeout 50 glycin-thumbnailer --input file:///home/t/$f.avif --output /home/t/$f.png --size 3840; echo "$f $?"; done; ls -la /home/t
