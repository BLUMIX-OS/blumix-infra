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

CMD ["make", "run"]
