# Wanna Pizza?

A Garmin Connect IQ **data field** that turns your workout into a pizza-seeking adventure.
It converts the calories you burn into guilt-free pizza slices (1 slice = 288 kcal), or
beers, ramen or fried chicken, and shows them on your watch or bike computer while you train.

Available on the Connect IQ Store:
[Wanna Pizza?](https://apps.garmin.com/apps/9e0377c7-f999-4371-b4a8-e0cbfceaa541)

![Screenshots](store-screenshots/07-pizza-party.png)

## Features

- Pick your treat in the settings:

  | Food | Serving | kcal | Source |
  |---|---|---|---|
  | Pizza (default) | 1 slice | 288 | |
  | Beer | 500 ml | 215 | USDA, regular beer: 43 kcal/100 ml |
  | Ramen | 1 pack (120 g) | 500 | Nongshim Shin Ramyun label |
  | Fried chicken | 1 drumstick | 193 | USDA, batter-fried drumstick with skin |

  Or set your own calories per serving (10-5000 kcal).
- Shows up to three servings side by side. The current one fills up in colour as you burn
  calories (a pizza slice from the tip, a beer from the bottom). Past three it shows one
  and a count (for example, `x 3.8`).
- Before you start, shows what you earned this week (Monday to Sunday), for example
  `This week: 12`.
- Sizes the slices to the data field and keeps them inside round bezels, in every layout.
- Follows the data field's background colour (dark mode).
- Pops up a "+1 Slice!" alert (CIQ 3.2+) with a tone or vibration each time you earn a whole
  serving.
- Records "Guilt-free Treats" to the activity FIT file: a chart and a total in the Garmin
  Connect activity summary.
- Supports 178 devices: watches and Edge bike computers. On the Connect IQ 1.x devices
  (fēnix 3, Forerunner 230/235/630/920XT, vívoactive, D2 Bravo, epix), which give a data
  field as little as 16 KB of memory, it shows pizza only and no weekly total.

## Building

### Requirements

- [Connect IQ SDK](https://developer.garmin.com/connect-iq/sdk/), installed with the SDK
  Manager. The app is developed with SDK 9.3.1.
- The device definitions for your target devices, also downloaded with the SDK Manager
- A developer key (`.der`). Store updates must be signed with the same key as the
  original release.

`build.sh` finds the SDK through `~/.Garmin/ConnectIQ/current-sdk.cfg`. You can override
it with these environment variables:

| Variable  | Default                                   |
|-----------|-------------------------------------------|
| `CIQ_SDK` | the SDK named in `current-sdk.cfg`        |
| `CIQ_KEY` | `~/.Garmin/ConnectIQ/developer_key.der`   |

### Commands

```sh
./build.sh                  # build for the default device (fenix5) -> bin/wannapizza.prg
./build.sh <device>         # build for one device, e.g. ./build.sh fr965
./build.sh run [device]     # build, then run in the simulator
./build.sh products         # regenerate <iq:products> in manifest.xml (see below)
./build.sh all              # build every product -> bin/<device>/wannapizza.prg
./build.sh export           # build the store package -> bin/wannapizza.iq
```

To build a release for the store:

```sh
CIQ_KEY=/path/to/your/developer_key.der ./build.sh export
```

Then upload `bin/wannapizza.iq` in the Connect IQ developer dashboard. Raise `version`
in `manifest.xml` before each upload.

### Supported devices

`./build.sh products` lists every downloaded device that supports data fields in
`manifest.xml`. It skips any device listed in `excluded-devices.txt` (none at the moment).

`monkey.jungle` builds the Connect IQ 1.x devices without the other foods
(`resources-foods/`, code annotated `(:foods)`) and the weekly total (`(:weekly)`), so they
fit in 16 KB. They also draw bitmaps without transparency, so they get pizza slices
flattened onto white from `resources-ciq1/`.

### Food images

`art/<food>_orig.png` are the source images. Pizza is a clip-art slice; beer, ramen and
chicken are drawn by `art/draw_foods.py`. Generate every bitmap, the `drawables.xml` files
and `source/FoodArt.mc` with:

```sh
python3 art/draw_foods.py art      # only after changing the drawings
python3 art/make_food_art.py
```

Each food comes in 7 heights (18-90 px), in colour and as a grey "ghost" for the part not
yet earned. Colour bitmaps have at most 15 colours and ghosts 3 greys, each with an explicit
palette: with transparency that is 16 and 4 palette entries, so they are stored at 4 and 2
bits per pixel. One more colour would double their size in the `.prg`.

The data field picks the largest size that fits the field. On devices before CIQ 4 it also
limits the size by free memory.

## Project layout

```
manifest.xml                 app id, version, supported devices, permissions
monkey.jungle                build configuration
build.sh                     build / export helper
excluded-devices.txt         devices left out of the manifest
source/
  wannapizzaApp.mc           application entry point
  wannapizzaView.mc          the data field: calories -> servings, layout, alerts, FIT
                             fields, weekly total
  FoodArt.mc                 generated: bitmap sizes and resource ids
resources/
  drawables/                 launcher icon, pizza bitmaps
  strings/                   app name, FIT field and setting labels
  settings/                  food and custom calories settings
  fitcontributions/          how FIT fields appear in Garmin Connect
resources-foods/             beer, ramen and chicken bitmaps (not on Connect IQ 1.x)
resources-ciq1/              pizza flattened onto white for Connect IQ 1.x devices
art/                         source images and the scripts that make the bitmaps
store-screenshots/           Connect IQ Store preview images
```


## License

[MIT](LICENSE)
