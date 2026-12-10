#!/usr/bin/env bash
# Proves the patches still fit the pinned upstream, for every flavor, without building.
# Run it after editing a patch and after bumping UPSTREAM.
#
#   scripts/check.sh [existing-clean-checkout]
#
# With no argument it clones the pinned tag into a temp dir (slow: ~1 GB with submodules).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
. "$here/UPSTREAM"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

if [ -n "${1:-}" ]; then
  base="$(cd "$1" && pwd)"
else
  base="$work/base"
  git clone -q --depth 1 --branch "$RUSTDESK_TAG" --recurse-submodules --shallow-submodules \
    "$RUSTDESK_REPO" "$base"
fi

got="$(git -C "$base/libs/hbb_common" rev-parse HEAD)"
[ "$got" = "$HBB_COMMON_COMMIT" ] || {
  echo "FAIL: hbb_common is at $got, UPSTREAM pins $HBB_COMMON_COMMIT" >&2; exit 1; }

fail=0
for env_file in "$here"/flavors/*.env; do
  flavor="$(basename "$env_file" .env)"
  tree="$work/$flavor"
  # A pristine copy of the tracked files only, so a dirty base cannot hide a bad patch.
  mkdir -p "$tree"
  git -C "$base" archive HEAD | tar -x -C "$tree"
  mkdir -p "$tree/libs/hbb_common"
  git -C "$base/libs/hbb_common" archive HEAD | tar -x -C "$tree/libs/hbb_common"
  git -C "$tree" init -q && git -C "$tree/libs/hbb_common" init -q

  if ! bash "$here/scripts/apply.sh" "$flavor" "$tree" >/dev/null; then
    echo "FAIL [$flavor]: apply.sh failed" >&2; fail=1; continue
  fi
  # shellcheck disable=SC1090
  . "$env_file"
  cfg="$tree/libs/hbb_common/src/config.rs"
  check() { # check <description> <grep args...>
    local what="$1"; shift
    if grep -q "$@"; then echo "ok   [$flavor] $what"; else echo "FAIL [$flavor] $what" >&2; fail=1; fi
  }
  absent() {
    local what="$1"; shift
    if grep -q "$@"; then echo "FAIL [$flavor] $what" >&2; fail=1; else echo "ok   [$flavor] $what"; fi
  }
  absent "app name no longer defaults to RustDesk" 'RwLock::new("RustDesk".to_owned())' "$cfg"
  absent "public RustDesk server is gone"          'rs-ny.rustdesk.com' "$cfg"
  check  "server is compiled in"                   'BUILD_RENDEZVOUS_SERVER: &str = "remote.lunacore.com.br"' "$cfg"
  check  "fallback server name is compiled in"     'BUILD_FALLBACK_RENDEZVOUS_SERVER: &str = "mdm2.lunacore.com.br"' "$cfg"
  check  "both names are in the server list"       '&\[BUILD_RENDEZVOUS_SERVER, BUILD_FALLBACK_RENDEZVOUS_SERVER\]' "$cfg"
  check  "one name failing keeps the other up"     'let independent = servers.len() > 1' "$tree/src/rendezvous_mediator.rs"
  check  "id differs from RustDesk on the same machine" 'id ^= app_name_hash();' "$cfg"
  check  "auto-update to official RustDesk is off"  '("allow-auto-update", "N")' "$cfg"
  check  "server options are locked"               'OVERWRITE_SETTINGS.*compiled_overwrite_settings' "$cfg"
  check  "settings pages are hidden"               'BUILTIN_SETTINGS.*compiled_builtin_settings' "$cfg"
  check  "custom.txt is ignored"                   'A custom.txt next to the executable is ignored' "$tree/src/common.rs"
  check  "exe file name cannot pick the server"    'bail!("server is compiled in")' "$tree/src/platform/windows.rs"
  check  "About links to the source"               'github.com/rokl4nd3r/lunadesk' "$tree/flutter/lib/desktop/pages/desktop_setting_page.dart"
  check  "brand constants are generated"           -F "kBrandDisplayName = '$DISPLAY_NAME'" "$tree/flutter/lib/brand.dart"
  check  "theme accent comes from the flavor"      -F "kBrandAccent = Color(0xFF${THEME_ACCENT^^})" "$tree/flutter/lib/brand.dart"
  check  "dark theme is the default"               '("theme", "dark")' "$cfg"
  check  "MyTheme uses the brand accent"           'static const Color accent = kBrandAccent;' "$tree/flutter/lib/common.dart"
  absent "tab bar title no longer says RustDesk"   '"RustDesk",' "$tree/flutter/lib/desktop/widgets/tabbar_widget.dart"
  check  "tray and texts use the display name"     'crate::get_display_name()' "$tree/src/tray.rs"
  check  "connection manager says who is in control" 'está vendo e controlando este computador' "$tree/flutter/lib/desktop/pages/server_page.dart"
  check  "Dart errors are logged to a file"        'flutter-error.log' "$tree/flutter/lib/main.dart"
  check  "main window has the repaint guard"        'luna_repaint::Attach(flutter_controller_.get()' "$tree/flutter/windows/runner/flutter_window.cpp"
  check  "sub-windows have the repaint guard"       'luna_repaint::Attach(flutter_view_controller' "$tree/flutter/windows/runner/flutter_window.cpp"
  check  "repaint guard is compiled"                '"luna_repaint.cpp"' "$tree/flutter/windows/runner/CMakeLists.txt"
  absent "connection manager is not auto-minimized" 'if (!hideCm) windowManager.minimize();' "$tree/flutter/lib/models/server_model.dart"
  check  "session toolbar ends in red"             'static const Color redColor = kBrandDanger;' "$tree/flutter/lib/desktop/widgets/remote_toolbar.dart"
  check  "exe product name is $DISPLAY_NAME"       -F "VALUE \"ProductName\", \"$DISPLAY_NAME\"" "$tree/flutter/windows/runner/Runner.rc"
  check  "exe original name is $APP_NAME.exe"      -F "OriginalFilename = \"$APP_NAME.exe\"" "$tree/Cargo.toml"
  if cmp -s "$here/branding/$flavor/icon.ico" "$tree/flutter/windows/runner/resources/app_icon.ico"; then
    echo "ok   [$flavor] icon replaced"
  else
    echo "FAIL [$flavor] icon not replaced" >&2; fail=1
  fi
done

[ "$fail" = 0 ] && echo "all flavors apply cleanly" || { echo "check failed" >&2; exit 1; }
