# Wanna Pizza?

A Garmin Connect IQ **data field** that turns your workout into a pizza-seeking adventure.
It converts the calories you burn into guilt-free pizza slices (1 slice = 288 kcal by default) and
shows them on your watch or bike computer while you train.

Available on the Connect IQ Store:
[Wanna Pizza?](https://apps.garmin.com/apps/9e0377c7-f999-4371-b4a8-e0cbfceaa541)

![Screenshots](store-screenshots/07-pizza-party.png)

## Features

- Shows up to three slices side by side. The current slice fills up in colour in a round arc
  from the tip outwards (like a pie eaten from the middle) as you burn calories. Past three slices it shows one slice and a count
  (for example, `x 3.8`).
- Sizes the slices to the data field and keeps them inside round bezels, in every layout.
- Follows the data field's background colour (dark mode).
- Pops up a "+1 Slice!" alert (CIQ 3.2+) with a tone or vibration each time you earn a whole
  slice.
- Records guilt-free slices to the activity FIT file: a chart, the total slices and the
  whole pizzas they make (8 slices each) in the Garmin Connect activity summary.
- Lets you set how many calories a slice is worth ("Calories per slice", 10-5000 kcal,
  default 288) in the Connect IQ / Garmin Connect app settings.
- Supports 178 devices: watches and Edge bike computers.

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

Connect IQ 1.x devices draw bitmaps without transparency. `monkey.jungle` gives them the
slices from `resources-ciq1/`, flattened onto white and onto black (for dark backgrounds),
and the `(:ciq1)` code that picks between them. The black copies stop at 70 px.

### Pizza images

The slices in `resources/drawables/` are generated from `art/pizza_orig.png`:

```sh
python3 art/make_slices.py art/pizza_orig.png resources/drawables 18,24,32,42,54,70,90,116
python3 art/flatten_ciq1.py     # then refresh resources-ciq1/
python3 art/make_mono.py resources-mono/drawables 18,24,32,42,54,70,90,116
python3 art/make_icons.py       # launcher icons in every device's size
```

1-bit screens (Instinct, Descent G1, Edge 130) get black-and-white slices from
`art/make_mono.py`, redrawn from the parts of the clip art: a white slice with black
pepperoni, peppers and crust line, and a black outer edge, so it reads on black and on white
fields. The part not earned yet is the outer outline only (`ghost`: black, for light fields;
`ghostb`: white, for dark fields). `art/make_icons.py` adds `resources-mono` and the `(:mono)`
annotation to those devices in `monkey.jungle`.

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
  wannapizzaView.mc          the data field: calories -> slices, layout, alerts, FIT fields
resources/
  drawables/                 launcher icon, slice and grey "ghost" bitmaps in 8 sizes
  strings/                   app name, FIT field and setting labels
  settings/                  "Calories per slice" setting and its default
  fitcontributions/          how FIT fields appear in Garmin Connect
resources-ciq1/              slices flattened onto white and black for Connect IQ 1.x devices
resources-kor/               Korean text for Garmin Connect (settings, activity charts)
resources-icon-<W>x<H>/      launcher icons for devices whose icon size is not 40x40
art/                         source pizza image and the script that makes the slices
store-screenshots/           Connect IQ Store preview images
```


## License

[MIT](LICENSE)
