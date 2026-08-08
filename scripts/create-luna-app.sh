#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
LAUNCHER_SOURCE="$SCRIPT_DIR/ultra-luna-launcher.m"

SOURCE_APP="/Applications/ChatGPT.app"
OUTPUT_APP="$HOME/Applications/ChatGPT-Ultra-Luna.app"
CODEX_BIN=""
CODE_MODE_HOST=""
BUNDLE_ID="local.codex.ultra-luna"
DISPLAY_NAME="ChatGPT Ultra Luna"
PROFILE_NAME="Codex-Ultra-Luna"
SHARED_CODEX_HOME="$HOME/.codex"
AUTH_HOME=""
SIGN_IDENTITY="-"
REPLACE=0
DRY_RUN=0

usage() {
  cat <<'EOF'
Build an isolated Ultra Luna app from the currently installed ChatGPT shell.

Usage:
  update-ultra-luna-app.sh [options]

Options:
  --source PATH            Source ChatGPT.app (default: /Applications/ChatGPT.app)
  --output PATH            Destination .app bundle
  --codex PATH             Custom Codex executable (required)
  --code-mode-host PATH    codex-code-mode-host executable
  --bundle-id ID           Distinct bundle identifier
  --display-name NAME      Finder/menu display name
  --profile-name NAME      Distinct Chromium/Application Support profile name
  --codex-home PATH        Shared Codex state directory (default: ~/.codex)
  --auth-home PATH         Separate Codex authentication directory
  --sign-identity ID       codesign identity (default: - for ad-hoc)
  --replace                Replace an existing destination after making a backup
  --dry-run                Validate and print the resolved build configuration only
  -h, --help               Show this help

The script never launches or stops either app. Without --replace it refuses to
touch an existing destination. With --replace it also refuses a running target.
EOF
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

log() {
  printf '==> %s\n' "$*"
}

need_value() {
  [ "$#" -ge 2 ] || die "missing value for $1"
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --source)
      need_value "$@"
      SOURCE_APP="$2"
      shift 2
      ;;
    --output)
      need_value "$@"
      OUTPUT_APP="$2"
      shift 2
      ;;
    --codex)
      need_value "$@"
      CODEX_BIN="$2"
      shift 2
      ;;
    --code-mode-host)
      need_value "$@"
      CODE_MODE_HOST="$2"
      shift 2
      ;;
    --bundle-id)
      need_value "$@"
      BUNDLE_ID="$2"
      shift 2
      ;;
    --display-name)
      need_value "$@"
      DISPLAY_NAME="$2"
      shift 2
      ;;
    --profile-name)
      need_value "$@"
      PROFILE_NAME="$2"
      shift 2
      ;;
    --codex-home)
      need_value "$@"
      SHARED_CODEX_HOME="$2"
      shift 2
      ;;
    --auth-home)
      need_value "$@"
      AUTH_HOME="$2"
      shift 2
      ;;
    --sign-identity)
      need_value "$@"
      SIGN_IDENTITY="$2"
      shift 2
      ;;
    --replace)
      REPLACE=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "unknown option: $1"
      ;;
  esac
done

[ -n "$AUTH_HOME" ] || AUTH_HOME="$HOME/Library/Application Support/$PROFILE_NAME/CodexHome"
[ -n "$CODE_MODE_HOST" ] || CODE_MODE_HOST="$SOURCE_APP/Contents/Resources/codex-code-mode-host"
ELECTRON_USER_DATA_PATH="$HOME/Library/Application Support/$PROFILE_NAME"

