#!/usr/bin/env bash
# Packages a built .app into a compressed .dmg plus its .sha256.
#
#   scripts/build-dmg.sh <App.app> [output.dmg] [volume-name]
#
# output.dmg   default: ./<App>-<CFBundleShortVersionString>-<arch>.dmg
# volume-name  default: CoCo
#
# The script does not sign: sign the .app first.
#
# Optional window design, read from packaging/dmg/ (override: DMG_ASSETS_DIR):
#   apply-layout.applescript  run as: osascript <file> <mounted volume name> <App.app>
#   layout.env                shell KEY=VALUE, exported to the AppleScript's environment
#   background.tiff           or background.png + background@2x.png, or background@2x.png.
#                             Always staged in the volume as .background/background.tiff
# Without apply-layout.applescript, or if Finder does not answer, the DMG still has the
# app and the /Applications link, with Finder's default layout.
# DMG_SKIP_LAYOUT=1 skips Finder; DMG_LAYOUT_TIMEOUT sets the seconds per attempt (60).
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }
log() { printf 'dmg [%s]: %s\n' "$(date -u +%H:%M:%S)" "$*" >&2; }
warn() {
  if [[ -n ${GITHUB_ACTIONS:-} ]]; then echo "::warning::$*"; else echo "warning: $*" >&2; fi
}

# Captures noisy stdout/stderr on success and prints it on stderr if the command fails.
run_logged() {
  local out_file status=0
  out_file=$(mktemp "$work/cmd.XXXXXX")
  if "$@" >"$out_file" 2>&1; then
    rm -f "$out_file"
    return 0
  else
    status=$?
  fi
  cat "$out_file" >&2
  rm -f "$out_file"
  return "$status"
}

# hdiutil fails now and then with "Resource busy", above all on CI runners.
retry() {
  local attempt status=0 label="$*"
  [[ $1 == run_logged ]] && label="${*:2}"
  for attempt in 1 2 3 4; do
    if "$@"; then return 0; else status=$?; fi
    warn "attempt $attempt/5 failed (exit $status): $label"
    sleep $((attempt * 2))
  done
  if "$@"; then return 0; else status=$?; fi
  echo "error: attempt 5/5 failed (exit $status): $label" >&2
  return "$status"
}

[[ $# -ge 1 && $# -le 3 && $1 != -h && $1 != --help ]] ||
  die "usage: $0 <App.app> [output.dmg] [volume-name]"

app=${1%/}
[[ -d $app && -f $app/Contents/Info.plist ]] || die "not an app bundle: $app"
app_name=$(basename "$app")
volume=${3:-CoCo}
assets=${DMG_ASSETS_DIR:-$(cd "$(dirname "$0")/.." && pwd)/packaging/dmg}

plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Contents/Info.plist"; }

out=${2:-}
if [[ -z $out ]]; then
  archs=$(lipo -archs "$app/Contents/MacOS/$(plist CFBundleExecutable)")
  [[ $archs == *" "* ]] && archs=universal
  out=${app_name%.app}-$(plist CFBundleShortVersionString)-$archs.dmg
fi
[[ $out == *.dmg ]] || die "output must end in .dmg: $out"
mkdir -p "$(dirname "$out")"
out=$(cd "$(dirname "$out")" && pwd)/$(basename "$out")

work=$(mktemp -d "${TMPDIR:-/tmp}/coco-dmg.XXXXXX")
mount_point=

detach() {
  [[ -n $mount_point ]] || return 0
  log "detaching $mount_point"
  if ! retry run_logged hdiutil detach "$mount_point"; then
    warn "normal detach failed; forcing detach of $mount_point"
    run_logged hdiutil detach "$mount_point" -force
  fi
  mount_point=
}
cleanup() {
  detach || warn "could not detach $mount_point"
  rm -rf "$work"
}
trap cleanup EXIT

log "staging $app_name"
stage=$work/stage
mkdir "$stage"
ditto "$app" "$stage/$app_name"
ln -s /Applications "$stage/Applications"

script=$assets/apply-layout.applescript
layout=false
if [[ -f $script && ${DMG_SKIP_LAYOUT:-0} != 1 ]]; then
  if pgrep -qx Finder; then layout=true; else warn "Finder is not running: default layout"; fi
fi

if [[ $layout == false ]]; then
  log "creating compressed DMG (default layout)"
  retry run_logged hdiutil create -ov -volname "$volume" -fs HFS+ -format UDZO \
    -srcfolder "$stage" "$out"
else
  background=
  if [[ -f $assets/background.tiff ]]; then
    background=$assets/background.tiff
  elif [[ -f $assets/background@2x.png ]]; then
    background=$work/background.tiff
    if [[ -f $assets/background.png ]]; then
      tiffutil -cathidpicheck "$assets/background.png" "$assets/background@2x.png" \
        -out "$background"
    else
      # 144 dpi makes Finder draw the 2x image at half its pixel size.
      sips -s format tiff -s dpiWidth 144 -s dpiHeight 144 "$assets/background@2x.png" \
        --out "$background" >/dev/null
    fi
  fi
  if [[ -n $background ]]; then
    mkdir "$stage/.background"
    cp "$background" "$stage/.background/background.tiff"
  fi

  # 20 MB of headroom for Finder's .DS_Store and the filesystem itself.
  size_kb=$(($(du -sk "$stage" | cut -f1) + 20480))
  log "creating read-write DMG (${size_kb}k)"
  retry run_logged hdiutil create -ov -volname "$volume" -fs HFS+ -format UDRW \
    -size "${size_kb}k" -srcfolder "$stage" "$work/rw.dmg"
  # The mount point can differ from the volume name ("CoCo 1") if one is mounted already.
  log "attaching read-write DMG"
  attached=$(retry hdiutil attach -readwrite -noverify -noautoopen "$work/rw.dmg")
  mount_point=$(printf '%s\n' "$attached" | awk -F'\t' '/\/Volumes\//{print $NF}')
  [[ -d $mount_point ]] || die "could not find the mount point"

  log "applying Finder layout on $mount_point"
  applied=false
  for attempt in 1 2 3; do
    # The subshell keeps layout.env away from this script's variables. perl's alarm
    # survives exec and is the timeout, since macOS ships no `timeout` command.
    if (
      if [[ -f $assets/layout.env ]]; then
        set -a
        # shellcheck disable=SC1091
        . "$assets/layout.env"
        set +a
      fi
      exec perl -e 'alarm shift; exec @ARGV or die' "${DMG_LAYOUT_TIMEOUT:-60}" \
        osascript "$script" "$(basename "$mount_point")" "$app_name"
    ); then
      applied=true
      break
    fi
    warn "Finder layout attempt $attempt failed"
    sleep $((attempt * 3))
  done
  [[ $applied == true ]] || warn "Finder layout not applied: the DMG keeps the default one"

  log "syncing and waiting before detach"
  sync
  sleep 2
  detach
  log "converting to compressed DMG"
  retry run_logged hdiutil convert "$work/rw.dmg" -ov -format UDZO -o "$out"
fi

log "verifying DMG"
run_logged hdiutil verify "$out"
log "writing SHA-256 checksum"
(cd "$(dirname "$out")" && shasum -a 256 "$(basename "$out")" >"$(basename "$out").sha256")
echo "$out"
