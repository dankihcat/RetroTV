@tool
class_name AnalogTVSettings
extends Resource
## The nine fault strengths of the analog TV chain, each 0-1. Saved as a .tres file it makes a preset that any
## AnalogTV or AnalogTVDisplay can use; the chain reads the values every frame, so changes show at once.

const IDS: PackedStringArray = ["snow", "sat", "ghost", "vroll", "hsync", "intf", "chroma", "inv", "sharp"]
const DEFAULTS := {
	"snow": 0.11, "sat": 0.0, "ghost": 0.11, "vroll": 0.0, "hsync": 0.0,
	"intf": 0.05, "chroma": 0.05, "inv": 0.0, "sharp": 0.04,
}

## Receiver noise of a weak signal; it also weakens sync.
@export_range(0.0, 1.0) var snow := 0.11
## Colour loss; above 0.35 the colour killer chatters between colour and black and white.
@export_range(0.0, 1.0) var sat := 0.0
## Multipath echoes to the right of every edge.
@export_range(0.0, 1.0) var ghost := 0.11
## Vertical sync loss: the field rolls and the field blanking interval shows.
@export_range(0.0, 1.0) var vroll := 0.0
## Horizontal sync loss: lines tear sideways where the picture is darker than the raised sync.
@export_range(0.0, 1.0) var hsync := 0.0
## Herringbone pattern, brightness wave and sparks; it also weakens sync a little.
@export_range(0.0, 1.0) var intf := 0.05
## Colour shifted to the right of the luma and smeared.
@export_range(0.0, 1.0) var chroma := 0.05
## Overload: bright parts fold back towards black, then the picture turns negative.
@export_range(0.0, 1.0) var inv := 0.0
## Sharpness: 0.5 is neutral, below it softens with ringing, above it peaks the edges.
@export_range(0.0, 1.0) var sharp := 0.04


func reset() -> void:
	for id in IDS:
		set(id, DEFAULTS[id])
