import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "js/ColorMath.js" as ColorMath

// Visual HSV spectrum & multi-color gradient editor for Hyprland active window borders.
Rectangle {
  id: root

  required property var strings
  property QtObject bar: null
  property string activeBorderColor: ""
  property bool cardEnabled: true

  readonly property bool textInputFocused: borderHexField.activeFocus
  readonly property int cardPad: Style.spacing.md
  readonly property color themeAccent: Commons.Color.accent
  readonly property string parsedBorderHex: {
    var norm = ColorMath.normalizeHex(borderHexField.text)
    return norm || ""
  }

  onThemeAccentChanged: previewCanvas.requestPaint()

  function drawRoundedRect(ctx, x, y, w, h, r) {
    ctx.beginPath()
    ctx.moveTo(x + r, y)
    ctx.lineTo(x + w - r, y)
    ctx.arcTo(x + w, y, x + w, y + r, r)
    ctx.lineTo(x + w, y + h - r)
    ctx.arcTo(x + w, y + h, x + w - r, y + h, r)
    ctx.lineTo(x + r, y + h)
    ctx.arcTo(x, y + h, x, y + h - r, r)
    ctx.lineTo(x, y + r)
    ctx.arcTo(x, y, x + r, y, r)
    ctx.closePath()
  }

  signal activeBorderColorRequested(string colorValue)

  property string editMode: "theme"
  property var stops: ["#3b82f6"]
  property int selectedStop: 0
  property int angle: 45
  property real hue: 217
  property real sat: 0.76
  property real val: 0.96
  property bool draggingSpectrum: false

  function activeStopHex() {
    if (stops && stops.length > 0) {
      var idx = Math.max(0, Math.min(stops.length - 1, selectedStop))
      return stops[idx]
    }
    return "#3b82f6"
  }

  function loadHsvFromHex(hex) {
    var hsv = ColorMath.hexToHsv(hex)
    hue = hsv.h
    sat = hsv.s
    val = hsv.v
  }

  function syncFromValue() {
    var spec = ColorMath.parseBorderSpec(root.activeBorderColor)
    editMode = spec.mode
    if (spec.colors.length > 0) {
      stops = spec.colors.slice()
      selectedStop = Math.max(0, Math.min(stops.length - 1, selectedStop))
      angle = spec.angle
      var cur = activeStopHex()
      loadHsvFromHex(cur)
      if (!borderHexField.activeFocus) borderHexField.text = cur
    } else if (!borderHexField.activeFocus) {
      borderHexField.text = ""
    }
    previewCanvas.requestPaint()
  }

  function clearTextFocus() {
    borderHexField.focus = false
  }

  function commitCurrentStops() {
    var out = ColorMath.formatBorderSpec(stops, angle)
    if (out) root.activeBorderColorRequested(out)
  }

  function setStopHex(index, hex, emitChange) {
    var norm = ColorMath.normalizeHex(hex)
    if (!norm) return
    var next = (stops && stops.length > 0) ? stops.slice() : ["#3b82f6"]
    var idx = Math.max(0, Math.min(next.length - 1, index))
    next[idx] = norm
    stops = next
    selectedStop = idx
    if (!draggingSpectrum) loadHsvFromHex(norm)
    if (!borderHexField.activeFocus) borderHexField.text = norm
    previewCanvas.requestPaint()
    if (emitChange) commitCurrentStops()
  }

  function applyMode(mode) {
    if (mode === "theme") {
      editMode = "theme"
      root.activeBorderColorRequested("")
      return
    }
    if (mode === "off") {
      editMode = "off"
      root.activeBorderColorRequested("none")
      return
    }
    var base = activeStopHex()
    if (mode === "solid") {
      editMode = "solid"
      stops = [base]
      selectedStop = 0
      loadHsvFromHex(base)
      borderHexField.text = base
      previewCanvas.requestPaint()
      commitCurrentStops()
      return
    }
    editMode = "gradient"
    var next = stops ? stops.slice() : [base]
    if (next.length < 2) {
      next = [base, ColorMath.shiftHueHex(base, 60)]
    }
    stops = next
    selectedStop = Math.max(0, Math.min(stops.length - 1, selectedStop))
    loadHsvFromHex(activeStopHex())
    borderHexField.text = activeStopHex()
    previewCanvas.requestPaint()
    commitCurrentStops()
  }

  function addGradientStop() {
    if (!stops || stops.length >= 4) return
    var seed = stops.length > 0 ? stops[stops.length - 1] : "#3b82f6"
    var added = ColorMath.shiftHueHex(seed, 60)
    var next = stops.slice()
    next.push(added)
    editMode = "gradient"
    stops = next
    selectedStop = next.length - 1
    loadHsvFromHex(added)
    borderHexField.text = added
    previewCanvas.requestPaint()
    commitCurrentStops()
  }

  function removeGradientStop(idx) {
    if (!stops || stops.length <= 2) return
    var next = stops.slice()
    next.splice(idx, 1)
    stops = next
    selectedStop = Math.max(0, Math.min(next.length - 1, selectedStop >= idx ? selectedStop - 1 : selectedStop))
    var cur = activeStopHex()
    loadHsvFromHex(cur)
    borderHexField.text = cur
    previewCanvas.requestPaint()
    commitCurrentStops()
  }

  function selectStop(idx) {
    if (!stops || idx < 0 || idx >= stops.length) return
    selectedStop = idx
    var cur = activeStopHex()
    loadHsvFromHex(cur)
    borderHexField.text = cur
  }

  onActiveBorderColorChanged: if (!draggingSpectrum) syncFromValue()
  Component.onCompleted: syncFromValue()

  implicitHeight: innerCol.implicitHeight + cardPad * 2
  height: implicitHeight
  radius: Math.max(Style.space(8), Style.cornerRadius)
  color: Util.alpha(Commons.Color.menu.text, 0.04)
  border.width: 1
  border.color: Util.alpha(Commons.Color.menu.text, 0.10)
  enabled: cardEnabled
  opacity: cardEnabled ? 1.0 : 0.45

  Column {
    id: innerCol
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: root.cardPad
    spacing: Style.spacing.sm

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: root.strings.t("settings.borderColor")
      color: Commons.Color.menu.text
      opacity: 0.72
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      font.weight: Font.Medium
      elide: Text.ElideRight
    }

    Flow {
      width: parent.width
      spacing: Style.spacing.xs

      PickerButton {
        text: root.strings.t("settings.borderColorTheme")
        selected: root.editMode === "theme"
        onClicked: root.applyMode("theme")
      }
      PickerButton {
        text: root.strings.t("settings.borderColorOff")
        selected: root.editMode === "off"
        onClicked: root.applyMode("off")
      }
      PickerButton {
        text: root.strings.t("settings.borderColorSolid")
        selected: root.editMode === "solid"
        onClicked: root.applyMode("solid")
      }
      PickerButton {
        text: root.strings.t("settings.borderColorGradient")
        selected: root.editMode === "gradient"
        onClicked: root.applyMode("gradient")
      }
    }

    // Live border preview box showing either theme/off state, solid stroke, or angled gradient stroke.
    Canvas {
      id: previewCanvas
      width: parent.width
      height: Style.space(38)

      onPaint: {
        var ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        var lw = Math.max(2, Style.space(3))
        var half = lw / 2 + 1
        var rw = Math.max(10, width - half * 2)
        var rh = Math.max(10, height - half * 2)
        var r = Math.min(Math.max(4, Style.cornerRadius), rh / 2)

        root.drawRoundedRect(ctx, half, half, rw, rh, r)

        ctx.lineWidth = lw
        if (root.editMode === "theme") {
          ctx.strokeStyle = Commons.Color.accent
        } else if (root.editMode === "off") {
          ctx.strokeStyle = Util.alpha(Commons.Color.menu.text, 0.20)
        } else if (root.editMode === "gradient" && root.stops.length >= 2) {
          var rad = root.angle * Math.PI / 180
          var span = Math.max(rw, rh) * 0.55
          var dx = Math.cos(rad) * span
          var dy = -Math.sin(rad) * span
          var grad = ctx.createLinearGradient(width / 2 - dx, height / 2 - dy, width / 2 + dx, height / 2 + dy)
          for (var i = 0; i < root.stops.length; i++) {
            grad.addColorStop(i / Math.max(1, root.stops.length - 1), root.stops[i])
          }
          ctx.strokeStyle = grad
        } else {
          ctx.strokeStyle = root.activeStopHex()
        }
        ctx.stroke()
      }

      Text {
        anchors.centerIn: parent
        width: parent.width - Style.spacing.md * 2
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: root.editMode === "theme"
          ? root.strings.t("settings.borderColorTheme")
          : (root.editMode === "off"
              ? root.strings.t("settings.borderColorOff")
              : ColorMath.formatBorderSpec(root.stops, root.angle))
        color: Commons.Color.menu.text
        opacity: 0.78
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }

    // Multi-color stop chips (2-4 colors) shown in Gradient mode.
    Flow {
      visible: root.editMode === "gradient"
      width: parent.width
      spacing: Style.spacing.xs

      Repeater {
        model: root.stops

        delegate: Rectangle {
          required property string modelData
          required property int index
          readonly property bool isSelected: root.selectedStop === index

          width: stopChipRow.implicitWidth + Style.spacing.sm * 2
          height: Style.space(26)
          radius: Style.cornerRadius
          color: isSelected
            ? Style.selectedFillFor(Commons.Color.menu.text, Commons.Color.accent)
            : Util.alpha(Commons.Color.menu.text, 0.06)
          border.width: isSelected ? Math.max(1, Style.space(2)) : 1
          border.color: isSelected ? Commons.Color.accent : Util.alpha(Commons.Color.menu.text, 0.22)

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.selectStop(index)
          }

          RowLayout {
            id: stopChipRow
            anchors.centerIn: parent
            spacing: Style.spacing.xs

            Rectangle {
              width: Style.space(13)
              height: Style.space(13)
              radius: Style.space(4)
              color: modelData
              border.width: 1
              border.color: Util.alpha(Commons.Color.menu.text, 0.35)
            }

            Text {
              textFormat: Text.PlainText
              text: modelData
              color: Commons.Color.menu.text
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }

            Rectangle {
              visible: root.stops.length > 2
              width: Style.space(15)
              height: Style.space(15)
              radius: width / 2
              color: removeMouse.containsMouse ? Util.alpha(Commons.Color.menu.text, 0.16) : "transparent"

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "×"
                color: Commons.Color.menu.text
                opacity: 0.72
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }

              MouseArea {
                id: removeMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.removeGradientStop(index)
              }
            }
          }
        }
      }

      PickerButton {
        visible: root.stops.length < 4
        text: "+ " + root.strings.t("settings.borderColorAddStop")
        horizontalPadding: Style.spacing.sm; verticalPadding: Style.space(3)
        onClicked: root.addGradientStop()
      }
    }

    // Visual 2D Saturation/Value box + Rainbow Hue bar.
    Column {
      visible: root.editMode === "solid" || root.editMode === "gradient"
      width: parent.width
      spacing: Style.spacing.xs

      Item {
        id: svBox
        width: parent.width
        height: Style.space(124)

        Rectangle {
          anchors.fill: parent
          radius: Style.cornerRadius
          color: ColorMath.hsvToHex(root.hue, 1, 1)

          Rectangle {
            anchors.fill: parent
            radius: Style.cornerRadius
            gradient: Gradient {
              orientation: Gradient.Horizontal
              GradientStop { position: 0.0; color: "#ffffffff" }
              GradientStop { position: 1.0; color: "#00ffffff" }
            }
          }
          Rectangle {
            anchors.fill: parent
            radius: Style.cornerRadius
            gradient: Gradient {
              orientation: Gradient.Vertical
              GradientStop { position: 0.0; color: "#00000000" }
              GradientStop { position: 1.0; color: "#ff000000" }
            }
          }
          Rectangle {
            anchors.fill: parent
            radius: Style.cornerRadius
            color: "transparent"
            border.width: 1
            border.color: Util.alpha(Commons.Color.menu.text, 0.25)
          }
        }

        Rectangle {
          readonly property real cursorSize: Style.space(14)
          x: Math.max(0, Math.min(svBox.width - width, root.sat * svBox.width - width / 2))
          y: Math.max(0, Math.min(svBox.height - height, (1 - root.val) * svBox.height - height / 2))
          width: cursorSize
          height: cursorSize
          radius: cursorSize / 2
          color: ColorMath.hsvToHex(root.hue, root.sat, root.val)
          border.width: 2
          border.color: "#ffffff"

          Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: width / 2
            color: "transparent"
            border.width: 1
            border.color: "#80000000"
          }
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.CrossCursor
          function pickAt(mx, my) {
            root.sat = Math.max(0, Math.min(1, mx / Math.max(1, svBox.width)))
            root.val = Math.max(0, Math.min(1, 1 - my / Math.max(1, svBox.height)))
            root.setStopHex(root.selectedStop, ColorMath.hsvToHex(root.hue, root.sat, root.val), false)
          }
          onPressed: function(mouse) {
            root.draggingSpectrum = true
            pickAt(mouse.x, mouse.y)
          }
          onPositionChanged: function(mouse) {
            if (pressed) pickAt(mouse.x, mouse.y)
          }
          onReleased: {
            root.draggingSpectrum = false
            root.commitCurrentStops()
          }
        }
      }

      Item {
        id: hueBar
        width: parent.width
        height: Style.space(18)

        Rectangle {
          anchors.fill: parent
          radius: height / 2
          border.width: 1
          border.color: Util.alpha(Commons.Color.menu.text, 0.25)
          gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.000; color: "#ff0000" }
            GradientStop { position: 0.167; color: "#ffff00" }
            GradientStop { position: 0.333; color: "#00ff00" }
            GradientStop { position: 0.500; color: "#00ffff" }
            GradientStop { position: 0.667; color: "#0000ff" }
            GradientStop { position: 0.833; color: "#ff00ff" }
            GradientStop { position: 1.000; color: "#ff0000" }
          }
        }

        Rectangle {
          x: Math.max(0, Math.min(hueBar.width - width, (root.hue / 360) * hueBar.width - width / 2))
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(10)
          height: hueBar.height + Style.space(2)
          radius: width / 2
          color: "#ffffff"
          border.width: 1
          border.color: "#90000000"
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          function pickHue(mx) {
            root.hue = Math.max(0, Math.min(359.9, (mx / Math.max(1, hueBar.width)) * 360))
            root.setStopHex(root.selectedStop, ColorMath.hsvToHex(root.hue, root.sat, root.val), false)
          }
          onPressed: function(mouse) {
            root.draggingSpectrum = true
            pickHue(mouse.x)
          }
          onPositionChanged: function(mouse) {
            if (pressed) pickHue(mouse.x)
          }
          onReleased: {
            root.draggingSpectrum = false
            root.commitCurrentStops()
          }
        }
      }
    }

    // Angle controls in Gradient mode.
    Column {
      visible: root.editMode === "gradient"
      width: parent.width
      spacing: Style.spacing.xs

      RowLayout {
        width: parent.width
        spacing: Style.spacing.xs

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: root.strings.t("settings.borderColorAngle")
          color: Commons.Color.menu.text
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Repeater {
          model: [0, 45, 90, 135, 180]
          delegate: PickerButton {
            required property int modelData
            text: Commons.I18n.formatNumber(modelData) + "°"
            selected: root.angle === modelData
            horizontalPadding: Style.spacing.xs; verticalPadding: Style.space(2)
            onClicked: {
              root.angle = modelData
              previewCanvas.requestPaint()
              root.commitCurrentStops()
            }
          }
        }
      }

      PanelSlider {
        width: parent.width
        bar: root.bar
        integer: true
        minimum: 0
        maximum: 359
        step: 1
        value: root.angle
        trackColor: Style.selectedFillFor(Commons.Color.menu.text, Commons.Color.accent)
        fillColor: Commons.Color.accent
        knobColor: Commons.Color.menu.text
        tickColor: Commons.Color.menu.background
        onMoved: function(v) {
          var next = Math.max(0, Math.min(359, Math.round(v)))
          if (next !== root.angle) {
            root.angle = next
            previewCanvas.requestPaint()
          }
        }
        onReleased: function(v) {
          root.angle = Math.max(0, Math.min(359, Math.round(v)))
          previewCanvas.requestPaint()
          root.commitCurrentStops()
        }
      }
    }

    // Solid color swatches (applies to active stop in gradient mode, or sets solid color).
    Flow {
      width: parent.width
      spacing: Style.spacing.sm

      Repeater {
        model: ColorMath.ACTIVE_BORDER_PRESETS

        delegate: Rectangle {
          required property string modelData
          readonly property bool isCurrent: root.editMode === "solid"
            ? (root.activeBorderColor === modelData)
            : (root.editMode === "gradient" && root.activeStopHex() === modelData)

          width: Style.space(24)
          height: Style.space(24)
          radius: Style.cornerRadius
          color: modelData
          border.width: isCurrent ? Math.max(2, Style.space(2)) : 1
          border.color: isCurrent ? Commons.Color.menu.text : Util.alpha(Commons.Color.menu.text, 0.28)
          scale: swatchMouse.containsMouse ? 1.08 : 1.0

          Behavior on scale {
            NumberAnimation { duration: Style.duration(100) }
          }

          MouseArea {
            id: swatchMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              if (root.editMode === "gradient") {
                root.setStopHex(root.selectedStop, modelData, true)
              } else {
                root.activeBorderColorRequested(modelData)
              }
            }
          }
        }
      }
    }

    // Multi-color gradient preset pills.
    Flow {
      width: parent.width
      spacing: Style.spacing.xs

      Repeater {
        model: ColorMath.ACTIVE_BORDER_GRADIENT_PRESETS

        delegate: Item {
          required property string modelData
          readonly property bool isCurrent: root.activeBorderColor === modelData
          readonly property var presetStops: ColorMath.parseBorderSpec(modelData).colors

          width: Style.space(48)
          height: Style.space(20)
          onIsCurrentChanged: presetCanvas.requestPaint()

          Canvas {
            id: presetCanvas
            anchors.fill: parent
            onPaint: {
              var ctx = getContext("2d")
              ctx.clearRect(0, 0, width, height)
              var r = Math.min(Style.cornerRadius, height / 2)
              root.drawRoundedRect(ctx, 1, 1, Math.max(2, width - 2), Math.max(2, height - 2), r)
              var grad = ctx.createLinearGradient(0, 0, width, 0)
              for (var i = 0; i < presetStops.length; i++) {
                grad.addColorStop(i / Math.max(1, presetStops.length - 1), presetStops[i])
              }
              ctx.fillStyle = grad
              ctx.fill()
              ctx.lineWidth = isCurrent ? 2 : 1
              ctx.strokeStyle = isCurrent ? Commons.Color.menu.text : Util.alpha(Commons.Color.menu.text, 0.28)
              ctx.stroke()
            }
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.activeBorderColorRequested(modelData)
          }
        }
      }
    }

    // Direct #RRGGBB entry for the active color stop.
    RowLayout {
      width: parent.width
      spacing: Style.spacing.xs

      Rectangle {
        width: Style.space(24)
        height: Style.space(24)
        radius: Style.cornerRadius
        color: root.parsedBorderHex
          ? root.parsedBorderHex
          : (root.editMode === "off" ? "transparent" : root.activeStopHex())
        opacity: (root.parsedBorderHex || root.editMode === "solid" || root.editMode === "gradient") ? 1.0 : 0.45
        border.width: 1
        border.color: Util.alpha(Commons.Color.menu.text, root.editMode === "off" ? 0.55 : 0.35)
      }

      TextField {
        id: borderHexField
        Layout.fillWidth: true
        foreground: Commons.Color.menu.text
        accent: Commons.Color.accent
        placeholderText: "#7aa2f7"
        maximumLength: 7
        verticalPadding: Style.space(2)
        onAccepted: {
          if (root.parsedBorderHex.length > 0) {
            if (root.editMode === "gradient") root.setStopHex(root.selectedStop, root.parsedBorderHex, true)
            else root.activeBorderColorRequested(root.parsedBorderHex)
          }
        }
      }

      PickerButton {
        text: root.strings.t("display.apply")
        enabled: root.parsedBorderHex.length > 0 && (
          root.editMode === "gradient"
            ? root.parsedBorderHex !== root.activeStopHex()
            : root.parsedBorderHex !== root.activeBorderColor
        )
        horizontalPadding: Style.spacing.sm
        onClicked: {
          if (root.editMode === "gradient") root.setStopHex(root.selectedStop, root.parsedBorderHex, true)
          else root.activeBorderColorRequested(root.parsedBorderHex)
        }
      }
    }
  }

  component PickerButton: Button {
    bordered: true
    focusable: false
    foreground: Commons.Color.menu.text
    background: Commons.Color.menu.background
    accent: Commons.Color.accent
    fontSize: Style.font.caption
    horizontalPadding: Style.spacing.md
    verticalPadding: Style.space(4)
  }
}
