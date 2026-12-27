#!/usr/bin/env python3
"""Prints what the machine can measure, then one line of readings per interval.

First line:  {"catalog": [{"id", "group", "kind", "min", "max", "n"?, "label"?}]}
Then:        {"v": {id: number or [numbers]}, "t": {id: "text"}}

Everything is read from /proc and /sys, with two exceptions. NVIDIA cards only
answer to nvidia-smi, and asking keeps such a card awake: all the time with
--gpu, and otherwise only now and then, unless the card draws the screen and is
always awake. Memory temperatures that Linux does not have come from a file.
"""
import ctypes
import glob
import json
import os
import shutil
import signal
import subprocess
import sys
import threading
import time

GIB = 1024 ** 3
# {"celsius": [46.5, 40.5]}, saved by mg.ram-temp-reader or anything else.
MEMORY_FILE = "/run/mg-ram-temp-reader/temperatures.json"
MEMORY_FILE_LASTS = 30  # seconds


def read(path):
    try:
        with open(path) as handle:
            return handle.read().strip()
    except OSError:
        return None


def number(text):
    try:
        return float(text)
    except (TypeError, ValueError):
        return None


def hwmons():
    found = []
    for path in glob.glob("/sys/class/hwmon/hwmon*"):
        found.append((read(path + "/name") or "", path))
    return sorted(found, key=lambda item: (item[0], os.path.realpath(item[1])))


def saved_temperatures(path=MEMORY_FILE):
    try:
        if time.time() - os.path.getmtime(path) > MEMORY_FILE_LASTS:
            return []
        with open(path) as handle:
            values = json.loads(handle.read(4096))["celsius"]
    except (OSError, ValueError, KeyError, TypeError):
        return []
    if not isinstance(values, list):
        return []
    return [value if type(value) in (int, float) and -40 <= value <= 150 else None for value in values]


def in_pair(values):
    """The page has two dials: with more modules, the second is the hottest of the rest."""
    if len(values) < 3:
        return values
    rest = [value for value in values[1:] if value is not None]
    return [values[0], max(rest) if rest else None]


class Rates:
    """Turns counters that only grow into amounts per second."""

    def __init__(self):
        self.last = {}

    def per_second(self, key, count, now):
        before = self.last.get(key)
        self.last[key] = (count, now)
        if before is None or now <= before[1] or count < before[0]:
            return 0.0
        return (count - before[0]) / (now - before[1])


class Nvidia:
    GLANCE = 30  # seconds, long enough for an unused card to fall asleep in between
    ASLEEP = [0, None, 0, None, 0, None]
    FIELDS = "utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw,enforced.power.limit"

    def __init__(self, interval):
        self.interval = interval
        self.process = None
        self.latest = None
        self.pci = next((os.path.dirname(path) for path in glob.glob("/sys/bus/pci/devices/*/class")
                         if (read(path) or "").startswith("0x03")
                         and read(os.path.dirname(path) + "/vendor") == "0x10de"), None)
        self.present = bool(self.pci and shutil.which("nvidia-smi"))
        self.draws_screen = bool(self.pci and read(self.pci + "/boot_vga") == "1")
        self.glanced = None

    def asleep(self):
        return read(self.pci + "/power/runtime_status") == "suspended"

    def query(self):
        return ["nvidia-smi", "--id=0", "--query-gpu=" + self.FIELDS, "--format=csv,noheader,nounits"]

    def start(self):
        if self.process and self.process.poll() is None:
            return
        # The card's helper goes when this process does, however it goes.
        libc = ctypes.CDLL(None)
        self.process = subprocess.Popen(
            self.query() + ["-lms", str(self.interval)],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
            preexec_fn=lambda: libc.prctl(1, signal.SIGTERM))
        threading.Thread(target=self.follow, args=(self.process,), daemon=True).start()

    def follow(self, process):
        for line in process.stdout:
            self.take(line)

    def take(self, line):
        self.latest = [number(field.strip()) for field in line.split(",")]

    def ask_once(self):
        try:
            answer = subprocess.run(self.query(), stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=10)
            self.take(answer.stdout)
        except (OSError, subprocess.TimeoutExpired):
            self.latest = None

    def stop(self):
        if self.process and self.process.poll() is None:
            self.process.terminate()
        self.process = None

    def sample(self, watched):
        if self.asleep():
            self.stop()
            return self.ASLEEP
        if watched or self.draws_screen:
            self.start()
        elif self.glanced is None or time.monotonic() - self.glanced >= self.GLANCE:
            self.glanced = time.monotonic()
            threading.Thread(target=self.ask_once, daemon=True).start()
        return self.latest if self.latest and len(self.latest) == 6 else None


