import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

// Puente con freeclipd. El daemon sostiene la conexión RFCOMM y publica un
// snapshot en JSON por líneas; aquí solo se acumula, se parsea y se expone.
Item {
  id: root

  readonly property string pluginDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")).replace(/\/$/, "")
  readonly property string socketPath: {
    var runtime = Quickshell.env("XDG_RUNTIME_DIR")
    var base = (runtime && String(runtime).length > 0) ? String(runtime) : "/tmp"
    return base.replace(/\/$/, "") + "/freeclip2.sock"
  }

  property var daemonState: ({})
  property bool daemonConnected: false
  property string lastError: ""

  // Se incrementa en cada snapshot para que la vista pueda reaccionar sin
  // comparar objetos enteros.
  property int revision: 0

  readonly property var device: daemonState.device || null
  readonly property var battery: daemonState.battery || null
  readonly property var settings: daemonState.settings || null
  readonly property var inEar: daemonState.inEar || null
  readonly property bool autoPause: daemonState.autoPause === true
  readonly property var spp: daemonState.spp || null
  readonly property bool deviceConnected: !!(device && device.connected)

  Component.onCompleted: refresh()

  function refresh() {
    send({ cmd: "status" })
  }

  function refreshSettings() {
    send({ cmd: "refresh_settings" })
  }

  function setEq(presetId) {
    send({ cmd: "set_eq", preset: Number(presetId) })
  }

  function setGesture(gesture, side, code) {
    send({ cmd: "set_gesture", gesture: String(gesture), side: String(side), code: Number(code) })
  }

  function setAutoPause(value) {
    send({ cmd: "set_auto_pause", value: !!value })
  }

  function setFlag(flag, value) {
    send({ cmd: "set_flag", flag: String(flag), value: !!value })
  }

  function startDaemon() {
    Quickshell.execDetached(["systemctl", "--user", "start", "freeclip2.service"])
  }

  function send(payload) {
    if (!socket.connected) return false
    try {
      socket.write(JSON.stringify(payload) + "\n")
      socket.flush()
      return true
    } catch (e) {
      return false
    }
  }

  property string _buffer: ""

  function _consume(chunk) {
    _buffer += chunk
    var newline = _buffer.indexOf("\n")
    while (newline >= 0) {
      var line = _buffer.slice(0, newline).trim()
      _buffer = _buffer.slice(newline + 1)
      if (line !== "") _handleLine(line)
      newline = _buffer.indexOf("\n")
    }
    // Un buffer sin salto de línea que crece sin control significa un daemon
    // que no habla nuestro protocolo; se descarta antes de comerse la memoria.
    if (_buffer.length > 65536) _buffer = ""
  }

  function _handleLine(line) {
    var message
    try {
      message = JSON.parse(line)
    } catch (e) {
      return
    }
    if (message.event === "state" && message.state) {
      daemonState = message.state
      revision += 1
      return
    }
    if (message.ok === false) lastError = String(message.error || "operación rechazada")
    else if (message.ok === true) lastError = ""
  }

  Socket {
    id: socket
    path: root.socketPath
    connected: true
    // SplitParser, no DataStreamParser: el segundo es abstracto
    // (isCreatable: false) y QML no deja instanciarlo. La señal se llama
    // `read`, no `data`, y el separador no llega dentro del dato.
    parser: SplitParser {
      onRead: function (line) {
        root._consume(String(line) + "\n")
      }
    }
    onConnectionStateChanged: {
      root.daemonConnected = socket.connected
      if (socket.connected) {
        root._buffer = ""
        root.refresh()
      }
    }
  }

  // Quickshell no reintenta solo: si el daemon arranca después que el shell (o
  // se reinicia), el socket hay que volver a pedirlo.
  Timer {
    interval: 2000
    repeat: true
    running: !socket.connected
    onTriggered: {
      socket.connected = true
      root.daemonConnected = socket.connected
    }
  }
}
