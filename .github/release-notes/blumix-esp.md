# BLUMIX ESP {{TAG}}

`{{IMAGE}}` is the Docker build and simulation environment for
[BLUMIX-OS/blumix-esp](https://github.com/{{TARGET_REPO}}), the ESP32 hardware
interface that bridges the SNES and the BLUMIX server.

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

The image runs the firmware in Espressif QEMU in `-nographic` mode. Press
Ctrl+A then X to exit.

## Release assets

- The two `*-flash.bin` assets are 4 MB images: one for Espressif QEMU and
  one for a physical ESP32. Boot the QEMU image with:

  ```bash
  qemu-system-xtensa -nographic -machine esp32 -drive file=<qemu-flash.bin>,if=mtd,format=raw
  ```

  Or flash it to an ESP32:

  ```bash
  esptool --chip esp32 write-flash 0x0 <esp32-flash.bin>
  ```

  The `.elf` asset is the linked executable with debug symbols, useful for
  debugging and inspection. It is not the image to flash onto the device.

- `README.md` — this release README.

Source repository: [{{TARGET_REPO}}](https://github.com/{{TARGET_REPO}})
