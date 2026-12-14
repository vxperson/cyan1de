# cyan1de package store

A Quickshell package store for the Arch repositories, the AUR and Flathub.
The UI is QML; all package work happens in `backend/store.py`, which answers
JSON requests and streams JSON lines for long-running actions.

Open it with **Super + Shift + P**, the launcher's **store** button, or the
**cyan1de Store** desktop entry.

## Sources

| Source | Backend |
| --- | --- |
| `core`, `extra`, `multilib` | `pacman` databases (via `pacman -Sl`, `expac` when available) |
| `aur` | AUR RPC v5, built with `yay`/`paru` or `git` + `makepkg` |
| `flathub` | Flathub v2 API and `flatpak` |

Repositories are read from `/etc/pacman.conf`; disabled or unsynced
repositories are reported in **Settings → Repository health**, and disabled
`multilib` includes the exact plumbing needed to enable it.

## Files

- `shell.qml` — the window, search, views, detail drawer, console and dialogs.
- `backend/store.py` — detection, search, listing, details, actions, caching.
- `Theme.qml` — colors, fonts, motion and source labels.
- `JsonCall.qml` — one-shot JSON request process (list/detail commands).
- `AppCard.qml`, `AppIcon.qml`, `SourceBadge.qml`, `FilterChip.qml` — list UI.
- `SkeletonCard.qml`, `Shimmer.qml`, `Spinner.qml` — loading animations.
- `DetailPanel.qml` — package detail drawer.
- `ConsolePanel.qml` — streamed action log and progress.
- `StoreButton.qml`, `NavItem.qml`, `SettingToggle.qml`, `SettingChoice.qml`,
  `Toast.qml` — controls and feedback.
- `toggle.sh` — starts the `store` Quickshell session and toggles the surface.
- `askpass.sh` — sudo askpass helper for password-mode elevation.
- `shared/` — liquid-glass `GlassSurface.qml`, `DesktopBackdrop.qml` and the
  compiled `liquidglass.frag.qsb` shader, mirrored from the parent config so
  the store is self-contained.

## Backend commands

```sh
python3 backend/store.py detect                 # tools, repos, settings
python3 backend/store.py popular                # featured packages
python3 backend/store.py search <query>         # ranked multi-source search
python3 backend/store.py info <source> <id>     # full metadata
python3 backend/store.py installed              # installed + updates
python3 backend/store.py updates                # available updates
python3 backend/store.py install <source> <id>  # streamed JSON lines
python3 backend/store.py update <source> <id>
python3 backend/store.py remove <source> <id>
python3 backend/store.py refresh <pacman|flathub>
python3 backend/store.py add-flathub
python3 backend/store.py cache-icons             # reads JSON on stdin
python3 backend/store.py save-settings <json>
```

Action commands print one JSON object per line: `log`, `progress`, `done`
and `error` events. The UI appends logs, animates progress, and reports the
final exit code.

## Elevation

1. `sudo -n` when passwordless sudo works.
2. `pkexec` when a polkit authentication agent is running.
3. `sudo -A` with `askpass.sh` in password mode.

In password mode the UI asks once per session and writes the secret to a
private temporary file (mode `0600`) referenced through
`CYAN1DE_STORE_ASKPASS_FILE`; it never appears in argv.

## Caching and settings

- Cache root: `$XDG_CACHE_HOME/cyan1de/store`, defaulting to
  `~/.cache/cyan1de/store` (icons, screenshots, HTTP responses).
- Settings: `~/.config/quickshell/store/settings.json`. Legacy
  `sources.pacman` / `sources.flatpak` keys are migrated on load.

## Dependencies

Required: `quickshell`, `python`, `pacman`, `xdg-utils`.

Optional: `flatpak` (Flathub), `yay`/`paru` (AUR helpers), `git` +
`base-devel` (makepkg fallback), `pkexec` or `sudo` (elevation).

## Testing

```sh
python3 -m py_compile backend/store.py
python3 backend/store.py search firefox | head
qs -c store            # loads the configuration
qs ipc -c store call store toggle
```
