const test = require("node:test")
const assert = require("node:assert")
const Model = require("../Model.js")

const catalog = [
  { id: "cpu.usage", group: "cpu", kind: "percent", min: 0, max: 100 },
  { id: "cpu.temp", group: "cpu", kind: "celsius", min: 20, max: 100 }
]
const fresh = () => Model.parse("")

test("coloring and undoing leaves nothing behind", () => {
  let config = Model.withColor(fresh(), "usage", "", "warning", "#112233")
  assert.deepEqual(config.builtIn, { usage: { warning: "#112233" } })
  assert.equal(Model.changed(config, "usage", ""), true)
  assert.deepEqual(Model.withColor(config, "usage", "", "warning", ""), fresh())
  config = Model.withColor(fresh(), "usage", "cpu.usage", "color", "red")
  assert.deepEqual(config.gauges, { "cpu.usage": { color: "red" } })
  assert.deepEqual(Model.withDefaults(config, "usage", "cpu.usage"), fresh())
})

test("levels", () => {
  const config = Model.withLevel(fresh(), "cpu.temp", "warnAt", 0)
  assert.deepEqual(config.gauges, { "cpu.temp": { warnAt: 0 } })
  assert.deepEqual(Model.withLevel(config, "cpu.temp", "warnAt", null), fresh())
})

test("own sets: made from the shown one, changed, colored, removed", () => {
  let config = Model.withNewSet(fresh(), "Mine", catalog)
  assert.equal(config.set, "set-1")
  assert.deepEqual(config.sets[0].gauges, ["cpu.usage"])
  config = Model.withToggled(config, "set-1", "cpu.temp")
  assert.deepEqual(Model.members(config, "set-1", catalog), ["cpu.usage", "cpu.temp"])
  config = Model.withColor(config, "set-1", "", "color", "cyan")
  assert.equal(config.sets[0].color, "cyan")
  assert.deepEqual(config.builtIn, {})
  assert.equal(Model.withName(config, "set-1", "  ").sets[0].name, "Mine")
  assert.deepEqual(Model.parse(JSON.stringify(config)), config)
  assert.deepEqual(Model.withoutSet(config, "set-1"), fresh())
})

test("a built-in set can be neither changed nor removed", () => {
  assert.deepEqual(Model.withToggled(fresh(), "usage", "cpu.usage"), fresh())
  assert.deepEqual(Model.withoutSet(fresh(), "usage"), fresh())
})
