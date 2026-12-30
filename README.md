# System gauges

[![Version](https://img.shields.io/github/v/release/mg-omarchy-plugins/system-gauges?label=version)](https://github.com/mg-omarchy-plugins/system-gauges/releases)

An [Omarchy](https://omarchy.org) shell plugin: one round gauge in the bar that turns amber when something runs hot or full and red when it is critical. Click it for a page with every reading.

- The page shows load and temperatures of the processor, graphics card, memory, disk and Wi-Fi, up to three fans, disk and network speeds, and one bar for each processor thread.
- Each group has its own color. A reading that is too high turns its number amber or red, and hovering the icon names the worst.
- The dials glide from one reading to the next, and their numbers count along ten times a second.
- It finds what your computer can measure by itself. Without fans or a graphics card the page closes up.
- If you use Claude Code, the weekly limits are there too, from what Omarchy's own agents panel already saved. The plugin does not touch your account.

## Install

```bash
omarchy plugin add https://github.com/mg-omarchy-plugins/system-gauges
omarchy plugin enable mg.system-gauges --section left
```

It needs `python`, and `nvidia-smi` for NVIDIA cards. `Esc` or a click elsewhere closes the page. To open it with a key, bind `omarchy-shell shell toggle mg.system-gauges`.

## RAM temperatures

The dials **RAM 1 temp** and **RAM 2 temp** are always there, but on many laptops they are dimmed and show a dash. DDR5 memory does have a temperature sensor. When the firmware write-protects the chip it sits on, though, Linux leaves the sensor alone, because it caused trouble when waking from sleep.

Reading it still works, but takes administrator rights, which a shell plugin does not have. A separate plugin does that in the background: [RAM temperature reader](https://github.com/mg-omarchy-plugins/ram-temp-reader). Install it and the two dials fill in.

Anything else can fill them too, by saving this to `/run/mg-ram-temp-reader/temperatures.json` at least every 30 seconds:

```json
{ "celsius": [46.5, 40.5] }
```

With more than two modules, the second dial shows the hottest of the rest. Where Linux does report the temperatures, neither is needed.

## On a screen of its own

With [Systems monitor](https://github.com/mg-omarchy-plugins/systems-monitor) the same page can fill a small extra monitor all the time, in turn with pages of other plugins. There is nothing to set up here.

## Settings

There is no settings window. Create `~/.config/omarchy/system-gauges.json` to change something; it applies when you save it.

```json
{
  "interval": 1000,
  "gauges": {
    "cpu.temp": { "warnAt": 85, "critAt": 98 },
    "disk.temp": { "warnAt": 0, "critAt": 0 },
    "net.down": { "max": 1000000000 }
  }
}
```

| Key | Is |
|---|---|
| `interval` | Milliseconds between readings, 250 to 10000. The dials glide from one to the next, so 500 looks livelier than the usual 1000 |
| `warnAt`, `critAt` | From where a gauge is amber and red; 0 is never |
| `max` | The value at which the ring is full |
| `name` | Another name for the dial, up to 16 characters |

Usual levels:

| Gauge | Amber | Red |
|---|---|---|
| `cpu.usage` | 85% | 95% |
| `cpu.temp` | 80 °C | 95 °C |
| `gpu.temp` | 75 °C | 85 °C |
| `gpu.memory` | 80% | 92% |
| `memory.usage` | 75% | 90% |
| `memory.swap` | 50% | 80% |
| `memory.temp1`, `memory.temp2` | 75 °C | 85 °C |
| `disk.temp` | 60 °C | 75 °C |
| `net.temp` | 75 °C | 90 °C |

`gpu.usage`, `gpu.power`, `disk.read`, `disk.write`, `net.down`, `net.up` and the fans have none until you set them. `python3 sampler.py` in the plugin's folder lists the ids of your fans.

## Good to know

- Disk and network rings use a square-root scale, so everyday speeds show: a quarter of the most fills half the ring.
- Asking an NVIDIA card for its readings keeps it awake. On a laptop that can switch the card off, it is only asked every 30 seconds while the page is closed, and not at all while it sleeps. A page that is always on a screen keeps the card awake.
- Version 0.1 had rings in the bar, sets, custom colors and a settings window. Those are gone; the levels in your settings file still count. If you had added a second entry with `"part": "icon"` to `shell.json`, remove it.

## Develop

```bash
node --test tests/
python3 tests/test_sampler.py
python3 sampler.py 1000 --gpu
omarchy plugin validate .
```

## Versions

The [releases page](https://github.com/mg-omarchy-plugins/system-gauges/releases) says what changed in each version. The middle number goes up for new features, the last one for fixes. `omarchy plugin update mg.system-gauges` brings the newest.

## License

[MIT](LICENSE)
