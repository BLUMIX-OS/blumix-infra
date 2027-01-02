# BLUMIX SNES {{TAG}}

`{{IMAGE}}` is the Docker environment for the
[BLUMIX-OS/blumix-snes](https://github.com/{{TARGET_REPO}}) devkitblumix
ecosystem: a kernel, optional libraries/Apps, and a PVSnesLib-based distro
build environment for SNES projects.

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

The image contains a blumix-snes checkout with `devkitblumix`, PVSnesLib, and
MesenCE. `BLUMIX_HOME` points to `/blumix-snes`, so a project Makefile following
the example layout can include `$(BLUMIX_HOME)/devkitblumix/snes_rules.mk`.
Libraries are optional: select `console_drv` (or another library) with `LIBS`,
or use `LIBS :=` to build without drivers.

Mount a local project into `/project` and pass `DIRECTORY` and `RULES`.
`RULES` is a comma-separated ordered list of `build`, `run`, and `clean`:

```bash
docker run --rm -it \
  -v "$PWD:/project" \
  ghcr.io/blumix-os/{{IMAGE}}:{{VERSION}} \
  DIRECTORY=. RULES=build,run
```

The image exits with an error when `DIRECTORY` or `RULES` is missing,
when the directory or its `Makefile` does not exist, or when a rule is
unknown. Builtin examples are not executed implicitly. For example, build only
or run then clean:

```bash
docker run --rm -v "$PWD:/project" \
  ghcr.io/blumix-os/{{IMAGE}}:{{VERSION}} DIRECTORY=. RULES=build

docker run --rm -v "$PWD:/project" \
  ghcr.io/blumix-os/{{IMAGE}}:{{VERSION}} DIRECTORY=. RULES=run,clean
```

`HEADLESS` defaults to `1`, so `run` uses MesenCE's headless test runner with
`scripts/headless.lua` and no window. Pass `HEADLESS=0` (as an argument or
environment variable) to run the windowed MesenCE. Windowed mode requires
`DISPLAY` and the X11 socket; the entrypoint validates the local X11 socket
before launching MesenCE:

```bash
docker run --rm -it \
  -v "$PWD:/project" \
  -e DISPLAY="$DISPLAY" \
  -v /tmp/.X11-unix:/tmp/.X11-unix \
  -v "$HOME/.Xauthority:/root/.Xauthority:ro" \
  ghcr.io/blumix-os/{{IMAGE}}:{{VERSION}} \
  DIRECTORY=. RULES=build,run HEADLESS=0
```

If `/dev/dri` is not passed into the container, the entrypoint enables Mesa
software rendering (`LIBGL_ALWAYS_SOFTWARE=1`) so the window still opens. Add
`--device /dev/dri` to use GPU rendering.

## Release assets

- `{{ARTIFACT_NAME}}` — Blumix kernel and compiled library objects archive
  (`libs.tar.gz`). It contains `kernel.obj` and `libs/<name>.obj` (for example
  `libs/console_drv.obj`) and can be extracted into a distro's `bin/`
  directory.
- `README.md` — this release README.

Source repository: [{{TARGET_REPO}}](https://github.com/{{TARGET_REPO}})
