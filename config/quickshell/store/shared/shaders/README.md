# Liquid glass shader

`liquidglass.frag` and `liquidglass.frag.qsb` are adapted from
[MacShell](https://github.com/0-ss/MacShell), MIT License,
Copyright (c) 2026 Rickky.

The QML side (`components/GlassSurface.qml`) uses the shader to draw a
refracting pane over a Quickshell-captured backdrop. Rebuild the shader after
editing the source with:

```sh
qsb --qt6 -o liquidglass.frag.qsb liquidglass.frag
```

# Beat edge ribbon shader

`beat_spikes.frag` and `beat_spikes.frag.qsb` render the Spotify-only
continuous wavy road/ribbon contour used by
`topbar/components/BeatEdgeSpikes.qml`.
Rebuild after editing the source with:

```sh
qsb --qt6 -o beat_spikes.frag.qsb beat_spikes.frag
```