case "$SOURCE_APP" in
  /*.app) ;;
  *) die "--source must be an absolute .app path" ;;
esac
case "$OUTPUT_APP" in
  /*.app) ;;
  *) die "--output must be an absolute .app path" ;;
esac
case "$SHARED_CODEX_HOME" in
  /*) ;;
  *) die "--codex-home must be absolute" ;;
esac
case "$AUTH_HOME" in
  /*) ;;
  *) die "--auth-home must be absolute" ;;
esac
case "$BUNDLE_ID" in
  com.openai.codex) die "refusing to reuse the official ChatGPT bundle identifier" ;;
  *[!A-Za-z0-9._-]*|'') die "invalid bundle identifier: $BUNDLE_ID" ;;
esac
case "$PROFILE_NAME" in
  *'/'*|*':'*|'') die "profile name must be one non-empty path component" ;;
esac

[ -d "$SOURCE_APP/Contents" ] || die "source app is missing: $SOURCE_APP"
[ -f "$SOURCE_APP/Contents/Info.plist" ] || die "source Info.plist is missing"
[ -f "$SOURCE_APP/Contents/Resources/app.asar" ] || die "source app.asar is missing"
[ -x "$CODEX_BIN" ] || die "custom Codex executable is missing or not executable: $CODEX_BIN"
[ -x "$CODE_MODE_HOST" ] || die "code-mode host is missing or not executable: $CODE_MODE_HOST"
[ -f "$LAUNCHER_SOURCE" ] || die "native launcher source is missing: $LAUNCHER_SOURCE"
[ -x /usr/bin/clang ] || die "Apple clang is required to build the native launcher"

SOURCE_PARENT="$(cd "$(dirname "$SOURCE_APP")" && pwd -P)"
SOURCE_APP="$SOURCE_PARENT/$(basename "$SOURCE_APP")"
OUTPUT_PARENT_RAW="$(dirname "$OUTPUT_APP")"
[ -d "$OUTPUT_PARENT_RAW" ] || die "output parent does not exist: $OUTPUT_PARENT_RAW"
OUTPUT_PARENT="$(cd "$OUTPUT_PARENT_RAW" && pwd -P)"
OUTPUT_APP="$OUTPUT_PARENT/$(basename "$OUTPUT_APP")"

[ "$SOURCE_APP" != "$OUTPUT_APP" ] || die "source and output resolve to the same app"
[ "$(basename "$OUTPUT_APP")" != "ChatGPT.app" ] || die "refusing an ambiguous ChatGPT.app destination"
[ "$OUTPUT_PARENT" != "/Applications" ] || die "build into a workspace first, not directly into /Applications"
case "$OUTPUT_APP" in
  "$HOME/Documents/"*|"$HOME/Library/Mobile Documents/"*|"$HOME/Library/CloudStorage/"*)
    die "refusing a File Provider or cloud-synced destination; use ~/Applications or another local directory"
    ;;
esac
[ ! -L "$OUTPUT_APP" ] || die "refusing a symlink destination: $OUTPUT_APP"

source_bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$SOURCE_APP/Contents/Info.plist")"
[ "$source_bundle_id" != "$BUNDLE_ID" ] || die "custom bundle identifier must differ from the source"

is_app_running() {
  local app_path="$1"
  local pid command
  while IFS= read -r pid; do
    [ -n "$pid" ] || continue
    command="$(ps -p "$pid" -o command= 2>/dev/null || true)"
    case "$command" in
      "$app_path/Contents/"*) return 0 ;;
    esac
  done < <(pgrep -f '/Contents/(MacOS|Frameworks|Resources)/' 2>/dev/null || true)
  return 1
}

if [ -e "$OUTPUT_APP" ]; then
  [ "$REPLACE" -eq 1 ] || die "destination exists; pass --replace to create a recoverable replacement: $OUTPUT_APP"
  [ -d "$OUTPUT_APP/Contents" ] || die "existing destination is not an app bundle: $OUTPUT_APP"
  ! is_app_running "$OUTPUT_APP" || die "destination is running; quit it before using --replace"
fi

source_asar_hash="$(shasum -a 256 "$SOURCE_APP/Contents/Resources/app.asar" | awk '{print $1}')"
declared_asar_hash="$(/usr/libexec/PlistBuddy -c 'Print :ElectronAsarIntegrity:Resources/app.asar:hash' "$SOURCE_APP/Contents/Info.plist")"
[ -n "$declared_asar_hash" ] || die "source ElectronAsarIntegrity hash is empty"

for executable in "$CODEX_BIN" "$CODE_MODE_HOST"; do
  file "$executable" | grep -q 'Mach-O' || die "not a Mach-O executable: $executable"
  lipo -archs "$executable" | grep -qw 'arm64' || die "arm64 slice is missing: $executable"
  codesign --verify --strict "$executable" >/dev/null 2>&1 || die "invalid code signature: $executable"
done

source_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$SOURCE_APP/Contents/Info.plist")"
source_build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$SOURCE_APP/Contents/Info.plist")"
codex_hash="$(shasum -a 256 "$CODEX_BIN" | awk '{print $1}')"
host_hash="$(shasum -a 256 "$CODE_MODE_HOST" | awk '{print $1}')"

cat <<EOF
Source:          $SOURCE_APP ($source_version, build $source_build)
Output:          $OUTPUT_APP
Custom Codex:    $CODEX_BIN
Code-mode host:  $CODE_MODE_HOST
Bundle ID:       $BUNDLE_ID
Display name:    $DISPLAY_NAME
Profile:         $PROFILE_NAME
Electron data:   $ELECTRON_USER_DATA_PATH
Shared state:    $SHARED_CODEX_HOME
Separate auth:   $AUTH_HOME
Signing:         $SIGN_IDENTITY
Replace:         $REPLACE
EOF

[ "$DRY_RUN" -eq 0 ] || {
  log "dry run complete; no files changed"
  exit 0
}

source_kb="$(du -sk "$SOURCE_APP" | awk '{print $1}')"
codex_kb="$((($(stat -f '%z' "$CODEX_BIN") + 1023) / 1024))"
available_kb="$(df -Pk "$OUTPUT_PARENT" | awk 'NR==2 {print $4}')"
required_kb="$((source_kb + codex_kb + 524288))"
[ "$available_kb" -gt "$required_kb" ] || die "insufficient free space: need roughly ${required_kb} KiB, have ${available_kb} KiB"

STAGE_ROOT="$(mktemp -d /private/tmp/ultra-luna-update.XXXXXX)"
STAGE_APP="$STAGE_ROOT/$(basename "$OUTPUT_APP")"
ENTITLEMENTS="$STAGE_ROOT/ultra-luna.entitlements.plist"
cleanup() {
  if [ -n "${STAGE_ROOT:-}" ] && [ -d "$STAGE_ROOT" ]; then
    rm -rf -- "$STAGE_ROOT"
  fi
}
trap cleanup EXIT INT TERM

log "copying the current ChatGPT shell into a private staging directory"
ditto --norsrc --noextattr "$SOURCE_APP" "$STAGE_APP"

log "installing the custom Codex executables"
/bin/cp -p "$CODEX_BIN" "$STAGE_APP/Contents/Resources/codex"
/bin/cp -p "$CODE_MODE_HOST" "$STAGE_APP/Contents/Resources/codex-code-mode-host"
chmod 0755 "$STAGE_APP/Contents/Resources/codex" "$STAGE_APP/Contents/Resources/codex-code-mode-host"

log "installing a native launcher with an isolated early Chromium profile"
/bin/mv "$STAGE_APP/Contents/MacOS/ChatGPT" "$STAGE_APP/Contents/MacOS/ChatGPT.real"
/usr/bin/clang -fobjc-arc -Os -framework Foundation \
  "$LAUNCHER_SOURCE" \
  -o "$STAGE_APP/Contents/MacOS/ChatGPT"
chmod 0755 "$STAGE_APP/Contents/MacOS/ChatGPT" "$STAGE_APP/Contents/MacOS/ChatGPT.real"

PLIST="$STAGE_APP/Contents/Info.plist"
plist_set_string() {
  local key="$1"
  local value="$2"
  if ! plutil -replace "$key" -string "$value" "$PLIST" 2>/dev/null; then
    plutil -insert "$key" -string "$value" "$PLIST"
  fi
}
plist_set_bool() {
  local key="$1"
  local value="$2"
  if ! plutil -replace "$key" -bool "$value" "$PLIST" 2>/dev/null; then
    plutil -insert "$key" -bool "$value" "$PLIST"
  fi
}

log "assigning a distinct app identity, profile, and auth directory"
plist_set_string CFBundleIdentifier "$BUNDLE_ID"
plist_set_string CFBundleDisplayName "$DISPLAY_NAME"
plist_set_string CFBundleName "$DISPLAY_NAME"
plist_set_string BundleSigningBaseName "$PROFILE_NAME"
plist_set_string CFBundleAlternateNames.0 "$PROFILE_NAME"
plist_set_string CrProductDirName "$BUNDLE_ID"
plist_set_string CFBundleURLTypes.0.CFBundleURLName "$DISPLAY_NAME"
plutil -replace CFBundleURLTypes.0.CFBundleURLSchemes -json '["codex"]' "$PLIST"
plist_set_string LSEnvironment.CODEX_HOME "$SHARED_CODEX_HOME"
plist_set_string LSEnvironment.CODEX_AUTH_HOME "$AUTH_HOME"
plist_set_string LSEnvironment.CODEX_ELECTRON_USER_DATA_PATH "$ELECTRON_USER_DATA_PATH"
plist_set_bool SUEnableAutomaticChecks false
plist_set_bool SUAutomaticallyUpdate false

plutil -lint "$PLIST" >/dev/null

log "removing copied extended attributes and signing the new top-level bundle"
xattr -crs "$STAGE_APP"
disallowed_xattrs="$(xattr -lrs "$STAGE_APP" 2>/dev/null | grep -E 'com\.apple\.(FinderInfo|ResourceFork)' || true)"
if [ -n "$disallowed_xattrs" ]; then
  printf '%s\n' "$disallowed_xattrs" >&2
  die "disallowed Finder metadata remains after cleanup"
fi
plutil -create xml1 "$ENTITLEMENTS"
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.app-sandbox bool false' "$ENTITLEMENTS"
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.automation.apple-events bool true' "$ENTITLEMENTS"
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.cs.allow-jit bool true' "$ENTITLEMENTS"
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.cs.allow-unsigned-executable-memory bool true' "$ENTITLEMENTS"
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.cs.disable-library-validation bool true' "$ENTITLEMENTS"
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.device.audio-input bool true' "$ENTITLEMENTS"
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.device.camera bool true' "$ENTITLEMENTS"
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.files.user-selected.read-write bool true' "$ENTITLEMENTS"
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.network.client bool true' "$ENTITLEMENTS"
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.personal-information.calendars bool true' "$ENTITLEMENTS"
codesign --force --options runtime --entitlements "$ENTITLEMENTS" --sign "$SIGN_IDENTITY" "$STAGE_APP/Contents/MacOS/ChatGPT.real"
codesign --force --options runtime --entitlements "$ENTITLEMENTS" --sign "$SIGN_IDENTITY" "$STAGE_APP"

log "performing static validation"
stage_asar_hash="$(shasum -a 256 "$STAGE_APP/Contents/Resources/app.asar" | awk '{print $1}')"
stage_declared_asar_hash="$(/usr/libexec/PlistBuddy -c 'Print :ElectronAsarIntegrity:Resources/app.asar:hash' "$PLIST")"
[ "$stage_asar_hash" = "$source_asar_hash" ] || die "staged app.asar changed unexpectedly"
[ "$stage_declared_asar_hash" = "$declared_asar_hash" ] || die "staged ElectronAsarIntegrity metadata changed unexpectedly"
[ "$(shasum -a 256 "$STAGE_APP/Contents/Resources/codex" | awk '{print $1}')" = "$codex_hash" ] || die "custom Codex hash mismatch"
[ "$(shasum -a 256 "$STAGE_APP/Contents/Resources/codex-code-mode-host" | awk '{print $1}')" = "$host_hash" ] || die "code-mode host hash mismatch"
[ -f "$STAGE_APP/Contents/Resources/native/browser-use-peer-authorization.node" ] || die "browser peer authorization bridge is missing"
[ -x "$STAGE_APP/Contents/Resources/cua_node/bin/node" ] || die "Computer Use Node runtime is missing"
[ -x "$STAGE_APP/Contents/Resources/cua_node/lib/node_modules/@oai/sky/Codex Computer Use.app/Contents/MacOS/SkyComputerUseService" ] || die "Computer Use service is missing"
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$PLIST")" = "$BUNDLE_ID" ] || die "bundle identifier validation failed"
[ "$(/usr/libexec/PlistBuddy -c 'Print :LSEnvironment:CODEX_HOME' "$PLIST")" = "$SHARED_CODEX_HOME" ] || die "CODEX_HOME validation failed"
[ "$(/usr/libexec/PlistBuddy -c 'Print :LSEnvironment:CODEX_AUTH_HOME' "$PLIST")" = "$AUTH_HOME" ] || die "CODEX_AUTH_HOME validation failed"
[ "$(/usr/libexec/PlistBuddy -c 'Print :LSEnvironment:CODEX_ELECTRON_USER_DATA_PATH' "$PLIST")" = "$ELECTRON_USER_DATA_PATH" ] || die "CODEX_ELECTRON_USER_DATA_PATH validation failed"
[ -x "$STAGE_APP/Contents/MacOS/ChatGPT.real" ] || die "real ChatGPT executable is missing"
codesign --verify --strict "$STAGE_APP/Contents/MacOS/ChatGPT.real"
codesign --verify --deep --strict "$STAGE_APP"

backup_path=""
if [ -e "$OUTPUT_APP" ]; then
  timestamp="$(date '+%Y%m%d-%H%M%S')"
  backup_path="$OUTPUT_APP.backup-$timestamp"
  [ ! -e "$backup_path" ] || die "backup path already exists: $backup_path"
  log "moving the previous destination to $backup_path"
  mv "$OUTPUT_APP" "$backup_path"
  if ! mv "$STAGE_APP" "$OUTPUT_APP"; then
    mv "$backup_path" "$OUTPUT_APP" || true
    die "failed to publish the new app; attempted to restore the previous destination"
  fi
else
  mv "$STAGE_APP" "$OUTPUT_APP"
fi

if ! (xattr -crs "$OUTPUT_APP" && codesign --verify --deep --strict "$OUTPUT_APP"); then
  failed_path="$OUTPUT_APP.failed-$(date '+%Y%m%d-%H%M%S')"
  mv "$OUTPUT_APP" "$failed_path" || true
  if [ -n "$backup_path" ] && [ -e "$backup_path" ]; then
    mv "$backup_path" "$OUTPUT_APP" || true
  fi
  die "published app failed validation; failed build preserved at $failed_path"
fi

log "build complete; the app was not launched"
printf 'Output:          %s\n' "$OUTPUT_APP"
printf 'Source version:  %s (build %s)\n' "$source_version" "$source_build"
printf 'Codex SHA-256:   %s\n' "$codex_hash"
printf 'Host SHA-256:    %s\n' "$host_hash"
printf 'ASAR SHA-256:    %s\n' "$stage_asar_hash"
if [ -n "$backup_path" ]; then
  printf 'Previous copy:   %s\n' "$backup_path"
fi
