#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PUBLISH_SCRIPT="$SCRIPT_DIR/publish-release.sh"
TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

new_case() {
  CASE_DIR="$(mktemp -d "$TMP_ROOT/case.XXXXXX")"
  STUB_BIN="$CASE_DIR/bin"
  LOG="$CASE_DIR/calls.log"
  mkdir -p "$STUB_BIN"
  : > "$LOG"

  cat > "$STUB_BIN/docker" <<'EOF'
#!/usr/bin/env bash
printf 'docker %s\n' "$*" >> "$STUB_LOG"
case "${1:-}" in
  pull) exit 0 ;;
  rm) exit 0 ;;
  create) printf 'fake-container-id\n' ;;
  start)
    [ "${STUB_FAIL_START:-0}" = "1" ] && exit 1
    exit 0
    ;;
  cp)
    if [ "${STUB_FAIL_CP:-0}" != "1" ]; then
      dest="${3:?}"
      mkdir -p "$(dirname "$dest")"
      printf 'fake-artifact' > "$dest"
    fi
    ;;
  *) exit 0 ;;
esac
EOF

  cat > "$STUB_BIN/gh" <<'EOF'
#!/usr/bin/env bash
printf 'gh %s\n' "$*" >> "$STUB_LOG"
if [ "${1:-}" = "release" ] && [ "${2:-}" = "view" ]; then
  [ "${STUB_RELEASE_EXISTS:-0}" = "1" ] && exit 0
  exit 1
fi
exit 0
EOF
  chmod +x "$STUB_BIN/docker" "$STUB_BIN/gh"

  cat > "$CASE_DIR/template.md" <<'EOF'
# {{IMAGE}} {{TAG}}
Version: {{VERSION}}
Artifact: {{ARTIFACT_NAME}}
Docker Hub: {{DOCKERHUB_USER}}
GHCR owner: {{GHCR_OWNER}}
Repo: {{TARGET_REPO}}
EOF
}

run_publish() {
  (
    cd "$CASE_DIR"
    env \
      PATH="$STUB_BIN:$PATH" \
      STUB_LOG="$LOG" \
      GH_TOKEN="test-token" \
      TAG="v0.1.0" \
      IMAGE="blumix" \
      GHCR_OWNER="blumix-os" \
      IMAGE_DIGEST="sha256:abc123" \
      TARGET_REPO="BLUMIX-OS/blumix" \
      SOURCE_REF="main" \
      ARTIFACT_PATH="/blumix/build/kernel.iso" \
      ASSET_PATTERN="blumix-{version}.iso" \
      PREPARE_CMD="make" \
      NOTES_TEMPLATE="template.md" \
      DOCKERHUB_USER="blumix" \
      "$@" \
      bash "$PUBLISH_SCRIPT"
  )
}

assert_log_line() {
  grep -Fqx -- "$1" "$LOG" || fail "expected call not found: $1"$'\n'"--- calls ---"$'\n'"$(cat "$LOG")"
}

assert_no_log_match() {
  if grep -Fq -- "$1" "$LOG"; then
    fail "unexpected call matching: $1"$'\n'"--- calls ---"$'\n'"$(cat "$LOG")"
  fi
}

test_stable_new_release() {
  new_case
  run_publish

  assert_log_line "docker pull ghcr.io/blumix-os/blumix@sha256:abc123"
  assert_log_line "docker create --name release-extract-blumix ghcr.io/blumix-os/blumix@sha256:abc123 sh -c make"
  assert_log_line "docker start -a release-extract-blumix"
  assert_log_line "docker cp release-extract-blumix:/blumix/build/kernel.iso release-assets/blumix-0.1.0.iso"
  assert_log_line "gh release create v0.1.0 --repo BLUMIX-OS/blumix --target main --title v0.1.0 --notes-file release-notes.md --prerelease=false release-assets/README.md release-assets/blumix-0.1.0.iso"
  assert_no_log_match "gh release edit"

  [ -s "$CASE_DIR/release-assets/blumix-0.1.0.iso" ] || fail "artifact asset missing"
  cmp -s "$CASE_DIR/release-notes.md" "$CASE_DIR/release-assets/README.md" || fail "README asset differs from release notes"

  expected="$CASE_DIR/expected-notes.md"
  cat > "$expected" <<'EOF'
# blumix v0.1.0
Version: 0.1.0
Artifact: blumix-0.1.0.iso
Docker Hub: blumix
GHCR owner: blumix-os
Repo: BLUMIX-OS/blumix
EOF
  cmp -s "$expected" "$CASE_DIR/release-notes.md" || fail "rendered notes mismatch: $(cat "$CASE_DIR/release-notes.md")"
  if grep -Fq '{{' "$CASE_DIR/release-notes.md"; then
    fail "unresolved placeholder in release notes"
  fi

  echo "PASS: stable new release"
}

test_existing_prerelease() {
  new_case
  run_publish \
    STUB_RELEASE_EXISTS=1 \
    TAG=v0.1.0-rc1 \
    IMAGE=blumix-esp \
    TARGET_REPO=BLUMIX-OS/blumix-esp \
    SOURCE_REF=develop \
    ARTIFACT_PATH=/blumix-esp/build-qemu/flash_image.bin \
    ASSET_PATTERN='blumix-esp-{version}-flash_image.bin' \
    PREPARE_CMD='make qemu-image'

  assert_log_line "docker create --name release-extract-blumix-esp ghcr.io/blumix-os/blumix-esp@sha256:abc123 sh -c make qemu-image"
  assert_log_line "docker cp release-extract-blumix-esp:/blumix-esp/build-qemu/flash_image.bin release-assets/blumix-esp-0.1.0-rc1-flash_image.bin"
  assert_log_line "gh release edit v0.1.0-rc1 --repo BLUMIX-OS/blumix-esp --title v0.1.0-rc1 --notes-file release-notes.md --prerelease=true"
  assert_log_line "gh release upload v0.1.0-rc1 --repo BLUMIX-OS/blumix-esp --clobber release-assets/README.md release-assets/blumix-esp-0.1.0-rc1-flash_image.bin"
  assert_no_log_match "gh release create"

  [ -s "$CASE_DIR/release-assets/blumix-esp-0.1.0-rc1-flash_image.bin" ] || fail "prerelease artifact missing"
  echo "PASS: existing prerelease"
}

