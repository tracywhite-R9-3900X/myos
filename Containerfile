# The recipe for the OS. Built by GitHub on every change (see .github/workflows/build.yml).
ARG BASE_IMAGE=quay.io/fedora/fedora-bootc:44

# Our own files, kept out of the finished image except where build.sh copies them.
FROM scratch AS ctx
COPY NAME /NAME
COPY build /build
COPY packages /packages
COPY signing /signing
COPY system_files /system_files

# The four programs we make from source ourselves.
FROM ${BASE_IMAGE} AS screen-keyboard
COPY build/screen-keyboard.sh build/windows-key.c build/share-dragged-files.c build/app-store-lock.c /
RUN /screen-keyboard.sh

# The names of the emoji in our languages.
FROM ${BASE_IMAGE} AS emoji
COPY build/emoji.sh build/emoji.py /
RUN /emoji.sh

FROM ${BASE_IMAGE}
COPY --from=screen-keyboard /out/ /
COPY --from=emoji /out/ /
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,target=/tmp \
    /ctx/build/build.sh

# bootc's own check that the result is a valid, bootable OS image.
RUN bootc container lint
