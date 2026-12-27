# cyan1de

A clean and portable **Hyprland + Quickshell** desktop configuration for Arch-based systems. It ships with floating pill panels, a full graphical settings app, a launcher, emoji picker, notification history, a compact OSD, lockscreen, a package store, and sensible default applications.

The shipped defaults use JetBrainsMono Nerd Font, a dark surface palette, and a blue-to-teal window-border gradient. Quickshell can draw its own liquid glass for the bar, launcher, settings and store, or fall back to solid surfaces when the effect is off.

![cyan1de desktop with the default applications](demopics/default_apps.png)

*The default desktop with the shipped panel and applications.*

---

## Highlights

- Floating **pills**, continuous **unified**, or edge-reveal **island** panel modes
- Panel on **top / bottom / left / right**, on **all displays** or one selected monitor
- Ten workspaces, scratchpad, floating-window controls, and per-monitor fullscreen bar hiding
- Discord activity for the running game, including Steam, Proton, Wine and games Discord cannot identify on its own
- Centered clock, system tray, Bluetooth, network, volume, brightness, battery, and power controls
- On left/right bars, the clock stacks the date and time and the unread notification badge floats just above the calendar element
- Software-brightness monitors dim the panel, topbar popups, other popups and cursor without affecting DDC-controlled displays
- Calendar popup with media controls and notification history
- Notification banners with hover pause, history, low-battery warnings, and configurable placement
- Single-line OSD for volume, brightness, keyboard brightness, and night light
- App launcher with application, file, calculator, and web-search actions
- cyan1de Store: a regular desktop window app for pacman, AUR and Flathub with Browse, Installed, Updates and Settings views; when the window is narrow the sidebar collapses behind a hamburger menu button in the header
- Custom cyan1de app icons for Files, Calculator, Processes, Store, Settings and the cyan1de logo, installed into the hicolor icon theme and shown in desktop entries, the launcher and app headers (the app icons stay the same in both UI styles)
- Default mode uses crisp pixel-art interface icons throughout the topbar, popups, launcher, Settings, Store, Files, Calculator, Welcome and lockscreen, paired with JetBrains Mono Nerd Font; M3 Expressive keeps the smooth Nerd/Material icons and uses Google Sans
- cyan1de Welcome desktop entry for the launcher, and a full-row tinted backplate with accent border across every cyan1de native app entry in the launcher to mark them
- cyan1de Files: an all-in-one explorer with sidebar places/bookmarks/drives/trash, grid and list views, breadcrumbs, search, copy/cut/paste, trash, compress/extract, drag-and-drop, a right-side details pane, and a file viewer that opens over the bottom half of the central file area with a transport/zoom/open/close controller
- cyan1de Calculator: a regular desktop calculator with keyboard support and a toggleable Scientific keypad (trig/inverse/log/roots/powers/constants/parentheses/factorial/percent, DEG/RAD); launch from the app launcher or `Super + C`
- cyan1de Processes: a task manager with CPU, memory and load meters, search, sortable columns, a details pane and End / Suspend / Resume / Force kill; launch from the app launcher or `Ctrl + Shift + Escape`
- Lockscreen with a crash watchdog, optional fingerprint recognition that accepts any enrolled finger, a **Fingerprint for sudo** toggle that writes a managed `pam_fprintd` block to `/etc/pam.d/sudo`, a **Fingerprint for polkit** toggle that writes a managed `/etc/pam.d/polkit-1` override with password fallback, and Settings → Lockscreen fingerprint enrollment/removal via fprintd (clickable two-hand picker with an in-app password prompt and scan progress; unreadable, busy or unauthorized readers fall back to the password prompt)
- Graphical settings app that rewrites the managed Hyprland Lua files
- Quickshell liquid glass for the bar, launcher, settings and store, with a solid fallback; Hyprland and Alacritty blur remain configurable
- Material 3 Expressive style with tonal surfaces, a DarkShadow-inspired shape library, rolling expressive clocks, wavy progress bars and ring loaders, state-layer buttons and chips, morphing slider handles, spring motion, plus a system-wide Font Switcher with `.ttf`/`.otf` drag-and-drop
- Style-aware fonts: Default loads JetBrains Mono Nerd Font, M3 Expressive loads Google Sans; Google Sans fonts are bundled with the installer and installed alongside JetBrains Mono Nerd Font
- Low-latency Quickshell UI sound effects for buttons, typing, sliders, toggles, applets, top-bar popups, notifications and workspace/lock transitions, with enable and volume controls
- Low-memory Quickshell runtime: each cyan1de app and the topbar launch through `config/quickshell/shared/qs-run.sh`, which uses Qt Quick's software scene graph for the non-video apps (falling back to OpenGL while liquid glass is enabled or for cyan1de Files, whose QtMultimedia `VideoOutput` cannot paint frames with the software scene graph), avoiding the ~350 MB NVIDIA/LLVM/Mesa driver stack per process elsewhere; UI sounds are played via `pw-play` instead of loading QtMultimedia into every process (Files loads QtMultimedia only when an audio/video file is actually opened), action popups and Store panels load on demand, and large wallpapers are pre-scaled per output into `~/.cache/cyan1de/wallpapers`

---

## Requirements

