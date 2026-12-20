FROM debian:bookworm-slim

ARG BLUMIX_REPO=https://github.com/BLUMIX-OS/blumix.git
ARG BLUMIX_REF=HEAD

ENV DEBIAN_FRONTEND=noninteractive

# Toolchain: gcc/g++ multilib (32-bit freestanding target), nasm, mold linker,
# GRUB + xorriso/mtools for grub-mkrescue, QEMU for running the ISO.
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential \
        gcc-multilib \
        g++-multilib \
        nasm \
        mold \
        grub-pc-bin \
        grub-common \
        xorriso \
        mtools \
        qemu-system-x86 \
        qemu-system-gui \
        git \
        ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN git clone "$BLUMIX_REPO" /blumix \
    && cd /blumix \
    && git checkout "$BLUMIX_REF"

WORKDIR /blumix
COPY release-artifact/ /release/

# Override at build time with --build-arg MAKE_SETUP_COMMAND=... and
# --build-arg MAKE_BUILD_COMMAND=... (set either to an empty string to skip).
ARG MAKE_SETUP_COMMAND=""
ARG MAKE_BUILD_COMMAND=""
RUN if [ -n "$MAKE_SETUP_COMMAND" ]; then sh -c "$MAKE_SETUP_COMMAND"; fi \
    && if [ -n "$MAKE_BUILD_COMMAND" ]; then sh -c "$MAKE_BUILD_COMMAND"; fi

# Override at runtime with -e MAKE_RUN_COMMAND='make test', or pass a command
# after the image name to replace the default entirely.
ENV MAKE_RUN_COMMAND="make run"
CMD ["sh", "-c", "if [ -n \"$MAKE_RUN_COMMAND\" ]; then exec sh -c \"$MAKE_RUN_COMMAND\"; else exec sh; fi"]
