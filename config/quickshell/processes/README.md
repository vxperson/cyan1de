# cyan1de Processes

A task manager for the cyan1de desktop: CPU, memory and load meters, a live
process table with search and sortable columns, a details pane, and End /
Suspend / Resume / Force kill (all but Resume ask first). Open it from the app
launcher or with Ctrl+Shift+Escape.

Keys: `Ctrl+F` or `/` search, arrows select, `Delete` end, `Shift+Delete` force
kill, `Space` pause, `Esc` clear, `Ctrl+W` close.

## Layout

- `shell.qml`: FloatingWindow + IpcHandler (`processes`), loads the app item.
- `ProcessesApp.qml`: the UI.
- `processes_helper.py`: stdlib-only `/proc` sampler. `watch` streams snapshots;
  `signal` refuses other users' processes and reused PIDs; `selftest` checks it.
- Theme and widgets are symlinks to cyan1de Files.

## Run / install

The copy in this repo under `config/quickshell/processes/` is the source of
truth; `cyanctl install`/`repair` copies it to `~/.config/quickshell/`,
the desktop entry to `~/.local/share/applications/` and the icon to
`~/.local/share/icons/`. For a quick live test:

```bash
cp -a config/quickshell/processes ~/.config/quickshell/
cp config/applications/cyan1de-processes.desktop ~/.local/share/applications/
cp config/icons/hicolor/256x256/apps/cyan1de-processes.png \
   ~/.local/share/icons/hicolor/256x256/apps/
~/.config/quickshell/processes/toggle.sh
```

`toggle.sh` opens or focuses the window; close it from the window itself.
