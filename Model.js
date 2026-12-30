// Everything that needs neither Quickshell nor a machine to measure: which
// readings are too high, how they are written, and where each dial stands.

// [warning, critical] in the gauge's own unit; 0 is never.
var LEVELS = {
  "cpu.usage": [85, 95], "cpu.temp": [80, 95], "gpu.usage": [0, 0], "gpu.temp": [75, 85], "gpu.memory": [80, 92],
  "memory.usage": [75, 90], "memory.swap": [50, 80], "memory.temp1": [75, 85], "memory.temp2": [75, 85],
  "disk.temp": [60, 75], "net.temp": [75, 90]
}

function isObject(value) { return !!value && typeof value === "object" && !Array.isArray(value) }

function cleanName(value) {
  return String(value || "").replace(/[\x00-\x1f\x7f]/g, " ").replace(/\s+/g, " ").trim().slice(0, 16).trim()
}

// The settings, made whole. Null when the file cannot be read as ours.
function parse(text) {
  var data = {}
  if (String(text || "").trim()) {
    try { data = JSON.parse(text) } catch (error) { return null }
    if (!isObject(data)) return null
  }
  var config = { interval: 1000, gauges: {} }
  if (Number(data.interval) >= 250) config.interval = Math.min(10000, Math.round(Number(data.interval)))
  for (var id in isObject(data.gauges) ? data.gauges : {}) {
    var source = data.gauges[id]
    if (!isObject(source)) continue
    var gauge = {}
    if (cleanName(source.name)) gauge.name = cleanName(source.name)
    ;["warnAt", "critAt", "max"].forEach(function(key) {
      if (typeof source[key] === "number" && source[key] >= 0) gauge[key] = source[key]
    })
    if (Object.keys(gauge).length > 0) config.gauges[id] = gauge
  }
  return config
}

// ---- too high or not

function levels(config, gauge) {
  var own = config.gauges[gauge.id] || {}
  var usual = LEVELS[gauge.id] || [0, 0]
  return { warnAt: own.warnAt === undefined ? usual[0] : own.warnAt, critAt: own.critAt === undefined ? usual[1] : own.critAt }
}

// "critical", "warning" or "".
function severity(config, gauge, value) {
  if (typeof value !== "number") return ""
  var limits = levels(config, gauge)
  if (limits.critAt > 0 && value >= limits.critAt) return "critical"
  if (limits.warnAt > 0 && value >= limits.warnAt) return "warning"
  return ""
}

// The worst there is, and the gauges that are that bad.
function worst(config, catalog, readings) {
  var found = { critical: [], warning: [] }
  ;(catalog || []).forEach(function(gauge) {
    var level = severity(config, gauge, readings[gauge.id])
    if (level) found[level].push(gauge)
  })
  var level = found.critical.length > 0 ? "critical" : found.warning.length > 0 ? "warning" : ""
  return { level: level, gauges: level ? found[level] : [] }
}

// ---- readings

function fraction(value, gauge, max) {
  if (!gauge) return 0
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
  return { number: value < 9.95 && i > 0 ? value.toFixed(1) : String(Math.round(value)), unit: units[i] }
}

// The readings, or their texts, on a straight line from one set to the next.
// Whatever has no number on both ends is the next one at once.
function between(from, to, share) {
  if (share >= 1) return to
  var found = {}
  Object.keys(to).forEach(function(id) {
    var a = from[id], b = to[id]
    found[id] = b
    if (typeof a === "number" && typeof b === "number") found[id] = a + (b - a) * share
    else if (typeof a === "string" && typeof b === "string") {
      var start = a.match(/^([\d.]+)( .*)$/), end = b.match(/^([\d.]+)( .*)$/)
      if (start && end && start[2] === end[2])
        found[id] = (Number(start[1]) + (end[1] - start[1]) * share).toFixed((end[1].split(".")[1] || "").length) + end[2]
    }
  })
  return found
}

