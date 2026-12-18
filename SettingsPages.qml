import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "TaskbarModel.js" as TaskbarModel

// Tab panes for SettingsCard.qml (Taskbar, Windows & Snap, Appearance, Power & System).
Column {
  id: root

  required property var strings
  property QtObject bar: null
  property string activeTab: "taskbar"

  property int barSize: 26
  property int iconSize: 16
  property real configuredIconSize: 0
  property string windowFilter: "all"
  property bool showAppsButton: true
  property bool twoLineClock: false
  property var hyprSettings: ({})
  property string activeBorderColor: ""
  property int idleDimMinutes: 0
  property bool companionInstalled: true
  property string companionInstallCmd: ""
  property bool nautilusMenuInstalled: false
  property bool nautilusAvailable: false
  property string fileChooser: "gtk"
  property bool folioPortalAvailable: false
  property int nightLightTemp: 6500
  property int nightLightGamma: 100
  property bool copyDone: false
  property bool nautilusRestartNeeded: false

  readonly property int maxIconPx: Math.max(16, root.barSize - 6)
  readonly property bool isAutoIcon: Number(root.configuredIconSize) <= 0
  readonly property int activeIconValue: isAutoIcon ? root.iconSize : Math.round(Number(root.configuredIconSize))
  readonly property bool textInputFocused: borderPicker.textInputFocused

  signal barHeightRequested(int px)
  signal iconSizeRequested(int px)
  signal barPositionRequested(string pos)
  signal windowFilterRequested(string scope)
  signal twoLineClockToggled(bool enabled)
  signal showAppsButtonToggled(bool enabled)
  signal nautilusMenuToggled(bool enabled)
  signal fileChooserRequested(string choice)
  signal nightLightRequested(int temp, int gamma)
  signal restartFilesRequested()
  signal hyprOptionToggled(string key, bool enabled)
  signal activeBorderColorRequested(string colorValue)
  signal idleDimMinutesRequested(int minutes)
  signal copyInstallCommandRequested()
  signal displaySetupRequested()

  function syncBorderHexField() {
    borderPicker.syncFromValue()
  }

  function clearTextFocus() {
    borderPicker.clearTextFocus()
  }

  spacing: Style.spacing.md

  // TAB 1: Taskbar
  Column {
    visible: root.activeTab === "taskbar"
    width: parent.width
    spacing: Style.spacing.md

    SettingsGroupCard {
      width: parent.width

      RowLayout {
        width: parent.width
        spacing: Style.spacing.sm

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: root.strings.t("settings.barHeight")
          color: Commons.Color.menu.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        Text {
          textFormat: Text.PlainText
          text: TaskbarModel.formatTemplate(
            root.strings.t("settings.pxValue"),
            Commons.I18n.formatNumber(Math.round(barHeightSlider.liveValue))
          )
          color: Commons.Color.menu.text
          opacity: 0.75
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      ModalButtonGroup {
        width: parent.width
        options: [
          { value: "26", label: Commons.I18n.formatNumber(26) },
          { value: "34", label: Commons.I18n.formatNumber(34) },
          { value: "40", label: Commons.I18n.formatNumber(40) },
          { value: "46", label: Commons.I18n.formatNumber(46) }
        ]
        value: String(Math.round(root.barSize))
        onChanged: function(val) {
          var px = parseInt(val, 10)
          if (isFinite(px)) root.barHeightRequested(px)
        }
      }

      ModalSlider {
        id: barHeightSlider
        width: parent.width
        minimum: 26
        maximum: 56
        step: 2
        value: Math.max(26, Math.min(56, Math.round(root.barSize)))
        onReleased: function(v) { root.barHeightRequested(Math.round(v)) }
      }

      RowLayout {
        width: parent.width
        spacing: Style.spacing.sm

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: root.strings.t("settings.iconSize")
          color: Commons.Color.menu.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        Text {
          textFormat: Text.PlainText
          text: (root.isAutoIcon && !iconSizeSlider.dragging)
            ? TaskbarModel.formatTemplate(
                root.strings.t("settings.autoValue"),
                Commons.I18n.formatNumber(root.iconSize)
              )
            : TaskbarModel.formatTemplate(
                root.strings.t("settings.pxValue"),
                Commons.I18n.formatNumber(Math.round(iconSizeSlider.liveValue))
              )
          color: Commons.Color.menu.text
          opacity: 0.75
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Button {
          text: root.strings.t("settings.auto")
          selected: root.isAutoIcon
          bordered: true
          focusable: false
          foreground: Commons.Color.menu.text
          background: Commons.Color.menu.background
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          horizontalPadding: Style.spacing.sm
          verticalPadding: Style.space(2)
          onClicked: root.iconSizeRequested(0)
        }
      }

      ModalSlider {
        id: iconSizeSlider
        width: parent.width
        minimum: 14
        maximum: root.maxIconPx
        step: 2
        value: Math.max(14, Math.min(root.maxIconPx, root.activeIconValue))
        onReleased: function(v) { root.iconSizeRequested(Math.round(v)) }
      }

      RowLayout {
        width: parent.width
        spacing: Style.spacing.sm

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: root.strings.t("settings.barPosition")
          color: Commons.Color.menu.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        ModalButtonGroup {
          options: [
            { value: "bottom", label: root.strings.t("settings.posBottom") },
            { value: "top", label: root.strings.t("settings.posTop") }
          ]
          value: root.bar ? String(root.bar.position || "bottom") : "bottom"
          onChanged: function(val) { root.barPositionRequested(val) }
        }
      }
    }

    SettingsGroupCard {
      width: parent.width

      RowLayout {
        width: parent.width
        spacing: Style.spacing.sm

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: root.strings.t("settings.windowFilter")
          color: Commons.Color.menu.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        ModalButtonGroup {
          options: [
            { value: "all", label: root.strings.t("settings.filterAll") },
            { value: "workspace", label: root.strings.t("settings.filterWorkspace") },
            { value: "monitor", label: root.strings.t("settings.filterMonitor") }
          ]
          value: root.windowFilter
          onChanged: function(val) { root.windowFilterRequested(val) }
        }
      }

      SettingToggleRow {
        label: root.strings.t("settings.twoLineClock")
        checked: root.twoLineClock
        onToggled: root.twoLineClockToggled(!root.twoLineClock)
      }

      SettingToggleRow {
        label: root.strings.t("settings.showAppsButton")
        checked: root.showAppsButton
        onToggled: root.showAppsButtonToggled(!root.showAppsButton)
      }
    }
  }

  // TAB 2: Windows & Snap
  Column {
    visible: root.activeTab === "windows"
    width: parent.width
    spacing: Style.spacing.md

    CompanionBanner {
      width: parent.width
    }

    Repeater {
      model: [
        { group: "mode", titleKey: "settings.groupWindowMode" },
        { group: "snap", titleKey: "settings.groupSnap" },
        { group: "behavior", titleKey: "settings.groupBehavior" }
      ]

      delegate: SettingsGroupCard {
        required property var modelData

        width: parent ? parent.width : 0
        title: root.strings.t(modelData.titleKey)

        Repeater {
          model: TaskbarModel.hyprSettingsForGroup(modelData.group)

          delegate: SettingToggleRow {
            required property var modelData
            readonly property bool isEnabled: Boolean(root.hyprSettings && root.hyprSettings[modelData.key])

            rowEnabled: root.companionInstalled
            label: root.strings.t(modelData.labelKey)
            checked: isEnabled
            onToggled: root.hyprOptionToggled(modelData.key, !isEnabled)
          }
        }
      }
    }
  }

  // TAB 3: Appearance
  Column {
    visible: root.activeTab === "appearance"
    width: parent.width
    spacing: Style.spacing.md

    CompanionBanner {
      width: parent.width
    }

    BorderColorPicker {
      id: borderPicker
      width: parent.width
      strings: root.strings
      bar: root.bar
      activeBorderColor: root.activeBorderColor
      cardEnabled: root.companionInstalled
      onActiveBorderColorRequested: function(colorValue) {
        root.activeBorderColorRequested(colorValue)
      }
    }

    SettingsGroupCard {
      width: parent.width
      title: root.strings.t("settings.nightLight")

      RowLayout {
        width: parent.width
        spacing: Style.spacing.sm

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: root.strings.t("settings.nightLight")
          color: Commons.Color.menu.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        Text {
          textFormat: Text.PlainText
          text: Math.round(nightLightSlider.liveValue) >= 6000
            ? root.strings.t("settings.idleDimOff")
            : (String(Math.round(nightLightSlider.liveValue)) + "K"
                + (root.nightLightGamma < 100 ? " \u00b7 " + String(root.nightLightGamma) + "%" : ""))
          color: Commons.Color.menu.text
          opacity: 0.75
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      ModalButtonGroup {
        width: parent.width
        options: [
          { value: "6500", label: root.strings.t("settings.idleDimOff") },
          { value: "4000", label: "4000K" },
          { value: "3200", label: "3200K" },
          { value: "2500", label: "2500K" },
          { value: "1900", label: "1900K" }
        ]
        value: String(root.nightLightTemp >= 1800 && root.nightLightTemp < 6000 ? Math.round(root.nightLightTemp) : 6500)
        onChanged: function(val) {
          var t = parseInt(val, 10)
          if (isFinite(t)) root.nightLightRequested(t, t >= 6000 ? 100 : root.nightLightGamma)
        }
      }

      ModalSlider {
        id: nightLightSlider
        width: parent.width
        minimum: 1800
        maximum: 6500
        step: 100
        value: root.nightLightTemp >= 1800 && root.nightLightTemp < 6000 ? Math.round(root.nightLightTemp) : 6500
        onReleased: function(v) {
          var t = Math.round(v)
          root.nightLightRequested(t, t >= 6000 ? 100 : root.nightLightGamma)
        }
      }

      RowLayout {
        width: parent.width
        spacing: Style.spacing.sm

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: root.strings.t("settings.nightLightGamma")
          color: Commons.Color.menu.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        Text {
          textFormat: Text.PlainText
          text: String(root.nightLightGamma) + "%"
          color: Commons.Color.menu.text
          opacity: 0.75
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      ModalButtonGroup {
        width: parent.width
        options: [
          { value: "100", label: "100%" },
          { value: "90", label: "90%" },
          { value: "80", label: "80%" },
          { value: "70", label: "70%" }
        ]
        value: String(root.nightLightGamma)
        onChanged: function(val) {
          var g = parseInt(val, 10)
          if (!isFinite(g)) return
          var targetTemp = root.nightLightTemp < 6000 ? root.nightLightTemp : (g < 100 ? 3200 : 6500)
          root.nightLightRequested(targetTemp, g)
        }
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.strings.t("settings.nightLightHint")
        color: Commons.Color.menu.text
        opacity: 0.68
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }
  }

  // TAB 4: Power & System
  Column {
    visible: root.activeTab === "system"
    width: parent.width
    spacing: Style.spacing.md

    SettingsGroupCard {
      width: parent.width
      title: root.strings.t("settings.displaySetup")

      RowLayout {
        width: parent.width
        spacing: Style.spacing.sm

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: root.strings.t("taskbar.displaySettings")
          color: Commons.Color.menu.text
          opacity: 0.78
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Button {
          text: TaskbarModel.sanitizePlainLabel(root.strings.t("settings.displaySetup"), 48)
          bordered: true
          focusable: false
          foreground: Commons.Color.menu.text
          background: Commons.Color.menu.background
          accent: Commons.Color.accent
          fontSize: Style.font.body
          horizontalPadding: Style.spacing.md
          verticalPadding: Style.space(4)
          onClicked: root.displaySetupRequested()
        }
      }
    }

    SettingsGroupCard {
      width: parent.width
      title: root.strings.t("settings.sectionPower")

      RowLayout {
        width: parent.width
        spacing: Style.spacing.sm

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: root.strings.t("settings.idleDim")
          color: Commons.Color.menu.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        Text {
          textFormat: Text.PlainText
          text: Math.round(idleDimSlider.liveValue) <= 0
            ? root.strings.t("settings.idleDimOff")
            : TaskbarModel.formatTemplate(
                root.strings.t("settings.minValue"),
                Commons.I18n.formatNumber(Math.round(idleDimSlider.liveValue))
              )
          color: Commons.Color.menu.text
          opacity: 0.75
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      ModalButtonGroup {
        width: parent.width
        options: [
          { value: "0", label: root.strings.t("settings.idleDimOff") },
          { value: "1", label: Commons.I18n.formatNumber(1) },
          { value: "2", label: Commons.I18n.formatNumber(2) },
          { value: "5", label: Commons.I18n.formatNumber(5) },
          { value: "10", label: Commons.I18n.formatNumber(10) }
        ]
        value: String(Math.round(root.idleDimMinutes))
        onChanged: function(val) {
          var m = parseInt(val, 10)
          if (isFinite(m)) root.idleDimMinutesRequested(m)
        }
      }

      ModalSlider {
        id: idleDimSlider
        width: parent.width
        minimum: 0
        maximum: 30
        step: 1
        value: Math.max(0, Math.min(30, Math.round(root.idleDimMinutes)))
        onReleased: function(v) { root.idleDimMinutesRequested(Math.round(v)) }
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.strings.t("settings.idleDimHint")
        color: Commons.Color.menu.text
        opacity: 0.68
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }

    SettingsGroupCard {
      visible: root.folioPortalAvailable
      width: parent.width
      title: root.strings.t("settings.fileChooser")

      ModalButtonGroup {
        width: parent.width
        options: [
          { value: "folio", label: "Folio" },
          { value: "gtk", label: "GTK" }
        ]
        value: root.fileChooser
        onChanged: function(val) {
          if (val === "folio" || val === "gtk") {
            root.fileChooserRequested(val)
          }
        }
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.strings.t("settings.fileChooserHint")
        color: Commons.Color.menu.text
        opacity: 0.68
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }

    SettingsGroupCard {
      visible: root.nautilusAvailable
      width: parent.width
      title: root.strings.t("settings.sectionFiles")

      SettingToggleRow {
        label: root.strings.t("settings.nautilusContextMenu")
        checked: root.nautilusMenuInstalled
        onToggled: root.nautilusMenuToggled(!root.nautilusMenuInstalled)
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.strings.t("settings.nautilusContextMenuHint")
        color: Commons.Color.menu.text
        opacity: 0.68
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      RowLayout {
        visible: root.nautilusRestartNeeded
        width: parent.width
        spacing: Style.spacing.sm

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: root.strings.t("settings.restartFilesHint")
          color: Commons.Color.menu.text
          opacity: 0.78
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Button {
          text: root.strings.t("settings.restartFiles")
          bordered: true
          focusable: false
          foreground: Commons.Color.menu.text
          background: Commons.Color.menu.background
          accent: Commons.Color.accent
          fontSize: Style.font.caption
          horizontalPadding: Style.spacing.sm
          verticalPadding: Style.space(2)
          onClicked: root.restartFilesRequested()
        }
      }
    }
  }

  component ModalButtonGroup: ButtonGroup {
    focusable: false
    foreground: Commons.Color.menu.text
    background: Commons.Color.menu.background
    accent: Commons.Color.accent
    fontSize: Style.font.caption
  }

  component ModalSlider: PanelSlider {
    bar: root.bar
    integer: true
    trackColor: Style.selectedFillFor(Commons.Color.menu.text, Commons.Color.accent)
    fillColor: Commons.Color.accent
    knobColor: Commons.Color.menu.text
    tickColor: Commons.Color.menu.background
  }

  component SettingsGroupCard: Rectangle {
    id: groupCard

    property string title: ""
    property bool cardEnabled: true
    default property alias content: innerCol.data

    readonly property int cardPad: Style.spacing.md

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
      x: groupCard.cardPad
      y: groupCard.cardPad
      width: groupCard.width - groupCard.cardPad * 2
      spacing: Style.spacing.sm

      Text {
        visible: groupCard.title.length > 0
        width: parent.width
        textFormat: Text.PlainText
        text: groupCard.title
        color: Commons.Color.menu.text
        opacity: 0.75
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.bold: true
        elide: Text.ElideRight
      }
    }
  }

  component CompanionBanner: Rectangle {
    visible: !root.companionInstalled
    implicitHeight: visible ? noticeCol.implicitHeight + Style.spacing.sm * 2 : 0
    height: implicitHeight
    radius: Math.max(Style.space(8), Style.cornerRadius)
    color: Util.alpha(Commons.Color.accent, 0.12)
    border.width: 1
    border.color: Util.alpha(Commons.Color.accent, 0.42)

    Column {
      id: noticeCol
      x: Style.spacing.sm
      y: Style.spacing.sm
      width: parent.width - Style.spacing.sm * 2
      spacing: Style.spacing.xs

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.strings.t("settings.companionMissing")
        color: Commons.Color.menu.text
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        elide: Text.ElideMiddle
        text: root.companionInstallCmd
        color: Commons.Color.accent
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Button {
        text: root.copyDone ? root.strings.t("settings.copied") : root.strings.t("settings.copyCommand")
        bordered: true
        focusable: false
        foreground: Commons.Color.menu.text
        background: Commons.Color.menu.background
        accent: Commons.Color.accent
        fontSize: Style.font.caption
        horizontalPadding: Style.spacing.sm
        verticalPadding: Style.space(2)
        onClicked: root.copyInstallCommandRequested()
      }
    }
  }

  component SettingToggleRow: Rectangle {
    id: toggleRow

    property string label: ""
    property bool checked: false
    property bool rowEnabled: true
    signal toggled()

    width: parent ? parent.width : 0
    height: Math.max(Style.space(30), Style.spacing.popupRowHeight)
    radius: Style.cornerRadius
    opacity: rowEnabled ? 1.0 : 0.45
    color: (rowEnabled && rowMouse.containsMouse) ? Util.alpha(Commons.Color.menu.text, 0.06) : "transparent"

    Text {
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.leftMargin: Style.spacing.xs
      anchors.right: sw.left
      anchors.rightMargin: Style.spacing.sm
      textFormat: Text.PlainText
      text: toggleRow.label
      elide: Text.ElideRight
      color: Commons.Color.menu.text
      font.family: Style.font.family
      font.pixelSize: Style.font.body
    }

    ToggleSwitch {
      id: sw
      anchors.verticalCenter: parent.verticalCenter
      anchors.right: parent.right
      anchors.rightMargin: Style.spacing.xs
      checked: toggleRow.checked
      trackHeight: 18
      interactive: false
      cursorRing: false
      foreground: Commons.Color.menu.text
      accent: Commons.Color.accent
    }

    MouseArea {
      id: rowMouse
      anchors.fill: parent
      enabled: toggleRow.rowEnabled
      hoverEnabled: true
      cursorShape: toggleRow.rowEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: toggleRow.toggled()
    }
  }
}
