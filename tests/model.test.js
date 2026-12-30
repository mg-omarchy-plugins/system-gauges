const test = require("node:test")
const assert = require("node:assert")
const Model = require("../Model.js")

const catalog = [
  { id: "cpu.usage", group: "cpu", kind: "percent", min: 0, max: 100 },
  { id: "cpu.temp", group: "cpu", kind: "celsius", min: 20, max: 100 },
  { id: "memory.temp1", group: "memory", kind: "celsius", min: 20, max: 100 },
  { id: "fan.x.1", group: "fan", kind: "rpm", min: 0, max: 4500 }
]
const gpu = { id: "gpu.usage", group: "gpu", kind: "percent", min: 0, max: 100 }
const fresh = Model.parse("")

test("settings: empty, broken, old and hostile files", () => {
  assert.deepEqual(fresh, { interval: 1000, gauges: {} })
  assert.equal(Model.parse("{oops"), null)
  assert.equal(Model.parse("[]"), null)
  // What earlier versions saved is ignored, except for the levels.
  assert.deepEqual(Model.parse(JSON.stringify({ set: "heat", style: "number", sets: [], interval: 1,
    gauges: { "cpu.temp": { color: "red", warnAt: 70, critAt: "80" }, "fan.x.1": { name: "CPU\nfan" }, bad: 5 } })),
    { interval: 1000, gauges: { "cpu.temp": { warnAt: 70 }, "fan.x.1": { name: "CPU fan" } } })
})

test("a reading is judged at once, and by its own levels", () => {
  assert.equal(Model.severity(fresh, catalog[1], 79.9), "")
  assert.equal(Model.severity(fresh, catalog[1], 80), "warning")
  assert.equal(Model.severity(fresh, catalog[1], 95), "critical")
  assert.equal(Model.severity(fresh, catalog[2], 75), "warning")
  assert.equal(Model.severity(fresh, catalog[3], 9999), "")
  assert.equal(Model.severity(fresh, catalog[1], undefined), "")
  const own = Model.parse(JSON.stringify({ gauges: { "cpu.temp": { warnAt: 0, critAt: 60 }, "fan.x.1": { warnAt: 4000 } } }))
  assert.equal(Model.severity(own, catalog[1], 59), "")
  assert.equal(Model.severity(own, catalog[1], 60), "critical")
  assert.equal(Model.severity(own, catalog[3], 4100), "warning")
})

test("the icon follows the worst reading and names only those", () => {
  assert.deepEqual(Model.worst(fresh, catalog, {}), { level: "", gauges: [] })
  assert.deepEqual(Model.worst(fresh, catalog, { "cpu.usage": 90, "cpu.temp": 50 }), { level: "warning", gauges: [catalog[0]] })
  assert.deepEqual(Model.worst(fresh, catalog, { "cpu.usage": 90, "cpu.temp": 99, "memory.temp1": 86 }),
    { level: "critical", gauges: [catalog[1], catalog[2]] })
})

test("readings", () => {
  assert.equal(Model.fraction(60, catalog[1]), 0.5)
  assert.equal(Model.fraction(undefined, catalog[1]), 0)
  assert.equal(Model.fraction(5, undefined), 0)
  assert.equal(Model.fraction(900, catalog[0]), 1)
  assert.equal(Model.fraction(1, { kind: "bits", min: 0, max: 100 }), 0.1)
  assert.deepEqual(Model.parts("bits", 12.34e6), { number: "12", unit: "Mbit/s" })
  assert.deepEqual(Model.parts("bytes", 1.5 * 1048576), { number: "1.5", unit: "MiB/s" })
  assert.deepEqual(Model.parts("percent", 14.2, "8.9 / 62 GiB"), { number: "8.9", unit: "GiB" })
  assert.deepEqual(Model.parts("percent", 14.2), { number: "14", unit: "%" })
  assert.deepEqual(Model.parts("celsius", undefined), { number: "\u{2013}", unit: "" })
  assert.equal(Model.format("celsius", 95.6), "96 °C")
  assert.equal(Model.format("percent", 90), "90%")
})

// Every cell of the grid is covered exactly once.
function covered(page) {
  const cells = {}
  page.cards.concat([page.cores], page.claude ? [page.claude] : []).forEach(card => {
    for (let row = card.row; row < card.row + card.rows; row++)
      for (let column = card.column; column < card.column + card.columns; column++)
        cells[row + "," + column] = (cells[row + "," + column] || 0) + 1
  })
  assert.equal(Object.keys(cells).length, page.columns * page.rows)
  assert.ok(Object.values(cells).every(count => count === 1))
}