cyan1de targets **Arch Linux** or a derivative because `cyanctl` installs packages with `pacman` and updates itself from an Arch package. It uses `sudo` for privileged operations, `systemctl` for optional service setup, and `xdg-mime` (from `xdg-utils`) for default applications.

`cyanctl install` handles packages such as:

- `hyprland`, `quickshell`, `alacritty`
- `qt6-multimedia`, `qt6-multimedia-ffmpeg` for Quickshell UI sound effects
- `firefox` (file management, PDF/image viewing and basic text editing are handled by cyan1de Files)
- `xdg-desktop-portal-hyprland`, `xdg-desktop-portal-gtk`
- `hyprpolkitagent`, `pavucontrol`
- `brightnessctl`, `ddcutil`, `hyprsunset`, `hypridle`
- `playerctl`, `power-profiles-daemon`, `fprintd`
- `bluez`, `bluez-utils`, `networkmanager`
- `pipewire`, `wireplumber`
- `qt6ct`, `adw-gtk-theme`
- `ttf-jetbrains-mono-nerd`, `noto-fonts-emoji` (the installer also installs the bundled Google Sans family into `~/.local/share/fonts/cyan1de/google-sans` and refreshes the font cache)
- `python`, `xdg-utils`, `ripgrep`, `wl-clipboard`
- `hyprpicker`, `wf-recorder`, `ffmpeg`
- `flatpak`, `base-devel`, `git` for the package store
- `udisks2` and `libnotify` for mounting drives in Files and the device notifications
- `fontconfig` (`fc-list`, `fc-cache`, `fc-scan`) and `python` for the Font Switcher and style font loading

You can decline package installation with `--no-packages` (or answer `n` to the prompt) and install them yourself.

---

## Installation

`cyanctl` is the installer and manager for cyan1de. The Arch package installs one binary, `/usr/bin/cyanctl`, with the configuration embedded; installing or repairing the dotfiles does not need a git checkout.

### Install from the AUR

