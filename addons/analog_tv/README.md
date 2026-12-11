# Analog TV – Godot-bővítmény

Analóg TV-adás hibáit szimuláló shaderlánc Godot 4-hez: hangyás kép, színvesztés, szellemkép, V-sync és H-sync vesztés, interferencia, színcsúszás, túlvezérlés és élesség. A lánc 360×270 képpontos képen dolgozik, 12 shaderlépésben, minden képkockában. Az eredmény egy textúra, amely bármilyen anyagon, felületen vagy 3D-s képernyőn megjeleníthető.

A vezérlés GDScriptben készült, így a bővítmény .NET nélküli projektben is működik. .NET-es projektekhez egy vékony C#-os burkoló is tartozik.

## Követelmények

- Godot 4. A bővítmény Godot 4.8-on, Forward+ renderelővel ellenőrzött.
- A C#-os burkolóhoz a Godot .NET-változata. GDScript-projektben a `csharp/` mappa törölhető.

## Telepítés

1. Az `addons/analog_tv` mappa másolása a célprojekt `addons/` mappájába.
2. A projekt megnyitása a szerkesztőben, hogy a Godot regisztrálja az osztályokat (`AnalogTV`, `AnalogTVDisplay`, `AnalogTVSettings`).

Bővítményt engedélyezni nem kell: az osztályok a másolás után azonnal elérhetők, a „Create New Node” ablakban is.

## Fájlok

| Fájl | Szerep |
| --- | --- |
| `analog_tv.gd` | `AnalogTV` csomópont: a lánc felépítése és képkockánkénti vezérlése |
| `analog_tv_display.gd` | `AnalogTVDisplay`: teljes képernyős (vagy tetszőleges méretű) mód egy SubViewport tartalmára |
| `analog_tv_settings.gd` | `AnalogTVSettings` erőforrás: a kilenc hibaerősség, .tres előbeállításként menthető |
| `shaders/*.gdshader` | A lánc lépései és a `crt_screen.gdshader` képernyőanyag |
| `shaders/*.gdshaderinc` | Közös shaderfüggvények |
| `csharp/AnalogTv.cs` | Típusos C#-os burkoló az `AnalogTV` csomóponthoz |

## Használati módok

### Textúraszűrő

Az `AnalogTV` csomópont bemenetként egy textúrát kap, és a zavart képet textúraként adja vissza. A bemenet lehet bármilyen `Texture2D`, például egy másik viewport textúrája vagy egy videó képe.

```gdscript
var tv := AnalogTV.new()
tv.input_texture = $Camera/SubViewport.get_texture()
tv.settings.snow = 0.4
add_child(tv)
$TextureRect.texture = tv.get_output_texture()
```

A `keep_aspect` (alapértelmezés: be) fekete sávokkal tartja a bemenet oldalarányát, kikapcsolva a kép 4:3-ra nyúlik. Bemeneti textúra helyett 2D-s csomópontok is rajzolhatók közvetlenül a lánc elejére: ami a `source_viewport` gyermeke, az lesz a kép. A `get_source_texture()` a zavar nélküli bemenetet adja, összehasonlításhoz.

### Teljes képernyős effekt

Az `AnalogTVDisplay` egy `SubViewportContainer`, és ugyanúgy használható: alá egy `SubViewport` kerül, abba a játék jelenete. A csomópont a SubViewport képét a láncon átvezetve jeleníti meg. Teljes képernyős effekthez a „Full Rect” horgonyzás kell.

```
AnalogTVDisplay   (Full Rect)
└── SubViewport
    └── Game      (a játék jelenete)
```

A beállítások az ellenőrben (Inspector) a `settings` erőforráson módosíthatók. Az egér- és érintésesemények a SubViewportba jutnak. A lánc kimenete pontosan ugyanarra a téglalapra kerül vissza, ezért a kattintások ott érkeznek, ahol a kép látszik. A játék teljes felbontásban renderelődik, majd 360×270-re kicsinyítve megy át a láncon; a `stretch_shrink` tulajdonsággal a renderelés felbontása csökkenthető.