test("the page closes up without fans or a graphics card, and has no holes", () => {
  const all = catalog.concat([gpu])
  const withoutFans = all.filter(gauge => gauge.group !== "fan")
  for (const claude of [true, false]) {
    for (const machine of [all, withoutFans, catalog, [catalog[0]], []]) covered(Model.layout(machine, claude))
  }
  assert.equal(Model.layout(all, true).columns, 6)
  assert.equal(Model.layout(all, true).rows, 4)
  assert.equal(Model.layout(withoutFans, true).columns, 5)
  assert.equal(Model.layout(catalog, true).rows, 3)
  assert.equal(Model.layout(catalog, false).claude, null)
})

test("the fans stand at the left and the network at the right, over all rows of dials", () => {
  const cards = Model.layout(catalog.concat([gpu]), true).cards
  const place = dial => { const card = cards.find(card => card.dials.includes(dial)); return [card.column, card.columns, card.row, card.rows] }
  assert.deepEqual(place("fan.x.1"), [0, 1, 0, 3])
  assert.deepEqual(place("net"), [5, 1, 1, 2])
  const strings = require("../i18n/en.json")
  cards.forEach(card => card.dials.filter(id => !id.startsWith("fan.")).forEach(id => assert.ok(strings["gauge." + id], id)))
})

test("both memory temperature dials keep their place without a sensor", () => {
  const dials = [].concat(...Model.layout([catalog[0]], true).cards.map(card => card.dials))
  assert.ok(dials.includes("memory.temp1") && dials.includes("memory.temp2"))
})

test("Claude limits", () => {
  const now = Date.parse("2026-12-25T12:00:00Z")
  const later = "2027-01-01T10:00:00+00:00"
  const read = data => Model.claudeLimits(JSON.stringify(data), now)
  assert.equal(Model.claudeLimits("", now), null)
  assert.equal(read({ limits: [] }), null)
  assert.equal(read({ limits: [{ label: "Session (5-hour)", percent: 0.03, resetsAt: later }] }), null)
  assert.deepEqual(read({ limits: [
    { label: "Session (5-hour)", percent: 0.03, resetsAt: later },
    { label: "Weekly (7-day)", percent: 0.415, resetsAt: later },
    { label: "Fable Weekly", percent: 1.4, resetsAt: later }
  ] }), { limits: [{ name: "", percent: 41.5 }, { name: "Fable", percent: 100 }], stale: false })
  assert.deepEqual(read({ limitsStale: true, limits: [{ label: "Weekly", percent: 0.8, resetsAt: "2026-12-25T11:00:00Z" }] }),
    { limits: [{ name: "", percent: null }], stale: true })
})

test("counting from one reading to the next", () => {
  const from = { "cpu.usage": 30, "gpu.temp": 50, "cpu.cores": [1, 2], "disk.temp": null }
  const to = { "cpu.usage": 80, "gpu.temp": 40, "cpu.cores": [3, 4], "disk.temp": 45, "fan.a.1": 900 }
  const at = share => Model.between(from, to, share)
  assert.deepEqual([0, 0.2, 0.4, 0.6, 0.8, 1].map(share => Math.round(at(share)["cpu.usage"])), [30, 40, 50, 60, 70, 80])
  assert.equal(at(0.5)["gpu.temp"], 45)
  assert.deepEqual(at(1), to)
  // What is new or not a number is there at once, and what is gone is gone.
  assert.deepEqual(at(0.2)["cpu.cores"], [3, 4])
  assert.equal(at(0.2)["disk.temp"], 45)
  assert.equal(at(0.2)["fan.a.1"], 900)
  assert.deepEqual(Model.between({ "cpu.usage": 30 }, {}, 0.5), {})
  assert.deepEqual(Model.between({}, { "cpu.usage": null }, 0.5), { "cpu.usage": null })
  assert.deepEqual(from["cpu.usage"], 30)

  // Amounts written out, as for memory, count too, unless the unit changes.
  const text = (a, b, share) => Model.between({ m: a }, { m: b }, share).m
  assert.equal(text("8.0 / 62 GiB", "9.0 / 62 GiB", 0.4), "8.4 / 62 GiB")
  assert.equal(text("8.0 / 62 GiB", "9.0 / 62 GiB", 1), "9.0 / 62 GiB")
  assert.equal(text("900 / 62 MiB", "1.2 / 62 GiB", 0.4), "1.2 / 62 GiB")
  assert.equal(text(undefined, "9.0 / 62 GiB", 0.4), "9.0 / 62 GiB")
})
