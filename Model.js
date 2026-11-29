.pragma library

// Lógica de presentación del panel. Sin estado: todo entra por parámetro para
// que sea trivial de probar y para que la vista no decida nada que no vea.

var UNKNOWN = "—"

// Orden en el que se muestran los gestos, el mismo de la app del teléfono.
var GESTURE_ORDER = ["double", "triple", "long", "swipe"]

// El gesto de deslizar guarda un solo valor para los dos lados.
var GESTURE_SINGLE_SIDE = { swipe: true }

var SIDE_LABELS = { left: "IZQ", right: "DER" }

function isNumber(value) {
  return typeof value === "number" && isFinite(value)
}

function present(value) {
  return isNumber(value) && value > 0
}

function percent(value) {
  return present(value) ? Math.round(value) + "%" : UNKNOWN
}

function ratio(value) {
  if (!present(value)) return 0
  return Math.max(0, Math.min(1, value / 100))
}

function shortLabel(key) {
  if (key === "left") return "IZQ"
  if (key === "right") return "DER"
  if (key === "case") return "EST"
  return String(key).toUpperCase()
}

// Por qué un componente puede faltar: 0 en el protocolo significa "no está
// conectado ahora mismo", no "0% de batería".
function batteryNote(key, value) {
  if (present(value)) return ""
  if (key === "case") return "fuera del estuche"
  return "no conectado"
}

function barGlyph(connected) {
  return "󰋋"
}

function statusLabel(connected, battery) {
  if (!connected) return "DESCONECTADO"
  if (battery && battery.charging) return "CARGANDO"
  return "CONECTADO"
}

function daemonHint(sppState, lastError) {
  if (sppState === "error") return lastError || "Error del daemon"
  if (sppState === "disconnected") {
    if (lastError) return "Sin conexión SPP: " + lastError
    return "Audífonos desconectados"
  }
  if (sppState === "connecting") return "Conectando…"
  return ""
}

// ---- Ecualizador -----------------------------------------------------------

// Los cuatro botones caben en una fila de 340 px; "Predeterminado" no.
var PRESET_SHORT = {
  "Predeterminado": "Predet.",
  "Motivación": "Motiv.",
  "Agudos": "Agudos",
  "Voces": "Voces"
}

function shortPreset(label) {
  return PRESET_SHORT[label] || label
}

function eqPresets(settings) {
  if (!settings || !settings.eq || !settings.eq.presets) return []
  return settings.eq.presets
}

// Nombre del preset activo, o cadena vacía si aún no hay datos.
function eqCurrentPreset(settings) {
  var current = eqCurrent(settings)
  var list = eqPresets(settings)
  for (var i = 0; i < list.length; i++)
    if (list[i].id === current) return list[i]
  return null
}

// ¿El preset activo es de los que cortan el audio en este modelo?
function eqCurrentGlitchy(settings) {
  var preset = eqCurrentPreset(settings)
  return !!(preset && preset.glitchy)
}

function eqCurrent(settings) {
  if (!settings || !settings.eq) return null
  return settings.eq.current
}

// ---- Gestos ----------------------------------------------------------------

function actionLabel(options, code) {
  if (code === null || code === undefined) return UNKNOWN
  if (!options) return String(code)
  for (var i = 0; i < options.length; i++) {
    if (options[i].code === code) return options[i].label
  }
  return "Acción " + code
}

// Una fila por gesto y lado. El gesto de deslizar solo tiene una.
function gestureRows(settings) {
  var rows = []
  if (!settings || !settings.gestures) return rows

  for (var g = 0; g < GESTURE_ORDER.length; g++) {
    var key = GESTURE_ORDER[g]
    var gesture = settings.gestures[key]
    if (!gesture) continue

    if (GESTURE_SINGLE_SIDE[key]) {
      rows.push({
        rowKey: key,
        gesture: key,
        side: "both",
        title: gesture.label,
        sideLabel: "",
        code: gesture.left,
        currentLabel: actionLabel(gesture.options, gesture.left),
        options: gesture.options || []
      })
      continue
    }

    var sides = ["left", "right"]
    for (var s = 0; s < sides.length; s++) {
      var side = sides[s]
      var code = side === "left" ? gesture.left : gesture.right
      rows.push({
        rowKey: key + ":" + side,
        gesture: key,
        side: side,
        title: gesture.label,
        sideLabel: SIDE_LABELS[side],
        code: code,
        currentLabel: actionLabel(gesture.options, code),
        options: gesture.options || []
      })
    }
  }
  return rows
}

function hasAnyGesture(settings) {
  return !!(settings && settings.gestures && Object.keys(settings.gestures).length > 0)
}
