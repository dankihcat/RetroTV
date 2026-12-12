# RetroTV

A Godot 4.8 (.NET) project: a 3D model of an old TV set in a room, with a simulation of analog TV signal faults on its screen. The effects are a shader port of the combined TV on the danki.hu/tv-mixer page: snow, colour loss, ghosting, V-sync and H-sync loss, interference, chroma shift, inversion and sharpness. On top of those, fine tuning (mistuning) exists only here, and the set has sound: the programme, reception noise, a buzz made from the picture, and the line whistle.

## Requirements

- Godot 4.8 .NET (mono) edition
- .NET 10 SDK

## Opening and running

1. Open `project.godot` in the Godot editor.
2. Press F5 to run. On the first start the editor builds the C# project.

## Controls

| Control | Effect |
|---|---|
| Source | The test card or one of the videos in the `videos` folder |
| Pause / Play | Freezes the picture and the noise |
| Clean signal | The undisturbed source picture and sound |
| Sliders | The strength of each fault; "All to defaults" restores the default values |
| Volume | The set's volume knob: the programme sound and the reception noise from the speaker |
| Scope line | Waveform monitor: the chosen picture line is marked in yellow on the screen, and at the bottom its signal is drawn as an oscilloscope triggered on the line sync shows it (10 µs and 100 mV a division) |
| Whistle | The level of the chassis' 15 625 Hz line whistle |
| Right mouse button + drag | Look around |
| Mouse wheel | Zoom in and out |
| H | Hide the control panel |
| F11 | Full screen |

## Structure

- `addons/analog_tv/` – the signal chain as a self-contained Godot addon that can be copied into other projects; see [addons/analog_tv/README.md](addons/analog_tv/README.md). `analog_tv.gd` builds a series of 360×270 SubViewports, each running one shader on the previous stage's picture. The order: head-end scrambling (Discret 11, Syster, Videocrypt), ghosting, sharpness, chroma shift, inversion, H-sync (in three passes, which also put the snow and the interference on every whole line, blanking and sync included), V-sync, AGC contrast, saturation. The per-frame random and stateful values (colour killer, roll phase, interference sparks) advance at 30 frames per second, like the web version. The shaders are in the `shaders/` subfolder, the C# wrapper (`AnalogTv`) in `csharp/`.
- `scripts/Main.cs` – the room, the model, the camera and the control panel. It uses the chain through the `AnalogTv` wrapper, and the set's sound (hiss, buzz, clicks, line whistle; see the addon's README) through `AnalogTvAudio`. Of the model's screen planes it keeps only the empty one visible and puts the chain's output on it with the `crt_screen.gdshader` material in `Local XZ` mode.
- `scripts/TestCard.cs` – the web version's test card.

The line-by-line state of H-sync (flywheel, black-level clamp, colour reference) is computed in the `sync_state` stage: one fragment runs per line, and each one works through from line 0 to its own line. This way it needs no compute shader and works with any renderer.

## Adding your own video

Because of its size, the git repository does not include the Kellogg's commercial; without it the program starts with the test card. To restore it, download the WebM file from the Wikimedia Commons page given in CREDITS.md, then convert it with the command below to `videos/kelloggs_corn_flakes_1950s.ogv`.

Godot only plays Theora (`.ogv`) video. Other formats can be converted with ffmpeg, for example; once in the `videos` folder, the video appears in the Source list:

```
ffmpeg -i input.mp4 -vf "scale=-2:480,fps=30" -c:v libtheora -q:v 7 -c:a libvorbis -q:a 4 videos/output.ogv
```

## Checking from the command line

The options after `--` let you check the picture without the editor:

```
Godot_v4.8-stable_mono_win64_console.exe --path . -- --source=0 --set=hsync:30,snow:0 --shot=picture.png
```

| Option | Meaning |
|---|---|
| `--source=<n>` | Source index (0 = test card) |
| `--set=id:value,...` | Slider values in percent (ids: snow, sat, ghost, vroll, hsync, intf, chroma, inv, sharp, tune, enc); `inv` is a switch: 0 off, 100 on; `enc` takes the encoding's index: 0 off, 1 Sync suppression, 2 Discret 11, 3 Syster, 4 Videocrypt |
| `--zoom=<factor>` | Zoom in |
| `--hide-panel` | Hide the panel |
| `--scope=<line>` | Turn on the waveform monitor on that picture line (1–270) |
| `--shot=<file.png>` | Save a screenshot and the chain's 360×270 picture (`<file>_picture.png`), print the average frame time, then quit |
| `--frames=<n>` | The frame at which the shot is taken (default: 90) |

## Credits

The sources and licences of the model and the video are listed in `CREDITS.md`.
