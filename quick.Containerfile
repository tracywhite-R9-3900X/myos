ARG BASE
FROM ${BASE}
COPY packages /ctx/packages
RUN dnf5 -y install --setopt=install_weak_deps=False glibc-all-langpacks libsane-hpaio && dnf5 clean all
COPY system_files /
RUN chown -R root: /usr/libexec/myos /usr/share/myos && systemctl preset myos-update-apps.timer && rm -rf /ctx
