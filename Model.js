// Everything that needs neither Quickshell nor a machine to measure: the sets,
// what a gauge is colored, when it warns, and how its reading is written.

var STYLES = ["ring", "number"]
var SLOTS = ["color", "warning", "critical"]
// Names a color can go by. They follow the theme; anything else is #rrggbb.
var TOKENS = ["foreground", "accent", "red", "orange", "yellow", "green", "cyan", "blue", "magenta"]
var GROUP_COLORS = { cpu: "green", gpu: "orange", memory: "blue", disk: "cyan", net: "magenta", fan: "foreground" }
var BUILT_IN = ["usage", "heat", "all"]
var MAX_SETS = 12
var MAX_NAME = 24

// [warning, critical] in the gauge's own unit; 0 is never.
var LEVELS = {
  "cpu.usage": [85, 95], "cpu.temp": [80, 95], "gpu.usage": [0, 0], "gpu.temp": [75, 85], "gpu.memory": [80, 92],
  "memory.usage": [75, 90], "memory.swap": [50, 80], "disk.temp": [60, 75], "net.temp": [75, 90]
}

function isObject(value) { return !!value && typeof value === "object" && !Array.isArray(value) }

function cleanName(value) {
  return String(value || "").replace(/[\x00-\x1f\x7f]/g, " ").replace(/\s+/g, " ").trim().slice(0, MAX_NAME).trim()
}

