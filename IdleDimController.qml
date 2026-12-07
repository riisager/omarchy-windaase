import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// Native Wayland idle monitor that dims laptop backlight before screensaver.
Item {
  id: root

  property int dimMinutes: 0
  property string configScriptPath: ""
  property bool stayAwake: false
  property bool stayAwakeLoaded: false
  property bool isDimmed: false

  readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Commons.Color.home + "/.local/state")
  readonly property string stayAwakeDir: stateHome + "/omarchy/indicators"
  readonly property string stayAwakePath: stayAwakeDir + "/stay-awake"
  readonly property string dimStatePath: (Quickshell.env("XDG_RUNTIME_DIR") || Quickshell.env("XDG_CACHE_HOME") || (Commons.Color.home + "/.cache")) + "/omarchy-windaase-dim.json"
  readonly property bool monitorEnabled: dimMinutes > 0 && stayAwakeLoaded && !stayAwake

  function retimeIdleMonitor() {
    var nextTimeout = Math.max(1, root.dimMinutes * 60)
    if (dimMonitor.isIdle || dimMonitor.timeout === nextTimeout) return
    dimMonitor.timeout = nextTimeout
    if (root.monitorEnabled) idleMonitorRearmTimer.restart()
  }

  onDimMinutesChanged: retimeIdleMonitor()

  function dimScreen() {
    if (!configScriptPath || !monitorEnabled || isDimmed) return
    isDimmed = true
    Util.execArgv(["python3", configScriptPath, "idle-dim", "dim"])
  }

  function restoreScreen(force) {
    if (!configScriptPath) return
    if (!force && !isDimmed) return
    isDimmed = false
    Util.execArgv(["python3", configScriptPath, "idle-dim", "restore"])
  }

  function handleIdleChanged() {
    if (!monitorEnabled) {
      restoreScreen(false)
    } else if (dimMonitor.isIdle) {
      dimScreen()
    } else {
      restoreScreen(false)
    }
  }

  onMonitorEnabledChanged: {
    if (!monitorEnabled) restoreScreen(false)
  }

  Component.onCompleted: retimeIdleMonitor()
  Component.onDestruction: restoreScreen(false)

  IdleMonitor {
    id: dimMonitor
    enabled: root.monitorEnabled && !idleMonitorRearmTimer.running
    respectInhibitors: true
    onIsIdleChanged: {
      root.handleIdleChanged()
      if (!isIdle) root.retimeIdleMonitor()
    }
  }

  Timer {
    id: idleMonitorRearmTimer
    interval: 150
    repeat: false
  }

  FileView {
    id: stayAwakeFile
    path: root.stayAwakePath
    watchChanges: true
    blockLoading: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      root.stayAwake = true
      root.stayAwakeLoaded = true
      root.restoreScreen(false)
    }
    onLoadFailed: {
      root.stayAwake = false
      root.stayAwakeLoaded = true
    }
  }

  FileView {
    id: stayAwakeDirWatcher
    path: root.stayAwakeDir
    watchChanges: true
    printErrors: false
    onFileChanged: stayAwakeFile.reload()
  }

  FileView {
    id: crashRecoveryStateFile
    path: root.dimStatePath
    watchChanges: false
    blockLoading: true
    printErrors: false
    onLoaded: root.restoreScreen(true)
    onLoadFailed: {}
  }
}
