# LunaDesk

Remote desktop for PCs managed by Luna MDM. It is [RustDesk](https://github.com/rustdesk/rustdesk)
with a small set of changes, built in two flavors from the same code:

| Flavor | App name | Shown as |
|---|---|---|
| `luna` | `LunaDesk` | LunaDesk |
| `leopards` | `LeopardsRemote` | Leopards Remote |

This repository holds only the changes: patches, icons and the build workflow. The build checks
out the upstream tag named in [`UPSTREAM`](UPSTREAM) and applies them.

## What changes compared to RustDesk

- **Its own identity.** The app name is compiled in. RustDesk derives the Windows service,
  the install directory, the config directory, the IPC pipe and the URI scheme from that name,
  so this build and a RustDesk on the same machine do not share anything.
- **One server, compiled in, under two DNS names.** Rendezvous server, relay and public key are
  constants and are locked: the config file, the settings UI, the command line, a `custom.txt`
  next to the executable and the executable's file name cannot change them.
  The two names (`remote.lunacore.com.br` and `mdm2.lunacore.com.br`) are the same service
  with the same key. The installed service registers through both and each name retries on its
  own, a connecting client falls back to the second name when the first cannot be reached, and
  the relay used is the one beside the name the session was set up through. Losing one name
  therefore needs no reinstall. Both names must reach the same `hbbs`: two independent servers
  do not share who is online.
- **Its own id.** RustDesk derives the id from the network card's MAC, so every RustDesk-based
  client on a machine gets the same number. This build mixes the app name into it: the id
  stays the same across reinstalls but differs from RustDesk's and between the two flavors.
- **No self-update.** RustDesk's updater would install the official release over this build.
  `allow-auto-update` is locked to `N`; new versions come through the MDM agent's package.
- **Settings that could repoint or stop a managed client are hidden**: network, server, proxy,
  security, "stop service", change ID. The permanent password is still set from the command line
  (`--password`, as administrator), which is how the MDM agent manages it.
- **No self-update from RustDesk.** Upstream already skips its update check when the app name
  is not "RustDesk".
- **Its own look.** A dark theme in the flavor's colors is the default (`THEME_*` in
  `flavors/<flavor>.env`, turned into `flutter/lib/brand.dart` by `apply.sh`), with the
  display name in window titles, the tray, the About page and translated texts. The home page
  is a single "connect to a computer" card with the recent list below (no LAN discovery,
  address book or account login: there is no account server). The session toolbar and the
  window shown on the accessed PC use the brand gradient, and that window says who is in
  control and offers a red "Encerrar acesso". Upstream minimizes that window a few seconds
  after a connection is authorized; here it stays up while anyone is connected (the person at
  the PC can still minimize it).
- **No white windows.** On machines without a GPU (software rendering) a Flutter window could
  stay white until resized: after being shown, maximized or restored, or when it was drawn while
  the monitor was off. The Windows runner resizes the Flutter view by 1 px and back a few times
  after each of those events (also display wake-up and session unlock), for the main window,
  the connection manager and the session windows. See `flutter/windows/runner/luna_repaint.h`
  in `patches/rustdesk-0007-*`. The Dart startup trace and errors go to
  `%APPDATA%\<AppName>\log\flutter-error.log`, and the runner adds a line there each time it
  does this.
- **Not included:** upstream's remote printer driver (it installs a device named after RustDesk).

The exact changes are the files in [`patches/`](patches) and the substitutions in
[`scripts/apply.sh`](scripts/apply.sh).

## Build

Run the **Build Windows** workflow. Each flavor produces `<AppName>.exe` and
`<AppName>.exe.sha256`. The executable is self-extracting: run it to use it as a portable client,
or `<AppName>.exe --silent-install` (as administrator) to install the service.

Builds are unsigned until a public code-signing certificate is configured (`SIGN_PFX_BASE64`,
`SIGN_PFX_PASSWORD` secrets). Windows SmartScreen warns on unsigned downloads.

## Changing something

    scripts/check.sh                 # clones the pinned tag and proves every flavor applies
    scripts/check.sh ~/src/rustdesk  # same, against a checkout you already have

To edit a patch: check out the pinned tag, run `scripts/apply.sh <flavor> <checkout>`, change the
code, and re-export with `git diff` (`patches/rustdesk-*` from the main tree, `patches/hbb_common-*`
from `libs/hbb_common`). To change icons, replace `branding/src/<flavor>.png` and run
`python3 scripts/make-icons.py [flavor]` (needs Pillow and numpy). `branding/src/luna.png` is the
neon crescent ("Neon Blue-Violet Crescent Moon"); LunaDesk's app icon puts it on a dark tile with
a cursor arrow, its tray icon is the crescent alone.

To move to a new RustDesk release, bump `UPSTREAM` and the tool versions at the top of the
workflow (copy them from upstream's `flutter-build.yml` at that tag), then run `scripts/check.sh`.

## License

AGPL-3.0, the same as RustDesk. See [LICENSE](LICENSE). RustDesk is copyright of its authors;
this repository is not affiliated with or endorsed by them.
