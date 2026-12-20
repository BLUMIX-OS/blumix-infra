# BLUMIX SNES {{TAG}}

`{{IMAGE}}` is the Docker build and emulation environment for
[BLUMIX-OS/blumix-snes](https://github.com/{{TARGET_REPO}}), a lightweight
SNES dumb terminal for BLUMIX OS.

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
docker run --rm -it \
  -e DISPLAY="$DISPLAY" \
  -v /tmp/.X11-unix:/tmp/.X11-unix \
  -v "$HOME/.Xauthority:/root/.Xauthority:ro" \
  ghcr.io/blumix-os/{{IMAGE}}:{{VERSION}}
```

The image runs `make run` by default, which opens the MesenCE window (X11 is
required).

## Release assets

- `{{ARTIFACT_NAME}}` — SNES ROM (`blumix.sfc`) built from the project. Load
  it in a SNES emulator such as MesenCE or on a compatible flash cart.
- `README.md` — this release README.

Source repository: [{{TARGET_REPO}}](https://github.com/{{TARGET_REPO}})
