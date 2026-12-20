# Release Artifacts per Project Repo — Design

Date: 2026-12-20
Status: approved

## Intent

`blumix-infra` builds and publishes three Docker images (`blumix`,
`blumix-snes`, `blumix-esp`) on version tags (`v*`) and manual dispatch.
Users who watch the project repositories (`BLUMIX-OS/blumix`,
`BLUMIX-OS/blumix-snes`, `BLUMIX-OS/blumix-esp`) should also receive a
GitHub release for that version containing the project's own build
artifact extracted from the Docker image, plus an English README.

The Docker image itself remains available in Docker Hub and GHCR; the
release does not attach the full Docker image archive.

## Goals

- Create or update one GitHub release per project repository for each
  published version, using the same version tag.
- Attach the project's final build artifact extracted from the published
  Docker image:
  - `BLUMIX-OS/blumix`: `blumix-<version>.iso` (`/blumix/build/kernel.iso`)
  - `BLUMIX-OS/blumix-snes`: `blumix-snes-<version>.sfc` (`/blumix-snes/blumix.sfc`)
  - `BLUMIX-OS/blumix-esp`: `blumix-esp-<version>-flash_image.bin` (`/blumix-esp/build-qemu/flash_image.bin`)
- Put an English README in the release body and attach the same content as
  a `README.md` asset. The README references the published Docker images
  (pull and run commands) and explains how to use the attached artifact.
- Keep release publishing idempotent for manual reruns.
- Document the required secret and new workflow behavior in the root README.

## Non-goals

- Attaching full Docker image archives (`.tar.gz`) or splitting large
  archives into parts.
- Building or publishing artifacts from the project repositories themselves.
- Changing the existing image build/push behavior, tags, or registries.

## Constraints

- `GITHUB_TOKEN` from `blumix-infra` cannot write releases in other
  repositories. A new secret `RELEASES_TOKEN` (fine-grained PAT with
  `Contents: Read and write` on the three project repositories) is required.
- Releases for tags not yet present in a project repository target the
  branch that the Dockerfile builds: `main` for `blumix`, `develop` for
  `blumix-snes` and `blumix-esp`.
- Pre-release versions (tag containing `-`) are marked as pre-releases.
- The `blumix` image does not pre-build the OS, and the `blumix-esp` image
  only runs `make` (not `make qemu-image`), so the workflow builds the
  needed artifact inside a throwaway container before copying it out.

## Approaches

1. **Integrated matrix job (chosen):** extend the existing `publish` matrix
   with repository/artifact metadata and add a release step after build and
   push. Each image already has its own job and failure isolation; `gh` is
   preinstalled on the runner.
2. **Separate release job:** keeps build jobs smaller, but requires passing
   digests or re-pulling mutable tags across jobs and complicates
   per-image failure isolation.
3. **Third-party release action:** adds a dependency and still needs
   cross-repository token/target configuration; the `gh` CLI covers the
   needed release create/edit/upload operations directly.

## Design

- Each matrix entry adds `repo`, `source_ref`, `artifact_path`,
  `asset_pattern`, and `prepare_cmd`.
- After `Build and push` (with step id `build`), a `Publish release` step
  calls `.github/scripts/publish-release.sh`.
- The script:
  1. Fails early if `GH_TOKEN` is empty.
  2. Pulls the exact pushed image from GHCR by digest
     (`ghcr.io/<owner>/<image>@<digest>`).
  3. Creates a container, runs `prepare_cmd` only when set, copies
     `artifact_path` out, and checks the artifact is non-empty.
  4. Renders the image-specific English README template
     `.github/release-notes/<image>.md` with version, image, repository,
     Docker Hub user, and artifact name placeholders.
  5. Creates the release with `gh release create` (title, notes file,
     target ref, pre-release flag, `README.md` and artifact assets) or, if
     the release already exists, edits it and uploads assets with
     `--clobber`.
- Placeholders in templates use `{{NAME}}` syntax to avoid colliding with
  shell variables such as `$DISPLAY` inside command examples.

## Decisions

- Asset filenames omit the leading `v` from the version (for example
  `blumix-0.1.0.iso` for tag `v0.1.0`).
- Release title is the version tag.
- The release step runs inside the existing matrix job with
  `fail-fast: false`, so one project's release failure does not block the
  others.
