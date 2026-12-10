import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "io.github.victornfws.freeclip2"
  ipcTarget: "io.github.victornfws.freeclip2"
  manageIpc: false

  Service {
    id: fc
  }

  // `omarchy bar set` guarda el valor como texto ("15"), así que hay que
  // convertirlo: sumar un string a un número daría una concatenación.
  readonly property var cfg: root.settings
  readonly property int iconSize: {
    var raw = (cfg && cfg.iconSize !== undefined) ? Number(cfg.iconSize) : 14
    if (!isFinite(raw) || raw <= 0) raw = 14
    return Math.max(12, Math.min(24, Math.round(raw)))
  }
  readonly property bool hideWidget: {
    var raw = (cfg && cfg.hideWhenDisconnected !== undefined) ? cfg.hideWhenDisconnected : true
    return raw === true || raw === "true"
  }
  // "main" | "settings" | "gestures"
  property string view: "main"

  readonly property var battery: fc.battery
  readonly property var deviceSettings: fc.settings
  readonly property var spp: fc.spp

  readonly property color fg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color dim: Qt.darker(root.fg, 1.45)
  readonly property color dimmer: Qt.darker(root.fg, 1.7)

  readonly property string icon: Model.barGlyph(fc.deviceConnected)
  readonly property var deviceList: (root.deviceSettings && root.deviceSettings.devices) ? root.deviceSettings.devices : []
  readonly property int connectedCount: {
    var count = 0
    for (var i = 0; i < root.deviceList.length; i++)
      if (root.deviceList[i].connected) count++
    return Math.min(count, 2)
  }
  readonly property string connectedNames: {
    var names = []
    for (var i = 0; i < root.deviceList.length; i++)
      if (root.deviceList[i].connected) names.push(root.deviceList[i].name)
    return names.length > 0 ? names.join(", ") : "sin dispositivos conectados"
  }
  readonly property string statusLine: Model.statusLabel(fc.deviceConnected, battery)
  readonly property string daemonHint: Model.daemonHint(spp ? spp.state : "", fc.lastError)

  readonly property var presets: Model.eqPresets(root.deviceSettings)
  // `var` y no `int`: sin snapshot todavía no hay preset, y un null no cabe
  // en un int — QML avisa y deja el valor sin definir.
  readonly property var currentPreset: Model.eqCurrent(root.deviceSettings)
  readonly property var gestureList: Model.gestureRows(root.deviceSettings)


  // Solo una fila de gestos expandida a la vez: el panel es estrecho y dos
  // listas de opciones abiertas no caben con sentido.
  property string expandedRow: ""

  visible: !root.hideWidget || fc.deviceConnected
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: {
    if (opened) {
      view = "main"
      expandedRow = ""
      fc.refresh()
      fc.refreshSettings()
    }
  }

  function setWidgetSetting(key, value) {
    Quickshell.execDetached(["omarchy", "bar", "set", "io.github.victornfws.freeclip2", key, String(value)])
  }

  function chooseGesture(row, code) {
    if (row.side === "both") fc.setGesture(row.gesture, "left", code)
    else fc.setGesture(row.gesture, row.side, code)
    expandedRow = ""
  }

  Timer {
    interval: 15000
    repeat: true
    running: root.opened && fc.daemonConnected
    onTriggered: fc.refresh()
  }

  ShellIpc {
    target: "io.github.victornfws.freeclip2"

    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
    function refresh() { fc.refreshSettings() }
    function setEq(preset: int): void { fc.setEq(preset) }
    function setGesture(gesture: string, side: string, code: int): void { fc.setGesture(gesture, side, code) }
    function setFlag(flag: string, value: bool): void { fc.setFlag(flag, value) }
    // El puente IPC no convierte bien un `bool` desde la CLI (llega siempre
    // como true), así que se expone también una variante entera para probar
    // desde terminal o para atar a un atajo.
    function setFlagInt(flag: string, value: int): void { fc.setFlag(flag, value !== 0) }
    // Abre o cierra la sección de gestos; también sirve para atajos.
    function setView(name: string): void { root.view = name }
    // Abre la fila de opciones de un gesto ("double:left"). Útil por teclado.
    function expand(rowKey: string): void { root.expandedRow = rowKey }
  }

  // El glifo de la barra se pinta a Style.bar.iconSize (12 px, de solo lectura)
  // y quedaba diminuto. BarIconButton no permite crecerlo, y su etiqueta usa
  // renderizado nativo, que junto a los iconos vecinos se veía tosco. Aquí el
  // glifo se dibuja con OpticalGlyph —el mismo que usan los iconos integrados,
  // con campos de distancia— a 16 px.
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: ""
    hasVisualContent: true
    fixedWidth: root.bar && root.bar.vertical ? -1 : Style.space(root.iconSize + 12)
    onPressed: function () { root.toggle() }

    OpticalGlyph {
      anchors.centerIn: parent
      width: Style.space(root.iconSize + 10)
      height: parent.height
      text: root.icon
      fontFamily: root.bar ? root.bar.fontFamily : ""
      fontSize: Style.space(root.iconSize + 8)
      paintedSize: Style.space(root.iconSize)
      color: root.fg
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(340))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function (direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.fill: parent
        spacing: Style.space(12)

        // ---------- Hero ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(heroGlyph.implicitHeight, heroText.implicitHeight)

          Text {
            id: heroGlyph
            text: root.icon
            color: root.fg
            opacity: fc.deviceConnected ? 1.0 : 0.45
            font.family: root.bar ? root.bar.fontFamily : ""
            font.pixelSize: Style.font.display
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          Row {
            id: heroButtons
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            HeaderButton {
              glyph: "󰋽"
              active: root.view === "gestures"
              onPicked: root.view = root.view === "gestures" ? "main" : "gestures"
            }

            HeaderButton {
              glyph: "󰒓"
              active: root.view === "settings"
              onPicked: root.view = root.view === "settings" ? "main" : "settings"
            }
          }

          Column {
            id: heroText
            anchors.left: heroGlyph.right
            anchors.leftMargin: Style.space(14)
            anchors.right: heroButtons.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              text: "HUAWEI FreeClip 2"
              textFormat: Text.PlainText
              color: root.fg
              font.family: root.bar ? root.bar.fontFamily : ""
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
              width: parent.width
            }

            Text {
              text: root.statusLine
              textFormat: Text.PlainText
              color: root.dim
              font.family: root.bar ? root.bar.fontFamily : ""
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1.2
              elide: Text.ElideRight
              width: parent.width
            }
          }
        }

        PanelSeparator {
          foreground: root.fg
        }

        // ---------- Batería ----------
        Column {
          visible: root.view === "main"
          width: parent.width
          spacing: Style.space(8)

          PanelSectionHeader {
            text: "BATERÍA"
            foreground: root.fg
            fontFamily: root.bar ? root.bar.fontFamily : ""
          }

          BatteryRow {
            width: parent.width
            label: Model.shortLabel("left")
            value: root.battery ? root.battery.left : null
            note: Model.batteryNote("left", root.battery ? root.battery.left : null)
          }

          BatteryRow {
            width: parent.width
            label: Model.shortLabel("right")
            value: root.battery ? root.battery.right : null
            note: Model.batteryNote("right", root.battery ? root.battery.right : null)
          }

          BatteryRow {
            width: parent.width
            label: Model.shortLabel("case")
            value: root.battery ? root.battery.case : null
            note: Model.batteryNote("case", root.battery ? root.battery.case : null)
          }
        }

        // ---------- Ecualizador ----------
        Column {
          visible: root.view === "main" && root.presets.length > 0
          width: parent.width
          spacing: Style.space(8)

          PanelSeparator {
            foreground: root.fg
          }

          PanelSectionHeader {
            text: "ECUALIZADOR"
            foreground: root.fg
            fontFamily: root.bar ? root.bar.fontFamily : ""
          }

          Row {
            id: presetRow
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: root.presets

              PresetButton {
                required property var modelData
                readonly property int slotCount: Math.max(1, root.presets.length)
                width: (presetRow.width - (slotCount - 1) * presetRow.spacing) / slotCount
                text: Model.shortPreset(modelData.label)
                current: modelData.id === root.currentPreset
                onPicked: fc.setEq(modelData.id)
              }
            }
          }

          // "Agudos" y "Motivación" cortan el audio en los FreeClip 2; el resto
          // de la cadena es igual, así que es el procesado del preset.
          Text {
            width: parent.width
            visible: Model.eqCurrentGlitchy(root.deviceSettings)
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: "Este preset corta el audio en los FreeClip 2. Usa Predeterminado o Voces."
            color: root.dim
            font.family: root.bar ? root.bar.fontFamily : ""
            font.pixelSize: Style.font.caption
          }
        }

        // ---------- Gestos ----------
        Column {
          visible: root.view === "gestures" && root.gestureList.length > 0
          width: parent.width
          spacing: Style.space(8)

          PanelSeparator {
            foreground: root.fg
          }

          PanelSectionHeader {
            text: "GESTOS"
            foreground: root.fg
            fontFamily: root.bar ? root.bar.fontFamily : ""
          }

          Repeater {
            model: root.gestureList

            Column {
              id: gestureGroup
              required property var modelData
              // Alias estable: dentro de los Repeaters anidados `modelData` es
              // el de la opción, así que la fila se referencia por id.
              readonly property var row: modelData
              width: parent.width
              spacing: Style.space(6)

              GestureRow {
                width: parent.width
                rowData: gestureGroup.row
                expanded: root.expandedRow === gestureGroup.row.rowKey
                onToggled: {
                  root.expandedRow = root.expandedRow === gestureGroup.row.rowKey ? "" : gestureGroup.row.rowKey
                }
              }

              Flow {
                visible: root.expandedRow === gestureGroup.row.rowKey
                width: parent.width
                spacing: Style.space(6)

                Repeater {
                  model: gestureGroup.row.options

                  Pill {
                    required property var modelData
                    text: modelData.label
                    current: modelData.code === gestureGroup.row.code
                    onPicked: root.chooseGesture(gestureGroup.row, modelData.code)
                  }
                }
              }
            }
          }
        }

        // ---------- Ajustes ----------
        Column {
          visible: root.view === "settings"
          width: parent.width
          spacing: Style.space(8)

          PanelSeparator {
            foreground: root.fg
          }

          PanelSectionHeader {
            text: "AJUSTES DE AUDIO"
            foreground: root.fg
            fontFamily: root.bar ? root.bar.fontFamily : ""
          }

          FlagRow {
            width: parent.width
            title: "Auto pausa"
            detail: "Al quitártelos, pausa la reproducción"
            value: fc.autoPause
            onToggled: fc.setAutoPause(!fc.autoPause)
          }

          DualRow {
            width: parent.width
            title: "Doble conexión"
            detail: root.connectedNames
            count: root.connectedCount
          }
        }

        // ---------- Ajustes del widget ----------
        Column {
          visible: root.view === "settings"
          width: parent.width
          spacing: Style.space(10)

          PanelSeparator {
            foreground: root.fg
          }

          PanelSectionHeader {
            text: "AJUSTES DEL WIDGET"
            foreground: root.fg
            fontFamily: root.bar ? root.bar.fontFamily : ""
          }

          Item {
            width: parent.width
            implicitHeight: Math.max(sizeLabel.implicitHeight, sizeStepper.implicitHeight)

            Text {
              id: sizeLabel
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              text: "Tamaño del icono"
              textFormat: Text.PlainText
              color: root.fg
              font.family: root.bar ? root.bar.fontFamily : ""
              font.pixelSize: Style.font.bodySmall
            }

            Row {
              id: sizeStepper
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(6)

              StepperButton {
                text: "−"
                enabledStep: root.iconSize > 12
                onPicked: root.setWidgetSetting("iconSize", Math.max(12, root.iconSize - 1))
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(22)
                horizontalAlignment: Text.AlignHCenter
                text: String(root.iconSize)
                textFormat: Text.PlainText
                color: root.fg
                font.family: root.bar ? root.bar.fontFamily : ""
                font.pixelSize: Style.font.bodySmall
              }

              StepperButton {
                text: "+"
                enabledStep: root.iconSize < 24
                onPicked: root.setWidgetSetting("iconSize", Math.min(24, root.iconSize + 1))
              }
            }
          }

          FlagRow {
            width: parent.width
            title: "Ocultar sin conexión"
            detail: "Esconde el icono si no hay audífonos"
            value: root.hideWidget
            onToggled: root.setWidgetSetting("hideWhenDisconnected", !root.hideWidget)
          }
        }

        // ---------- Estado del daemon ----------
        Column {
          visible: root.daemonHint !== "" || !fc.daemonConnected
          width: parent.width
          spacing: Style.space(8)

          PanelSeparator {
            foreground: root.fg
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: !fc.daemonConnected
              ? "El daemon no responde. Sin él no hay batería ni ajustes."
              : root.daemonHint
            color: root.dim
            font.family: root.bar ? root.bar.fontFamily : ""
            font.pixelSize: Style.font.bodySmall
          }

          Rectangle {
            visible: !fc.daemonConnected
            width: startLabel.implicitWidth + Style.space(20)
            implicitHeight: startLabel.implicitHeight + Style.space(12)
            color: "transparent"
            radius: Style.space(3)
            border.width: Math.max(1, Style.space(1))
            border.color: root.dimmer

            Text {
              id: startLabel
              anchors.centerIn: parent
              text: "Iniciar daemon"
              textFormat: Text.PlainText
              color: root.fg
              font.family: root.bar ? root.bar.fontFamily : ""
              font.pixelSize: Style.font.bodySmall
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: fc.startDaemon()
            }
          }
        }
      }
    }
  }

  // ---- Componentes locales ----

  component BatteryRow: Item {
    id: row
    required property string label
    required property var value
    required property string note

    readonly property bool present: Model.present(value)
    readonly property real ratio: Model.ratio(value)

    implicitHeight: Math.max(rowLabel.implicitHeight, track.implicitHeight, rowValue.implicitHeight)

    Text {
      id: rowLabel
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(34)
      text: row.label
      textFormat: Text.PlainText
      color: row.present ? root.fg : root.dimmer
      font.family: root.bar ? root.bar.fontFamily : ""
      font.pixelSize: Style.font.caption
      font.bold: true
    }

    Rectangle {
      id: track
      anchors.left: rowLabel.right
      anchors.leftMargin: Style.space(8)
      anchors.right: rowValue.left
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      height: Style.space(6)
      radius: height / 2
      color: root.dimmer

      Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: parent.width * row.ratio
        radius: parent.radius
        color: row.present ? root.fg : "transparent"
      }
    }

    Text {
      id: rowValue
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      horizontalAlignment: Text.AlignRight
      text: row.present ? Model.percent(row.value) : (row.note !== "" ? row.note : Model.UNKNOWN)
      textFormat: Text.PlainText
      color: row.present ? root.fg : root.dimmer
      opacity: row.present ? 1.0 : 0.75
      font.family: root.bar ? root.bar.fontFamily : ""
      font.pixelSize: Style.font.caption
    }
  }

  component PresetButton: Rectangle {
    id: preset
    required property string text
    required property bool current
    signal picked()

    implicitHeight: presetLabel.implicitHeight + Style.space(14)
    radius: Style.space(3)
    color: current ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
    border.width: Math.max(1, Style.space(1))
    border.color: current ? root.fg : root.dimmer

    Text {
      id: presetLabel
      anchors.centerIn: parent
      width: parent.width - Style.space(8)
      horizontalAlignment: Text.AlignHCenter
      text: preset.text
      textFormat: Text.PlainText
      color: root.fg
      font.family: root.bar ? root.bar.fontFamily : ""
      font.pixelSize: Style.font.caption
      font.bold: preset.current
      elide: Text.ElideRight
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: preset.picked()
    }
  }

  component GestureRow: Rectangle {
    id: gesture
    required property var rowData
    required property bool expanded
    signal toggled()

    implicitHeight: gestureContent.implicitHeight + Style.space(14)
    radius: Style.space(3)
    color: expanded ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
    border.width: Math.max(1, Style.space(1))
    border.color: expanded ? root.dim : "transparent"

    Item {
      id: gestureContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(6)
      anchors.rightMargin: Style.space(6)
      implicitHeight: Math.max(gestureTitle.implicitHeight, gestureValue.implicitHeight)

      Column {
        id: gestureTitle
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0

        Text {
          text: gesture.rowData.title
          textFormat: Text.PlainText
          color: root.fg
          font.family: root.bar ? root.bar.fontFamily : ""
          font.pixelSize: Style.font.bodySmall
        }

        Text {
          visible: gesture.rowData.sideLabel !== ""
          text: gesture.rowData.sideLabel
          textFormat: Text.PlainText
          color: root.dimmer
          font.family: root.bar ? root.bar.fontFamily : ""
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }

      Text {
        id: gestureValue
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: gesture.rowData.currentLabel
        textFormat: Text.PlainText
        color: gesture.expanded ? root.fg : root.dim
        font.family: root.bar ? root.bar.fontFamily : ""
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
        width: parent.width * 0.55
        horizontalAlignment: Text.AlignRight
      }
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: gesture.toggled()
    }
  }

  component FlagRow: Item {
    id: flagRow
    required property string title
    required property string detail
    required property bool value
    signal toggled()

    implicitHeight: Math.max(flagLabels.implicitHeight, flagSwitch.implicitHeight)

    Column {
      id: flagLabels
      anchors.left: parent.left
      anchors.right: flagSwitch.left
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      spacing: 0

      Text {
        width: parent.width
        text: flagRow.title
        textFormat: Text.PlainText
        color: root.fg
        font.family: root.bar ? root.bar.fontFamily : ""
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideRight
      }

      Text {
        width: parent.width
        text: flagRow.detail
        textFormat: Text.PlainText
        color: root.dimmer
        font.family: root.bar ? root.bar.fontFamily : ""
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }
    }

    ToggleSwitch {
      id: flagSwitch
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      checked: flagRow.value
      foreground: root.fg
      onToggled: flagRow.toggled()
    }
  }

  // Dos puntos: rellenos tantos como dispositivos conectados. Solo indica, no
  // cambia nada — el multipunto se gestiona desde el teléfono.
  component HeaderButton: Item {
    id: headerButton
    required property string glyph
    required property bool active
    signal picked()

    width: Style.space(24)
    height: Style.space(24)

    Text {
      anchors.centerIn: parent
      text: headerButton.glyph
      textFormat: Text.PlainText
      color: headerButton.active ? root.fg : root.dim
      font.family: root.bar ? root.bar.fontFamily : ""
      font.pixelSize: Style.font.heading
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: headerButton.picked()
    }
  }

  component StepperButton: Rectangle {
    id: stepper
    required property string text
    property bool enabledStep: true
    signal picked()

    width: Style.space(20)
    height: Style.space(20)
    radius: Style.space(3)
    color: "transparent"
    border.width: Math.max(1, Style.space(1))
    border.color: stepper.enabledStep ? root.dimmer : "transparent"
    opacity: stepper.enabledStep ? 1.0 : 0.35

    Text {
      anchors.centerIn: parent
      text: stepper.text
      textFormat: Text.PlainText
      color: root.fg
      font.family: root.bar ? root.bar.fontFamily : ""
      font.pixelSize: Style.font.bodySmall
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: stepper.enabledStep ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: if (stepper.enabledStep) stepper.picked()
    }
  }

  component DualRow: Item {
    id: dualRow
    required property string title
    required property string detail
    required property int count

    implicitHeight: Math.max(dualLabels.implicitHeight, dualDots.implicitHeight)

    Column {
      id: dualLabels
      anchors.left: parent.left
      anchors.right: dualDots.left
      anchors.rightMargin: Style.space(12)
      anchors.verticalCenter: parent.verticalCenter
      spacing: 0

      Text {
        width: parent.width
        text: dualRow.title
        textFormat: Text.PlainText
        color: root.fg
        font.family: root.bar ? root.bar.fontFamily : ""
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideRight
      }

      Text {
        width: parent.width
        text: dualRow.detail
        textFormat: Text.PlainText
        color: root.dimmer
        font.family: root.bar ? root.bar.fontFamily : ""
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }
    }

    Row {
      id: dualDots
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(6)

      Repeater {
        model: 2

        Rectangle {
          required property int index
          width: Style.space(10)
          height: width
          radius: width / 2
          color: index < dualRow.count ? root.fg : "transparent"
          border.width: Math.max(1, Style.space(1))
          border.color: index < dualRow.count ? root.fg : root.dimmer
        }
      }
    }
  }

  component Pill: Rectangle {
    id: pill
    required property string text
    required property bool current
    signal picked()

    implicitWidth: Math.min(pillLabel.implicitWidth + Style.space(16), 150)
    implicitHeight: pillLabel.implicitHeight + Style.space(10)
    radius: height / 2
    color: current ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
    border.width: Math.max(1, Style.space(1))
    border.color: current ? root.fg : root.dimmer

    Text {
      id: pillLabel
      anchors.centerIn: parent
      width: parent.width - Style.space(12)
      horizontalAlignment: Text.AlignHCenter
      text: pill.text
      textFormat: Text.PlainText
      color: root.fg
      font.family: root.bar ? root.bar.fontFamily : ""
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: pill.picked()
    }
  }
}
