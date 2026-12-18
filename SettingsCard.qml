import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Centered Windows 11-style Windåse settings modal chrome and sidebar navigation.
Item {
  id: root

  required property var strings
  property QtObject bar: null
  property bool open: false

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

  property string activeTab: "taskbar"
  property bool copyDone: false
  property bool nautilusRestartNeeded: false

  readonly property var navItems: [
    { id: "taskbar", glyph: "\u229e", labelKey: "settings.sectionTaskbar" },
    { id: "windows", glyph: "\u2752", labelKey: "settings.navWindows" },
    { id: "appearance", glyph: "\u25d1", labelKey: "settings.navAppearance" },
    { id: "system", glyph: "\u2699", labelKey: "settings.navSystem" }
  ]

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
  signal closeRequested()

  function close() {
    root.closeRequested()
  }

  function stepTab(delta) {
    var idx = 0
    for (var i = 0; i < root.navItems.length; i++) {
      if (root.navItems[i].id === root.activeTab) {
        idx = i
        break
      }
    }
    var nextIdx = (idx + delta + root.navItems.length) % root.navItems.length
    root.activeTab = root.navItems[nextIdx].id
  }

  function focusKeyCatcher() {
    if (root.open && !pages.textInputFocused && keyCatcher) {
      keyCatcher.forceActiveFocus()
    }
  }

  onActiveTabChanged: {
    contentFlick.contentY = 0
    focusKeyCatcher()
  }
  onOpenChanged: {
    if (open) {
      pages.syncBorderHexField()
      contentFlick.contentY = 0
      Qt.callLater(focusKeyCatcher)
    } else {
      copyResetTimer.stop()
      copyDone = false
      nautilusRestartNeeded = false
    }
  }
  Component.onDestruction: copyResetTimer.stop()

  Timer {
    id: copyResetTimer
    interval: 1600
    onTriggered: root.copyDone = false
  }

  OverlayWindow {
    id: overlay
    shown: root.open
    WlrLayershell.namespace: "omarchy-windaase-settings"
    shownKeyboardFocus: (root.open && overlay.contentRevealed) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onContentReadyChanged: if (contentReady) Qt.callLater(root.focusKeyCatcher)
    onContentRevealedChanged: if (contentRevealed) Qt.callLater(root.focusKeyCatcher)

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.menu.scrim
      opacity: root.open ? 1 : 0

      Behavior on opacity {
        NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: root.close()
    }

    BorderSurface {
      id: card

      width: Math.min(Math.max(Style.space(460), overlay.width - Style.space(48)), Style.space(720))
      height: Math.min(Math.max(Style.space(360), overlay.height - Style.space(64)), Style.space(560))
      anchors.centerIn: parent
      radius: Math.max(Style.space(10), Style.cornerRadius)
      color: Commons.Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.normalBorderWidth))
      padding: Style.spacing.panelPadding

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: {}
      }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Escape) {
            if (pages.textInputFocused) {
              pages.clearTextFocus()
              keyCatcher.forceActiveFocus()
            } else {
              root.close()
            }
            event.accepted = true
          } else if (!pages.textInputFocused && event.key === Qt.Key_Up) {
            root.stepTab(-1)
            event.accepted = true
          } else if (!pages.textInputFocused && event.key === Qt.Key_Down) {
            root.stepTab(1)
            event.accepted = true
          }
        }
      }

      ColumnLayout {
        x: card.contentLeftInset
        y: card.contentTopInset
        width: card.width - card.contentLeftInset - card.contentRightInset
        height: card.height - card.contentTopInset - card.contentBottomInset
        spacing: Style.spacing.md

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.spacing.sm

          Text {
            textFormat: Text.PlainText
            text: root.strings.t("settings.title")
            color: Commons.Color.menu.text
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            font.bold: true
            elide: Text.ElideRight
          }

          Text {
            textFormat: Text.PlainText
            text: "\u00b7"
            color: Commons.Color.menu.text
            opacity: 0.45
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
          }

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: root.strings.t("appGrid.settings")
            color: Commons.Color.menu.text
            opacity: 0.65
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
          }

          Button {
            text: "\u2715"
            bordered: true
            focusable: false
            foreground: Commons.Color.menu.text
            background: Commons.Color.menu.background
            accent: Commons.Color.accent
            fontSize: Style.font.caption
            horizontalPadding: Style.spacing.sm
            verticalPadding: Style.space(4)
            onClicked: root.close()
          }
        }

        PanelSeparator {
          Layout.fillWidth: true
          foreground: Commons.Color.menu.text
        }

        RowLayout {
          Layout.fillWidth: true
          Layout.fillHeight: true
          spacing: Style.spacing.md

          Column {
            Layout.preferredWidth: Style.space(184)
            Layout.fillHeight: true
            spacing: Style.spacing.xs

            Repeater {
              model: root.navItems

              delegate: Rectangle {
                required property var modelData
                readonly property bool isActive: root.activeTab === modelData.id

                width: parent ? parent.width : Style.space(184)
                height: Style.space(36)
                radius: Math.max(Style.space(6), Style.cornerRadius)
                color: isActive
                  ? Util.alpha(Commons.Color.accent, 0.16)
                  : (navMouse.containsMouse ? Util.alpha(Commons.Color.menu.text, 0.06) : "transparent")
                border.width: isActive ? 1 : 0
                border.color: isActive ? Util.alpha(Commons.Color.accent, 0.35) : "transparent"

                Rectangle {
                  visible: isActive
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.left: parent.left
                  anchors.leftMargin: Style.space(4)
                  width: Style.space(3)
                  height: Style.space(16)
                  radius: Style.space(2)
                  color: Commons.Color.accent
                }

                RowLayout {
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(14)
                  anchors.rightMargin: Style.spacing.sm
                  spacing: Style.spacing.sm

                  Text {
                    textFormat: Text.PlainText
                    text: modelData.glyph
                    color: isActive ? Commons.Color.accent : Commons.Color.menu.text
                    opacity: isActive ? 1.0 : 0.72
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                  }

                  Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: root.strings.t(modelData.labelKey)
                    color: Commons.Color.menu.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                    font.bold: isActive
                    elide: Text.ElideRight
                  }
                }

                MouseArea {
                  id: navMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.activeTab = modelData.id
                }
              }
            }
          }

          Rectangle {
            Layout.fillHeight: true
            width: Math.max(1, Style.spacing.hairline)
            color: Util.alpha(Commons.Color.menu.text, 0.14)
          }

          Flickable {
            id: contentFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: pageCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
              id: pageCol
              width: contentFlick.width
              spacing: Style.spacing.md

              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: {
                  for (var i = 0; i < root.navItems.length; i++) {
                    if (root.navItems[i].id === root.activeTab) return root.strings.t(root.navItems[i].labelKey)
                  }
                  return ""
                }
                color: Commons.Color.menu.text
                font.family: Style.font.family
                font.pixelSize: Style.font.subtitle
                font.bold: true
                elide: Text.ElideRight
              }

              SettingsPages {
                id: pages
                width: parent.width
                strings: root.strings
                bar: root.bar
                activeTab: root.activeTab
                barSize: root.barSize
                iconSize: root.iconSize
                configuredIconSize: root.configuredIconSize
                windowFilter: root.windowFilter
                showAppsButton: root.showAppsButton
                twoLineClock: root.twoLineClock
                hyprSettings: root.hyprSettings
                activeBorderColor: root.activeBorderColor
                idleDimMinutes: root.idleDimMinutes
                companionInstalled: root.companionInstalled
                companionInstallCmd: root.companionInstallCmd
                nautilusMenuInstalled: root.nautilusMenuInstalled
                nautilusAvailable: root.nautilusAvailable
                fileChooser: root.fileChooser
                folioPortalAvailable: root.folioPortalAvailable
                nightLightTemp: root.nightLightTemp
                nightLightGamma: root.nightLightGamma
                copyDone: root.copyDone
                nautilusRestartNeeded: root.nautilusRestartNeeded

                onBarHeightRequested: function(px) { root.barHeightRequested(px) }
                onIconSizeRequested: function(px) { root.iconSizeRequested(px) }
                onBarPositionRequested: function(pos) { root.barPositionRequested(pos) }
                onWindowFilterRequested: function(scope) { root.windowFilterRequested(scope) }
                onTwoLineClockToggled: function(enabled) { root.twoLineClockToggled(enabled) }
                onShowAppsButtonToggled: function(enabled) { root.showAppsButtonToggled(enabled) }
                onNautilusMenuToggled: function(enabled) { root.nautilusMenuToggled(enabled) }
                onFileChooserRequested: function(choice) { root.fileChooserRequested(choice) }
                onNightLightRequested: function(temp, gamma) { root.nightLightRequested(temp, gamma) }
                onRestartFilesRequested: {
                  root.nautilusRestartNeeded = false
                  root.restartFilesRequested()
                }
                onHyprOptionToggled: function(key, enabled) { root.hyprOptionToggled(key, enabled) }
                onActiveBorderColorRequested: function(colorValue) { root.activeBorderColorRequested(colorValue) }
                onIdleDimMinutesRequested: function(minutes) { root.idleDimMinutesRequested(minutes) }
                onCopyInstallCommandRequested: {
                  root.copyInstallCommandRequested()
                  root.copyDone = true
                  copyResetTimer.restart()
                }
                onDisplaySetupRequested: root.displaySetupRequested()
              }
            }
          }
        }
      }
    }
  }
}
