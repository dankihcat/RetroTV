# Analog TV – Godot addon

A shader chain for Godot 4 that simulates the faults of an analog TV broadcast: snow, colour loss, ghosting, V-sync and H-sync loss, interference, chroma shift, overload, sharpness and mistuning, with an optional sound model to match. The chain works on a 360×270 picture in 12 shader stages, every frame. The result is a texture that can be shown on any material, surface or 3D screen.

The control code is GDScript, so the addon works in projects without .NET. A thin C# wrapper is included for .NET projects.

## Requirements

- Godot 4. The addon has been checked with Godot 4.8 and the Forward+ renderer.
- For the C# wrapper, the .NET edition of Godot. In a GDScript project the `csharp/` folder can be deleted.

## Installation

1. Copy the `addons/analog_tv` folder into the target project's `addons/` folder.
2. Open the project in the editor so that Godot registers the classes (`AnalogTV`, `AnalogTVDisplay`, `AnalogTVSettings`).

There is no plugin to enable: the classes are available right after copying, in the "Create New Node" dialog too.

## Files

| File | Role |
| --- | --- |
| `analog_tv.gd` | `AnalogTV` node: builds the chain and drives it every frame |
| `analog_tv_display.gd` | `AnalogTVDisplay`: full-screen (or any size) mode for the contents of a SubViewport |
| `analog_tv_settings.gd` | `AnalogTVSettings` resource: the ten fault strengths, savable as a .tres preset |
| `analog_tv_audio.gd` | `AnalogTVAudio`: the set's sound, driven by an `AnalogTV` (optional) |
| `shaders/*.gdshader` | The chain's stages and the `crt_screen.gdshader` screen material |
| `shaders/*.gdshaderinc` | Shared shader functions |
| `csharp/AnalogTv.cs` | Typed C# wrapper for the `AnalogTV` node |
| `csharp/AnalogTvAudio.cs` | Typed C# wrapper for the `AnalogTVAudio` node |

## Ways to use it

### Texture filter

The `AnalogTV` node takes a texture as input and returns the disturbed picture as a texture. The input can be any `Texture2D`, such as another viewport's texture or a video's picture.

```gdscript
var tv := AnalogTV.new()
tv.input_texture = $Camera/SubViewport.get_texture()
tv.settings.snow = 0.4
add_child(tv)
$TextureRect.texture = tv.get_output_texture()
```

`keep_aspect` (on by default) keeps the input's aspect ratio with black bars; off, the picture is stretched to 4:3. Instead of an input texture, 2D nodes can draw straight into the start of the chain: whatever is a child of `source_viewport` becomes the picture. `get_source_texture()` returns the undisturbed input, for comparison.

The chain's first stage (`scramble.gdshader`, the head end) keeps the picture's luma within PAL's range, black at the blanking level (16) up to white (235), so a full-range source's darkest shades do not sink below the blanking.

For a look at the signal itself, set `scope_line` to a picture line (0–269; -1, the default, turns it off and costs nothing): `get_scope_texture()` then returns an 886×240 waveform monitor of that line (`scope.gdshader`), drawn as an oscilloscope triggered on the line sync shows it, 10 µs and 100 mV a division, with the colour subcarrier as a band around the trace, narrowing with the colour loss (the burst too) and widening as the colour swells when tuned high, and the snow and the interference on it; the colour killer is the set's own and does not show. `scope_line` is a screen line: with the field rolled it may show a line of the field blanking, with its equalising and broad pulses, teletext or test signals. It is the signal as it comes into the set: the picture after ghosting, sharpness and chroma, with the porches, the sync and the burst, and on an encoded channel the raised blanking, the split sync and the front porch burst. `crt_screen.gdshader`'s `marker_line` marks a line across the screen.

### Full-screen effect

`AnalogTVDisplay` is a `SubViewportContainer` and is used the same way: a `SubViewport` goes under it, with the game scene inside. The node shows the SubViewport's picture through the chain. For a full-screen effect, use the "Full Rect" anchor preset.

