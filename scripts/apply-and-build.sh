#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
KIT_DIR="$(cd "$SCRIPT_DIR/.." && pwd -P)"
BASE_PATCH="$KIT_DIR/patches/codex-luna-base.patch"
SMART_COMPACT_PATCH="$KIT_DIR/patches/codex-smart-compact.patch"
BASE_COMMIT="fa5d5ae047d1891a2f816c22d9ed926a0728ba47"
WITH_SMART_COMPACT=0

usage() {
  cat <<'EOF'
Usage:
  apply-and-build.sh [--with-smart-compact] /absolute/path/to/openai-codex

The target must be a clean clone of https://github.com/openai/codex.git at the
base commit documented by this kit. The script applies the source patch, builds
the release Codex CLI, and ad-hoc signs the resulting arm64 macOS executable.

Options:
  --with-smart-compact  Also add get_context_remaining, compact_context, and
                        model-managed automatic compaction. Disabled by default.
  -h, --help            Show this help.
EOF
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

POSITIONAL=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    --with-smart-compact)
      WITH_SMART_COMPACT=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --*)
      die "unknown option: $1"
      ;;
    *)
      POSITIONAL+=("$1")
      shift
      ;;
  esac
done

[ "${#POSITIONAL[@]}" -eq 1 ] || {
  usage >&2
  exit 2
}

REPO="${POSITIONAL[0]}"
case "$REPO" in
  /*) ;;
  *) die "repository path must be absolute" ;;
esac

[ -d "$REPO/.git" ] || die "not a Git clone: $REPO"
[ -f "$BASE_PATCH" ] || die "base patch is missing: $BASE_PATCH"
[ -f "$SMART_COMPACT_PATCH" ] || die "smart compact patch is missing: $SMART_COMPACT_PATCH"
[ "$(git -C "$REPO" rev-parse HEAD)" = "$BASE_COMMIT" ] || \
  die "checkout base commit $BASE_COMMIT before applying this kit"

apply_component() {
  local patch_file="$1"
  local label="$2"
  if git -C "$REPO" apply --reverse --check "$patch_file" >/dev/null 2>&1; then
    printf '==> %s is already applied\n' "$label"
    return
  fi
  git -C "$REPO" apply --check "$patch_file" || die "$label does not apply cleanly"
  git -C "$REPO" apply "$patch_file"
  printf '==> %s applied\n' "$label"
}

if ! git -C "$REPO" apply --reverse --check "$BASE_PATCH" >/dev/null 2>&1; then
  [ -z "$(git -C "$REPO" status --porcelain)" ] || \
    die "target repository must be clean before applying the Luna base patch"
fi

apply_component "$BASE_PATCH" "Luna/auth patch"
if [ "$WITH_SMART_COMPACT" -eq 1 ]; then
  apply_component "$SMART_COMPACT_PATCH" "smart compact patch"
else
  printf '%s\n' '==> smart compact is disabled (pass --with-smart-compact to include it)'
fi

printf '%s\n' '==> building codex-cli in release mode'
cargo build --manifest-path "$REPO/codex-rs/Cargo.toml" --release -p codex-cli

CODEX_BIN="$REPO/codex-rs/target/release/codex"
[ -x "$CODEX_BIN" ] || die "build did not produce $CODEX_BIN"
file "$CODEX_BIN" | grep -q 'Mach-O' || die "built Codex is not a macOS Mach-O executable"
lipo -archs "$CODEX_BIN" | grep -qw arm64 || die "built Codex has no arm64 slice"
codesign --force --sign - "$CODEX_BIN"
codesign --verify --strict "$CODEX_BIN"

printf '%s\n' '==> build complete'
printf 'Codex binary: %s\n' "$CODEX_BIN"
printf 'Smart compact: %s\n' "$([ "$WITH_SMART_COMPACT" -eq 1 ] && printf enabled || printf disabled)"
printf 'Next command:  %s --codex %q\n' "$KIT_DIR/scripts/create-luna-app.sh" "$CODEX_BIN"
