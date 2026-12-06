#!/usr/bin/env bash
# Turns a clean RustDesk checkout into one LunaDesk flavor: applies the patches, sets the
# Windows version-info strings and copies the flavor's icons.
#
#   scripts/apply.sh <flavor> <rustdesk-checkout>
#
# The checkout must be the tag named in UPSTREAM, with submodules, and unmodified.
set -euo pipefail

flavor="${1:?usage: apply.sh <flavor> <rustdesk-checkout>}"
src="$(cd "${2:?usage: apply.sh <flavor> <rustdesk-checkout>}" && pwd)"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

env_file="$here/flavors/$flavor.env"
brand="$here/branding/$flavor"
[ -f "$env_file" ] || { echo "unknown flavor: $flavor" >&2; exit 2; }
# shellcheck disable=SC1090
. "$env_file"

# 1. Patches. rustdesk-* go on the main tree, hbb_common-* on the submodule.
for p in "$here"/patches/rustdesk-*.patch; do
  git -C "$src" apply --whitespace=nowarn "$p"
done
for p in "$here"/patches/hbb_common-*.patch; do
  git -C "$src/libs/hbb_common" apply --whitespace=nowarn "$p"
done

# 2. Version-info strings Windows shows for the executable. Upstream's copyright line stays.
#    Every substitution must hit, or upstream moved the line and this script needs a look.
subst() { # subst <file> <exact old text> <new text>
  local file="$1" old="$2" new="$3"
  grep -qF -- "$old" "$file" || { echo "apply.sh: '$old' not found in $file" >&2; exit 1; }
  OLD="$old" NEW="$new" perl -0pi -e 's/\Q$ENV{OLD}\E/$ENV{NEW}/g' "$file"
}
rc="$src/flutter/windows/runner/Runner.rc"
subst "$rc" 'VALUE "CompanyName", "Purslane Tech Pte. Ltd."' "VALUE \"CompanyName\", \"$COMPANY\""
subst "$rc" 'VALUE "FileDescription", "RustDesk Remote Desktop"' "VALUE \"FileDescription\", \"$DISPLAY_NAME\""
subst "$rc" 'VALUE "InternalName", "rustdesk"' "VALUE \"InternalName\", \"$APP_NAME\""
subst "$rc" 'VALUE "OriginalFilename", "rustdesk.exe"' "VALUE \"OriginalFilename\", \"$APP_NAME.exe\""
subst "$rc" 'VALUE "ProductName", "RustDesk"' "VALUE \"ProductName\", \"$DISPLAY_NAME\""
for toml in "$src/Cargo.toml" "$src/libs/portable/Cargo.toml"; do
  subst "$toml" 'ProductName = "RustDesk"' "ProductName = \"$DISPLAY_NAME\""
  subst "$toml" 'FileDescription = "RustDesk Remote Desktop"' "FileDescription = \"$DISPLAY_NAME\""
  subst "$toml" 'OriginalFilename = "rustdesk.exe"' "OriginalFilename = \"$APP_NAME.exe\""
done

# 3. Icons. flutter/assets/icon.png and logo.png are optional upstream; the app prefers them
#    over the bundled SVGs when present.
cp "$brand/icon.ico"      "$src/res/icon.ico"
cp "$brand/icon.ico"      "$src/flutter/windows/runner/resources/app_icon.ico"
cp "$brand/tray-icon.ico" "$src/res/tray-icon.ico"
cp "$brand/icon.png"      "$src/res/icon.png"
cp "$brand/icon.png"      "$src/flutter/assets/icon.png"
cp "$brand/logo.png"      "$src/flutter/assets/logo.png"
cp "$brand/32x32.png"     "$src/res/32x32.png"
cp "$brand/64x64.png"     "$src/res/64x64.png"
cp "$brand/128x128.png"   "$src/res/128x128.png"
cp "$brand/128x128@2x.png" "$src/res/128x128@2x.png"

echo "applied flavor '$flavor' ($APP_NAME / $DISPLAY_NAME) to $src"
