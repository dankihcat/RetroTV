# Analog TV – Godot addon

A shader chain for Godot 4 that simulates the faults of an analog TV broadcast: snow, colour loss, ghosting, V-sync and H-sync loss, interference, chroma shift, overload and sharpness. The chain works on a 360×270 picture in 12 shader stages, every frame. The result is a texture that can be shown on any material, surface or 3D screen.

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
| `analog_tv_settings.gd` | `AnalogTVSettings` resource: the nine fault strengths, savable as a .tres preset |
| `shaders/*.gdshader` | The chain's stages and the `crt_screen.gdshader` screen material |
| `shaders/*.gdshaderinc` | Shared shader functions |
| `csharp/AnalogTv.cs` | Typed C# wrapper for the `AnalogTV` node |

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

The nine values of the `AnalogTVSettings` resource range from 0 to 1. The chain reads them every frame, so changes show at once and can be animated. One resource can be shared between several TVs, or saved as a .tres file for a preset. `reset()` restores the defaults.

| Id | Fault | Default |
| --- | --- | --- |
| `snow` | Snow; it also weakens sync | 0.11 |
| `sat` | Colour loss; above 0.35 the colour killer chatters | 0 |
| `ghost` | Ghosting | 0.11 |
| `vroll` | V-sync loss: rolling picture, visible field blanking | 0 |
| `hsync` | H-sync loss: picture tearing line by line | 0 |
| `intf` | Interference: herringbone pattern, brightness wave, sparks | 0.05 |
| `chroma` | Chroma shift | 0.05 |
| `inv` | Overload, then a negative picture | 0 |
| `sharp` | Sharpness: 0.5 is neutral, softer below, edge-peaked above | 0.04 |

`playing = false` freezes the picture, the noise and the rolling.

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

## Limitations

- The resolution is fixed at 360×270, because the faults' sizes, given in pixels, are tuned to it. `WIDTH` and `HEIGHT` also appear in `analog_tv.gd`, `shaders/common.gdshaderinc` and `csharp/AnalogTv.cs`.
- One `AnalogTV` uses 13 SubViewports. RetroTV's whole frame time on the development machine is about 6 ms, and about 9 ms with H-sync at 50%.
- The addon has not been tried with the Mobile and Compatibility (OpenGL) renderers.