class Machine:
    def __init__(self, interval, gpu):
        self.want_gpu = gpu
        self.rates = Rates()
        self.cpu_last = {}
        self.catalog = []
        self.files = {}
        self.nvidia = Nvidia(interval)
        self.amd = None
        self.discover()

    def add(self, id, group, kind, low, high, path=None, scale=1.0, **more):
        self.catalog.append(dict(id=id, group=group, kind=kind, min=low, max=high, **more))
        if path:
            self.files[id] = (path, scale)

    def temperature(self, id, group, path, **more):
        self.add(id, group, "celsius", 20, 100, path, 1000.0, **more)

    def discover(self):
        monitors = hwmons()
        self.add("cpu.usage", "cpu", "percent", 0, 100)
        path = self.cpu_temperature(monitors)
        if path:
            self.temperature("cpu.temp", "cpu", path)
        self.add("cpu.cores", "cpu", "cores", 0, 100)

        if self.nvidia.present:
            limit = 175
            self.add("gpu.usage", "gpu", "percent", 0, 100)
            self.temperature("gpu.temp", "gpu", None)
            self.add("gpu.memory", "gpu", "percent", 0, 100)
            self.add("gpu.power", "gpu", "watts", 0, limit)
        else:
            self.discover_amd()

        self.add("memory.usage", "memory", "percent", 0, 100)
        if self.meminfo().get("SwapTotal", 0) > 0:
            self.add("memory.swap", "memory", "percent", 0, 100)
        # Listed also without a sensor: the file can turn up later.
        self.modules = [path + "/temp1_input" for name, path in monitors if name in ("spd5118", "jc42")]
        for n in (1, 2):
            self.temperature("memory.temp" + str(n), "memory", None, n=n)

        self.disks = [name for name in os.listdir("/sys/block") if os.path.exists("/sys/block/" + name + "/device")]
        if self.disks:
            self.add("disk.read", "disk", "bytes", 0, 2 * GIB)
            self.add("disk.write", "disk", "bytes", 0, 2 * GIB)
        disk = next((path for name, path in monitors if name in ("nvme", "drivetemp")), None)
        if disk:
            self.temperature("disk.temp", "disk", disk + "/temp1_input")

        self.add("net.down", "net", "bits", 0, 500e6)
        self.add("net.up", "net", "bits", 0, 500e6)
        radio = next((path for name, path in monitors if name.startswith(("iwlwifi", "ath1", "mt7", "rtw"))), None)
        if radio and os.path.exists(radio + "/temp1_input"):
            self.temperature("net.temp", "net", radio + "/temp1_input")
        self.discover_fans(monitors)

    def cpu_temperature(self, monitors):
        for name, path in monitors:
            if name not in ("coretemp", "k10temp", "zenpower", "cpu_thermal"):
                continue
            for label in sorted(glob.glob(path + "/temp*_label")):
                if (read(label) or "").startswith(("Package", "Tctl", "Tdie")):
                    return label.replace("_label", "_input")
            if os.path.exists(path + "/temp1_input"):
                return path + "/temp1_input"
        return None

    def discover_amd(self):
        for path in sorted(glob.glob("/sys/class/drm/card*/device/gpu_busy_percent")):
            self.amd = os.path.dirname(path)
            self.add("gpu.usage", "gpu", "percent", 0, 100, path)
            sensors = next(iter(glob.glob(self.amd + "/hwmon/hwmon*")), None)
            if sensors and os.path.exists(sensors + "/temp1_input"):
                self.temperature("gpu.temp", "gpu", sensors + "/temp1_input")
            if os.path.exists(self.amd + "/mem_info_vram_total"):
                self.add("gpu.memory", "gpu", "percent", 0, 100)
            for name in ("power1_average", "power1_input"):
                if sensors and os.path.exists(sensors + "/" + name):
                    cap = number(read(sensors + "/power1_cap"))
                    self.add("gpu.power", "gpu", "watts", 0, cap / 1e6 if cap else 150, sensors + "/" + name, 1e6)
                    break
            return

    def discover_fans(self, monitors):
        fans = []
        for name, path in monitors:
            for source in glob.glob(path + "/fan*_input"):
                digits = os.path.basename(source)[3:-6]
                if digits.isdigit() and read(source) is not None:
                    fans.append((name, int(digits), source))
        # ACPI repeats fans that a real driver reports better.
        if any(name != "acpi_fan" for name, _, _ in fans):
            fans = [fan for fan in fans if fan[0] != "acpi_fan"]
        for n, (name, digits, source) in enumerate(sorted(fans), 1):
            stem = source[:-6]
            more = {"n": n}
            if read(stem + "_label"):
                more["label"] = read(stem + "_label")
            self.add("fan." + name + "." + str(digits), "fan", "rpm", 0, number(read(stem + "_max")) or 5000, source, **more)

    def memory_temperatures(self):
        if not self.modules:
            return saved_temperatures()
        values = [number(read(path)) for path in self.modules]
        return [None if value is None else value / 1000 for value in values]

    def meminfo(self):
        info = {}
        for line in (read("/proc/meminfo") or "").splitlines():
            key, _, rest = line.partition(":")
            info[key] = (number(rest.split()[0]) or 0) * 1024
        return info

    def cpu(self):
        shares = []
        for line in (read("/proc/stat") or "").splitlines():
            if not line.startswith("cpu"):
                break
            name, *fields = line.split()
            fields = [int(field) for field in fields[:8]]
            total, idle = sum(fields), fields[3] + fields[4]
            old_total, old_idle = self.cpu_last.get(name, (total, idle))
            self.cpu_last[name] = (total, idle)
            spent = total - old_total
            shares.append(round(100 * (1 - (idle - old_idle) / spent), 1) if spent > 0 else 0.0)
        return shares

    def interface(self):
        for line in (read("/proc/net/route") or "").splitlines()[1:]:
            fields = line.split()
            if len(fields) > 3 and fields[1] == "00000000":
                return fields[0]
        return None

    def sample(self):
        now = time.monotonic()
        values, texts = {}, {}

        def share(id, used, total):
            if used is None or not total:
                return
            values[id] = 100 * used / total
            texts[id] = "%.1f / %.0f GiB" % (used / GIB, total / GIB)

        for id, (path, scale) in self.files.items():
            value = number(read(path))
            if value is not None:
                values[id] = value / scale

        shares = self.cpu()
        if shares:
            values["cpu.usage"], values["cpu.cores"] = shares[0], shares[1:]

        memory = self.meminfo()
        share("memory.usage", memory.get("MemTotal", 0) - memory.get("MemAvailable", 0), memory.get("MemTotal"))
        share("memory.swap", memory.get("SwapTotal", 0) - memory.get("SwapFree", 0), memory.get("SwapTotal"))

        for n, value in enumerate(in_pair(self.memory_temperatures()), 1):
            if value is not None:
                values["memory.temp" + str(n)] = value

        if self.nvidia.present:
            card = self.nvidia.sample(self.want_gpu)
            if card:
                usage, heat, used, total, power, limit = card
                for id, value in (("gpu.usage", usage), ("gpu.temp", heat), ("gpu.power", power)):
                    if value is not None:
                        values[id] = value
                share("gpu.memory", used * 1024 ** 2 if used is not None else None, total * 1024 ** 2 if total else None)
        elif self.amd:
            share("gpu.memory", number(read(self.amd + "/mem_info_vram_used")), number(read(self.amd + "/mem_info_vram_total")))

        if self.disks:
            sectors = [0, 0]
            for name in self.disks:
                fields = (read("/sys/block/" + name + "/stat") or "").split()
                if len(fields) > 6:
                    sectors[0] += int(fields[2])
                    sectors[1] += int(fields[6])
            values["disk.read"] = self.rates.per_second("read", sectors[0] * 512, now)
            values["disk.write"] = self.rates.per_second("write", sectors[1] * 512, now)

        name = self.interface()
        for id, counter in (("net.down", "rx_bytes"), ("net.up", "tx_bytes")):
            count = number(read("/sys/class/net/%s/statistics/%s" % (name, counter))) if name else None
            values[id] = self.rates.per_second(id + str(name), count * 8, now) if count is not None else 0.0

        rounded = {id: value if isinstance(value, list) else round(value, 2) for id, value in values.items()}
        return {"v": rounded, "t": texts}


def main():
    interval = next((int(arg) for arg in sys.argv[1:] if arg.isdigit()), 1000)
    interval = max(250, min(10000, interval))
    parent = os.getppid()
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    machine = Machine(interval, "--gpu" in sys.argv)
    try:
        print(json.dumps({"catalog": machine.catalog}), flush=True)
        machine.sample()
        time.sleep(0.2)
        due = time.monotonic()
        # Stops with the shell that started it.
        while os.getppid() == parent:
            print(json.dumps(machine.sample()), flush=True)
            # Measuring takes time too: keep to the clock, or the dials wait for it.
            now = time.monotonic()
            due = max(due + interval / 1000, now)
            time.sleep(due - now)
    except (BrokenPipeError, KeyboardInterrupt):
        pass
    finally:
        machine.nvidia.stop()


if __name__ == "__main__":
    main()
