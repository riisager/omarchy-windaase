const assert = require("assert");
const fs = require("fs");
const path = require("path");
const TaskbarModel = require("../TaskbarModel.js");

function run() {
  // 1. normalizeId & normalizeAddress
  assert.strictEqual(TaskbarModel.normalizeId(" google-chrome.desktop "), "google-chrome");
  assert.strictEqual(TaskbarModel.normalizeId("antigravity"), "antigravity");

  assert.strictEqual(TaskbarModel.normalizeAddress("0x561976dfba10"), "0x561976dfba10");
  assert.strictEqual(TaskbarModel.normalizeAddress("561976dfba10"), "0x561976dfba10");
  assert.strictEqual(TaskbarModel.normalizeAddress("  0xABC123 "), "0xABC123");
  assert.strictEqual(TaskbarModel.normalizeAddress(""), "");
  assert.strictEqual(TaskbarModel.normalizeAddress(null), "");
  assert.strictEqual(TaskbarModel.normalizeAddress("0x123; rm -rf /"), "");
  assert.strictEqual(TaskbarModel.normalizeAddress("0x" + "a".repeat(25)), "");

  // 2. isDockWindow & claimingEntryId
  assert.strictEqual(TaskbarModel.isDockWindow({ key: "foot", hasEntry: true, workspaceId: 1 }), true);
  assert.strictEqual(TaskbarModel.isDockWindow({ key: "foot", hasEntry: false, workspaceId: 1 }), false);
  assert.strictEqual(TaskbarModel.isDockWindow({ key: "foot", hasEntry: false, minimized: true, workspaceId: -1 }), true);
  assert.strictEqual(TaskbarModel.isDockWindow(null), false);

  const entries = [
    { id: "org.omarchy.agent", execString: "foot --app-id=org.omarchy.agent", command: ["agent"], runInTerminal: true },
    { id: "nvim", execString: "", command: ["/usr/bin/nvim"], runInTerminal: true }
  ];
  assert.strictEqual(TaskbarModel.claimingEntryId("org.omarchy.agent", entries), "org.omarchy.agent");
  assert.strictEqual(TaskbarModel.claimingEntryId("org.omarchy.nvim", entries), "nvim");
  assert.strictEqual(TaskbarModel.claimingEntryId("google-chrome", entries), "");

  // 3. buildItems with combined & uncombined apps
  const pinned = ["org.gnome.Nautilus", "google-chrome", "foot"];
  const zeroWins = TaskbarModel.buildItems(pinned, [], ["google-chrome"]);
  assert.strictEqual(zeroWins.length, 3);
  assert.deepStrictEqual(zeroWins[1], {
    key: "google-chrome",
    appKey: "google-chrome",
    pinned: true,
    split: false,
    windows: []
  });

  const wins = [
    { key: "foot", hasEntry: true, workspaceId: 1, address: "0x1", title: "term1" },
    { key: "google-chrome", hasEntry: true, workspaceId: 2, address: "0x2", title: "Tab A" },
    { key: "google-chrome", hasEntry: true, workspaceId: 3, address: "0x3", title: "Tab B" },
    { key: "foot", hasEntry: true, workspaceId: 1, address: "0x4", title: "term2" },
    { key: "chromium", hasEntry: true, workspaceId: 1, address: "0x5", title: "Cr1" },
    { key: "chromium", hasEntry: true, workspaceId: 1, address: "0x6", title: "Cr2" }
  ];
  const splitPinned = TaskbarModel.buildItems(pinned, wins, ["google-chrome"]);
  assert.deepStrictEqual(splitPinned.map(x => [x.key, x.appKey, x.pinned, x.split, x.windows.length]), [
    ["org.gnome.Nautilus", "org.gnome.Nautilus", true, false, 0],
    ["google-chrome::0x2", "google-chrome", true, true, 1],
    ["google-chrome::0x3", "google-chrome", true, true, 1],
    ["foot", "foot", true, false, 2],
    ["chromium", "chromium", false, false, 2]
  ]);

  const unpinnedSplit = TaskbarModel.buildItems(["foot"], wins, ["google-chrome"]);
  assert.deepStrictEqual(unpinnedSplit.map(x => [x.key, x.appKey, x.pinned, x.split, x.windows.length]), [
    ["foot", "foot", true, false, 2],
    ["google-chrome::0x2", "google-chrome", false, true, 1],
    ["google-chrome::0x3", "google-chrome", false, true, 1],
    ["chromium", "chromium", false, false, 2]
  ]);

  // 3b. computeDropIndex & reorderTaskbarItems (drag-and-drop)
  assert.strictEqual(TaskbarModel.computeDropIndex(0, 0, 42, 5), 0);
  assert.strictEqual(TaskbarModel.computeDropIndex(0, 50, 42, 5), 1);
  assert.strictEqual(TaskbarModel.computeDropIndex(1, -50, 42, 5), 0);
  assert.strictEqual(TaskbarModel.computeDropIndex(3, 500, 42, 5), 4);
  assert.strictEqual(TaskbarModel.computeDropIndex(1, -500, 42, 5), 0);

  // Case 1: Split windows of same app reorder window ranks
  const dragOrder = { seq: 4, byAddr: { "0x1": 1, "0x2": 2, "0x3": 3, "0x5": 4 } };
  const splitReorder = TaskbarModel.reorderTaskbarItems(splitPinned, pinned, dragOrder, 2, 1);
  assert.deepStrictEqual(splitReorder, {
    kind: "windows",
    orderState: { seq: 4, byAddr: { "0x1": 1, "0x2": 3, "0x3": 2, "0x5": 4 } }
  });
  assert.strictEqual(dragOrder.byAddr["0x2"], 2);

  // Case 2a: Reorder pinned app right & left
  assert.deepStrictEqual(
    TaskbarModel.reorderTaskbarItems(splitPinned, pinned, dragOrder, 0, 3),
    { kind: "pins", pinned: ["google-chrome", "foot", "org.gnome.Nautilus"] }
  );
  assert.deepStrictEqual(
    TaskbarModel.reorderTaskbarItems(splitPinned, pinned, dragOrder, 3, 0),
    { kind: "pins", pinned: ["foot", "org.gnome.Nautilus", "google-chrome"] }
  );

  // Case 2b: Dragging pinned past unpinned moves to end of pins without unpinning
  assert.deepStrictEqual(
    TaskbarModel.reorderTaskbarItems(splitPinned, pinned, dragOrder, 0, 4),
    { kind: "pins", pinned: ["google-chrome", "foot", "org.gnome.Nautilus"] }
  );
  assert.strictEqual(
    TaskbarModel.reorderTaskbarItems(splitPinned, pinned, dragOrder, 3, 4),
    null
  );

  // Case 2c: Dragging unpinned into pinned pins at exact slot
  assert.deepStrictEqual(
    TaskbarModel.reorderTaskbarItems(splitPinned, pinned, dragOrder, 4, 0),
    { kind: "pins", pinned: ["chromium", "org.gnome.Nautilus", "google-chrome", "foot"] }
  );
  assert.deepStrictEqual(
    TaskbarModel.reorderTaskbarItems(splitPinned, pinned, dragOrder, 4, 3),
    { kind: "pins", pinned: ["org.gnome.Nautilus", "google-chrome", "chromium", "foot"] }
  );

  // Case 3: Both unpinned reorder in window orderState
  const unpinnedOrderInit = { seq: 4, byAddr: { "0x1": 1, "0x2": 2, "0x3": 3, "0x5": 4, "0x6": 5 } };
  const unpinnedReordered = TaskbarModel.reorderTaskbarItems(unpinnedSplit, ["foot"], unpinnedOrderInit, 3, 1);
  assert.strictEqual(unpinnedReordered.kind, "windows");
  assert.deepStrictEqual(
    TaskbarModel.stabilizeWindows(
      [
        { address: "0x2" },
        { address: "0x3" },
        { address: "0x5" },
        { address: "0x6" }
      ],
      TaskbarModel.reorderTaskbarItems(unpinnedSplit, ["foot"], { seq: 5, byAddr: unpinnedOrderInit.byAddr }, 3, 1).orderState
    ).map(w => w.address),
    ["0x5", "0x6", "0x2", "0x3"]
  );

  // 4. stabilizeWindows order preservation + pruning
  const state = { seq: 0, byAddr: {} };
  const s1 = TaskbarModel.stabilizeWindows([{ address: "0x10" }, { address: "0x20" }], state);
  assert.deepStrictEqual(s1.map(w => w.address), ["0x10", "0x20"]);
  const s2 = TaskbarModel.stabilizeWindows([{ address: "0x20" }, { address: "0x10" }], state);
  assert.deepStrictEqual(s2.map(w => w.address), ["0x10", "0x20"]);
  const s3 = TaskbarModel.stabilizeWindows([{ address: "0x30" }, { address: "0x20" }], state);
  assert.deepStrictEqual(s3.map(w => w.address), ["0x20", "0x30"]);
  assert.strictEqual(state.byAddr["0x10"], undefined);

  // 5. sanitizeTooltipText (control chars, truncation, markup-shaped text pass-through)
  assert.strictEqual(TaskbarModel.sanitizeTooltipText("  Hello\n\tworld   test  ", 96), "Hello world test");
  assert.strictEqual(TaskbarModel.sanitizeTooltipText("abcdefghij", 6), "abcde…");
  assert.strictEqual(
    TaskbarModel.sanitizeTooltipText('<img src="https://example.invalid/x"> Page', 96),
    '<img src="https://example.invalid/x"> Page'
  );

  // 6. browserProfileSpec, browserProfileConfigDir & isValidProfileDir
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("google-chrome", "/home/alice/"), "/home/alice/.config/google-chrome");
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("chromium.desktop", "/home/alice"), "/home/alice/.config/chromium");
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("brave-browser", "/home/alice"), "/home/alice/.config/BraveSoftware/Brave-Browser");
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("vivaldi-stable", "/home/alice"), "/home/alice/.config/vivaldi");
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("vivaldi-snapshot", "/home/alice"), "/home/alice/.config/vivaldi-snapshot");
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("microsoft-edge", "/home/alice"), "/home/alice/.config/microsoft-edge");
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("microsoft-edge-beta", "/home/alice"), "/home/alice/.config/microsoft-edge-beta");
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("microsoft-edge-dev", "/home/alice"), "/home/alice/.config/microsoft-edge-dev");
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("firefox", "/home/alice"), "/home/alice/.mozilla/firefox");
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("org.mozilla.firefox.desktop", "/home/alice"), "/home/alice/.mozilla/firefox");
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("firefox-developer-edition", "/home/alice"), "/home/alice/.mozilla/firefox");
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("zen-browser", "/home/alice"), "/home/alice/.zen");
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("app.zen_browser.zen", "/home/alice"), "/home/alice/.zen");
  assert.strictEqual(TaskbarModel.browserProfileConfigDir("foot", "/home/alice"), "");

  const edgeSpec = TaskbarModel.browserProfileSpec("microsoft-edge-stable", "/home/alice");
  assert.deepStrictEqual(edgeSpec, {
    family: "chromium",
    dir: "/home/alice/.config/microsoft-edge",
    stateFile: "/home/alice/.config/microsoft-edge/Local State",
    fallbackStateFile: "",
    defaultBin: "microsoft-edge-stable"
  });
  const zenSpec = TaskbarModel.browserProfileSpec("zen", "/home/alice");
  assert.deepStrictEqual(zenSpec, {
    family: "gecko",
    dir: "/home/alice/.zen",
    stateFile: "/home/alice/.zen/profiles.ini",
    fallbackStateFile: "",
    defaultBin: "zen-browser"
  });
  assert.strictEqual(
    TaskbarModel.browserProfileSpec("firefox", "/home/alice").fallbackStateFile,
    "/home/alice/.config/mozilla/firefox/profiles.ini"
  );

  assert.strictEqual(TaskbarModel.isValidProfileDir("Profile 1"), true);
  assert.strictEqual(TaskbarModel.isValidProfileDir(".."), false);
  assert.strictEqual(TaskbarModel.isValidProfileDir("."), false);
  assert.strictEqual(TaskbarModel.isValidProfileDir("foo/bar"), false);
  assert.strictEqual(TaskbarModel.isValidProfileDir("bad\nname"), false);

  // 7. parseChromeProfiles, parseGeckoProfiles & browserProfileLaunchArgv
  assert.deepStrictEqual(TaskbarModel.parseChromeProfiles("{not json", "/tmp"), []);
  const synth = {
    profile: {
      info_cache: {
        "Profile 10": { name: "Ten", user_name: "ten@example.com", gaia_picture_file_name: "pic.png" },
        "Profile 2": { name: "Two\nLine", user_name: "two@example.com", gaia_picture_file_name: "../evil.png" },
        "Profile 1": { name: "One", user_name: "one@example.com" },
        "Default": { name: "Main", user_name: "main@example.com", gaia_picture_file_name: "Google Profile Picture.png" },
        "Profile 3": { name: "Three", user_name: "three@example.com" },
        "Profile 4": { name: "Four", user_name: "four@example.com" },
        "Profile 5": { name: "Five", user_name: "five@example.com" },
        "Profile 6": { name: "Six", user_name: "six@example.com" },
        "CustomDir": { name: "Work", user_name: "work@example.com", edge_picture_file_name: "Edge Profile Picture.png" },
        "Guest Profile": { name: "Guest" },
        "System Profile": { name: "System" },
        "Profile 99": { name: "Eph", is_ephemeral: true },
        "Profile 98": { name: "Omit", is_omitted_from_profile_list: true },
        "../evil": { name: "EvilDir" }
      }
    }
  };
  const parsed = TaskbarModel.parseChromeProfiles(JSON.stringify(synth), "/home/test/.config/google-chrome/");
  assert.deepStrictEqual(parsed.map(p => p.dir), [
    "Default", "Profile 1", "Profile 2", "Profile 3", "Profile 4", "Profile 5", "Profile 6", "Profile 10", "CustomDir"
  ]);
  assert.strictEqual(parsed[0].picturePath, "/home/test/.config/google-chrome/Default/Google Profile Picture.png");
  assert.strictEqual(parsed[0].initial, "M");
  assert.strictEqual(parsed[2].name, "Two Line");
  assert.strictEqual(parsed[2].picturePath, "");
  assert.strictEqual(parsed[8].picturePath, "/home/test/.config/google-chrome/CustomDir/Edge Profile Picture.png");

  const geckoIni = [
    "; comment",
    "[Install4F96D1932A9F858E]",
    "Default=abc123.work",
    "Locked=1",
    "",
    "[Profile2]",
    "Name=Alpha",
    "IsRelative=1",
    "Path=zzz.alpha",
    "",
    "[Profile0]",
    "Name=default-release",
    "IsRelative=1",
    "Path=def.default",
    "",
    "[Profile1]",
    "Name=Work",
    "IsRelative=1",
    "Path=abc123.work",
    "",
    "[Profile3]",
    "Name=Work",
    "IsRelative=1",
    "Path=dup.work",
    "",
    "[Profile4]",
    "Name=-flag-injection",
    "IsRelative=1",
    "Path=bad.flag",
    "",
    "[Profile5]",
    "Name=Traversal",
    "IsRelative=1",
    "Path=../outside"
  ].join("\n");
  const geckoParsed = TaskbarModel.parseBrowserProfiles(geckoIni, zenSpec);
  assert.deepStrictEqual(geckoParsed, [
    { dir: "Work", name: "Work", email: "", picturePath: "", initial: "W" },
    { dir: "Alpha", name: "Alpha", email: "", picturePath: "", initial: "A" },
    { dir: "default-release", name: "default-release", email: "", picturePath: "", initial: "D" }
  ]);
  assert.deepStrictEqual(
    TaskbarModel.browserProfileLaunchArgv("microsoft-edge-stable", "Profile 1", edgeSpec),
    ["uwsm-app", "--", "microsoft-edge-stable", "--profile-directory=Profile 1"]
  );
  assert.deepStrictEqual(
    TaskbarModel.browserProfileLaunchArgv("firefox", "Work", { family: "gecko" }),
    ["uwsm-app", "--", "firefox", "-P", "Work"]
  );
  assert.deepStrictEqual(TaskbarModel.browserProfileLaunchArgv("firefox", "-evil", zenSpec), []);
  assert.deepStrictEqual(TaskbarModel.browserProfileLaunchArgv("firefox", "../evil", zenSpec), []);

  // Browser profile badges & tooltip labels
  const profA = { dir: "Default", name: "Personal", initial: "P", picturePath: "/tmp/p.png", confident: true };
  const profB = { dir: "Profile 1", name: "Work", initial: "W", picturePath: "", confident: true };
  const profMap = { "0xaa1": profA, "0xbb2": profB };

  assert.deepStrictEqual(
    TaskbarModel.profileBadgeForItem({ windows: [{ address: "0xAA1" }] }, profMap),
    profA
  );
  assert.deepStrictEqual(
    TaskbarModel.profileBadgeForItem({ windows: [{ address: "0xaa1" }, { address: "0xaa1" }] }, profMap),
    profA
  );
  assert.strictEqual(
    TaskbarModel.profileBadgeForItem({ windows: [{ address: "0xaa1" }, { address: "0xbb2" }] }, profMap),
    null
  );
  assert.strictEqual(
    TaskbarModel.profileBadgeForItem({ windows: [{ address: "0xaa1" }, { address: "0xcc3" }] }, profMap),
    null
  );
  assert.strictEqual(TaskbarModel.profileBadgeForItem({ windows: [] }, profMap), null);
  assert.strictEqual(TaskbarModel.formatWindowTooltipWithProfile("Gmail", profA), "Personal \u00b7 Gmail");
  assert.strictEqual(TaskbarModel.formatWindowTooltipWithProfile("", profA), "Personal");
  assert.strictEqual(TaskbarModel.formatWindowTooltipWithProfile("Gmail", null), "Gmail");

  // 8. parseHiddenEntryIds, entryName & filterAndSortApps
  const hiddenMap = TaskbarModel.parseHiddenEntryIds("\n btop.desktop \navahi-discover\n\n");
  assert.deepStrictEqual(hiddenMap, { btop: true, "avahi-discover": true });
  assert.strictEqual(TaskbarModel.entryName({ name: "Files", id: "org.gnome.Nautilus" }), "Files");
  assert.strictEqual(TaskbarModel.entryName({ id: "foot" }), "foot");
  assert.strictEqual(TaskbarModel.entryName(null), "");

  const appEntries = [
    { id: "btop", name: "Btop++", genericName: "System Monitor", keywords: ["top"] },
    { id: "avahi-discover.desktop", name: "Avahi SSH", genericName: "Discovery" },
    { id: "hidden-flag", name: "Hidden Flag", noDisplay: true },
    { id: "org.gnome.Nautilus", name: "Files", genericName: "File Manager", keywords: ["folder", "explorer"] },
    { id: "google-chrome", name: "Google Chrome", genericName: "Web Browser", keywords: ["internet"] },
    { id: "foot", name: "Foot", genericName: "Terminal", keywords: ["shell"] },
    { id: "my-file-tool", name: "Quick File Viewer", genericName: "Viewer", comment: "Preview files" },
    { id: "code-visual", name: "Visual Studio Code", genericName: "Text Editor", keywords: ["ide"] }
  ];

  const allVisible = TaskbarModel.filterAndSortApps(appEntries, "", hiddenMap);
  assert.deepStrictEqual(allVisible.map(e => e.id), [
    "org.gnome.Nautilus",
    "foot",
    "google-chrome",
    "my-file-tool",
    "code-visual"
  ]);

  const fileRanked = TaskbarModel.filterAndSortApps(appEntries, "fil", hiddenMap);
  assert.deepStrictEqual(fileRanked.map(e => e.id), [
    "org.gnome.Nautilus",
    "my-file-tool"
  ]);

  const acronymRanked = TaskbarModel.filterAndSortApps(appEntries, "vsc", hiddenMap);
  assert.deepStrictEqual(acronymRanked.map(e => e.id), ["code-visual"]);

  const multiWord = TaskbarModel.filterAndSortApps(appEntries, "web google", hiddenMap);
  assert.deepStrictEqual(multiWord.map(e => e.id), ["google-chrome"]);

  // 9. resolveIconSize
  assert.strictEqual(TaskbarModel.resolveIconSize(26, 0, 14), 16);
  assert.strictEqual(TaskbarModel.resolveIconSize(40, 0, 14), 26);
  assert.strictEqual(TaskbarModel.resolveIconSize(44, 0, 14), 29);
  assert.strictEqual(TaskbarModel.resolveIconSize(40, 28, 14), 28);
  assert.strictEqual(TaskbarModel.resolveIconSize(26, 99, 14), 20);
  assert.strictEqual(TaskbarModel.resolveIconSize(26, 4, 14), 14);

  // 10. Settings & uncombine helpers
  const defaults = TaskbarModel.defaultHyprSettings();
  assert.deepStrictEqual(defaults, {
    snap_layouts: true,
    snap_assist: true,
    snap_resize: true,
    aero_snap: true,
    floating_only: false,
    hover_scroll: true,
    soft_maximize: true,
    auto_raise: true,
    shortcuts: true,
    alt_tab: true,
    ultrawide_layout: false
  });

  assert.deepStrictEqual(
    TaskbarModel.parseHyprSettings(JSON.stringify({ hover_scroll: false, snap_resize: false, ultrawide_layout: true, auto_raise: "nope", extra: false })),
    {
      snap_layouts: true,
      snap_assist: true,
      snap_resize: false,
      aero_snap: true,
      floating_only: false,
      hover_scroll: false,
      soft_maximize: true,
      auto_raise: true,
      shortcuts: true,
      alt_tab: true,
      ultrawide_layout: true
    }
  );
  assert.deepStrictEqual(TaskbarModel.parseHyprSettings("{bad"), defaults);

  assert.deepStrictEqual(
    TaskbarModel.buildUpdatedWidgetEntry({ id: "riisager.windaase", uncombine: ["google-chrome"], iconSize: 28, windowFilter: "workspace" }, "riisager.windaase", { iconSize: 0, uncombine: [], windowFilter: "all" }),
    { id: "riisager.windaase" }
  );
  assert.deepStrictEqual(
    TaskbarModel.buildUpdatedWidgetEntry({ showAppsButton: true }, "riisager.windaase", { iconSize: 24.4, uncombine: ["chromium"], windowFilter: "monitor" }),
    { id: "riisager.windaase", showAppsButton: true, iconSize: 24, uncombine: ["chromium"], windowFilter: "monitor" }
  );

  assert.strictEqual(TaskbarModel.isAppUncombined(["google-chrome.desktop"], "Google-Chrome"), true);
  assert.strictEqual(TaskbarModel.isAppUncombined(["google-chrome"], "foot"), false);
  assert.deepStrictEqual(TaskbarModel.toggleUncombineApp(["google-chrome"], "chromium.desktop"), ["google-chrome", "chromium"]);
  assert.deepStrictEqual(TaskbarModel.toggleUncombineApp(["google-chrome", "chromium"], "Google-Chrome"), ["chromium"]);

  assert.strictEqual(
    TaskbarModel.isTwoLineClockFormat(JSON.stringify({ bar: { layout: { right: [{ id: "omarchy.clock", format: "HH:mm\ndd-MM-yyyy" }] } } })),
    true
  );
  assert.strictEqual(
    TaskbarModel.isTwoLineClockFormat(JSON.stringify({ bar: { layout: { right: [{ id: "omarchy.clock", format: "dddd HH:mm" }] } } })),
    false
  );
  assert.strictEqual(TaskbarModel.isTwoLineClockFormat("{bad"), false);

  // 11. Shared pinned extraction, launch argv & template formatting
  assert.deepStrictEqual(
    TaskbarModel.extractPinnedList(JSON.stringify({ dock: { pinned: ["foot", "google-chrome"] } })),
    ["foot", "google-chrome"]
  );
  assert.strictEqual(TaskbarModel.extractPinnedList("{bad"), null);
  assert.strictEqual(TaskbarModel.extractPinnedList(JSON.stringify({ dock: {} })), null);

  assert.deepStrictEqual(
    TaskbarModel.launchArgvForEntry({ id: "google-chrome" }),
    ["uwsm-app", "--", "gtk-launch", "google-chrome.desktop"]
  );
  assert.deepStrictEqual(
    TaskbarModel.launchArgvForEntry({ id: "org.gnome.Nautilus.desktop" }),
    ["uwsm-app", "--", "gtk-launch", "org.gnome.Nautilus.desktop"]
  );
  assert.deepStrictEqual(
    TaskbarModel.launchArgvForEntry({ id: "nvim", runInTerminal: true, command: ["nvim", "%F", "%u"] }),
    ["omarchy-launch-tui", "nvim"]
  );
  assert.deepStrictEqual(TaskbarModel.launchArgvForEntry(null), []);

  assert.strictEqual(TaskbarModel.formatTemplate("[Minimeret] %1", "Docs $HOME"), "[Minimeret] Docs $HOME");
  assert.strictEqual(TaskbarModel.formatTemplate("%1 (%2)", "Chrome", "3"), "Chrome (3)");
  assert.strictEqual(TaskbarModel.formatTemplate("appGrid.noAppsMatch", ""), "appGrid.noAppsMatch");

  // 12. v1.1 scope filter, Snap Layouts keyboard navigation & Snap Assist helpers
  assert.strictEqual(TaskbarModel.normalizeWindowFilter("workspace"), "workspace");
  assert.strictEqual(TaskbarModel.normalizeWindowFilter("MONITOR"), "monitor");
  assert.strictEqual(TaskbarModel.normalizeWindowFilter("unknown"), "all");

  assert.strictEqual(TaskbarModel.minimizedOriginWorkspaceId(["omarchy-floating-workspace", "omarchy-minimized-from-3"]), 3);
  assert.strictEqual(TaskbarModel.minimizedOriginWorkspaceId(["omarchy-showdesktop-2"]), 2);
  assert.strictEqual(TaskbarModel.minimizedOriginWorkspaceId([]), -1);

  const scopeWins = [
    { key: "foot", address: "0x1", workspaceId: 1, monitorName: "DP-1", minimized: false, tags: [] },
    { key: "google-chrome", address: "0x2", workspaceId: 2, monitorName: "DP-2", minimized: false, tags: [] },
    { key: "obsidian", address: "0x3", workspaceId: -1, monitorName: "DP-1", minimized: true, tags: ["omarchy-minimized-from-1"] },
    { key: "spotify", address: "0x4", workspaceId: -1, monitorName: "DP-2", minimized: true, tags: ["omarchy-minimized-from-2"] }
  ];
  assert.deepStrictEqual(TaskbarModel.filterWindowsByScope(scopeWins, "all", 1, "DP-1").map(w => w.key), ["foot", "google-chrome", "obsidian", "spotify"]);
  assert.deepStrictEqual(TaskbarModel.filterWindowsByScope(scopeWins, "workspace", 1, "DP-1").map(w => w.key), ["foot", "obsidian"]);
  assert.deepStrictEqual(TaskbarModel.filterWindowsByScope(scopeWins, "monitor", 1, "DP-1").map(w => w.key), ["foot", "obsidian"]);

  const layoutsJson = JSON.parse(fs.readFileSync(path.join(__dirname, "../layouts.json"), "utf8"));
  const snapCards = layoutsJson.layouts.concat([layoutsJson.ultrawideLayout]);
  assert.strictEqual(snapCards.length, 7);
  assert.deepStrictEqual(TaskbarModel.nextSnapZone(snapCards, 0, 0, "right"), { card: 0, zone: 1 });
  assert.deepStrictEqual(TaskbarModel.nextSnapZone(snapCards, 0, 1, "right"), { card: 1, zone: 0 });
  assert.deepStrictEqual(TaskbarModel.nextSnapZone(snapCards, 2, 1, "down"), { card: 2, zone: 2 });
  assert.deepStrictEqual(TaskbarModel.nextSnapZone(snapCards, 2, 1, "left"), { card: 2, zone: 0 });
  assert.deepStrictEqual(TaskbarModel.nextSnapZone(snapCards, 4, 0, "down"), { card: 4, zone: 2 });
  assert.deepStrictEqual(TaskbarModel.nextSnapZone(snapCards, 0, 0, "left"), { card: 6, zone: 2 });
  assert.deepStrictEqual(TaskbarModel.jumpToSnapCard(snapCards, 3, 0, 0), { card: 2, zone: 0 });
  assert.deepStrictEqual(TaskbarModel.jumpToSnapCard(snapCards, 3, 2, 0), { card: 2, zone: 1 });
  assert.deepStrictEqual(TaskbarModel.jumpToSnapCard(snapCards, 7, 0, 0), { card: 6, zone: 0 });
  assert.strictEqual(TaskbarModel.jumpToSnapCard(snapCards, 8, 0, 0), null);

  const assistPool = [
    { address: "0x1", workspaceId: 1, minimized: false, floating: true, fullscreen: false, title: "Snapped" },
    { address: "0x2", workspaceId: 1, minimized: false, floating: true, fullscreen: false, title: "Target" },
    { address: "0x3", workspaceId: 1, minimized: false, floating: false, fullscreen: false, title: "Tiled" },
    { address: "0x4", workspaceId: 1, minimized: true, floating: true, fullscreen: false, title: "Min" },
    { address: "0x5", workspaceId: 2, minimized: false, floating: true, fullscreen: false, title: "OtherWS" }
  ];
  assert.deepStrictEqual(
    TaskbarModel.filterSnapAssistCandidates(assistPool, "0x1", 1).map(w => w.address),
    ["0x2"]
  );
  assert.deepStrictEqual(
    TaskbarModel.filterSnapAssistCandidates(
      [
        { address: "0xabc123", workspaceId: 1, minimized: false, floating: true, fullscreen: false, title: "Snapped" },
        { address: "0xDEF456", workspaceId: 1, minimized: false, floating: true, fullscreen: false, title: "Target" }
      ],
      "0xABC123",
      1
    ).map(w => w.address),
    ["0xDEF456"]
  );

  // Urgency tracking & Always-on-Top window target resolution
  let uMap = TaskbarModel.markWindowUrgent({}, "abc123", "0xdef456");
  assert.deepStrictEqual(uMap, { "0xabc123": true });
  // Must ignore urgent event if window is already active
  assert.deepStrictEqual(TaskbarModel.markWindowUrgent(uMap, "0xDEF456", "0xdef456"), { "0xabc123": true });
  uMap = TaskbarModel.markWindowUrgent(uMap, "0x999", "0xdef456");
  assert.deepStrictEqual(TaskbarModel.clearWindowUrgent(uMap, "0x999"), { "0xabc123": true });

  const urgentWins = [
    { address: "0xABC123", activated: false, minimized: false },
    { address: "0x777", activated: true, minimized: false },
    { address: "0x888", activated: true, minimized: true }
  ];
  assert.deepStrictEqual(
    TaskbarModel.pruneUrgentWindows({ "0xabc123": true, "0x777": true, "0x888": true, "0xgone": true }, urgentWins),
    { "0xabc123": true, "0x888": true }
  );
  assert.strictEqual(
    TaskbarModel.isItemUrgent({ windows: [{ address: "0xABC123", activated: false, minimized: false }] }, { "0xabc123": true }),
    true
  );
  assert.strictEqual(
    TaskbarModel.isItemUrgent({ windows: [{ address: "0xABC123", activated: true, minimized: false, urgent: true }] }, { "0xabc123": true }),
    false
  );
  assert.strictEqual(
    TaskbarModel.targetWindowForPin({
      windows: [
        { address: "0x1", minimized: true, activated: false },
        { address: "0x2", minimized: false, activated: false },
        { address: "0x3", minimized: false, activated: true }
      ]
    }).address,
    "0x3"
  );
  assert.strictEqual(
    TaskbarModel.targetWindowForPin({
      windows: [
        { address: "0x1", minimized: true },
        { address: "0x2", minimized: false }
      ]
    }).address,
    "0x2"
  );
  assert.strictEqual(
    TaskbarModel.targetWindowForPin({ windows: [{ address: "0x1", minimized: true }] }),
    null
  );

  // Snap Groups detection + alt_tab setting default/parsing
  const snapDefaults = TaskbarModel.defaultHyprSettings();
  assert.strictEqual(snapDefaults.alt_tab, true);
  assert.strictEqual(TaskbarModel.parseHyprSettings('{"alt_tab":false}').alt_tab, false);

  const halfSideBySide = [
    { address: "0xa1", workspaceId: 1, monitorName: "DP-1", floating: true, minimized: false, fullscreen: false, x: 10, y: 40, w: 940, h: 1100, appKey: "google-chrome" },
    { address: "0xa2", workspaceId: 1, monitorName: "DP-1", floating: true, minimized: false, fullscreen: false, x: 966, y: 40, w: 940, h: 1100, appKey: "code" }
  ];
  const gHalf = TaskbarModel.detectSnapGroups(halfSideBySide, [halfSideBySide[0]]);
  assert.strictEqual(gHalf.length, 1);
  assert.strictEqual(gHalf[0].members.length, 2);
  assert.strictEqual(gHalf[0].focusAddr, "0xa1");
  assert.ok(gHalf[0].members[0].rw < 0.55 && gHalf[0].members[0].rx === 0);

  // 50 | 25/25 3-pane layout + deduplication when target item owns two panes
  const threePane = [
    { address: "0xb1", workspaceId: 2, monitorName: "DP-1", floating: true, minimized: false, fullscreen: false, x: 10, y: 40, w: 940, h: 1100, appKey: "firefox" },
    { address: "0xb2", workspaceId: 2, monitorName: "DP-1", floating: true, minimized: false, fullscreen: false, x: 966, y: 40, w: 940, h: 520, appKey: "foot" },
    { address: "0xb3", workspaceId: 2, monitorName: "DP-1", floating: true, minimized: false, fullscreen: false, x: 966, y: 602, w: 940, h: 538, appKey: "foot" }
  ];
  const gThree = TaskbarModel.detectSnapGroups(threePane, [threePane[1], threePane[2]]);
  assert.strictEqual(gThree.length, 1, "Two target panes in same 3-pane Snap Group must deduplicate");
  assert.strictEqual(gThree[0].members.length, 3);
  assert.strictEqual(gThree[0].focusAddr, "0xb2");

  // Overlapping floating windows must NOT form a Snap Group
  const overlapping = [
    { address: "0xc1", workspaceId: 1, monitorName: "DP-1", floating: true, minimized: false, fullscreen: false, x: 100, y: 100, w: 900, h: 700 },
    { address: "0xc2", workspaceId: 1, monitorName: "DP-1", floating: true, minimized: false, fullscreen: false, x: 800, y: 100, w: 900, h: 700 }
  ];
  assert.deepStrictEqual(TaskbarModel.detectSnapGroups(overlapping, [overlapping[0]]), []);

  // Mismatched-height dialog beside large snapped pane (fills < 0.72 bbox and/or < 0.40 overlap) rejected
  const dialogBeside = [
    { address: "0xd1", workspaceId: 1, monitorName: "DP-1", floating: true, minimized: false, fullscreen: false, x: 10, y: 40, w: 940, h: 1100 },
    { address: "0xd2", workspaceId: 1, monitorName: "DP-1", floating: true, minimized: false, fullscreen: false, x: 966, y: 300, w: 420, h: 320 }
  ];
  assert.deepStrictEqual(TaskbarModel.detectSnapGroups(dialogBeside, [dialogBeside[0]]), []);

  // Minimized, fullscreen, and tiled windows must be ignored
  const nonEligible = [
    { address: "0xe1", workspaceId: 1, monitorName: "DP-1", floating: true, minimized: false, fullscreen: false, x: 10, y: 40, w: 940, h: 1100 },
    { address: "0xe2", workspaceId: 1, monitorName: "DP-1", floating: true, minimized: true, fullscreen: false, x: 966, y: 40, w: 940, h: 1100 },
    { address: "0xe3", workspaceId: 1, monitorName: "DP-1", floating: false, minimized: false, fullscreen: false, x: 966, y: 40, w: 940, h: 1100 },
    { address: "0xe4", workspaceId: 1, monitorName: "DP-1", floating: true, minimized: false, fullscreen: true, x: 966, y: 40, w: 940, h: 1100 }
  ];
  assert.deepStrictEqual(TaskbarModel.detectSnapGroups(nonEligible, [nonEligible[0]]), []);

  // collectTerminalEntries filters runInTerminal or --app-id= entries cleanly
  assert.deepStrictEqual(TaskbarModel.collectTerminalEntries(null), []);
  assert.deepStrictEqual(
    TaskbarModel.collectTerminalEntries([
      { id: "firefox", execString: "firefox %u", command: ["firefox"], runInTerminal: false },
      { id: "nvim", execString: "nvim %F", command: ["nvim"], runInTerminal: true },
      { id: "org.omarchy.btop", execString: "xdg-terminal-exec --app-id=org.omarchy.btop -e btop", command: ["xdg-terminal-exec"], runInTerminal: false }
    ]),
    [
      { id: "nvim", execString: "nvim %F", command: ["nvim"], runInTerminal: true },
      { id: "org.omarchy.btop", execString: "xdg-terminal-exec --app-id=org.omarchy.btop -e btop", command: ["xdg-terminal-exec"], runInTerminal: false }
    ]
  );

  // resolveSelectedWindowIndex preserves selection by address even when windows disappear
  assert.strictEqual(TaskbarModel.resolveSelectedWindowIndex([], "0x1", 0), -1);
  assert.strictEqual(
    TaskbarModel.resolveSelectedWindowIndex(
      [{ address: "0xa" }, { address: "0xB" }, { address: "0xc" }],
      "0xb",
      0
    ),
    1
  );
  // Missing earlier window shifts array indices, but address match keeps selection on 0x3
  assert.strictEqual(
    TaskbarModel.resolveSelectedWindowIndex(
      [{ address: "0x1" }, { address: "0x3" }],
      "0x3",
      2
    ),
    1
  );
  // Clamps fallback index when selected address is absent
  assert.strictEqual(
    TaskbarModel.resolveSelectedWindowIndex(
      [{ address: "0x1" }, { address: "0x3" }],
      "0x999",
      5
    ),
    1
  );

  // resolveIconSource handles empty fallback, file/image URLs, absolute paths, and themed icons
  const fakeIcons = {
    "application-x-executable": "/icons/fallback.svg",
    firefox: "/icons/firefox.svg"
  };
  const fakeLookup = (name) => fakeIcons[name] || "";
  const fakeFileUrl = (p) => `file://${p}`;
  assert.strictEqual(TaskbarModel.resolveIconSource(null, "", fakeLookup, fakeFileUrl), "/icons/fallback.svg");
  assert.strictEqual(TaskbarModel.resolveIconSource({ icon: "file:///a.png" }, "x", fakeLookup, fakeFileUrl), "file:///a.png");
  assert.strictEqual(TaskbarModel.resolveIconSource({ icon: "image://theme/x" }, "x", fakeLookup, fakeFileUrl), "image://theme/x");
  assert.strictEqual(TaskbarModel.resolveIconSource({ icon: "/usr/share/pixmaps/app.png" }, "x", fakeLookup, fakeFileUrl), "file:///usr/share/pixmaps/app.png");
  assert.strictEqual(TaskbarModel.resolveIconSource({ icon: "firefox" }, "ignored", fakeLookup, fakeFileUrl), "/icons/firefox.svg");
  assert.strictEqual(TaskbarModel.resolveIconSource({ icon: "missing-icon" }, "", fakeLookup, fakeFileUrl), "/icons/fallback.svg");

  // Monitor arrangement helpers & AutoText label sanitization
  assert.strictEqual(
    TaskbarModel.sanitizePlainLabel(' <img src="https://example.invalid/x">\tDELL\nU2412M ', 64),
    '\u2039img src="https://example.invalid/x"\u203a DELL U2412M'
  );
  assert.strictEqual(TaskbarModel.cleanMonitorScale(1.25, 1920, 1200), "1.25");
  assert.strictEqual(TaskbarModel.cleanMonitorScale(1.5, 1920, 1200), "1.5");
  assert.strictEqual(TaskbarModel.cleanMonitorScale(1.5, 2560, 1440), "1.6");
  assert.strictEqual(TaskbarModel.cleanMonitorScale(1.25, 2560, 1440), "1.25");
  const scales1920 = TaskbarModel.availableMonitorScales(1920, 1200, 1.25).map((s) => s.value);
  assert.ok(scales1920.includes("1") && scales1920.includes("1.25") && scales1920.includes("1.5") && scales1920.includes("1.6") && scales1920.includes("2"));

  assert.deepStrictEqual(
    TaskbarModel.monitorLogicalSizeForSpec({ mode: "preferred", width: 1920, height: 1200, scale: 1.25, transform: 0 }),
    { w: 1536, h: 960 }
  );
  assert.deepStrictEqual(
    TaskbarModel.monitorLogicalSizeForSpec({ mode: "1920x1200@59.95Hz", width: 1920, height: 1200, scale: 1.25, transform: 1 }),
    { w: 960, h: 1536 }
  );

  // Magnetic snap to right edge and top-align
  const snapped = TaskbarModel.snapMonitorRect(
    { x: 1890, y: 25, w: 1536, h: 960 },
    [{ x: 0, y: 0, w: 1920, h: 1200, enabled: true }],
    72
  );
  assert.deepStrictEqual(snapped, { x: 1920, y: 0, snappedX: true, snappedY: true });

  // Layout normalization: dragging rightmost monitor to far left normalizes origin to 0x0 and preserves intentional stagger
  const normDrag = TaskbarModel.normalizeMonitorLayout([
    { matchKey: "DP-1", name: "DP-1", width: 1920, height: 1200, scale: 1, x: 0, y: 0, enabled: true },
    { matchKey: "DP-2", name: "DP-2", width: 1920, height: 1200, scale: 1, x: -2400, y: 200, enabled: true }
  ], "DP-2");
  assert.strictEqual(normDrag[1].x, 0);
  assert.strictEqual(normDrag[1].y, 200);
  assert.strictEqual(normDrag[0].x, 1920);
  assert.strictEqual(normDrag[0].y, 0);

  // Changing scale from 1.0 -> 1.25 closes gap automatically
  const normScale = TaskbarModel.normalizeMonitorLayout([
    { matchKey: "eDP-1", name: "eDP-1", width: 1920, height: 1200, scale: 1.25, x: 0, y: 0, enabled: true },
    { matchKey: "DP-1", name: "DP-1", width: 1920, height: 1200, scale: 1, x: 1920, y: 0, enabled: true }
  ], "");
  assert.strictEqual(normScale[0].x, 0);
  assert.strictEqual(normScale[1].x, 1536);

  // Overlapping drop pushes monitor cleanly onto nearest non-overlapping edge
  const normOverlap = TaskbarModel.normalizeMonitorLayout([
    { matchKey: "DP-1", name: "DP-1", width: 1920, height: 1200, scale: 1, x: 0, y: 0, enabled: true },
    { matchKey: "DP-2", name: "DP-2", width: 1920, height: 1200, scale: 1, x: 1400, y: 100, enabled: true }
  ], "DP-2");
  assert.strictEqual(normOverlap[0].x, 0);
  assert.strictEqual(normOverlap[1].x, 1920);

  // Portrait rotation repacks cleanly without overlap
  const normRotate = TaskbarModel.normalizeMonitorLayout([
    { matchKey: "DP-1", name: "DP-1", width: 1920, height: 1200, scale: 1, transform: 1, x: 0, y: 0, enabled: true },
    { matchKey: "DP-2", name: "DP-2", width: 1920, height: 1200, scale: 1, transform: 0, x: 1920, y: 0, enabled: true }
  ], "DP-1");
  assert.strictEqual(normRotate[0].logicalW, 1200);
  assert.strictEqual(normRotate[0].logicalH, 1920);
  assert.strictEqual(normRotate[0].x, 0);
  assert.strictEqual(normRotate[1].x, 1200);

  const proj = TaskbarModel.computeCanvasProjection(normScale, 680, 240, 36);
  assert.ok(proj.scale > 0 && proj.bboxW === 1536 + 1920 && proj.bboxH === 1200);
  assert.strictEqual(TaskbarModel.monitorsStateChanged(normScale, normScale), false);
  assert.strictEqual(TaskbarModel.monitorsStateChanged(normScale, normDrag), true);

  // Verify i18n JSON files cover all 50 Omarchy locales cleanly with exact key & placeholder parity
  const i18nDir = path.join(__dirname, "../i18n");
  const omarchyLocalesPath = "/usr/share/omarchy/default/i18n/locales.json";
  const fallbackLocales = [
    "ar", "bg", "bn", "ca", "cs", "da", "de", "el", "en", "es-MX",
    "et", "fa", "fi", "fil", "fr", "ga", "he", "hi", "hr", "hu",
    "id", "is", "it", "ja", "ko", "lt", "lv", "ms", "nl", "no",
    "pl", "pt", "pt-BR", "ro", "ru", "si", "sk", "sl", "sr", "sv",
    "sw", "ta", "th", "tr", "uk", "ur", "uz", "vi", "zh-CN", "zh-TW"
  ];
  let expectedLocales = fallbackLocales;
  if (fs.existsSync(omarchyLocalesPath)) {
    const rawLocales = JSON.parse(fs.readFileSync(omarchyLocalesPath, "utf8"));
    const list = Array.isArray(rawLocales)
      ? rawLocales
      : (rawLocales.locales || Object.keys(rawLocales));
    expectedLocales = list.map((entry) =>
      typeof entry === "string" ? entry : (entry.code || entry.id || entry.locale)
    );
  }
  assert.strictEqual(expectedLocales.length, 50, "Expected 50 Omarchy locales");

  const actualFiles = fs.readdirSync(i18nDir).filter((f) => f.endsWith(".json")).sort();
  const expectedFiles = expectedLocales.map((loc) => `${loc}.json`).sort();
  assert.deepStrictEqual(actualFiles, expectedFiles, "i18n directory must match the 50 Omarchy locales exactly");

  const en = JSON.parse(fs.readFileSync(path.join(i18nDir, "en.json"), "utf8"));
  const enKeys = Object.keys(en).sort();
  assert.strictEqual(enKeys.length, 120, "Expected 120 keys in en.json");
  assert.strictEqual(en["settings.fileChooser"], "File chooser");
  assert.strictEqual(en["settings.nightLight"], "Night light");
  assert.strictEqual(en["taskbar.floatWindow"], "Float window");
  assert.strictEqual(en["settings.borderColorGradient"], "Gradient");
  assert.strictEqual(en["settings.snapResize"], "Snap Resize");
  assert.strictEqual(en["settings.borderColor"], "Window border color");
  assert.strictEqual(en["settings.idleDim"], "Dim screen when idle");
  assert.strictEqual(en["settings.navWindows"], "Windows & Snap");
  assert.ok(
    TaskbarModel.HYPR_SETTINGS_TOGGLES.some((t) => t.key === "snap_resize" && t.labelKey === "settings.snapResize"),
    "HYPR_SETTINGS_TOGGLES must expose snap_resize"
  );

  const groupedKeys = [
    ...TaskbarModel.hyprSettingsForGroup("mode"),
    ...TaskbarModel.hyprSettingsForGroup("snap"),
    ...TaskbarModel.hyprSettingsForGroup("behavior"),
  ].map((t) => t.key);
  assert.strictEqual(groupedKeys.length, TaskbarModel.HYPR_OPTION_KEYS.length);
  assert.deepStrictEqual([...new Set(groupedKeys)].sort(), [...TaskbarModel.HYPR_OPTION_KEYS].sort());

  assert.strictEqual(TaskbarModel.defaultHyprSettings().floating_only, false);
  assert.strictEqual(TaskbarModel.parseHyprSettings('{"floating_only":true}').floating_only, true);

  assert.strictEqual(TaskbarModel.normalizeIdleDimMinutes(0), 0);
  assert.strictEqual(TaskbarModel.normalizeIdleDimMinutes(-5), 0);
  assert.strictEqual(TaskbarModel.normalizeIdleDimMinutes(""), 0);
  assert.strictEqual(TaskbarModel.normalizeIdleDimMinutes("abc"), 0);
  assert.strictEqual(TaskbarModel.normalizeIdleDimMinutes(1), 1);
  assert.strictEqual(TaskbarModel.normalizeIdleDimMinutes(15), 15);
  assert.strictEqual(TaskbarModel.normalizeIdleDimMinutes(99), 60);
  assert.strictEqual(TaskbarModel.parseIdleDimMinutes(""), 0);
  assert.strictEqual(TaskbarModel.parseIdleDimMinutes("{}"), 0);
  assert.strictEqual(TaskbarModel.parseIdleDimMinutes('{"idle_dim_minutes":5}'), 5);
  assert.strictEqual(TaskbarModel.parseIdleDimMinutes('{"idle_dim_minutes":120}'), 60);

  const placeholders = (str) => [...(str.match(/%[12]/g) || [])].sort();

  for (const loc of expectedLocales) {
    const file = path.join(i18nDir, `${loc}.json`);
    const catalog = JSON.parse(fs.readFileSync(file, "utf8"));
    assert.deepStrictEqual(Object.keys(catalog).sort(), enKeys, `Key parity mismatch in ${loc}.json`);
    for (const key of enKeys) {
      const val = catalog[key];
      assert.strictEqual(typeof val, "string", `${loc}.${key} must be a string`);
      assert.ok(val.trim().length > 0, `${loc}.${key} must be non-empty`);
      assert.deepStrictEqual(
        placeholders(val),
        placeholders(en[key]),
        `Placeholder mismatch in ${loc}.json key ${key}`
      );
    }
  }

  // Qt6 QVariantList proxy simulation (array-like objects where Array.isArray(...) is false)
  const qvariantList = (arr) => {
    const obj = Object.create(null);
    for (let i = 0; i < arr.length; i++) obj[i] = arr[i];
    obj.length = arr.length;
    return obj;
  };
  assert.strictEqual(Array.isArray(qvariantList([1, 2])), false);
  assert.strictEqual(TaskbarModel.isArrayLike(qvariantList([1, 2])), true);

  const qvMonitors = qvariantList([
    { matchKey: "DP-1", name: "DP-1", width: 1920, height: 1200, scale: 1, x: 0, y: 0, enabled: true },
    { matchKey: "DP-2", name: "DP-2", width: 1920, height: 1200, scale: 1, x: 2400, y: 0, enabled: true }
  ]);
  const qvNorm = TaskbarModel.normalizeMonitorLayout(qvMonitors, "DP-2");
  assert.strictEqual(qvNorm.length, 2);
  assert.strictEqual(qvNorm[1].x, 1920);

  const qvGroup = {
    workspaceId: 1,
    focusAddr: "0x1",
    members: qvariantList([
      { window: { address: "0x1" } },
      { window: { address: "0x2" } }
    ])
  };
  const groupSteps = TaskbarModel.buildBringGroupForwardSteps(qvGroup);
  assert.deepStrictEqual(groupSteps, [
    'hl.dsp.focus({ workspace = "1" })',
    'hl.dsp.window.alter_zorder({ mode = "top", window = "address:0x2" })',
    'hl.dsp.focus({ window = "address:0x1" })',
    'hl.dsp.window.alter_zorder({ mode = "top", window = "address:0x1" })'
  ]);

  const qvTl = {
    address: "0x55",
    wayland: { appId: "foot", title: "Shell", activated: true },
    workspace: { id: 2, name: "2" },
    monitor: { name: "DP-5" },
    lastIpcObject: {
      floating: true,
      fullscreen: 0,
      pinned: false,
      at: qvariantList([10, 20]),
      size: qvariantList([900, 600]),
      tags: qvariantList(["omarchy-minimized-from-2", "omarchy-showdesktop-2"])
    }
  };
  const normTl = TaskbarModel.normalizeToplevelWindow(qvTl, {});
  assert.strictEqual(normTl.x, 10);
  assert.strictEqual(normTl.y, 20);
  assert.strictEqual(normTl.w, 900);
  assert.strictEqual(normTl.h, 600);
  assert.deepStrictEqual(normTl.tags, ["omarchy-minimized-from-2", "omarchy-showdesktop-2"]);

  // WindowActions dispatch builders + mergeProfileProbeOutput
  const restorePlan = TaskbarModel.buildRestoreDispatchPlan([
    { address: "0x55", minimized: true, tags: ["omarchy-minimized-from-2", "omarchy-showdesktop-2"] }
  ], 3);
  assert.ok(restorePlan.beforeSteps.some((s) => s.includes('tag = "-omarchy-showdesktop-2"')));
  assert.ok(restorePlan.beforeSteps.some((s) => s.includes('workspace = "3"')));
  assert.strictEqual(restorePlan.afterSteps.length, 1);
  const restoreCmd = TaskbarModel.formatRestoreShellCommand(restorePlan, (s) => `'${s}'`);
  assert.ok(restoreCmd.includes("sleep 0.4"));

  const minSteps = TaskbarModel.buildMinimizeDispatchSteps([
    { address: "0x55", minimized: false, workspaceId: 2, tags: [] }
  ], 2);
  assert.ok(minSteps.some((s) => s.includes('tag = "+omarchy-minimized-from-2"')));
  assert.ok(minSteps.some((s) => s.includes('workspace = "special:minimized"')));

  const pinSteps = TaskbarModel.buildTogglePinDispatchSteps({ address: "0x55", floating: false, pinned: false });
  assert.strictEqual(pinSteps.length, 3);

  assert.strictEqual(TaskbarModel.hasTiledWindow([{ address: "0x55", floating: true, minimized: false }]), false);
  assert.strictEqual(TaskbarModel.hasTiledWindow([{ address: "0x55", floating: false, minimized: true }]), false);
  assert.strictEqual(TaskbarModel.hasTiledWindow([{ address: "0x55", floating: false, minimized: false }]), true);

  const floatSteps = TaskbarModel.buildFloatDispatchSteps([
    { address: "0x55", floating: false, minimized: false },
    { address: "0x66", floating: true, minimized: false },
    { address: "0x77", floating: false, minimized: true },
    { address: "0x88", floating: false, minimized: false }
  ]);
  assert.deepStrictEqual(floatSteps, [
    'hl.dsp.window.float({ action = "on", window = "address:0x55" })',
    'hl.dsp.window.float({ action = "on", window = "address:0x88" })',
    'hl.dsp.focus({ window = "address:0x88" })',
    'hl.dsp.window.alter_zorder({ mode = "top", window = "address:0x88" })'
  ]);

  const probeMerged = TaskbarModel.mergeProfileProbeOutput(
    JSON.stringify({ "0x55": { dir: "Profile 1", name: "Work", initial: "W", picturePath: "", confident: true } }),
    {}
  );
  assert.strictEqual(probeMerged.changed, true);
  assert.strictEqual(probeMerged.merged["0x55"].dir, "Profile 1");

  // Border color normalization, multi-color gradient specs, HSV conversion, & JSON parsing
  assert.strictEqual(TaskbarModel.ACTIVE_BORDER_PRESETS.length, 10);
  assert.strictEqual(TaskbarModel.ACTIVE_BORDER_GRADIENT_PRESETS.length, 6);
  for (const gp of TaskbarModel.ACTIVE_BORDER_GRADIENT_PRESETS) {
    assert.strictEqual(TaskbarModel.normalizeBorderColor(gp), gp);
  }
  assert.strictEqual(TaskbarModel.normalizeBorderColor("#7AA2F7"), "#7aa2f7");
  assert.strictEqual(TaskbarModel.normalizeBorderColor("22c55e"), "#22c55e");
  assert.strictEqual(TaskbarModel.normalizeBorderColor("#F97316 #EC4899"), "#f97316 #ec4899 45deg");
  assert.strictEqual(TaskbarModel.normalizeBorderColor("#f97316, #ec4899, 135deg"), "#f97316 #ec4899 135deg");
  assert.strictEqual(TaskbarModel.normalizeBorderColor("#112233 #445566 #778899 #aabbcc 360deg"), "#112233 #445566 #778899 #aabbcc 0deg");
  assert.strictEqual(TaskbarModel.normalizeBorderColor("#112233 45deg"), null);
  assert.strictEqual(TaskbarModel.normalizeBorderColor("#111111 #222222 #333333 #444444 #555555 45deg"), null);
  assert.strictEqual(TaskbarModel.normalizeBorderColor("#112233 #445566 400deg"), null);
  assert.strictEqual(TaskbarModel.normalizeBorderColor("theme"), "");
  assert.strictEqual(TaskbarModel.normalizeBorderColor(""), "");
  assert.strictEqual(TaskbarModel.normalizeBorderColor("NONE"), "none");
  assert.strictEqual(TaskbarModel.normalizeBorderColor("red"), null);
  assert.strictEqual(TaskbarModel.normalizeBorderColor("#123"), null);
  assert.strictEqual(TaskbarModel.parseActiveBorderColor('{"active_border_color":"#ABCDEF"}'), "#abcdef");
  assert.strictEqual(TaskbarModel.parseActiveBorderColor('{"active_border_color":"#F97316 #EC4899 90deg"}'), "#f97316 #ec4899 90deg");
  assert.strictEqual(TaskbarModel.parseActiveBorderColor('{"active_border_color":"none"}'), "none");
  assert.strictEqual(TaskbarModel.parseActiveBorderColor('{"active_border_color":"bad"}'), "");
  assert.strictEqual(TaskbarModel.parseActiveBorderColor("{broken"), "");

  const gSpec = TaskbarModel.parseBorderSpec("#f97316 #ec4899 120deg");
  assert.deepStrictEqual(gSpec, { mode: "gradient", colors: ["#f97316", "#ec4899"], angle: 120 });
  assert.strictEqual(TaskbarModel.formatBorderSpec(["#f97316", "#ec4899"], 120), "#f97316 #ec4899 120deg");
  assert.strictEqual(TaskbarModel.formatBorderSpec(["#3b82f6"], 90), "#3b82f6");

  assert.strictEqual(TaskbarModel.hsvToHex(0, 1, 1), "#ff0000");
  assert.strictEqual(TaskbarModel.hsvToHex(120, 1, 1), "#00ff00");
  assert.strictEqual(TaskbarModel.hsvToHex(240, 1, 1), "#0000ff");
  const hsvBack = TaskbarModel.hexToHsv("#3b82f6");
  assert.strictEqual(TaskbarModel.hsvToHex(hsvBack.h, hsvBack.s, hsvBack.v), "#3b82f6");
  const shifted = TaskbarModel.shiftHueHex("#3b82f6", 60);
  assert.ok(/^#[0-9a-f]{6}$/.test(shifted) && shifted !== "#3b82f6");

  // Reactive monitor and screen resolution helpers
  assert.strictEqual(TaskbarModel.resolveScreenName({ name: "eDP-1", width: 1536, height: 960 }, null), "eDP-1");
  assert.strictEqual(TaskbarModel.resolveScreenName({ name: "FALLBACK", width: 1920, height: 1080 }, { name: "DP-1", width: 2560, height: 1440 }), "DP-1");
  assert.strictEqual(TaskbarModel.resolveScreenName({ name: "eDP-1", width: 0, height: 960 }, { name: "eDP-1", width: 1536, height: 960 }), "eDP-1");
  assert.strictEqual(TaskbarModel.resolveScreenName({ name: "FALLBACK", width: 1920, height: 1080 }, { name: "FALLBACK", width: 0, height: 0 }), "");
  assert.strictEqual(TaskbarModel.resolveScreenName(null, { name: "DP-2" }), "DP-2");

  const edpMon = { id: 0, name: "eDP-1" };
  const dpMon = { id: 1, name: "DP-1" };
  assert.strictEqual(TaskbarModel.findMonitorByName([edpMon, dpMon], "DP-1"), dpMon);
  assert.strictEqual(TaskbarModel.findMonitorByName({ values: [edpMon, dpMon] }, "eDP-1"), edpMon);
  assert.strictEqual(TaskbarModel.findMonitorByName({ length: 1, 0: dpMon }, "DP-1"), dpMon);
  assert.strictEqual(TaskbarModel.findMonitorByName([edpMon], "FALLBACK"), null);
  assert.strictEqual(TaskbarModel.findMonitorByName([edpMon], "HDMI-A-1"), null);

  // Portal FileChooser config parsing
  assert.strictEqual(TaskbarModel.parseFileChooserPortal(""), "gtk");
  assert.strictEqual(TaskbarModel.parseFileChooserPortal("[preferred]\ndefault=hyprland;gtk\n"), "gtk");
  assert.strictEqual(
    TaskbarModel.parseFileChooserPortal("[preferred]\ndefault=hyprland;gtk\norg.freedesktop.impl.portal.FileChooser=folio;gtk\n"),
    "folio"
  );
  assert.strictEqual(
    TaskbarModel.parseFileChooserPortal("# comment\n[preferred]\norg.freedesktop.impl.portal.FileChooser = gtk\n"),
    "gtk"
  );
  assert.strictEqual(
    TaskbarModel.parseFileChooserPortal("[other]\norg.freedesktop.impl.portal.FileChooser=folio;gtk\n"),
    "gtk"
  );
  assert.strictEqual(
    TaskbarModel.parseFileChooserPortal("[preferred]\norg.freedesktop.impl.portal.FileChooser=kde;gtk\n"),
    "custom"
  );

  // Night Light normalization and status parsing
  assert.strictEqual(TaskbarModel.normalizeNightLightTemp("off"), 6500);
  assert.strictEqual(TaskbarModel.normalizeNightLightTemp(0), 6500);
  assert.strictEqual(TaskbarModel.normalizeNightLightTemp(6500), 6500);
  assert.strictEqual(TaskbarModel.normalizeNightLightTemp(1200), 1800);
  assert.strictEqual(TaskbarModel.normalizeNightLightTemp(2800), 2800);
  assert.strictEqual(TaskbarModel.normalizeNightLightTemp(5950), 5900);
  assert.strictEqual(TaskbarModel.normalizeNightLightGamma(30), 50);
  assert.strictEqual(TaskbarModel.normalizeNightLightGamma(80), 80);
  assert.strictEqual(TaskbarModel.normalizeNightLightGamma(120), 100);
  assert.deepStrictEqual(
    TaskbarModel.parseNightLightStatus('{"enabled":true,"temperature":2500,"gamma":80}'),
    { enabled: true, temperature: 2500, gamma: 80 }
  );
  assert.deepStrictEqual(
    TaskbarModel.parseNightLightStatus('{"enabled":false,"temperature":6500,"gamma":100}'),
    { enabled: false, temperature: 6500, gamma: 100 }
  );
  assert.deepStrictEqual(
    TaskbarModel.parseNightLightStatus("not-json"),
    { enabled: false, temperature: 6500, gamma: 100 }
  );

  console.log("ALL TASKBAR MODEL & I18N TESTS PASSED");
}

run();