```
AnalogTVDisplay   (Full Rect)
└── SubViewport
    └── Game      (the game scene)
```

The settings can be changed in the Inspector, on the `settings` resource. Mouse and touch events reach the SubViewport: the chain's output is drawn back over exactly the same rectangle, so clicks land where the picture shows. The game renders at full resolution and is scaled down to 360×270 on its way through the chain; the `stretch_shrink` property lowers the rendering resolution.

### CRT screen material

`crt_screen.gdshader` is an unshaded spatial material with faint scan lines and a darker rim. The simplest way to use it is the `screens` list of `AnalogTV`: a mesh added there gets the material with the chain's output in `_ready()`.

```gdscript
var tv := AnalogTV.new()
tv.input_texture = preload("res://ui/broadcast.png")
tv.screens.append($TV/Screen)
add_child(tv)
```

If the mesh already has a `ShaderMaterial` override (`material_override`), `AnalogTV` only sets its `picture` parameter. This way the material can also be set up in the editor:

| Parameter | Meaning |
| --- | --- |
| `picture` | The picture to show; the `screens` list fills it in |
| `uv_source` | `Mesh UV`: the mesh's UV coordinates; `Local XZ`: the mesh's local x and z, for a mesh whose UVs point into a texture atlas |
| `x_range`, `z_range` | In `Local XZ` mode, the mesh's extent (AABB) along x and z |
| `screen_aspect` | The screen's width/height ratio; above 4:3 the picture is cropped at the sides, as with overscan |
| `flip_x`, `flip_y` | Mirroring, if the picture shows the wrong way round |
| `brightness` | Brightness multiplier |

## Settings

The eleven values of the `AnalogTVSettings` resource range from 0 to 1 (`inv` is a switch: 0 off, 1 on; `enc` is an index into `ENCODINGS`: 0 off, 1 Sync suppression, 2 Discret 11, 3 Syster, 4 Videocrypt). The chain reads them every frame, so changes show at once and can be animated. One resource can be shared between several TVs, or saved as a .tres file for a preset. `reset()` restores the defaults.

