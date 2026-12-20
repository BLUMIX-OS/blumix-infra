# BLUMIX OS {{TAG}}

`{{IMAGE}}` is the Docker build and runtime environment for
[BLUMIX-OS/blumix](https://github.com/{{TARGET_REPO}}), a distributed,
microkernel-based operating system derived from MINIX and compliant with
POSIX.

## Docker images

GitHub Container Registry:

```bash
docker pull ghcr.io/blumix-os/{{IMAGE}}:{{VERSION}}
```

Docker Hub:

```bash
docker pull {{DOCKERHUB_USER}}/{{IMAGE}}:{{VERSION}}
```

Images are published with the exact version (`{{VERSION}}`), the
major.minor series tag, and `latest` for stable releases.

## Run

```bash
docker run --rm -it ghcr.io/blumix-os/{{IMAGE}}:{{VERSION}}
```

The default command runs `make run`, which builds the OS ISO and boots it in
QEMU.

## Release assets

- `{{ARTIFACT_NAME}}` — bootable GRUB ISO built from the project
  (`build/kernel.iso`). Boot it with QEMU:

  ```bash
  qemu-system-i386 -cdrom {{ARTIFACT_NAME}} -no-reboot -no-shutdown
  ```

- `README.md` — this release README.

Source repository: [{{TARGET_REPO}}](https://github.com/{{TARGET_REPO}})