test_no_prepare_command() {
  new_case
  run_publish \
    TAG=v1.2.3 \
    IMAGE=blumix-snes \
    TARGET_REPO=BLUMIX-OS/blumix-snes \
    SOURCE_REF=develop \
    ARTIFACT_PATH=/blumix-snes/blumix.sfc \
    ASSET_PATTERN='blumix-snes-{version}.sfc' \
    PREPARE_CMD=

  assert_log_line "docker create --name release-extract-blumix-snes ghcr.io/blumix-os/blumix-snes@sha256:abc123"
  assert_no_log_match "docker start"
  assert_no_log_match "sh -c"
  assert_log_line "docker cp release-extract-blumix-snes:/blumix-snes/blumix.sfc release-assets/blumix-snes-1.2.3.sfc"
  assert_log_line "gh release create v1.2.3 --repo BLUMIX-OS/blumix-snes --target develop --title v1.2.3 --notes-file release-notes.md --prerelease=false release-assets/README.md release-assets/blumix-snes-1.2.3.sfc"

  echo "PASS: no prepare command"
}

test_missing_token() {
  new_case
  set +e
  output="$(run_publish GH_TOKEN= 2>&1)"
  status=$?
  set -e

  [ "$status" -ne 0 ] || fail "missing token should fail"
  case "$output" in
    *RELEASES_TOKEN*) ;;
    *) fail "missing token error should mention RELEASES_TOKEN, got: $output" ;;
  esac
  [ ! -s "$LOG" ] || fail "missing token should not invoke docker or gh: $(cat "$LOG")"

  echo "PASS: missing token"
}

test_missing_artifact() {
  new_case
  set +e
  output="$(run_publish STUB_FAIL_CP=1 2>&1)"
  status=$?
  set -e

  [ "$status" -ne 0 ] || fail "missing artifact should fail"
  assert_no_log_match "gh release create"
  assert_no_log_match "gh release edit"
  assert_no_log_match "gh release upload"

  echo "PASS: missing artifact"
}

test_failed_prepare_command() {
  new_case
  if run_publish STUB_FAIL_START=1 >/dev/null 2>&1; then
    fail "failed prepare command should fail"
  fi

  assert_no_log_match "docker cp"
  assert_no_log_match "gh release create"
  assert_no_log_match "gh release edit"
  assert_no_log_match "gh release upload"

  echo "PASS: failed prepare command"
}

test_real_templates() {
  local repo_root image artifact_path asset_pattern prepare_cmd usage asset_name notes
  repo_root="$(cd "$SCRIPT_DIR/../.." && pwd)"

  for image in blumix blumix-snes blumix-esp; do
    case "$image" in
      blumix)
        artifact_path="/blumix/build/kernel.iso"
        asset_pattern="blumix-{version}.iso"
        prepare_cmd="make"
        ;;
      blumix-snes)
        artifact_path="/blumix-snes/blumix.sfc"
        asset_pattern="blumix-snes-{version}.sfc"
        prepare_cmd=""
        ;;
      blumix-esp)
        artifact_path="/blumix-esp/build-qemu/flash_image.bin"
        asset_pattern="blumix-esp-{version}-flash_image.bin"
        prepare_cmd="make qemu-image"
        ;;
    esac

    asset_name="$(printf '%s' "$asset_pattern" | sed 's/{version}/0.1.0/g')"

    new_case
    run_publish \
      IMAGE="$image" \
      TARGET_REPO="BLUMIX-OS/$image" \
      ARTIFACT_PATH="$artifact_path" \
      ASSET_PATTERN="$asset_pattern" \
      PREPARE_CMD="$prepare_cmd" \
      NOTES_TEMPLATE="$repo_root/.github/release-notes/$image.md" \
      DOCKERHUB_USER="blumix-user"

    notes="$CASE_DIR/release-notes.md"
    [ -s "$notes" ] || fail "missing rendered notes for $image"
    if grep -Fq '{{' "$notes"; then
      fail "unresolved placeholder in $image template"
    fi
    grep -Fq "docker pull ghcr.io/blumix-os/${image}:0.1.0" "$notes" || fail "missing GHCR pull in $image template"
    grep -Fq "docker pull blumix-user/${image}:0.1.0" "$notes" || fail "missing Docker Hub pull in $image template"
    grep -Fq "docker run --rm -it" "$notes" || fail "missing docker run in $image template"

    case "$image" in
      blumix) usage="qemu-system-i386 -cdrom ${asset_name} -no-reboot -no-shutdown" ;;
      blumix-snes) usage="SNES ROM" ;;
      blumix-esp) usage="esptool --chip esp32 write_flash 0x0 ${asset_name}" ;;
    esac
    grep -Fq "$usage" "$notes" || fail "missing artifact usage for $image"
  done

  echo "PASS: real templates"
}

test_stable_new_release
test_existing_prerelease
test_no_prepare_command
test_missing_token
test_missing_artifact
test_failed_prepare_command
test_real_templates
