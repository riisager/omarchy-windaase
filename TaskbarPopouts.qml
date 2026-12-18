import QtQuick
import qs.Commons
import qs.Commons as Commons
import "TaskbarModel.js" as TaskbarModel
import "js/BrowserProfiles.js" as BrowserProfiles
import "js/WindowActions.js" as WindowActions
import "js/ColorMath.js" as ColorMath

// Hosts the taskbar hover preview, right-click context menu, and centered settings modal.
Item {
  id: host

  required property var taskbar
  required property var strings

  readonly property alias pickerOwner: pickerOwnerObj
  readonly property alias pickerContainsMouse: pickerCard.containsMouse

  function markNautilusRestartNeeded() {
    settingsCard.nautilusRestartNeeded = true
  }

  QtObject {
    id: pickerOwnerObj
    function close() {
      host.taskbar.cancelHoverPreview()
      host.taskbar.pickerKey = ""
      host.taskbar.pickerTriggerMode = "click"
    }
  }

  QtObject {
    id: menuOwnerObj
    function close() { host.taskbar.menuKey = "" }
  }

  WindowPickerCard {
    id: pickerCard

    readonly property var targetItem: host.taskbar.pickerKey.length > 0 ? host.taskbar.itemFor(host.taskbar.pickerKey) : null

    anchorItem: host.taskbar.pickerAnchor || host.taskbar
    owner: pickerOwnerObj
    bar: host.taskbar.bar
    triggerMode: host.taskbar.pickerTriggerMode
    open: host.taskbar.pickerKey.length > 0 && !!targetItem && targetItem.windows.length > 0
    strings: host.strings
    item: targetItem
    snapGroups: (open && targetItem) ? host.taskbar.collectSnapGroupsForItem(targetItem) : []
    fallbackLabel: targetItem ? host.taskbar.labelFor(targetItem) : ""
    appIconSource: targetItem ? host.taskbar.iconFor(targetItem) : ""

    onContainsMouseChanged: {
      if (containsMouse) host.taskbar.stopHoverClose()
      else host.taskbar.scheduleHoverClose()
    }
    onWindowActivated: function(win) { host.taskbar.activateWindow(win) }
    onWindowClosed: function(win) { host.taskbar.closeWindow(win) }
    onWindowPinToggled: function(win) { host.taskbar.togglePinWindow(win) }
    onSnapGroupActivated: function(grp) { host.taskbar.bringGroupForward(grp) }
  }

  AppMenuCard {
    id: menuCard

    readonly property var targetItem: host.taskbar.menuKey.length > 0 ? host.taskbar.itemFor(host.taskbar.menuKey) : null
    readonly property string targetAppKey: targetItem ? (targetItem.appKey || targetItem.key) : ""
    readonly property bool isBrowser: !!BrowserProfiles.browserProfileSpec(targetAppKey, Commons.Color.home)
    readonly property var pinTarget: TaskbarModel.targetWindowForPin(targetItem)

    anchorItem: host.taskbar.menuAnchor || host.taskbar
    owner: menuOwnerObj
    bar: host.taskbar.bar
    open: host.taskbar.menuKey.length > 0 && !!targetItem
    strings: host.strings
    item: targetItem
    appKey: targetAppKey
    hasEntry: !!targetItem && !!host.taskbar.entryFor(targetItem)
    running: !!targetItem && targetItem.windows.length > 0
    allMinimized: host.taskbar.isItemAllMinimized(targetItem)
    hasTiled: WindowActions.hasTiledWindow(targetItem && targetItem.windows)
    canTogglePin: !!pinTarget
    isPinnedOnTop: !!(pinTarget && pinTarget.pinned)
    splitWindows: TaskbarModel.isAppUncombined(host.taskbar.uncombinedApps, targetAppKey)
    showProfiles: isBrowser && host.taskbar.browserProfiles.length > 0
    browserProfiles: host.taskbar.browserProfiles

    onProfileLaunched: function(dir) { host.taskbar.launchBrowserProfile(targetItem, dir) }
    onNewWindowRequested: host.taskbar.launch(targetItem)
    onMinimizeRequested: host.taskbar.minimizeAll(targetItem)
    onRestoreRequested: host.taskbar.restoreAll(targetItem)
    onFloatRequested: host.taskbar.floatTiledWindows(targetItem)
    onPinOnTopToggled: {
      if (pinTarget) host.taskbar.togglePinWindow(pinTarget)
    }
    onPinToggled: function(pinned) { host.taskbar.setPinned(targetAppKey, pinned) }
    onSplitWindowsToggled: host.taskbar.updateWidgetSettings({
      uncombine: TaskbarModel.toggleUncombineApp(host.taskbar.uncombinedApps, targetAppKey)
    })
    onCloseRequested: host.taskbar.quitItem(targetItem)
    onDisplaySettingsRequested: host.taskbar.openDisplaySettings()
    onSettingsRequested: {
      Qt.callLater(function() { if (host.taskbar && !host.taskbar._destroyed) host.taskbar.openSettings(null) })
    }
  }

  SettingsCard {
    id: settingsCard

    bar: host.taskbar.bar
    open: host.taskbar.settingsOpen
    onCloseRequested: host.taskbar.settingsOpen = false
    strings: host.strings
    barSize: host.taskbar.barSize
    iconSize: host.taskbar.iconSize
    configuredIconSize: Number(host.taskbar.configuredIconSize) || 0
    windowFilter: host.taskbar.windowFilter
    showAppsButton: host.taskbar.showAppsButton
    twoLineClock: host.taskbar.twoLineClock
    hyprSettings: host.taskbar.hyprSettings
    activeBorderColor: host.taskbar.activeBorderColor
    idleDimMinutes: host.taskbar.idleDimMinutes
    companionInstalled: host.taskbar.companionInstalled
    companionInstallCmd: host.taskbar.companionInstallCmd
    nautilusMenuInstalled: host.taskbar.nautilusMenuInstalled
    nautilusAvailable: host.taskbar.nautilusAvailable
    fileChooser: host.taskbar.fileChooser
    folioPortalAvailable: host.taskbar.folioPortalAvailable
    nightLightTemp: host.taskbar.nightLightTemp
    nightLightGamma: host.taskbar.nightLightGamma

    onBarHeightRequested: function(px) { host.taskbar.runConfigHelper(["bar-height", String(px)]) }
    onIconSizeRequested: function(px) { host.taskbar.updateWidgetSettings({ iconSize: px > 0 ? px : 0 }) }
    onBarPositionRequested: function(pos) { if (pos === "top" || pos === "bottom") Util.execArgv(["omarchy", "bar", "position", pos]) }
    onWindowFilterRequested: function(scope) { host.taskbar.updateWidgetSettings({ windowFilter: TaskbarModel.normalizeWindowFilter(scope) }) }
    onTwoLineClockToggled: function(enabled) {
      host.taskbar.twoLineClock = enabled
      host.taskbar.runConfigHelper(["two-line-clock", enabled ? "on" : "off"])
    }
    onShowAppsButtonToggled: function(enabled) { host.taskbar.updateWidgetSettings({ showAppsButton: enabled }) }
    onHyprOptionToggled: function(key, enabled) {
      var next = TaskbarModel.parseHyprSettings(JSON.stringify(host.taskbar.hyprSettings))
      next[key] = enabled
      host.taskbar.hyprSettings = next
      host.taskbar.runConfigHelper(["hypr-set", key, enabled ? "true" : "false"])
    }
    onActiveBorderColorRequested: function(colorValue) {
      var norm = ColorMath.normalizeBorderColor(colorValue)
      if (norm === null) return
      host.taskbar.activeBorderColor = norm
      host.taskbar.runConfigHelper(["border-color", norm || "theme"])
    }
    onIdleDimMinutesRequested: function(minutes) {
      var norm = TaskbarModel.normalizeIdleDimMinutes(minutes)
      host.taskbar.idleDimMinutes = norm
      host.taskbar.runConfigHelper(["idle-dim-minutes", String(norm)])
      Commons.IpcRegistry.call("riisager.windaase", "setIdleDimMinutes", [norm])
    }
    onCopyInstallCommandRequested: Util.execArgv(["wl-copy", "--", host.taskbar.companionInstallCmd])
    onNautilusMenuToggled: function(enabled) { host.taskbar.setNautilusMenuEnabled(enabled) }
    onFileChooserRequested: function(choice) { host.taskbar.setFileChooser(choice) }
    onNightLightRequested: function(temp, gamma) { host.taskbar.setNightLight(temp, gamma) }
    onRestartFilesRequested: Util.execArgv(["nautilus", "-q"])
    onDisplaySetupRequested: host.taskbar.openDisplaySettings()
  }
}
