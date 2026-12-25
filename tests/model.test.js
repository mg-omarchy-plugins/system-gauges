const test = require("node:test")
const assert = require("node:assert")
const Model = require("../Model.js")

const catalog = [
  { id: "cpu.usage", group: "cpu", kind: "percent", min: 0, max: 100 },
  { id: "cpu.temp", group: "cpu", kind: "celsius", min: 20, max: 100 },
  { id: "fan.x.1", group: "fan", kind: "rpm", min: 0, max: 4500 }
]

test("settings: empty, broken and hostile files", () => {
  assert.equal(Model.parse("").set, "usage")
  assert.equal(Model.parse("{oops"), null)
  assert.equal(Model.parse("[]"), null)
  const config = Model.parse(JSON.stringify({
    set: "gone", style: "neon", interval: 1, sets: [{ id: "usage" }, { id: "Bad Id" }, { id: "a", name: "A\nB", gauges: ["cpu.temp", 5], color: "url(x)" }],
    gauges: { "cpu.usage": { color: "#ABCDEF", warnAt: "9" } }
  }))
  assert.equal(config.set, "usage")
  assert.equal(config.style, "ring")
  assert.equal(config.interval, 1000)
  assert.deepEqual(config.sets, [{ id: "a", name: "A B", gauges: ["cpu.temp"] }])
  assert.deepEqual(config.gauges, { "cpu.usage": { color: "#abcdef" } })
})

test("built-in sets split load from heat, and own sets keep the machine's order", () => {
  const config = Model.parse(JSON.stringify({ sets: [{ id: "a", gauges: ["fan.x.1", "cpu.usage", "not.here"] }] }))
  assert.deepEqual(Model.members(config, "usage", catalog), ["cpu.usage"])
  assert.deepEqual(Model.members(config, "heat", catalog), ["cpu.temp", "fan.x.1"])
  assert.equal(Model.members(config, "all", catalog).length, 3)
  assert.deepEqual(Model.members(config, "a", catalog), ["cpu.usage", "fan.x.1"])
})

test("a gauge's color wins over its set's, which wins over its group's", () => {
  const config = Model.parse(JSON.stringify({ builtIn: { heat: { color: "red", critical: "#ff0000" } }, gauges: { "cpu.temp": { color: "cyan" } } }))
  assert.equal(Model.colorOf(config, "heat", catalog[1], "color"), "cyan")
  assert.equal(Model.colorOf(config, "heat", catalog[2], "color"), "red")
  assert.equal(Model.colorOf(config, "usage", catalog[0], "color"), "green")
  assert.equal(Model.colorOf(config, "heat", catalog[1], "critical"), "#ff0000")
  assert.equal(Model.colorOf(config, "usage", catalog[1], "warning"), "yellow")
})

test("levels", () => {
  const config = Model.parse(JSON.stringify({ gauges: { "cpu.temp": { warnAt: 0 } } }))
  assert.deepEqual(Model.levels(config, catalog[1]), { warnAt: 0, critAt: 95 })
  assert.equal(Model.slotFor(94, Model.levels(config, catalog[1])), "color")
  assert.equal(Model.slotFor(95, Model.levels(config, catalog[1])), "critical")
  assert.equal(Model.slotFor(9999, Model.levels(config, catalog[2])), "color")
})

test("readings", () => {
  assert.equal(Model.fraction(60, catalog[1]), 0.5)
  assert.equal(Model.fraction(undefined, catalog[1]), 0)
  assert.equal(Model.fraction(900, catalog[0]), 1)
  assert.equal(Model.fraction(1, { kind: "bits", min: 0, max: 100 }), 0.1)
  assert.equal(Model.format("bits", 12.34e6), "12 Mbit/s")
  assert.equal(Model.format("bytes", 1.5 * 1048576), "1.5 MiB/s")
  assert.equal(Model.short("rpm", 1714), "1.7")
  assert.equal(Model.short("bits", 1000), "0")
  assert.equal(Model.format("cores", [1, 40, 3]), "40%")
})