[`cyanctl`](https://aur.archlinux.org/packages/cyanctl) is on the AUR. With an AUR helper such as `paru` or `yay`:

```bash
paru -S cyanctl
cyanctl install
```

### Install from a release package

Download the latest `cyanctl-*.pkg.tar.zst` package and its `.sha256` file from the [GitHub releases](https://github.com/vxperson/cyan1de/releases), then run:

```bash
cd ~/Downloads
sha256sum -c cyanctl-0.4.30-1-x86_64.pkg.tar.zst.sha256
sudo pacman -U ./cyanctl-0.4.30-1-x86_64.pkg.tar.zst
cyanctl install
```

`cyanctl install` asks whether to install the required packages with `pacman` (use `--packages` or `--no-packages` to choose non-interactively). It:

1. Optionally installs the required packages, sets default apps only when their desktop files are present, and best-effort enables `fprintd.service`, `bluetooth.service`, `power-profiles-daemon.service`, and `NetworkManager.service`, plus the PipeWire user units.
2. Backs up existing `~/.config/hypr` and `~/.config/quickshell` directories with a timestamp (`.bak.YYYYMMDDHHMMSS`).
3. Copies the embedded `hypr`, `quickshell`, `fonts`, `icons`, `applications` and `dbus` files into their home-directory locations, including the bundled Google Sans fonts under `~/.local/share/fonts/cyan1de/google-sans`, and runs `fc-cache -f` so both style fonts are immediately available.
4. Makes all shipped Quickshell helper scripts executable.

After installation, reload Hyprland or log out and back in.

To install the configuration from an older version, pass its commit ID:

```bash
cyanctl install --no-packages --commit 0c28e59
```

`--commit` downloads the GitHub source archive for that commit, validates and extracts its `config/` tree, backs up the existing `~/.config/hypr` and `~/.config/quickshell`, and installs that commit's files with the same symlink and executable-script handling as the embedded configuration. `cyanctl repair` or `cyanctl update` later restores the configuration embedded in the installed `cyanctl` package.

### Build from source

```bash
git clone https://github.com/vxperson/cyan1de
cd cyan1de
makepkg -si
cyanctl install
```

`makepkg` builds the `cyanctl` package from tag `v<version>` of this repository; the binary embeds the `config/` tree, so the checkout is not needed after installation.

### Managing cyan1de

| Command | What it does |
| --- | --- |
| `cyanctl install [--packages\|--no-packages] [--yes] [--commit <commit ID>]` | Install the dotfiles, backing up existing config directories. Prompts before installing packages unless a flag is given. With `--commit`, downloads and installs the configuration from that GitHub commit instead of the embedded one. |
| `cyanctl update [--check] [--force] [--no-config]` | Fetch the latest GitHub release, download its `.pkg.tar.zst` asset, verify a published checksum, install it with `pacman -U`, then refresh the installed dotfiles without touching user settings. `--check` only reports. |
| `cyanctl repair [--dry-run] [--no-packages]` | Verify the installation and restore missing or changed program files while preserving user settings (`settings.json`, Hyprland files, `game-presence.conf`). It also migrates legacy Quickshell app daemon entries out of `autostart.lua` so Hyprland only launches the topbar, first-run welcome, and lockscreen. Installs missing `quickshell`/`qt6-multimedia` packages required by the UI unless `--no-packages` is passed. |
| `cyanctl backup [FILE] [--force]` | Save all cyan1de settings to a `.cyanset` file (defaults to `cyan1de-<timestamp>.cyanset` in the current directory). |
| `cyanctl import FILE` | Restore all cyan1de settings from a `.cyanset` backup. `restore` is an alias for `import`. |
| `cyanctl remove [--packages\|--no-packages] [--yes] [--dry-run]` | Remove the installed dotfiles. Optionally also removes the cyan1de packages with `pacman -Rns` after a prompt. |
| `cyanctl setup-autologin` | Configure passwordless autologin on tty1 for the current user with a systemd `getty@tty1` drop-in, and add a guarded `exec start-hyprland` block to the detected login shell's startup file (bash, zsh, fish, sh/dash/ksh). |

`cyanctl backup` captures the Quickshell settings, themes, store and Discord game-presence settings, calendar/timetable events, emoji data, notification/welcome/state files, the whole `~/.config/hypr` tree, Alacritty and Qt6CT configs, the custom GTK themes, Fontconfig/GTK settings, and the cyan1de-managed Firefox profile files. Each file is checksummed inside the `.cyanset` archive and paths are validated on import.

`cyanctl update` requires a published GitHub release with a `*.pkg.tar.zst` asset. Use `--check` to compare versions without installing anything. After updating, it runs `cyanctl repair`, which also installs missing `quickshell` and `qt6-multimedia` packages so the Quickshell components and UI sound effects can start.

`cyanctl setup-autologin` writes `/etc/systemd/system/getty@tty1.service.d/autologin.conf` using `sudo` (or directly when run as root), reloads systemd and enables `getty@tty1.service`. It then detects the user's login shell from the account database and adds an idempotent marked block to the matching startup file (`~/.bash_profile`/`~/.profile`, `~/.zprofile`, `~/.config/fish/config.fish`, or `~/.profile`) that runs `start-hyprland` only on `/dev/tty1` when no graphical session is already active.

### New features

- Color picker: `Super + Alt + C` picks a color and copies its hex value (`hyprpicker -a`).
- Idle inhibitor: `Super + Alt + I` toggles the idle inhibitor.
- Theme toggle: `Super + Alt + T` toggles light/dark.
- Screen recording: `Super + Alt + R` starts and stops an MP4 recording. Desktop sound and the real microphone are mixed from separate, independently adjustable capture channels; without audio support it falls back to video only.
- Replay clips: a rolling buffer runs in the background; `Super + Alt + V` saves the last minute to an MP4 clip, and `Super + Alt + B` toggles the buffer on or off. The action section has a small status cluster before Bluetooth with the gray replay pill, the red recording chip, and a coffee icon while the idle inhibitor is active.
- Screen Capturing settings: control recording and clip folders, display, resolution, frame rate, quality, separate desktop/microphone levels and mutes, clip length, screenshot behavior, and optional app-name subfolders in one page.
- cyan1de Files: launch **cyan1de Files** from the app launcher or `Super + Shift + E` as a regular desktop window (manage it with the window manager; the close button sits at the top right). In Settings > Programs, **File manager**, **Image viewer**, **PDF viewer** and **Text editor** default to **cyan1de Files**; choosing **Custom** from the dropdown on the right ungrays their command fields for a custom app. Installing, repairing, updating or applying Settings registers **cyan1de Files** as the XDG default handler for directories, PDFs, images, video, audio, `.txt` and `.md`, so Firefox, Teams, Discord and other apps open those files in cyan1de Files (the desktop entry accepts `%U` file URIs and the launcher decodes `file://` URIs). Firefox profiles are also updated (`browser_file_handlers.py`) so PDFs/images that Firefox marks as “open in Firefox” are switched to “use system default” and handed to cyan1de Files on restart. A small `org.freedesktop.FileManager1` D-Bus service (`config/quickshell/files/files_filemanager1.py`, activated via `config/dbus/org.freedesktop.FileManager1.service`) handles "Show in folder"/ShowItems/ShowFolders requests from Firefox and other apps and forwards them to cyan1de Files instead of Nautilus. Pin any directory to the **Folders** section on the left from the folder context menu (or empty-area menu); right-click a pinned folder to unpin it. Pinned folders are stored in `files-prefs.json` and included in `.cyanset` backups. Double-click an image, video, audio, PDF, `.txt` or `.md` file (or press `Space`) to open it in the viewer, which takes over the bottom half of the central file area; `.txt`/`.md` files open in a basic plain-text editor with the caret focused immediately, unsaved/saved status, Ctrl+S / Save button and debounced auto-save (no rich formatting), while source-code files open read-only in the viewer only when `Space` is pressed (double-click still opens the Open With chooser), while media/PDF controls step between files, play/pause with a draggable progress knob, zoom images and PDFs, switch PDF pages, maximize/restore the viewer, or close it; scroll the wheel over images/PDFs to zoom (and over video/audio to seek too). Opening any other non-executable file type (text, source code, HTML and so on) opens a centered **Open with** window populated from the same desktop-entry source as the app launcher: relevant apps are grouped in their own **Relevant** section and every remaining launcher application appears under **All apps**, with **Open** and **Always open with this** buttons at the bottom (the latter sets the default app for that file type, remembers it in `files-prefs.json`, and opens the file; future opens of that type launch the chosen app directly). Opening an executable such as an ELF binary or AppImage shows a **Run this program?** prompt before running it. Opening an archive (double-click, `Enter`, `Space` or **Open**) extracts it immediately next to the archive. Multiple instances can run at once: launching Files again, clicking **New window** or pressing `Ctrl+N` opens an independent window. Right-clicking a `.png`/`.jpg` file offers **Set as wallpaper**, which writes the portable image path to `settings.json` so the live Quickshell background switches immediately. Context menus always open to the top-right of the cursor. **cyan1de Calculator** opens as a desktop window (launcher entry or `Super + C`) with a Basic/Scientific toggle in the header and full keyboard input. **Take ownership** appears in the file/folder context menu (and folder background menu) only for files or folders the current user does not own, and makes you the owner with `pkexec chown -R` through a polkit root authorization prompt (system locations such as `/etc` and `/usr` are refused). The app follows both **cyan1de Default** and **M3 Expressive** designs, including theme-aware folder glyphs, icons, glass, motion and shape badges, and plays the shared cyan1de sound effects for buttons, navigation, typing, menus, dialogs, sliders and viewer controls.

---

## Default applications

`cyanctl install` sets these defaults when package installation is enabled and the desktop files are present:

| Type | Application |
| --- | --- |
| File manager | Nautilus |
| Text editor | GNOME Text Editor |
| Image viewer | Loupe |
| PDF viewer | Papers |
| Browser | Firefox |

The default applications and desktop layout are selected to work together out of the box; the result is shown at the top of this README.

---

## Top bar

The default panel is a floating pill layout with the app menu and workspaces on the left, the clock centered, and system controls on the right. Open a control to reveal its popup; the active control gets a sliding highlight.

![Top bar action section](demopics/action_section.png)

*The action section with quick system controls and popups.*

### Panel modes

Change this in **Settings → Appearance → Panel → Layout**:

| Mode | Behavior |
| --- | --- |
| `pills` | Separate floating pills for each group — default |
| `unified` | One continuous rounded panel with side margins |
| `unifiedCorners` | Unified bar attached flush to the screen corners |
| `unifiedWrap` | Unified bar plus a same-color frame around the other three screen edges, with every inner corner curved into the bar using Hyprland's window rounding radius |
| `island` | Compact panel that reveals near the selected screen edge |

The corners and wrap options are layout choices, not separate toggles. Existing configs that used the old **Unified bar + Corners on** combination are migrated to `unifiedCorners`, and configs saved with the earlier side-ramp option are migrated to `unifiedWrap` automatically.

The panel can sit on any edge and can follow all monitors or a single display. On left/right edges the clock shows a stacked date and time instead of a horizontal label. The unread notification badge sits just above that clock element rather than being buried inside it.

The reserved bar area follows **Outer gaps**. Detached layouts keep one outer gap between the screen edge and the bar; attached layouts sit flush. In both cases the gap between the bar and window space matches the normal window outer gap.

With `unifiedWrap`, the frame genuinely acts as the display border: **Outer gaps** is applied between the wrap and the window space, so tiled windows sit one gap away from the bar on its edge and one gap away from the frame on the other three edges. The frame stays a fixed 7px wide, so the frame edges use `7 + Outer gaps` while the bar edge uses `Outer gaps` directly. New floating windows that Hyprland would centre in the usable area are centred in that window space instead. Layout, edge, display and **Outer gaps** changes refresh the window gaps immediately from Settings; **Apply** is still needed for other Hyprland settings. Per-side wrap gaps apply only in `unifiedWrap` when the panel follows all displays; a single-display filter keeps gaps uniform on the other monitors. Every other layout leaves `gaps_out` uniform, so the outer gap is measured from the real screen edge and no wrap frame is involved.

The bar hides automatically on a monitor when that monitor’s active workspace has a fullscreen window, so fullscreen video is not covered. Other monitors keep their bars.

---

## App launcher

Press **Super + Space** to open the launcher. It supports application search, file search, calculator results, and web queries. Results can be launched directly or opened with the configured terminal and helper apps.

![Application launcher](demopics/launcher.png)

*Application search and quick actions.*

![Launcher calculator](demopics/launcher_calculation.png)

*Calculator results appear inline.*

![Launcher file search](demopics/launcher_file_search.png)

*File search opens results with the configured apps.*

![Launcher web search](demopics/launcher_web_search.png)

*Web queries can be sent straight to the browser.*

---

## Calendar and notifications

Click the clock to open the calendar. The popup can include media controls and notification history, and its layout and width are configurable in **Settings → Notifications → Calendar**.

![Calendar element and notification badge](demopics/calendar_element.png)

*The clock, calendar popup, and unread notification badge.*

Notifications support:

- top or bottom and left or right placement
- bubble duration and maximum visible count
- pause on hover
- optional persistent popups
- app icon and app name
- low-battery warnings
- notification history inside the calendar

---

## Settings app

Press **Super + comma** to open the settings app. It includes pages for:

- Appearance — wallpaper, panel, colors, and cursor
- Windows — borders, corner rounding, and gaps
- Effects — animations and blur
- Input — keyboard, pointer, touchpad, and gestures
- Keybindings — shortcuts and window actions
- Monitors — arrangement, scale, rotation, and refresh rate
- Lockscreen — lock screen media controller, fingerprint unlock toggle, fingerprint for sudo and polkit toggles, fingerprint enrollment/removal, idle dimming and lock timing
- Notifications — banners, history, calendar layout, and low-battery behavior
- Autostart — commands launched with Hyprland
- Programs — terminal, browser, file manager, and other defaults
- Environment — variables exported to applications
- Rules — window rules and per-app overrides

Hover any setting name for a short explanation of what it does. Ambiguous names such as **Layout** and **Sensitivity** have page-specific help text.

![Easy-to-configure settings](demopics/easy_to_configure_settings.png)

*Grouped controls make appearance and behavior changes straightforward.*

### How settings are written

Settings live in `~/.config/quickshell/settings.json` for Quickshell and in Hyprland Lua files for compositor behavior.

**Screen Capturing** settings are read directly by the capture helpers, so changes to folders, displays, resolution, frame rate, quality, audio levels, mutes and clip length take effect on the next capture without pressing Apply. Apply is needed for Hyprland/Quickshell appearance and keybinding changes.

With **Organize by app folders** enabled, a recording is placed under its configured folder using the app active when recording starts, and a clip is placed under its configured folder using the app active when the clip is saved. For a named capture display, the most recently focused app on that display is used. Reverse-DNS app ids are shortened to readable names (`org.gnome.Nautilus` becomes `Nautilus`). If no app can be resolved, captures go to a `Base Profile` subfolder under the configured folder.

**Desktop audio level** and **Microphone level** change only the capture stream levels for recordings and replay clips, not the system speaker or microphone volume. Each has its own mute button. Values above 100% boost the input. New recordings use them immediately; the active replay buffer picks up changes within ten seconds.

Files managed by the settings app are rewritten when you press **Apply**:

- `input.lua`
- `programs.lua`
- `monitors.lua`
- `autostart.lua`
- `env.lua`
- `ui_overrides.lua`
- `animations.lua`
- `keybindings.lua`

Hand-edited files that Settings does not rewrite:

- `look_and_feel.lua`
- `permissions.lua`
- `rules.lua`

---

## Material 3 Expressive and typography

The Settings header has a compact **Default | M3 Expressive** segmented toggle directly to the left of the search field. It writes `uiStyle` to `~/.config/quickshell/settings.json` immediately and every Quickshell session reloads it live.

- **Default** keeps the classic cyan1de surfaces, loads `JetBrainsMono Nerd Font` (with `JetBrainsMono Nerd Font Mono` labels), and by default switches interface icons across the topbar, popups, launcher, Settings, Store, Files, Calculator, Welcome and lockscreen to crisp pixel-art sprites (`PixelIcon` / `PixelGlyph` in `config/quickshell/shared/`). The cyan1de application icons themselves stay unchanged in both modes.
- **M3 Expressive** loads Google Sans and switches every Quickshell surface (`settings`, `topbar` popups, calendar/media, `osd`, `launcher`, `emoji`, `notifications`, `background`, `welcome`, `store`, `lockscreen`) to a tonal Material 3 scheme derived from the saved accent, surface and dark/light mode. It uses distinct `surfaceContainerLowest` … `surfaceContainerHighest` steps, `primary`/`secondary`/`tertiary` container roles, large card/dialog radii, full-pill controls and secondary-container navigation highlights. Existing liquid-glass behaviour is preserved: glass surfaces stay legible with tonal scrims, while solid mode renders crisp M3 containers.
- **Icon set** (Settings → Appearance → Typography) picks pixel art or regular icons independently of the style. While **Automatic icon set switching** is on (the default), the switcher is disabled and icons follow the style; turned off, the chosen set applies in both styles. Stored as `icons.auto` and `icons.set` in `settings.json`.
- Wavy progress bars are used for OSD volume/brightness/keyboard bars, popup volume/brightness sliders, Settings sliders, media progress and the store action console. Waves animate while adjusting or playing and flatten smoothly when idle, paused, under **reduced motion**, or in **performance mode**.
- **Beat effects** (Settings → Effects) makes M3 Expressive progress-bar waves, shape decorations and the optional screen-edge ribbons react to playing music. M3 shapes pulse with the kick, spin faster with the beat and settle back when music pauses. The main switch gates every beat-reactive component; the **Edge waves** switch only toggles the left/right edge ribbons. Both obey reduced motion / performance mode and stay inactive in the Default design.
- Spring/damped motion is applied to popups, segmented controls, toggles, cards and drawers. Reduced motion collapses transitions to a single frame.
- DarkShadow-inspired expressive details: a Canvas shape library (`cookie`, `clover`, `flower`, `daisy`, `scallop`, `blob`, `star4`, `sun8`, `burst` and more) rotates and morphs behind the lock-screen clock, welcome badge, notification icons, OSD, media artwork, launcher/store empty states; clocks roll their digits with an expressive overshoot; busy spinners use a wavy ring; buttons, chips, nav rows, app cards and toggles get Material state layers; segmented controls pop a check mark with a filled primary selection; and sliders morph into a thin vertical handle bar with an end-stop dot while dragging.
- The launcher gains an M3 pill search bar with a tilting search icon, a clear button, a selected pill that pops from its middle, round tool buttons with spring press feedback, keycap-style footer hints and expressive empty-state shapes.
- Pixel-style motion polish: lock-screen shapes cycle kinds with a spring pop, breathe slowly, bloom outward on unlock and make the UI shake on a wrong password; media artwork gets a morphing rotating shape halo while playing and state layers on its controls; store cards pop in with an overshoot; check marks animate in and out; and the OSD icon sits on a cycling shape badge.
- M3 Expressive shape badges and corner shapes now run across the whole interface: Settings header, search box, active sidebar rows and section cards; Store brand, navigation rows, search box and package-detail header; every top-bar action popup header and popup surface; the calendar header; the emoji picker header and card; and the launcher search bar and window corners. Inactive badges stay calm while active/focused rows cycle and spin, matching the DarkShadow-style shell feel.

### Performance and memory
- **Software-first Quickshell launcher with refresh-rate animation**: `~/.config/quickshell/shared/qs-run.sh` is used by the topbar autostart, every app `toggle.sh`, the lockscreen, emoji picker and performance-mode restore. It sets `QT_QUICK_BACKEND=software`, `QSG_RHI_BACKEND=software` and `QSG_RENDER_LOOP=threaded` while liquid glass is off, except for `-c files`: cyan1de Files is launched with OpenGL/threaded because QtMultimedia's `VideoOutput` needs the hardware scene graph to display video frames in the preview. The threaded software loop lets Qt Quick animations and `FrameAnimation`/Canvas widgets run on compositor frame pacing (e.g. 240/280 Hz on a high-refresh monitor, 60 Hz on a 60 Hz display) instead of the basic loop's fixed ~60 fps cap, and it automatically switches to OpenGL/threaded when `effects.glass` is enabled so glass shaders keep working. Toggling liquid glass in Settings restarts the panel with the right renderer.
- **Paced decorative motion**: software rendering repaints every changed pixel on the CPU, so M3 Expressive shapes turn on one shared 15 Hz clock (`shared/M3Ticker.qml`), wavy progress bars and beat pulses run at 30 Hz, and none of them run while hidden. Transitions still use the full refresh rate and stop once the remaining movement is below a quarter pixel.
- **No QtMultimedia in the UI hot path**: `shared/SoundFX.qml` spawns the lightweight `pw-play` client per clip instead of importing QtMultimedia (which pulls the FFmpeg plugin and GPU driver libraries into every QML process). `cyan1de Files` keeps its media player in `FilesMediaEngine.qml`, loaded only when an audio/video file is viewed.
- **On-demand OpenGL beat-wave helper**: Qt Quick's software scene graph cannot draw `ShaderEffect`, so when **Beat effects → Edge waves** is active in the default software renderer, the topbar starts the standalone `~/.config/quickshell/edgewave` OpenGL helper only while music is playing. It opens one narrow window per screen edge, not a full-screen overlay, so the compositor blends only the strips. It fades out and exits shortly after playback stops (and watches its parent process), so idle memory stays at software-topbar levels while the edge ribbons keep the full shader look.
- **Lazy topbar and Store UI**: the topbar action popups load on first open inside the shared `ActionPopupHost` window; Store loads its console, detail drawer and settings page only when opened; Files already loads its explorer asynchronously after the window appears.
- **Screen-sized wallpaper cache**: `shared/wallpaper-cache.sh` uses `ffmpeg` once to produce a cached screen-sized copy per output/mode in `~/.cache/cyan1de/wallpapers`, avoiding repeated full-resolution 4K wallpaper decoding and scaling in the live shell process. The background frame is drawn with thin edge strips and tiny corner canvases instead of a full-screen Canvas.
- **Software-compatible app chrome**: `CyanIcon`, `Files/Pic.qml` and media cover-art effects fall back to plain `Image` rendering under the software backend so icons and thumbnails never disappear; `cyanctl repair` also migrates an older `autostart.lua`: it moves the topbar command to the new wrapper and removes legacy standalone Quickshell app launches (`osd`, `launcher`, `emoji`, `background`, `settings`, `notifications`, and the old always-open `welcome`) so upgrading does not reopen every cyan1de app when Hyprland starts.
- **Typical footprint** on the dual-monitor development setup after these changes: topbar ~345 MB RSS (~255 MB PSS), Calculator ~175 MB, Files ~490 MB RSS (~255 MB PSS) in OpenGL mode (rising when QtMultimedia loads FFmpeg and video buffers), Store ~200 MB, Welcome ~210 MB, Settings ~280 MB; cold window appearance is roughly 150–390 ms once the QML cache is warm.

### Google Sans provisioning and the Font Switcher

Selecting **Default** loads `JetBrainsMono Nerd Font`; selecting **M3 Expressive** loads **Google Sans**. Both font families are installed by `cyanctl install`/`repair` (JetBrains Mono Nerd Font via the `ttf-jetbrains-mono-nerd` package, Google Sans from the bundled `config/fonts/google-sans` assets copied to `~/.local/share/fonts/cyan1de/google-sans`), and the topbar runs `font_manager.py ensure-style` once per session so the active style font is applied at login. Switching styles in Settings applies the selected font across Quickshell, fontconfig, GTK, Qt, Alacritty and Firefox immediately. If Google Sans is unavailable, the store falls back to the best matching installed family (usually **Noto Sans**) and reports the fallback in the Settings footer and Font Switcher card. A custom font chosen in the Font Switcher is preserved across style switches.

Open **Settings → Appearance → Typography** to manage fonts:

- Choose any installed family from the **Font family** dropdown (deduplicated and sorted, including system fonts, `JetBrainsMono Nerd Font`, `Google Sans` when present, and imported fonts). **Use style preset** clears a custom override.
- Drag a `.ttf` (or `.otf`) file onto the drop zone, or use **Browse .ttf File**. Files are validated by extension and font header (`fc-scan`), copied into `~/.local/share/fonts/cyan1de-custom/`, registered with `fc-cache -f`, and selected automatically. Invalid or unreadable files produce a clear error status.
- The selected font is stored under `fonts` in `settings.json` and applied across Quickshell live. A background Python helper (`config/quickshell/settings/font_manager.py`) also updates:
  - **fontconfig**: `~/.config/fontconfig/conf.d/99-cyan1de-font.conf` with `# BEGIN cyan1de FONT` / `# END cyan1de FONT` markers. Strong pattern matches remap generic families (`sans-serif`, `serif`, `system-ui`, `ui-sans-serif`, `ui-serif`, `monospace`, `ui-monospace`) to the selected family/monospace pairing so Firefox, Chromium/Electron, GTK, Qt and other fontconfig apps switch fonts too, while `JetBrainsMono Nerd Font` and `Noto Color Emoji` remain fallback families for missing glyphs.
  - **GTK 3/4**: `gtk-font-name` in `~/.config/gtk-3.0/settings.ini` and `~/.config/gtk-4.0/settings.ini`, plus the GNOME `font-name` setting when `gsettings` is available.
  - **Qt**: `~/.config/qt6ct/qt6ct.conf` `[Appearance] font=`.
  - **Alacritty**: updates the font family in `alacritty.toml` (or existing `.yml` / `.json`) with backup and TOML validation. Proportional UI fonts are paired with `JetBrainsMono Nerd Font Mono` for the terminal.
  - **Firefox**: every profile found via `profiles.ini` / `*.default*` under `~/.config/mozilla/firefox` (current Firefox), `~/.mozilla/firefox`, the Flatpak and Snap Firefox roots gets a managed block in `user.js` (enabling legacy user stylesheets and font prefs for Western, Unicode and Cyrillic language groups) plus `chrome/userChrome.css` and `chrome/userContent.css` font rules wrapped in `# BEGIN cyan1de FONT` / `# END cyan1de FONT` markers. Profiles are skipped cleanly when Firefox has never been launched; restart Firefox after switching fonts.

Applying and reloading:

- Quickshell panels react to `settings.json` automatically; no session restart is needed.
- Hyprland Lua settings (`input.lua`, `animations.lua`, `keybindings.lua`, etc.) still use the **Apply** button as before.
- `fontconfig` takes effect through `fc-cache -f`; restart GTK/Qt applications to pick up their new font. Restart Alacritty and Firefox after a font change.
- Toggling between Default and M3 Expressive repeatedly is deterministic: the Font Switcher dropdown always shows the active family, the preset line shows the Default/M3 presets, and custom overrides are marked explicitly.

---

## Store

Open the store with **Super + Shift + P** or the **cyan1de Store** launcher entry. One search surface covers the Arch repositories (`core`, `extra`, `multilib`), the AUR and Flathub.

- **Search** every source at once, with `All / core / extra / multilib / AUR / Flathub` chips, relevance/popularity/name sorting, and debounced incremental results. Press `/` or `Ctrl + F` to focus the search field and `Esc` to step back.
- **Browse** featured picks when the search box is empty, with package icons, repo badges and thumbnails. Open a card for the detail drawer with the full description, version, maintainer, licenses, screenshots and Install/Update/Remove/Launch actions.
- **Installed** and **Updates** views list pacman, AUR and Flatpak packages, with confirmation before removal.
- **Settings** shows repository health (sync status and package counts), source toggles, AUR helper selection, Flatpak scope, and elevation mode.
- Package actions run in the background and stream their output into a console panel, so the window never blocks. Exit status is reported when the operation finishes.

Elevated actions prefer passwordless `sudo`, then polkit, then a sudo password dialog. The password is passed over stdin and never written to disk or the process list. AUR installs use `yay` or `paru`; without a helper the store falls back to `git clone` + `makepkg -si`. Flatpak installs are per-user by default. When `multilib` is disabled in `/etc/pacman.conf`, the store explains how to enable it instead of failing silently.

Icons and screenshots are cached under `~/.cache/cyan1de/store/` (or `$XDG_CACHE_HOME/cyan1de/store/`).

![cyan1de Store](demopics/store.png)

*The store over the desktop with the glass panel.*

## Monitor configuration

The **Monitors** page can arrange displays, set scale and rotation, enable or disable outputs, and configure resolution + refresh rate.
![Monitor settings](demopics/monitor_settings.png)

*Monitor arrangement and display settings.*

---

## Emoji picker

Press **Super + period** to open the emoji picker. Search results can be copied to the clipboard or pasted into the focused application, and copied emoji are kept in a local clipboard history.

![Emoji picker with clipboard history](demopics/emoji_picker_clipboard_history.png)

*Searchable emoji picker with clipboard history.*

---

## Window management

The default setup includes ten workspaces, a scratchpad, dwindle tiling, floating toggles, pseudo-tiling, split-direction toggling, and configurable window borders with a blue-to-teal gradient.

![Easy Window Management](demopics/eye_candy_window_management.png)

*Workspaces, borders, gaps, and window layout in use.*

![Workspace switcher](demopics/workspace_switcher.png)

*Switching between workspaces.*

---

## Developer friendly

Alacritty, the terminal-first launcher actions, and the compact OSD make this a comfortable daily driver for development. Window blur and transparency stay configurable without adding blur to Quickshell surfaces.

![Great for developers](demopics/great_for_developers.png)

*A terminal-focused desktop with the full panel and window effects available.*

---

## Default keybindings

`SUPER` is the main modifier.

| Shortcut | Action |
| --- | --- |
| `Super + Return` | Open terminal |
| `Super + Q` | Close window |
| `Super + E` | Open file manager |
| `Super + V` | Toggle floating state |
| `Super + Space` | Open app launcher |
| `Super + P` | Pseudo-tile window |
| `Super + J` | Toggle split direction |
| `Super + W` | Open browser |
| `Super + L` | Lock screen |
| `Super + comma` | Open settings |
| `Super + period` | Open emoji picker |
| `Super + Shift + P` | Open the package store |
| `Super + Ctrl + P` | Toggle performance mode |
| `Super + 1` … `Super + 0` | Focus workspace 1–10 |
| `Super + Shift + 1` … `Shift + 0` | Move window to workspace 1–10 |
| `Super + F` | Toggle true fullscreen |
| `Super + S` | Toggle scratchpad |
| `Super + Alt + S` | Move window to scratchpad |
| `Super + Arrow keys` | Focus neighboring window |
| `Super + mouse_down` / `mouse_up` | Cycle workspaces |
| `Super + left click` / `right click` | Drag or resize floating window |
| `Super + Shift + S` | Take a screenshot |
| `Super + Home` | Toggle screen recording |
| `Home` | Save a clip |
| `Ctrl + Home` | Toggle replay clips |
| `Super + Alt + C` | Pick color and copy hex |
| `Super + Alt + I` | Toggle idle inhibitor |
| `Super + Alt + T` | Toggle light/dark theme |
| `Super + M` | Toggle power/session menu |
| `XF86Audio*` | Volume, mute, and media controls |
| `XF86MonBrightness*` | Display brightness |
| `XF86KbdBrightness*` | Keyboard brightness |

Screenshots freeze the output with a one-frame `wf-recorder` PNG capture and open in a Quickshell inline editor with brush, marker, eraser, save, copy, and discard actions; recordings also use `wf-recorder`. Video encoding prefers NVIDIA NVENC, then VAAPI, with `libx264` only as a fallback. Replay clips are assembled with `ffmpeg` by stream-copying the already hardware-encoded rolling buffer in `XDG_RUNTIME_DIR`, so saving a clip does not run a second encode.

---

## Layout

```text
cyan1de/
├── PKGBUILD
├── README.md
├── cli/
│   ├── Cargo.toml
│   ├── build.rs
│   └── src/
├── demopics/
├── demosite/
└── config/
    ├── applications/
    │   └── cyan1de-store.desktop
    ├── hypr/
    │   ├── hypridle.conf
    │   ├── hyprland.lua
    │   └── hyprland/
    └── quickshell/
        ├── background/
        ├── capture/
        ├── discord/
        ├── emoji/
        ├── input/
        ├── launcher/
        ├── lockscreen/
        ├── notifications/
        ├── osd/
        ├── performance/
        ├── power/
        ├── recorder/
        ├── settings/
        ├── shared/
        ├── store/
        ├── topbar/
        ├── welcome/
        └── settings.json
```

Quickshell runs as separate named sessions: `topbar`, `osd`, `launcher`, `emoji`, `background`, `settings`, `store`, `notifications`, and `welcome`, plus the lockscreen watchdog.

The package store lives in `config/quickshell/store/`: `shell.qml` and its QML components form the UI, while `backend/store.py` answers JSON requests and streams package actions. The typography controls live in `config/quickshell/settings/font_manager.py` and the shared M3 tokens/wavy progress live in `config/quickshell/shared/m3.js` and `WavyProgress.qml`.

---

## Notes

- Use a Wayland session with Hyprland.
- JetBrainsMono Nerd Font and Noto Emoji are expected; without them, glyphs may fall back.
- Quickshell panels are intentionally opaque. The available blur options are **Hyprland blur** and **Alacritty blur** in Settings.
- If a panel looks wrong after upgrading, run `cyanctl repair` (or `cyanctl install`, which backs up old `~/.config/quickshell` and `~/.config/hypr` directories first).
- Popup content uses a shared fixed size; the calendar has its own fixed height to keep month switching stable.
- Discord Rich Presence uses `~/.config/quickshell/discord/game-presence.conf`; set `enabled=false` to turn it off, disable `use_discord_game_ids` to always use the fallback app, or replace `client_id` with your own Discord application. Recognized games use Discord's official name and icon via its cached detectable-game list.
- Demo screenshots live in `demopics/`.
