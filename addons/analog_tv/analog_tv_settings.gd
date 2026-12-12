@tool
class_name AnalogTVSettings
extends Resource
## The fault strengths of the analog TV chain, each 0-1 (inv and enc are switches: 0 off, 1 on). Saved as a .tres
## file it makes a preset that any AnalogTV or AnalogTVDisplay can use; the chain reads the values every frame, so
## changes show at once.

const IDS: PackedStringArray = ["snow", "sat", "ghost", "vroll", "hsync", "intf", "chroma", "inv", "sharp", "tune", "enc"]
const DEFAULTS := {
	"snow": 0.11, "sat": 0.0, "ghost": 0.11, "vroll": 0.0, "hsync": 0.0,
	"intf": 0.05, "chroma": 0.05, "inv": 0.0, "sharp": 0.04, "tune": 0.5, "enc": 0.0,
}

## Receiver noise of a weak signal; it also weakens sync.
@export_range(0.0, 1.0) var snow := 0.11
## Colour loss; above 0.35 the colour killer chatters between colour and black and white.
@export_range(0.0, 1.0) var sat := 0.0
## Multipath echoes to the right of every edge.
@export_range(0.0, 1.0) var ghost := 0.11
## V-hold: how unstable the field sync is. Locked, the picture bounces a little; now and then it slips and jumps
## out, showing the field blanking near the top or the bottom, until it catches the field sync again, more and more
## often and for longer; at 1 it never locks. The field blanking rises with it.
@export_range(0.0, 1.0) var vroll := 0.0
## Horizontal sync loss: lines tear sideways where the picture is darker than the raised sync.
@export_range(0.0, 1.0) var hsync := 0.0
## Herringbone pattern, brightness wave and sparks; it also weakens sync a little.
@export_range(0.0, 1.0) var intf := 0.05
## Colour shifted to the right of the luma and smeared.
@export_range(0.0, 1.0) var chroma := 0.05
## Inversion, on or off: 0 is the normal picture, 1 the negative (only the active video; see inverted()).
@export_range(0.0, 1.0, 1.0) var inv := 0.0
## Sharpness: 0.5 is neutral, below it softens with ringing, above it peaks the edges.
@export_range(0.0, 1.0) var sharp := 0.04
## Fine tuning: 0.48-0.52 is tuned. Tuned low, the colour and the sound go and snow and hiss come in at once, until
## nothing else is left. Tuned high, the picture sharpens and the colour swells, then the colour drops out and the
## picture breaks up into vertical contour lines over zigzag interference, which swells until, near the end, the
## picture turns to snow all at once; the video leaks into the sound as a buzz that follows the picture (AnalogTVAudio) before hiss takes over.
@export_range(0.0, 1.0) var tune := 0.5

## Encoded channel, on or off: the blanking is raised 30% of the way to white (60% while the video is negative)
## and a white stripe cuts each line sync pulse in two, so the line sync tears with the picture (see encoded()).
@export_range(0.0, 1.0, 1.0) var enc := 0.0

## The tuned zone of the fine tuning: anywhere in it the picture and the sound are clean.
const TUNED_FROM := 0.48
const TUNED_TO := 0.52


## How far the set is tuned low (x) and high (y), 0-1 each, from the tuned zone's edge to the end of the scale.
func detuning() -> Vector2:
	return Vector2(clampf((TUNED_FROM - tune) / TUNED_FROM, 0.0, 1.0),
			clampf((tune - TUNED_TO) / (1.0 - TUNED_TO), 0.0, 1.0))


## Whether the picture is negative: inv is a switch, from 0.5 up it is on.
func inverted() -> bool:
	return inv >= 0.5


## Whether the channel is encoded: enc is a switch, from 0.5 up it is on.
func encoded() -> bool:
	return enc >= 0.5


func reset() -> void:
	for id in IDS:
		set(id, DEFAULTS[id])
