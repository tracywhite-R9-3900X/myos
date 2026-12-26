# The recipe for the OS. Built by GitHub on every change (see .github/workflows/build.yml).
ARG BASE_IMAGE=quay.io/fedora/fedora-bootc:44

# Our own files, kept out of the finished image except where build.sh copies them.
FROM scratch AS ctx
COPY NAME /NAME
COPY build /build
COPY packages /packages
COPY system_files /system_files

FROM ${BASE_IMAGE}
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,target=/tmp \
    /ctx/build/build.sh

# bootc's own check that the result is a valid, bootable OS image.
RUN bootc container lint
