// Shared active-border color parsing, gradient formatting, and HSV conversion helpers.

var ACTIVE_BORDER_PRESETS = [
  "#3b82f6",
  "#06b6d4",
  "#22c55e",
  "#eab308",
  "#f97316",
  "#ef4444",
  "#ec4899",
  "#a855f7",
  "#e2e8f0",
  "#64748b"
]

var ACTIVE_BORDER_GRADIENT_PRESETS = [
  "#f97316 #ec4899 45deg",
  "#06b6d4 #3b82f6 45deg",
  "#22c55e #06b6d4 45deg",
  "#a855f7 #ec4899 45deg",
  "#eab308 #f97316 #ef4444 45deg",
  "#ef4444 #eab308 #22c55e #3b82f6 45deg"
]

function isArrayLike(val) {
  return Boolean(val && typeof val === "object" && typeof val.length === "number")
}

function normalizeHex(raw) {
  var s = String(raw === undefined || raw === null ? "" : raw).trim().toLowerCase()
  var m = /^#?([0-9a-f]{6})$/.exec(s)
  return m ? ("#" + m[1]) : null
}

function _parseBorderTokens(raw) {
  var val = String(raw === undefined || raw === null ? "" : raw).trim().toLowerCase()
  if (val === "" || val === "theme" || val === "default") {
    return { mode: "theme", colors: [], angle: 45 }
  }
  if (val === "none" || val === "off" || val === "transparent") {
    return { mode: "off", colors: [], angle: 45 }
  }

  var parts = val.split(/[\s,]+/)
  var angle = null
  var last = parts[parts.length - 1]
  var angMatch = /^([0-9]{1,3})deg$/.exec(last)
  if (angMatch) {
    var deg = parseInt(angMatch[1], 10)
    if (!(deg >= 0 && deg <= 360)) return null
    angle = deg % 360
    parts.pop()
  }

  if (parts.length === 1 && angle === null) {
    var singleHex = normalizeHex(parts[0])
    return singleHex ? { mode: "solid", colors: [singleHex], angle: 45 } : null
  }
  if (parts.length < 2 || parts.length > 4) return null

  var colors = []
  for (var i = 0; i < parts.length; i++) {
    var hex = normalizeHex(parts[i])
    if (!hex) return null
    colors.push(hex)
  }
  return { mode: "gradient", colors: colors, angle: angle === null ? 45 : angle }
}

function normalizeBorderColor(raw) {
  var parsed = _parseBorderTokens(raw)
  if (!parsed) return null
  if (parsed.mode === "theme") return ""
  if (parsed.mode === "off") return "none"
  if (parsed.mode === "solid") return parsed.colors[0]
  return parsed.colors.join(" ") + " " + parsed.angle + "deg"
}

function parseBorderSpec(raw) {
  return _parseBorderTokens(raw) || { mode: "theme", colors: [], angle: 45 }
}

function formatBorderSpec(colors, angle) {
  var clean = []
  var list = isArrayLike(colors) ? colors : []
  for (var i = 0; i < list.length && clean.length < 4; i++) {
    var hex = normalizeHex(list[i])
    if (hex) clean.push(hex)
  }
  if (clean.length === 0) return ""
  if (clean.length === 1) return clean[0]
  var n = Math.round(Number(angle))
  var normDeg = isFinite(n) ? (((n % 360) + 360) % 360) : 45
  return clean.join(" ") + " " + normDeg + "deg"
}

function parseActiveBorderColor(rawJson) {
  try {
    var parsed = JSON.parse(String(rawJson || ""))
    if (parsed && typeof parsed === "object" && !isArrayLike(parsed)) {
      var norm = normalizeBorderColor(parsed.active_border_color)
      return norm === null ? "" : norm
    }
  } catch (e) {}
  return ""
}

function _pad2(n) {
  var s = Math.max(0, Math.min(255, Math.round(n))).toString(16)
  return s.length < 2 ? ("0" + s) : s
}

function hsvToHex(h, s, v) {
  var hue = isFinite(Number(h)) ? (((Number(h) % 360) + 360) % 360) : 0
  var sat = Math.max(0, Math.min(1, Number(s) || 0))
  var val = Math.max(0, Math.min(1, Number(v) || 0))
  var c = val * sat
  var x = c * (1 - Math.abs(((hue / 60) % 2) - 1))
  var m = val - c
  var r1 = 0, g1 = 0, b1 = 0
  if (hue < 60) { r1 = c; g1 = x; b1 = 0 }
  else if (hue < 120) { r1 = x; g1 = c; b1 = 0 }
  else if (hue < 180) { r1 = 0; g1 = c; b1 = x }
  else if (hue < 240) { r1 = 0; g1 = x; b1 = c }
  else if (hue < 300) { r1 = x; g1 = 0; b1 = c }
  else { r1 = c; g1 = 0; b1 = x }
  return "#" + _pad2((r1 + m) * 255) + _pad2((g1 + m) * 255) + _pad2((b1 + m) * 255)
}

function hexToHsv(hex) {
  var norm = normalizeHex(hex) || "#3b82f6"
  var r = parseInt(norm.slice(1, 3), 16) / 255
  var g = parseInt(norm.slice(3, 5), 16) / 255
  var b = parseInt(norm.slice(5, 7), 16) / 255
  var max = Math.max(r, g, b)
  var min = Math.min(r, g, b)
  var d = max - min
  var h = 0
  if (d > 0) {
    if (max === r) h = 60 * (((g - b) / d) % 6)
    else if (max === g) h = 60 * (((b - r) / d) + 2)
    else h = 60 * (((r - g) / d) + 4)
  }
  if (h < 0) h += 360
  return {
    h: h,
    s: max === 0 ? 0 : (d / max),
    v: max
  }
}

function shiftHueHex(hex, deltaDeg) {
  var hsv = hexToHsv(hex)
  var sat = hsv.s < 0.25 ? 0.85 : hsv.s
  var val = hsv.v < 0.35 ? 0.92 : hsv.v
  return hsvToHex(hsv.h + (Number(deltaDeg) || 60), sat, val)
}

if (typeof module !== "undefined") {
  module.exports = {
    ACTIVE_BORDER_PRESETS: ACTIVE_BORDER_PRESETS,
    ACTIVE_BORDER_GRADIENT_PRESETS: ACTIVE_BORDER_GRADIENT_PRESETS,
    normalizeHex: normalizeHex,
    normalizeBorderColor: normalizeBorderColor,
    parseBorderSpec: parseBorderSpec,
    formatBorderSpec: formatBorderSpec,
    parseActiveBorderColor: parseActiveBorderColor,
    hsvToHex: hsvToHex,
    hexToHsv: hexToHsv,
    shiftHueHex: shiftHueHex
  }
}