// A reading as the number and the unit under it. The text is the sampler's
// "8.9 / 62 GiB", which says more about memory than a share does.
function parts(kind, value, text) {
  if (typeof value !== "number") return { number: "\u{2013}", unit: "" }
  var amount = String(text || "").match(/^([\d.]+) \/ \d+ (\S+)$/)
  if (amount) return { number: amount[1], unit: amount[2] }
  if (kind === "bytes") return scaled(value, 1024, ["B/s", "KiB/s", "MiB/s", "GiB/s"])
  if (kind === "bits") return scaled(value, 1000, ["bit/s", "kbit/s", "Mbit/s", "Gbit/s"])
  return { number: String(Math.round(value)), unit: { celsius: "°C", rpm: "rpm", watts: "W" }[kind] || "%" }
}

function format(kind, value) {
  var written = parts(kind, value)
  return written.unit === "%" ? written.number + "%" : (written.number + " " + written.unit).trim()
}

// ---- the page

// Cards on a grid. Each says which card of its row it is, as the gaps go by
// cards, and the columns and rows it covers. "net" is one dial for down and up.
// Without fans or a graphics card their places close up. Any other sensor a
// machine lacks leaves its dial in place, empty.
function layout(catalog, withClaude) {
  function ids(group) {
    return (catalog || []).filter(function(gauge) { return gauge.group === group }).map(function(gauge) { return gauge.id })
  }
  var rows = ids("gpu").length > 0 ? 3 : 2
  var fans = ids("fan").slice(0, rows)
  var left = fans.length > 0 ? 1 : 0
  var columns = left + 5
  var cards = [
    { dials: ["cpu.usage", "cpu.temp"], card: left, column: left, columns: 2, row: 0, rows: 1 },
    { dials: ["disk.read", "disk.write", "disk.temp"], card: left + 1, column: left + 2, columns: 3, row: 0, rows: 1 },
    { dials: ["memory.usage", "memory.swap", "memory.temp1", "memory.temp2"], card: left, column: left, columns: 4, row: rows - 1, rows: 1 },
    { dials: rows > 2 ? ["net.temp", "net"] : ["net"], card: left + 1, column: left + 4, columns: 1, row: 1, rows: rows - 1 }
  ]
  if (rows > 2) cards.push({ dials: ["gpu.usage", "gpu.temp", "gpu.memory", "gpu.power"], card: left, column: left, columns: 4, row: 1, rows: 1 })
  if (left) cards.push({ dials: fans, card: 0, column: 0, columns: 1, row: 0, rows: rows })
  return {
    columns: columns, rows: rows + 1, gaps: left + 1, cards: cards,
    cores: { card: 0, column: 0, columns: withClaude ? columns - 2 : columns, row: rows, rows: 1, gaps: withClaude ? left : left + 1 },
    claude: withClaude ? { card: left + 1, column: columns - 2, columns: 2, row: rows, rows: 1 } : null
  }
}

// The weekly limits from what Omarchy's agents panel last saved, at most two:
// [{ name, percent }], the name empty for the one over all models and the
// percent null when it is not known anymore. The file has fractions, 1 for a
// limit used up. Null without any.
function claudeLimits(text, now) {
  var data = null
  try { data = JSON.parse(text) } catch (error) { return null }
  if (!isObject(data) || !Array.isArray(data.limits)) return null
  var found = data.limits.filter(function(limit) {
    return isObject(limit) && /week/i.test(String(limit.label)) && typeof limit.percent === "number"
  }).slice(0, 2).map(function(limit) {
    var over = Date.parse(limit.resetsAt) < now
    return {
      name: cleanName(String(limit.label).replace(/\(.*?\)/g, "").replace(/weekly|week/ig, "")),
      percent: over ? null : Math.max(0, Math.min(100, limit.percent * 100))
    }
  })
  return found.length > 0 ? { limits: found, stale: data.limitsStale === true } : null
}

if (typeof module !== "undefined") module.exports = {
  parse: parse, levels: levels, severity: severity, worst: worst, fraction: fraction,
  between: between, parts: parts, format: format, layout: layout, claudeLimits: claudeLimits
}