function cleanColor(value) {
  var color = String(value || "").trim().toLowerCase()
  if (TOKENS.indexOf(color) >= 0) return color
  if (/^#?[0-9a-f]{6}$/.test(color)) return color.charAt(0) === "#" ? color : "#" + color
  return ""
}

function cleanColors(source) {
  var out = {}
  SLOTS.forEach(function(slot) {
    var color = isObject(source) ? cleanColor(source[slot]) : ""
    if (color) out[slot] = color
  })
  return out
}

// The settings, made whole. Null when the file is not one to overwrite.
function parse(text) {
  var data = {}
  if (String(text || "").trim()) {
    try { data = JSON.parse(text) } catch (error) { return null }
    if (!isObject(data)) return null
  }
  var config = { set: "usage", style: "ring", icon: data.icon !== false, interval: 1000, sets: [], builtIn: {}, gauges: {} }
  if (STYLES.indexOf(data.style) >= 0) config.style = data.style
  if (Number(data.interval) >= 250) config.interval = Math.min(10000, Math.round(Number(data.interval)))

  var taken = BUILT_IN.slice()
  ;(Array.isArray(data.sets) ? data.sets : []).slice(0, MAX_SETS).forEach(function(set) {
    if (!isObject(set) || !/^[a-z0-9-]+$/.test(String(set.id)) || taken.indexOf(set.id) >= 0) return
    taken.push(set.id)
    config.sets.push(Object.assign(cleanColors(set), {
      id: set.id, name: cleanName(set.name) || set.id,
      gauges: (Array.isArray(set.gauges) ? set.gauges : []).filter(function(id) { return typeof id === "string" })
    }))
  })
  BUILT_IN.forEach(function(id) {
    var colors = cleanColors(isObject(data.builtIn) ? data.builtIn[id] : null)
    if (Object.keys(colors).length > 0) config.builtIn[id] = colors
  })
  for (var id in isObject(data.gauges) ? data.gauges : {}) {
    var source = data.gauges[id]
    if (!isObject(source)) continue
    var gauge = cleanColors(source)
    if (cleanName(source.name)) gauge.name = cleanName(source.name)
    ;["warnAt", "critAt", "max"].forEach(function(key) {
      if (typeof source[key] === "number" && source[key] >= 0) gauge[key] = source[key]
    })
    if (Object.keys(gauge).length > 0) config.gauges[id] = gauge
  }
  if (taken.indexOf(data.set) >= 0) config.set = data.set
  return config
}

function isHeat(gauge) { return gauge.kind === "celsius" || gauge.kind === "rpm" || gauge.kind === "watts" }

// The ids a set shows, in the machine's order.
function members(config, setId, catalog) {
  var own = customSet(config, setId)
  return (catalog || []).filter(function(gauge) {
    if (own) return own.gauges.indexOf(gauge.id) >= 0
    if (setId === "usage") return !isHeat(gauge)
    if (setId === "heat") return isHeat(gauge)
    return true
  }).map(function(gauge) { return gauge.id })
}

function customSet(config, setId) {
  for (var i = 0; i < config.sets.length; i++) if (config.sets[i].id === setId) return config.sets[i]
  return null
}

function setColors(config, setId) {
  return customSet(config, setId) || config.builtIn[setId] || {}
}

// A gauge's own color, else its set's, else its group's.
function colorOf(config, setId, gauge, slot) {
  var own = config.gauges[gauge.id] || {}
  var fallback = slot === "warning" ? "yellow" : slot === "critical" ? "red" : GROUP_COLORS[gauge.group] || "accent"
  return own[slot] || setColors(config, setId)[slot] || fallback
}

function levels(config, gauge) {
  var own = config.gauges[gauge.id] || {}
  var usual = LEVELS[gauge.id] || (gauge.kind === "celsius" ? [70, 85] : [0, 0])
  return { warnAt: own.warnAt === undefined ? usual[0] : own.warnAt, critAt: own.critAt === undefined ? usual[1] : own.critAt }
}

function slotFor(value, limits) {
  if (limits.critAt > 0 && value >= limits.critAt) return "critical"
  if (limits.warnAt > 0 && value >= limits.warnAt) return "warning"
  return "color"
}

function fraction(value, gauge, max) {
  var top = max > gauge.min ? max : gauge.max
  if (typeof value !== "number" || !(top > gauge.min)) return 0
  var share = Math.max(0, Math.min(1, (value - gauge.min) / (top - gauge.min)))
  // Speeds are mostly a sliver of the most possible, so theirs are drawn on a
  // scale that opens up the low end.
  return gauge.kind === "bits" || gauge.kind === "bytes" ? Math.sqrt(share) : share
}

function scaled(value, base, units) {
  var i = 0
  while (value >= base && i < units.length - 1) { value /= base; i++ }
  return (value < 10 && i > 0 ? value.toFixed(1) : String(Math.round(value))) + " " + units[i]
}

function format(kind, value) {
  if (Array.isArray(value)) return Math.round(Math.max.apply(null, value.concat([0]))) + "%"
  if (typeof value !== "number") return "-"
  if (kind === "percent" || kind === "cores") return Math.round(value) + "%"
  if (kind === "celsius") return Math.round(value) + "°C"
  if (kind === "rpm") return Math.round(value) + " rpm"
  if (kind === "watts") return Math.round(value) + " W"
  if (kind === "bytes") return scaled(value, 1024, ["B/s", "KiB/s", "MiB/s", "GiB/s"])
  if (kind === "bits") return scaled(value, 1000, ["bit/s", "kbit/s", "Mbit/s", "Gbit/s"])
  return String(Math.round(value))
}

// Three characters at most, to fit in a ring.
function short(kind, value) {
  if (typeof value !== "number") return ""
  function compact(amount) { return amount < 9.95 && amount >= 0.05 ? amount.toFixed(1) : String(Math.min(999, Math.round(amount))) }
  if (kind === "rpm") return value === 0 ? "0" : compact(value / 1000)
  if (kind === "bytes") return compact(value / 1048576)
  if (kind === "bits") return compact(value / 1e6)
  return String(Math.min(999, Math.round(value)))
}

function unit(kind) {
  return { celsius: "°C", rpm: "rpm", watts: "W", bytes: "MiB/s", bits: "Mbit/s" }[kind] || "%"
}

// How many of a reading's own units one of the shown units is.
function unitSize(kind) { return kind === "bytes" ? 1048576 : kind === "bits" ? 1e6 : 1 }

function newSetId(config) {
  var n = 1
  while (customSet(config, "set-" + n)) n++
  return "set-" + n
}

// ---- changes, each giving back a new config

function copy(config) { return JSON.parse(JSON.stringify(config)) }

// Colors a gauge, or the whole set when gaugeId is empty. No color undoes it.
function withColor(config, setId, gaugeId, slot, color) {
  var next = copy(config)
  var pool = gaugeId ? next.gauges : next.builtIn
  var key = gaugeId || setId
  var target = gaugeId ? null : customSet(next, setId)
  if (!target) target = pool[key] = pool[key] || {}
  if (cleanColor(color)) target[slot] = cleanColor(color)
  else delete target[slot]
  if (pool[key] && Object.keys(pool[key]).length === 0) delete pool[key]
  return next
}

function withLevel(config, gaugeId, key, value) {
  var next = copy(config)
  var gauge = next.gauges[gaugeId] = next.gauges[gaugeId] || {}
  if (typeof value === "number" && value >= 0) gauge[key] = value
  else delete gauge[key]
  if (Object.keys(gauge).length === 0) delete next.gauges[gaugeId]
  return next
}

// Back to how the plugin came, for a gauge or a whole set.
function withDefaults(config, setId, gaugeId) {
  var next = copy(config)
  if (gaugeId) delete next.gauges[gaugeId]
  else if (customSet(next, setId)) SLOTS.forEach(function(slot) { delete customSet(next, setId)[slot] })
  else delete next.builtIn[setId]
  return next
}

function changed(config, setId, gaugeId) {
  if (gaugeId) return !!config.gauges[gaugeId]
  return Object.keys(cleanColors(setColors(config, setId))).length > 0
}

function withToggled(config, setId, gaugeId) {
  var next = copy(config)
  var set = customSet(next, setId)
  if (!set) return next
  var at = set.gauges.indexOf(gaugeId)
  if (at >= 0) set.gauges.splice(at, 1)
  else set.gauges.push(gaugeId)
  return next
}

// A new set starts as a copy of the one being shown.
function withNewSet(config, name, catalog) {
  var next = copy(config)
  if (next.sets.length >= MAX_SETS) return next
  var id = newSetId(next)
  next.sets.push(Object.assign(cleanColors(setColors(config, config.set)), {
    id: id, name: cleanName(name) || id, gauges: members(config, config.set, catalog)
  }))
  next.set = id
  return next
}

function withName(config, setId, name) {
  var next = copy(config)
  var set = customSet(next, setId)
  if (set && cleanName(name)) set.name = cleanName(name)
  return next
}

function withoutSet(config, setId) {
  var next = copy(config)
  next.sets = next.sets.filter(function(set) { return set.id !== setId })
  if (next.set === setId) next.set = "usage"
  return next
}

function setIds(config) { return BUILT_IN.concat(config.sets.map(function(set) { return set.id })) }

// A single number for a ring: the busiest core stands for all of them.
function peak(value) { return Array.isArray(value) ? Math.max.apply(null, value.concat([0])) : value }

if (typeof module !== "undefined") {
  module.exports = { withColor: withColor, withLevel: withLevel, withDefaults: withDefaults, changed: changed, withToggled: withToggled,
    withNewSet: withNewSet, withName: withName, withoutSet: withoutSet, setIds: setIds, peak: peak,
    parse: parse, members: members, colorOf: colorOf, levels: levels, slotFor: slotFor, fraction: fraction,
    format: format, short: short, cleanColor: cleanColor, cleanName: cleanName, newSetId: newSetId, setColors: setColors }
}