| Id | Fault | Default |
| --- | --- | --- |
| `snow` | Snow, part of the signal: it lies on the whole line, blanking and sync included, tears and rolls with the picture and covers the field blanking too (`rf_noise.gdshaderinc`); it also unsettles the line sync (jitter, cycle slips), but does not raise the blanking: only `hsync` does | 0.11 |
| `sat` | Colour loss; above 0.35 the colour killer chatters | 0 |
| `ghost` | Ghosting | 0.11 |
| `vroll` | V-hold: how unstable the field sync is, not how fast the picture rolls. Locked, the picture bounces by up to 3 lines; now and then it slips off the field sync and jumps out by 25–80 lines, so the whole field blanking bar shows near the top or the bottom of the screen, and after a random while it locks again with a 10-line overshoot. The higher the value, the more often it slips and the longer it stays out (about 1 s at 0.3, 2 s at 0.9); at 1 it never locks and jumps from place to place. With the line oscillator running free (fine tuning far low) the picture rolls instead, 180 lines a second. The field blanking shows while the field is off, its edges and pulses softened like the line blanking's, and the black level swings with what passes the set's black-level reference in the retrace (the picture and the blanking wash out or darken); as the value grows, the whole blanking interval rises as one, sync pulses, teletext and test lines with it, from black up to white at 1 | 0 |
| `hsync` | H-sync loss: picture tearing line by line, the black level jumping from line to line where the clamp lands on picture instead of the back porch (the harder, the less stable the sync, down to black), picture and blanking alike; as it grows, the whole line blanking rises as one, from black up to white at 1, the sync tip keeping its depth below the porches; once the tip rises above the darkest parts of the picture (about 0.25), the slicer fires on those too and the picture tears. As in a real set, the slicer cuts at a fixed depth (15) above a peak detector that holds the darkest level seen, charging at once and leaking back over about a field; of the stretches under that level starting in the oscillator's window it takes the first whose length (at least 3 columns) is nearest a sync pulse's, 30 columns, and locks to its falling edge; a line with nothing dark enough gives no pulse, and the line oscillator runs on at its own frequency. Now and then the flywheel is knocked out of lock and slips a whole line (a cycle slip, more often the stronger `hsync`: at 1 it starts on 1 line in 300), sliding 15–40 columns a line, so the picture breaks diagonally across 11–30 lines. The colour reference follows the oscillator's phase error, a full turn of hue for 90 columns: measured over the first and the last 20 lines of the field, the hue turns from the one to the other down the picture | 0 |
| `intf` | Interference: herringbone pattern, brightness wave, sparks; like the snow, part of the signal, over the whole line and the field blanking | 0.05 |
| `chroma` | Chroma, as a PAL set shows it at every setting: the colour goes through a causal RC low-pass, so colour edges trail off to the right (time constant 0.85 px, the 1.3 MHz of PAL, at 0; up to 2.2 px, about VHS's 0.5 MHz, at 1), each line's colour is averaged with the line before (the PAL delay line), and the colour comes late by up to 7 px (1 µs, a badly set luma delay line) | 0.05 |
| `inv` | A switch, normal or negative picture (0 or 1; from 0.5 up it is negative, `inverted()`); only the active video, the blanking stays as it is (the sync slicer sees the inverted picture) | 0 |
| `enc` | Encoding, an index into `ENCODINGS` (`encoding()`). Discret 11, Syster and Videocrypt scramble the picture before it is sent (`scramble.gdshader`, first in the chain) and leave the sync alone, with new keys every frame; over all three the decoder, with no card in it, shows PLEASE WAIT for 3 seconds after the encoding comes on, then PLEASE / INSERT  CARD, in its VCR-style on-screen font (prerendered images, `images/osd_wait.png` and `images/osd_insert_card.png`, made by `fonts/render_osd.gd` from `fonts/vcr_osd_mono.ttf`, VCR OSD Mono by MrManet); the set's picture shows the message, laid over it in `hsync`, but it is not in the signal, so the scope does not show it: Discret 11 delays each line by 0, 0.9 or 1.8 µs (0, 6 or 12 px), black showing before it; Nagravision Syster sends the lines out of order: the encoder holds 32 lines, a 256-entry key table (read at (r + (2k + 1) i) mod 256, r and k new every frame) picks which of them goes next, and the next picture line takes its place (`syster.gdshader`), so half the lines land over 19 lines from home and one in ten over 38; Videocrypt cuts each line at a random point in its middle 76% and swaps the two parts, and its colour is unsteady: the hue drifts and jumps from frame to frame and differs from line to line with the cut point (the cut breaks the colour subcarrier's phase), and the saturation flickers between about 55% and 125%. Sync suppression (1) scrambles the sync instead: the line and field blanking are raised 60% of the way to white, and each line sync pulse is split by a white stripe (short tip, white, long tip). The set's slicer never gets the line sync, so it never locks: the line oscillator runs at its own, slightly wrong frequency, and with the slicer's level held over the field (see `hsync`), only lines with something near the field's darkest black pull it; on the rest it runs free, so the picture leans and tears with the picture. Every 20–30 seconds the scrambler flips the active video between normal and negative (on top of `inv`). The field sync is a little unsettled too, as with `vroll` at 0.2 (on top of `vroll`): the picture bounces and now and then jumps out for a moment. The front porch carries a second colour burst, red and chroma only (its hue turned with the picture's when the line sync is off, see `hsync`), reaching 4 columns into the right edge of the picture, with white dashes in it (1 line high, 3 lines apart, from 3 columns into the picture to the 8th column of the porch) running up the screen a line a frame | 0 |
| `sharp` | Sharpness: 0.5 is neutral, softer below, edge-peaked above | 0.04 |
| `tune` | Fine tuning: 0.48–0.52 is the tuned zone, with a clean picture and sound anywhere in it (`TUNED_FROM`, `TUNED_TO`); 0 and 1 are nothing but snow. Tuned low: colour and detail go and snow comes in at once. Tuned high, the picture runs ahead of the sound (what the detuning would show at 0.80 it shows at 0.62): the picture sharpens and the colour swells, up to 4× saturation, then the edge peaking runs away and the picture breaks up into vertical contour lines (about 0.61–0.77), still in its swelling colour; between 0.72 and 0.76 the colour flickers on and off as the colour killer chatters (as with `sat`), black and white winning towards 0.76, and beyond that the colour is gone over grey and black interference lines that run down the screen in a ragged zigzag, turning at random every 3–12 lines by 1–8 columns, and racing downwards, with a wavering line sync. The zigzag lies over the whole signal, the line and field blanking and the sync too (`zigzag.gdshaderinc`); the blanking itself is not raised, but as the zigzag hardens its dark stripes sink below the blanking (0 V) and the sync tip. The zigzag stays fine up to 0.75; from there to 0.90 only the zigzag changes: it swells (up to 12×) with soft edges and turns hard black and white (its levels overshoot and clip, and the picture's contrast rises up to 2×), while the contours stay. The sync slicer takes its dark stripes and the contours' undershoots for sync pulses, so the picture tears more and more as the zigzag hardens. Between 0.91 and 0.93 the signal goes in a short rush: snow comes up over the zigzag, and from 0.93 the picture is nothing but hard, contrasty snow. In the sound, a buzz made from the picture. Below 0.125, with the picture nearly lost in snow, line sync is gone altogether: the picture leans at 45° (each line one column later) and races to the right (3 600 columns a second), its blanking showing as a slanted dark band, the field sync is lost too and the picture rolls, and the snow turns hard and contrasty (up to 2.6× towards the ends). Before that, from 0.25 down and 0.75 up, the field sync is missed now and then: for 2–4 frames the picture rolls up or down very fast, 30–55 lines a frame, then snaps straight back (`AnalogTV.jumped`), up to about once a second. All through the stages above. | 0.5 |

The first nine follow the danki.hu/tv-mixer web page; `tune` exists only in this addon.

`playing = false` freezes the picture, the noise and the rolling.

## Sound

`AnalogTVAudio` is an optional node that makes the set's sound from the same settings, so the sound follows the picture. Its `tv` property points at the `AnalogTV`; the players carrying the programme sound go into `programme_players` (or `route(player)` puts one there at run time).

```gdscript
var audio := AnalogTVAudio.new()
audio.tv = tv
audio.programme_players.append($VideoStreamPlayer)
add_child(audio)
```

As in a real set, the sound comes from two places:

- **The speaker** plays the programme sound and what the reception adds to it, through a small-speaker band filter (150 Hz – 7 kHz) and the volume knob (`volume`).
- **The chassis** whistles at the line frequency (15 625 Hz), from the line-output transformer. The volume knob does not affect it; its level is `whistle`, and 0 turns it off.

The buzz is made from the picture itself. In a PAL intercarrier set the sound is taken from the difference between the vision and sound carriers; when the set is tuned high, the vision carrier slides down the IF filter's slope, and the video phase-modulates that difference, and the FM detector turns it into sound. The node therefore builds one field of video line by line, from the row brightness of the source picture plus the sync pulses and blanking, and plays its rate of change through the 50 µs de-emphasis. A field repeats 50 times a second, so the buzz is made of 50 Hz harmonics; contrasty pictures and captions make it harsher, and it changes with every cut. Its level also follows the picture's average brightness: dark scenes buzz quietly, bright ones loudly. In tests at `tune` 0.75, a dark picture buzzed at about −34 dB and a bright one at about −27 dB (a programme sound runs at about −24 dB), and a picture of white stripes had a different balance of harmonics from a plain one.

How the faults sound, and why:

| Fault | Sound |
| --- | --- |
| Fine tuning, low (`tune` below 0.48) | The sound carrier slides out of the passband's top at once: no buzz, the hiss rises straight away and the programme fades, gone at 0 |
| Fine tuning, high (`tune` above 0.52) | The video buzz, growing fast: by 0.75 it is about as loud as the programme, saturating the speaker, and the programme distorts. Beyond 0.75 the sound carrier slides off the filter's flat top too: hiss rises and the buzz riding on the carrier fades with it, gone into the hiss by about 0.9–0.95; the programme fades from about 0.83 and is gone from 0.90. The picture swells into zigzag interference and turns to snow in a short rush between 0.91 and 0.93. |
| Snow (weak signal) | The FM sound holds up while the picture is already snowy, then breaks down fast past its threshold (about 55–95%): hiss rises, the programme fades and drops out with crackles. A weak signal also lets some video buzz through. |
| Interference | A click with each spark in the picture (`AnalogTV.sparked`), plus a little video buzz |
| Picture jump (fine tuning) | A crackle of 3–7 clicks within a tenth of a second with each jump (`AnalogTV.jumped`), standing out of the hiss |
| Overload | Strong video buzz, as the overloaded vision carrier crushes the sync pulses |
| H-sync loss | The free-running line oscillator, and its whistle, sink below 15 625 Hz, towards 15 150 Hz at full loss (and at the free-running low end of the fine tuning). The pitch follows the picture's distortion line by line (`AnalogTV.line_slips()`): where the lines bend, tear or jump, it swings, about 70 Hz per column of slip, never below 14 800 Hz nor above 15 625 Hz; a still picture gives a steady tone, a moving one a wavering one (in tests 14.8–15.6 kHz on video). Snow, interference and mistuning add to it as in the picture (`AnalogTV.line_instability`). |
| V-sync loss, colour loss, ghosting, chroma shift, sharpness | No sound of their own: these only change the picture |

Reading the picture back stalls the GPU a little, so the node only does it while the buzz can be heard.

`clean = true` drops the reception faults from the sound, for comparison with the clean picture; the chassis keeps whistling. When `AnalogTV.playing` is off, the speaker goes quiet apart from the programme sound.

The node adds two buses, `AnalogTV <n> speaker` and `AnalogTV <n> programme`, and removes them when it is freed. Everything ends up on `output_bus` (default `Master`).

## C#

`csharp/AnalogTv.cs` creates the GDScript node and adds typed properties:

```csharp
using AnalogTvAddon;

var tv = new AnalogTv { InputTexture = GetNode<SubViewport>("Camera/SubViewport").GetTexture() };
AddChild(tv.Node);
tv["snow"] = 0.4f;
GetNode<TextureRect>("Screen").Texture = tv.Output;
```

Other members: `Ids`, `Defaults`, `Settings`, `Playing`, `KeepAspect`, `SourceViewport`, `Source`, `ResetToDefaults()`. `AnalogTVDisplay` works in .NET projects the same way, in the scene tree from the editor; it has no wrapper of its own.

The sound has its own wrapper, `AnalogTvAudio`:

```csharp
var audio = new AnalogTvAudio(tv) { Volume = 0.8f };
AddChild(audio.Node);
audio.Route(GetNode<VideoStreamPlayer>("Video"));
```

## Limitations

- The resolution is fixed at 360×270, because the faults' sizes, given in pixels, are tuned to it. `WIDTH` and `HEIGHT` also appear in `analog_tv.gd`, `shaders/common.gdshaderinc` and `csharp/AnalogTv.cs`.
- One `AnalogTV` uses 13 SubViewports. RetroTV's whole frame time on the development machine is about 6 ms, and about 9 ms with H-sync at 50%.
- The addon has not been tried with the Mobile and Compatibility (OpenGL) renderers.
- `AnalogTVAudio` computes its sound sample by sample in GDScript. In RetroTV this did not change the frame time measurably. With `tune` at 0.8 the frame time was about 7.3 ms; that includes both the picture's unsteady sync and reading the picture back for the buzz.
- In Movie Maker mode (`--write-movie`), Godot reports the two sound generators of `AnalogTVAudio` as leaked at exit; normal runs do not.