### CRT-képernyőanyag

A `crt_screen.gdshader` egy fénynek nem kitett (unshaded) térbeli anyag, halvány pásztasorokkal és sötétebb szélekkel. A legegyszerűbb használat az `AnalogTV` `screens` listája: az ide felvett háló a `_ready()` során megkapja az anyagot a lánc kimenetével.

```gdscript
var tv := AnalogTV.new()
tv.input_texture = preload("res://ui/broadcast.png")
tv.screens.append($TV/Screen)
add_child(tv)
```

Ha a hálónak már van `ShaderMaterial` felülírása (`material_override`), az `AnalogTV` csak a `picture` paraméterét állítja be. Így az anyag a szerkesztőben is beállítható:

| Paraméter | Jelentés |
| --- | --- |
| `picture` | A megjelenítendő kép; a `screens` lista ezt tölti ki |
| `uv_source` | `Mesh UV`: a háló UV-koordinátái; `Local XZ`: a háló helyi x és z koordinátája, ha a háló UV-je egy textúraatlaszba mutat |
| `x_range`, `z_range` | `Local XZ` módban a háló kiterjedése (AABB) x és z irányban |
| `screen_aspect` | A képernyő szélesség/magasság aránya; 4:3 felett a kép oldalt levágódik, mint a túlpásztázásnál |
| `flip_x`, `flip_y` | Tükrözés, ha a kép fordítva jelenik meg |
| `brightness` | Fényerő-szorzó |

## Beállítások

Az `AnalogTVSettings` erőforrás kilenc értéke 0 és 1 között van. A lánc minden képkockában kiolvassa őket, ezért a változás azonnal látszik, animálható is. Egy erőforrás több tévé között megosztható, vagy .tres fájlként előbeállításnak menthető. A `reset()` visszaállítja az alapértékeket.

| Azonosító | Zavar | Alapérték |
| --- | --- | --- |
| `snow` | Hangyás kép; a szinkront is gyengíti | 0,11 |
| `sat` | Színvesztés; 0,35 felett a színölő villog | 0 |
| `ghost` | Szellemkép | 0,11 |
| `vroll` | V-sync vesztés: gördülő kép, látható mezőkioltás | 0 |
| `hsync` | H-sync vesztés: soronként elcsúszó kép | 0 |
| `intf` | Interferencia: halszálkaminta, fényerőhullám, szikrák | 0,05 |
| `chroma` | Színcsúszás | 0,05 |
| `inv` | Túlvezérlés, majd negatív kép | 0 |
| `sharp` | Élesség: 0,5 semleges, alatta lágyabb, felette élkiemelt | 0,04 |

A `playing = false` megállítja a képet, a zajt és a gördülést.

## C#

A `csharp/AnalogTv.cs` létrehozza a GDScript-csomópontot, és típusos tulajdonságokat ad hozzá:

```csharp
using AnalogTvAddon;

var tv = new AnalogTv { InputTexture = GetNode<SubViewport>("Camera/SubViewport").GetTexture() };
AddChild(tv.Node);
tv["snow"] = 0.4f;
GetNode<TextureRect>("Screen").Texture = tv.Output;
```

További tagok: `Ids`, `Defaults`, `Settings`, `Playing`, `KeepAspect`, `SourceViewport`, `Source`, `ResetToDefaults()`. Az `AnalogTVDisplay` .NET-es projektben is a jelenetfában, a szerkesztőből használható; ehhez nincs külön burkoló.

## Korlátok

- A felbontás rögzített 360×270, mert a zavarok képpontban megadott méretei erre vannak hangolva. A `WIDTH` és `HEIGHT` értéke az `analog_tv.gd`, a `shaders/common.gdshaderinc` és a `csharp/AnalogTv.cs` fájlban is szerepel.
- Egy `AnalogTV` 13 SubViewportot használ. A RetroTV teljes képkockaideje a fejlesztői gépen kb. 6 ms, 50%-os H-sync mellett kb. 9 ms.
- A Mobile és a Compatibility (OpenGL) renderelővel a bővítmény nincs kipróbálva.
