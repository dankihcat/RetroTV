# RetroTV

Godot 4.8 (.NET) projekt: egy régi tévékészülék 3D-modellje egy szobában, a képernyőjén az analóg TV-jelzavarok szimulációjával. A hatások a danki.hu/tv-mixer oldal kombinált tévéjének shaderes átültetései: hangyás kép, szaturációvesztés, szellemkép, V-sync és H-sync vesztés, interferencia, színcsúszás, képinverzió és élesség.

## Előfeltételek

- Godot 4.8 .NET (mono) változat
- .NET 10 SDK

## Megnyitás és futtatás

1. A `project.godot` megnyitása a Godot-szerkesztőben.
2. Futtatás az F5 billentyűvel. Első indításkor a szerkesztő lefordítja a C#-projektet.

## Kezelés

| Művelet | Hatás |
|---|---|
| Source | Tesztábra vagy a `videos` mappa egyik videója |
| Pause / Play | A kép és a zaj megállítása |
| Clean signal | A zavarmentes forráskép |
| Csúszkák | Az egyes zavarok erőssége; az „All to defaults” visszaállítja az alapértékeket |
| Volume | A videó hangereje |
| Jobb egérgomb + húzás | Körbenézés |
| Görgő | Közelítés, távolítás |
| H | A vezérlőpanel elrejtése |
| F11 | Teljes képernyő |

## Felépítés

- `addons/analog_tv/` – a jelfeldolgozó lánc önálló, más projektbe másolható Godot-bővítményként; leírása az [addons/analog_tv/README.md](addons/analog_tv/README.md) fájlban. Az `analog_tv.gd` 360×270-es SubViewportok sorát építi fel, mindegyikben egy-egy shader dolgozza fel az előző lépés képét. A sorrend: szellemkép, élesség, színcsúszás, H-sync (három menetben), V-sync, inverzió, interferencia, hangyás kép, szaturáció. A képkockánkénti véletlen és állapotfüggő értékeket (színkioltó, gördülési fázis, interferencia-szikrák) 30 képkocka/s ütemben számolja, mint a webes változat. A shaderek a `shaders/` almappában, a C#-os burkoló (`AnalogTv`) a `csharp/` almappában van.
- `scripts/Main.cs` – a szoba, a modell, a kamera és a vezérlőpanel. A láncot az `AnalogTv` burkolón át használja. A modell képernyősíkjai közül csak az üreset hagyja láthatóan, és arra teszi a lánc kimenetét a `crt_screen.gdshader` anyaggal, `Local XZ` módban.
- `scripts/TestCard.cs` – a webes változat tesztábrája.

A H-sync sorról sorra épülő állapota (lendkerék, feketeszint-befogás, színreferencia) a `sync_state` lépésben készül: soronként egy fragmens fut, és mindegyik a 0. sortól számolja végig a saját soráig. Így compute shader nélkül, bármelyik renderelővel működik.

## Saját videó hozzáadása

A git-tároló a mérete miatt nem tartalmazza a Kellogg's-reklámot. A program nélküle a tesztábrával indul. Visszaállításához a WebM-fájl a CREDITS.md-ben megadott Wikimedia Commons-oldalról tölthető le, majd az alábbi paranccsal `videos/kelloggs_corn_flakes_1950s.ogv` néven alakítható át.

A Godot csak Theora (`.ogv`) videót játszik le. Más formátumú videó például ffmpeg-gel alakítható át, majd a `videos` mappába kerül, és a Source listában megjelenik:

```
ffmpeg -i bemenet.mp4 -vf "scale=-2:480,fps=30" -c:v libtheora -q:v 7 -c:a libvorbis -q:a 4 videos/kimenet.ogv
```

## Ellenőrzés parancssorból

A program a `--` utáni kapcsolókkal szerkesztő nélkül is ellenőrizhető:

```
Godot_v4.8-stable_mono_win64_console.exe --path . -- --source=0 --set=hsync:30,snow:0 --shot=kep.png
```

| Kapcsoló | Jelentés |
|---|---|
| `--source=<n>` | Forrás sorszáma (0 = tesztábra) |
| `--set=azonosító:érték,...` | Csúszkák beállítása (azonosítók: snow, sat, ghost, vroll, hsync, intf, chroma, inv, sharp) |
| `--zoom=<szorzó>` | Közelítés |
| `--hide-panel` | A panel elrejtése |
| `--shot=<fájl.png>` | Képernyőkép és a lánc 360×270-es képe (`<fájl>_picture.png`) mentése, az átlagos képkockaidő kiírása, majd kilépés |
| `--frames=<n>` | Hányadik képkockánál készüljön a kép (alapértelmezés: 90) |

## Felhasznált anyagok

A modell és a videó forrása és licence a `CREDITS.md` fájlban található.
