# Wanna Pizza?

A Garmin Connect IQ **data field** that turns your workout into a pizza-seeking adventure.
It converts the calories you burn into guilt-free pizza slices (1 slice = 288 kcal) and
shows them on your watch or bike computer while you train.

Available on the Connect IQ Store:
[Wanna Pizza?](https://apps.garmin.com/apps/9e0377c7-f999-4371-b4a8-e0cbfceaa541)

![Screenshots](store-screenshots/05-fr965-1094.png)

## Features

- Shows up to three slices side by side, with the current slice filling up as you burn
  calories. Past three slices it shows one slice and a count (for example, `x 3.8`).
- Records "Guilt-free Pizzas" to the activity FIT file, so you can see it in Garmin Connect.
- Supports 166 devices: watches and Edge bike computers.

### In development (next version)

- Vector-drawn pizza art that scales cleanly to any field size and uses less memory
- Layout that fits the field and keeps slices inside round bezels
- Dark mode that follows the data field's background colour
- A "+1 Slice!" alert with a tone or vibration for each whole slice earned (CIQ 3.2+)
- A "Total Pizzas" value in the Garmin Connect activity summary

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
`manifest.xml`. It skips the devices in `excluded-devices.txt`. Those devices ran out of
memory at startup in the simulator.

## Project layout

```
manifest.xml                 app id, version, supported devices, permissions
monkey.jungle                build configuration
build.sh                     build / export helper
excluded-devices.txt         devices left out of the manifest
source/
  wannapizzaApp.mc           application entry point
  wannapizzaView.mc          the data field: calories -> slices, layout, alerts, FIT fields
  PizzaArt.mc                vector pizza slice drawing
resources/
  drawables/                 launcher icon
  strings/                   app name and FIT field labels
  fitcontributions/          how FIT fields appear in Garmin Connect
store-screenshots/           Connect IQ Store preview images
```


## License

[MIT](LICENSE)
