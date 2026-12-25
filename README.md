# System gauges

An [Omarchy](https://omarchy.org) shell plugin that shows load, temperatures, fans and speeds as small ring gauges in the bar.

- It finds what your machine can measure by itself: CPU and its cores, NVIDIA or AMD graphics, memory, swap, disk, network and fans.
- Gauges come in sets. **Usage**, **Temperatures** and **Everything** are built in, and you can make your own.
- Colors follow your theme. Any gauge or whole set can have its own, also for warning and critical, and you choose from which value those apply.
- Rings alone, or rings with a number inside.

## Install

```bash
omarchy plugin add https://github.com/mg-omarchy-plugins/system-gauges
omarchy plugin enable mg.system-gauges --section left
```

Click the gauges to open the window. For a button elsewhere in the bar as well, add a second entry to a section of `bar.layout` in `~/.config/omarchy/shell.json`:

```json
{ "id": "mg.system-gauges", "part": "icon" }
```

The window can hide that button and bring it back. It needs `python`, and `nvidia-smi` for NVIDIA cards.

## Use

Right-click the gauges or the button for the next set. In the window, click a gauge to color it, or the name of the set to color all of it. Clicking a picked color again undoes it.

| Key | Does |
|---|---|
| Arrows | Choose a gauge, or the whole set above the first |
| `Tab`, `1` to `9` | Switch sets |
| `n` | New set, starting as a copy of the one shown |
| `Space` | Put the gauge in your set, or take it out |
| `r`, `x` | Rename or delete your set |
| `Esc` | Close |

From scripts:

```bash
omarchy-shell mg.system-gauges set heat      # usage, heat, all, or the id of your own
omarchy-shell mg.system-gauges next
omarchy-shell mg.system-gauges style number  # or ring
omarchy-shell mg.system-gauges icon false
```

Settings are kept in `~/.config/omarchy/system-gauges.json`. Two are only there: `interval`, in milliseconds, and `max` for a gauge under `gauges`, the value at which its ring is full.

## Good to know

- Disk and network rings use a square-root scale, so everyday speeds show: a quarter of the most fills half the ring.
- The core bars become one ring, for the busiest core, in the window and on a vertical bar.
- On a laptop that can switch its NVIDIA card off, showing a GPU gauge keeps the card awake. A set without one lets it sleep.

## Develop

```bash
node --test tests/
python3 sampler.py 1000 --gpu
omarchy plugin validate .
```

## License

[MIT](LICENSE)
