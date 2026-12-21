#!/usr/bin/env python3
"""Unit tests for windaase-config.py in an isolated temporary HOME."""

import glob
import importlib.util
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SCRIPT_PATH = os.path.join(REPO_ROOT, "windaase-config.py")
INSTALL_SH = os.path.join(REPO_ROOT, "install.sh")
UNINSTALL_SH = os.path.join(REPO_ROOT, "uninstall.sh")
if REPO_ROOT not in sys.path:
    sys.path.insert(0, REPO_ROOT)


class ConfigHelperTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = self.tmp.name
        self.omarchy_dir = os.path.join(self.home, ".config", "omarchy")
        self.runtime_dir = os.path.join(self.home, ".runtime")
        self.cache_dir = os.path.join(self.home, ".cache")
        self.state_home = os.path.join(self.home, ".local", "state")
        os.makedirs(self.omarchy_dir, exist_ok=True)
        os.makedirs(self.runtime_dir, exist_ok=True)
        os.makedirs(self.cache_dir, exist_ok=True)
        os.makedirs(self.state_home, exist_ok=True)
        self.env = os.environ.copy()
        self.env["HOME"] = self.home
        self.env["XDG_RUNTIME_DIR"] = self.runtime_dir
        self.env["XDG_CACHE_HOME"] = self.cache_dir
        self.env["XDG_STATE_HOME"] = self.state_home

    def tearDown(self):
        self.tmp.cleanup()

    def run_helper(self, *args):
        return subprocess.run(
            [sys.executable, SCRIPT_PATH, *args],
            env=self.env,
            capture_output=True,
            text=True,
            check=False,
        )

    def read_text(self, path):
        with open(path, "r", encoding="utf-8") as handle:
            return handle.read()

    def read_json(self, path):
        with open(path, "r", encoding="utf-8") as handle:
            return json.load(handle)

    def test_bar_height_create_and_update_preserves_other_sections(self):
        res = self.run_helper("bar-height", "40")
        self.assertEqual(res.returncode, 0, res.stderr)
        toml_path = os.path.join(self.omarchy_dir, "shell.toml")
        self.assertEqual(self.read_text(toml_path), "[bar]\nsize-horizontal = 40\n")

        with open(toml_path, "w", encoding="utf-8") as handle:
            handle.write("[font]\nbase-size = 14\n\n[bar]\n# comment\nsize-horizontal = 26\n")
        res = self.run_helper("bar-height", "46")
        self.assertEqual(res.returncode, 0, res.stderr)
        content = self.read_text(toml_path)
        self.assertIn("[font]\nbase-size = 14\n", content)
        self.assertIn("size-horizontal = 46\n", content)
        self.assertIn("# comment\n", content)

    def test_bar_height_rejects_out_of_range(self):
        for bad in ("20", "70", "abc", "-5"):
            res = self.run_helper("bar-height", bad)
            self.assertNotEqual(res.returncode, 0)

    def test_two_line_clock_toggle_preserves_other_clock_fields(self):
        shell_json = os.path.join(self.omarchy_dir, "shell.json")
        initial = {
            "bar": {
                "position": "bottom",
                "layout": {
                    "right": [
                        {
                            "id": "omarchy.clock",
                            "format": "dddd HH:mm",
                            "formatAlt": "d MMMM 'W'ww yyyy",
                            "verticalFormat": "HH\n—\nmm",
                        }
                    ]
                },
            }
        }
        with open(shell_json, "w", encoding="utf-8") as handle:
            json.dump(initial, handle)

        res = self.run_helper("two-line-clock", "on")
        self.assertEqual(res.returncode, 0, res.stderr)
        loaded = self.read_json(shell_json)
        clock = loaded["bar"]["layout"]["right"][0]
        self.assertEqual(clock["format"], "HH:mm\ndd-MM-yyyy")
        self.assertEqual(clock["formatAlt"], "d MMMM 'W'ww yyyy")
        self.assertEqual(clock["verticalFormat"], "HH\n—\nmm")

        res = self.run_helper("two-line-clock", "off")
        self.assertEqual(res.returncode, 0, res.stderr)
        loaded = self.read_json(shell_json)
        self.assertEqual(loaded["bar"]["layout"]["right"][0]["format"], "dddd HH:mm")

    def test_hypr_set_and_validation(self):
        res = self.run_helper("hypr-set", "hover_scroll", "false", "--no-reload")
        self.assertEqual(res.returncode, 0, res.stderr)
        res = self.run_helper("hypr-set", "auto_raise", "true", "--no-reload")
        self.assertEqual(res.returncode, 0, res.stderr)
        res = self.run_helper("hypr-set", "snap_assist", "false", "--no-reload")
        self.assertEqual(res.returncode, 0, res.stderr)
        res = self.run_helper("hypr-set", "snap_resize", "false", "--no-reload")
        self.assertEqual(res.returncode, 0, res.stderr)
        res = self.run_helper("hypr-set", "ultrawide_layout", "true", "--no-reload")
        self.assertEqual(res.returncode, 0, res.stderr)
        res = self.run_helper("hypr-set", "alt_tab", "false", "--no-reload")
        self.assertEqual(res.returncode, 0, res.stderr)

        cfg_path = os.path.join(self.omarchy_dir, "windaase.json")
        loaded = self.read_json(cfg_path)
        self.assertEqual(
            loaded,
            {
                "hover_scroll": False,
                "auto_raise": True,
                "snap_assist": False,
                "snap_resize": False,
                "ultrawide_layout": True,
                "alt_tab": False,
            },
        )

        self.assertNotEqual(self.run_helper("hypr-set", "evil_key", "false", "--no-reload").returncode, 0)
        self.assertNotEqual(self.run_helper("hypr-set", "hover_scroll", "yes", "--no-reload").returncode, 0)

    def test_bar_height_reset_preserves_other_sections_or_deletes_empty_file(self):
        toml_path = os.path.join(self.omarchy_dir, "shell.toml")
        self.assertEqual(self.run_helper("bar-height", "40").returncode, 0)
        self.assertEqual(self.run_helper("bar-height-reset").returncode, 0)
        self.assertFalse(os.path.exists(toml_path))

        with open(toml_path, "w", encoding="utf-8") as handle:
            handle.write("[font]\nbase-size = 14\n\n[bar]\nsize-horizontal = 40\n")
        res = self.run_helper("bar-height-reset")
        self.assertEqual(res.returncode, 0, res.stderr)
        content = self.read_text(toml_path)
        self.assertIn("[font]\nbase-size = 14\n", content)
        self.assertNotIn("size-horizontal", content)
        self.assertNotIn("[bar]", content)

    def _luac_ok(self, content):
        luac = shutil.which("luac")
        if not luac:
            return
        res = subprocess.run([luac, "-p", "-"], input=content, text=True, capture_output=True, check=False)
        self.assertEqual(res.returncode, 0, f"Invalid Lua output:\n{res.stderr}\n---\n{content}")

    def test_strip_hyprland_loader_single_and_multiline_setup(self):
        lua_path = os.path.join(self.home, "hyprland.lua")

        # 1. Single-line setup() with banner comment
        single = (
            'o.bind("SUPER + Return", "Terminal", { term = "foot" })\n\n'
            "-- Omarchy-windåse\n"
            'require("hypr.windaase").setup()\n'
        )
        with open(lua_path, "w", encoding="utf-8") as handle:
            handle.write(single)
        res = self.run_helper("strip-hyprland-loader", lua_path)
        self.assertEqual(res.returncode, 0, res.stderr)
        cleaned = self.read_text(lua_path)
        self.assertEqual(cleaned, 'o.bind("SUPER + Return", "Terminal", { term = "foot" })\n')
        self._luac_ok(cleaned)

        # 2. Exact documented multiline setup({...}) with nested tables, strings & comments with ) / }
        multiline = (
            'o.bind("SUPER + Q", "Close", hl.dsp.window.close())\n\n'
            "-- Omarchy-windåse\n"
            'require("hypr.windaase").setup({\n'
            "  aero_snap = true,     -- handle ) and } inside comments\n"
            "  snap_layouts = true,  -- Top-edge drag & Super + Z\n"
            "  soft_maximize = true,\n"
            "  auto_raise = true,\n"
            "  hover_scroll = true,\n"
            '  shortcuts = true,     -- string ) test: "})" }\n'
            "  gap_out = 8,\n"
            "  gap_in = 8,\n"
            '  extra = { nested = { label = "ok ) }" } },\n'
            "})\n\n"
            'o.bind("SUPER + W", "Workspace", "test")\n'
        )
        with open(lua_path, "w", encoding="utf-8") as handle:
            handle.write(multiline)
        res = self.run_helper("strip-hyprland-loader", lua_path)
        self.assertEqual(res.returncode, 0, res.stderr)
        cleaned = self.read_text(lua_path)
        self._luac_ok(cleaned)
        self.assertNotIn("hypr.windaase", cleaned)
        self.assertNotIn("aero_snap", cleaned)
        self.assertNotIn("-- Omarchy-windåse", cleaned)
        self.assertIn('o.bind("SUPER + Q"', cleaned)
        self.assertIn('o.bind("SUPER + W"', cleaned)

    def test_strip_hyprland_loader_table_call_local_var_and_comments(self):
        lua_path = os.path.join(self.home, "hyprland.lua")
        source = (
            '-- Keep commented reference: require("hypr.windaase").setup()\n'
            "local keep = 42\n"
            "-- Omarchy-windåse\n"
            'require("hypr.windaase").setup { hover_scroll = false }\n'
            'local w = require("hypr.windaase")\n'
            "w.setup({\n"
            "  shortcuts = false,\n"
            "})\n"
        )
        with open(lua_path, "w", encoding="utf-8") as handle:
            handle.write(source)
        res = self.run_helper("strip-hyprland-loader", lua_path)
        self.assertEqual(res.returncode, 0, res.stderr)
        cleaned = self.read_text(lua_path)
        self._luac_ok(cleaned)
        self.assertIn('-- Keep commented reference: require("hypr.windaase").setup()', cleaned)
        self.assertIn("local keep = 42", cleaned)
        self.assertNotIn("hover_scroll", cleaned)
        self.assertNotIn("shortcuts", cleaned)

    def test_strip_hyprland_loader_refuses_unsafe_expressions(self):
        lua_path = os.path.join(self.home, "hyprland.lua")
        cases = [
            'if require("hypr.windaase") then\n  print("ok")\nend\n',
            'local w = require("hypr.windaase")\no.bind("SUPER + D", "Desktop", w.show_desktop)\n',
            'pcall(require, "hypr.windaase")\n',
        ]
        for body in cases:
            with open(lua_path, "w", encoding="utf-8") as handle:
                handle.write(body)
            res = self.run_helper("strip-hyprland-loader", lua_path)
            self.assertNotEqual(res.returncode, 0, f"Expected refusal for:\n{body}")
            self.assertEqual(self.read_text(lua_path), body)

    def _make_stub_bin(self):
        stub_dir = os.path.join(self.home, "stub-bin")
        os.makedirs(stub_dir, exist_ok=True)

        stubs = {
            "omarchy": (
                "#!/bin/bash\n"
                'if [[ "${1:-} ${2:-}" == "plugin validate" ]]; then\n'
                '  [[ -f "${3:-}/manifest.json" ]] || exit 1\n'
                "fi\n"
                "exit 0\n"
            ),
            "omarchy-shell": "#!/bin/bash\nexit 0\n",
            "hyprctl": "#!/bin/bash\nexit 0\n",
            "omarchy-hyprland-workspace-layout-default": (
                "#!/bin/bash\n"
                'modes_dir="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/workspace-layouts"\n'
                'mkdir -p "$modes_dir"\n'
                'if [[ "${WINDASE_TEST_BUSY_WS1:-0}" == "1" ]]; then\n'
                '  printf \'o.workspace_mode({ workspace = "1", mode = "dwindle" })\\n\' > "$modes_dir/1.lua"\n'
                'else\n'
                '  for f in "$modes_dir"/[0-9]*.lua; do\n'
                '    [[ -f "$f" ]] || continue\n'
                '    rm -f "$f"\n'
                '  done\n'
                'fi\n'
                'printf \'o.workspace_mode({ default = "%s" })\\n\' "${1:-floating}" > "$modes_dir/default.lua"\n'
            ),
        }
        for name, content in stubs.items():
            path = os.path.join(stub_dir, name)
            with open(path, "w", encoding="utf-8") as handle:
                handle.write(content)
            os.chmod(path, os.stat(path).st_mode | stat.S_IXUSR)
        return stub_dir

    def test_uninstall_sh_cleanly_removes_multiline_setup(self):
        stub_dir = self._make_stub_bin()
        hypr_dir = os.path.join(self.home, ".config", "hypr")
        os.makedirs(hypr_dir, exist_ok=True)
        hyprland_lua = os.path.join(hypr_dir, "hyprland.lua")
        with open(hyprland_lua, "w", encoding="utf-8") as handle:
            handle.write(
                "-- Existing user config\n"
                'o.bind("SUPER + Return", "Term", { term = "foot" })\n\n'
                "-- Omarchy-windåse\n"
                'require("hypr.windaase").setup({\n'
                "  aero_snap = true,\n"
                "  snap_layouts = true,\n"
                "  gap_out = 8,\n"
                "  gap_in = 8,\n"
                "})\n"
            )

        env = self.env.copy()
        env["PATH"] = f"{stub_dir}:{env['PATH']}"
        env["XDG_STATE_HOME"] = os.path.join(self.home, ".local", "state")

        res = subprocess.run(["bash", UNINSTALL_SH], env=env, capture_output=True, text=True, check=False)
        self.assertEqual(res.returncode, 0, res.stderr + res.stdout)

        cleaned = self.read_text(hyprland_lua)
        self._luac_ok(cleaned)
        self.assertNotIn("hypr.windaase", cleaned)
        self.assertNotIn("aero_snap", cleaned)
        self.assertIn('o.bind("SUPER + Return"', cleaned)
        backups = glob.glob(f"{hyprland_lua}.bak-uninstall-*")
        self.assertEqual(len(backups), 1)

    def test_install_full_backs_up_and_preserves_workspace_layout_overrides(self):
        stub_dir = self._make_stub_bin()
        hypr_dir = os.path.join(self.home, ".config", "hypr")
        state_home = os.path.join(self.home, ".local", "state")
        layouts_dir = os.path.join(state_home, "omarchy", "workspace-layouts")
        os.makedirs(hypr_dir, exist_ok=True)
        os.makedirs(layouts_dir, exist_ok=True)

        with open(os.path.join(hypr_dir, "hyprland.lua"), "w", encoding="utf-8") as handle:
            handle.write("-- Clean start\n")
        with open(os.path.join(self.omarchy_dir, "shell.json"), "w", encoding="utf-8") as handle:
            handle.write('{"bar":{"position":"top"}}\n')
        with open(os.path.join(layouts_dir, "default.lua"), "w", encoding="utf-8") as handle:
            handle.write('o.workspace_mode({ default = "dwindle" })\n')
        with open(os.path.join(layouts_dir, "2.lua"), "w", encoding="utf-8") as handle:
            handle.write('o.workspace_mode({ workspace = "2", mode = "floating" })\n')
        with open(os.path.join(layouts_dir, "3.lua"), "w", encoding="utf-8") as handle:
            handle.write('o.workspace_mode({ workspace = "3", mode = "scrolling" })\n')

        env = self.env.copy()
        env["PATH"] = f"{stub_dir}:{env['PATH']}"
        env["XDG_STATE_HOME"] = state_home
        env["WINDASE_TEST_BUSY_WS1"] = "1"

        res = subprocess.run(["bash", INSTALL_SH, "--full"], env=env, capture_output=True, text=True, check=False)
        self.assertEqual(res.returncode, 0, res.stderr + res.stdout)

        layout_backups = glob.glob(os.path.join(state_home, "omarchy", "workspace-layouts.bak-*"))
        self.assertEqual(len(layout_backups), 1)
        self.assertTrue(os.path.exists(os.path.join(layout_backups[0], "default.lua")))
        self.assertTrue(os.path.exists(os.path.join(layout_backups[0], "3.lua")))

        shell_backups = glob.glob(os.path.join(self.omarchy_dir, "shell.json.bak-*"))
        self.assertEqual(len(shell_backups), 1)

        self.assertEqual(
            self.read_text(os.path.join(layouts_dir, "default.lua")),
            'o.workspace_mode({ default = "floating" })\n',
        )
        self.assertFalse(os.path.exists(os.path.join(layouts_dir, "1.lua")))
        self.assertTrue(os.path.exists(os.path.join(layouts_dir, "2.lua")))
        self.assertFalse(os.path.exists(os.path.join(layouts_dir, "3.lua")))
        windaase_cfg = self.read_json(os.path.join(self.omarchy_dir, "windaase.json"))
        self.assertTrue(windaase_cfg.get("floating_only"))

    def test_strip_hyprland_loader_refuses_submodule_and_handles_crlf(self):
        lua_path = os.path.join(self.home, "hyprland.lua")

        submod = 'local snap = require("hypr.windaase.snap")\nsnap.apply_snap(nil, "left")\n'
        with open(lua_path, "w", encoding="utf-8") as handle:
            handle.write(submod)
        res = self.run_helper("strip-hyprland-loader", lua_path)
        self.assertNotEqual(res.returncode, 0)
        self.assertEqual(self.read_text(lua_path), submod)

        crlf = (
            'o.bind("SUPER + Return", "Term", { term = "foot" })\r\n\r\n'
            "-- Omarchy-windåse\r\n"
            'require("hypr.windaase").setup({\r\n'
            '  note = "line\\\r\ncontinued",\r\n'
            "  hover_scroll = true,\r\n"
            "})\r\n"
        )
        with open(lua_path, "wb") as handle:
            handle.write(crlf.encode("utf-8"))
        res = self.run_helper("strip-hyprland-loader", lua_path)
        self.assertEqual(res.returncode, 0, res.stderr)
        with open(lua_path, "rb") as handle:
            cleaned = handle.read().decode("utf-8")
        self._luac_ok(cleaned)
        self.assertEqual(cleaned, 'o.bind("SUPER + Return", "Term", { term = "foot" })\r\n')

    def _setup_fake_install_state(self, hyprland_content, installed_helper_body=None):
        stub_dir = self._make_stub_bin()
        hypr_dir = os.path.join(self.home, ".config", "hypr")
        plugin_dir = os.path.join(self.home, ".config", "omarchy", "plugins", "riisager.windaase")
        lua_sub_dir = os.path.join(hypr_dir, "windaase")
        lua_entry = os.path.join(hypr_dir, "windaase.lua")
        windaase_json = os.path.join(self.omarchy_dir, "windaase.json")
        hyprland_lua = os.path.join(hypr_dir, "hyprland.lua")
        state_home = os.path.join(self.home, ".local", "state")

        os.makedirs(plugin_dir, exist_ok=True)
        os.makedirs(lua_sub_dir, exist_ok=True)
        with open(hyprland_lua, "w", encoding="utf-8") as handle:
            handle.write(hyprland_content)
        with open(lua_entry, "w", encoding="utf-8") as handle:
            handle.write("-- module\nreturn {}\n")
        with open(os.path.join(lua_sub_dir, "snap.lua"), "w", encoding="utf-8") as handle:
            handle.write("return {}\n")
        with open(windaase_json, "w", encoding="utf-8") as handle:
            handle.write('{"hover_scroll":true}\n')
        if installed_helper_body is not None:
            with open(os.path.join(plugin_dir, "windaase-config.py"), "w", encoding="utf-8") as handle:
                handle.write(installed_helper_body)

        env = self.env.copy()
        env["PATH"] = f"{stub_dir}:{env['PATH']}"
        env["XDG_STATE_HOME"] = state_home
        return {
            "env": env,
            "hyprland_lua": hyprland_lua,
            "lua_entry": lua_entry,
            "lua_sub_dir": lua_sub_dir,
            "plugin_dir": plugin_dir,
            "windaase_json": windaase_json,
        }

    def test_uninstall_sh_prefers_script_dir_helper_over_older_installed_helper(self):
        original = (
            'o.bind("SUPER + Return", "Term", { term = "foot" })\n\n'
            "-- Omarchy-windåse\n"
            'require("hypr.windaase").setup({\n'
            "  aero_snap = true,\n"
            "  gap_out = 8,\n"
            "})\n"
        )
        old_helper = '#!/usr/bin/env python3\nimport sys\nsys.stderr.write("Unknown subcommand\\n")\nsys.exit(1)\n'
        st = self._setup_fake_install_state(original, installed_helper_body=old_helper)

        res = subprocess.run(["bash", UNINSTALL_SH], env=st["env"], capture_output=True, text=True, check=False)
        self.assertEqual(res.returncode, 0, res.stderr + res.stdout)

        cleaned = self.read_text(st["hyprland_lua"])
        self._luac_ok(cleaned)
        self.assertNotIn("hypr.windaase", cleaned)
        self.assertFalse(os.path.exists(st["lua_entry"]))
        self.assertFalse(os.path.exists(st["lua_sub_dir"]))
        self.assertFalse(os.path.exists(st["plugin_dir"]))
        self.assertFalse(os.path.exists(st["windaase_json"]))

    def test_uninstall_sh_keeps_lua_module_when_older_fallback_helper_fails(self):
        original = (
            "-- Omarchy-windåse\n"
            'require("hypr.windaase").setup({\n'
            "  aero_snap = true,\n"
            "})\n"
        )
        old_helper = '#!/usr/bin/env python3\nimport sys\nsys.stderr.write("Unknown subcommand\\n")\nsys.exit(1)\n'
        st = self._setup_fake_install_state(original, installed_helper_body=old_helper)

        toml_path = os.path.join(self.omarchy_dir, "shell.toml")
        with open(toml_path, "w", encoding="utf-8") as handle:
            handle.write("[bar]\nsize-horizontal = 40\n")

        isolated_dir = os.path.join(self.home, "alone")
        os.makedirs(isolated_dir, exist_ok=True)
        solo_uninstall = os.path.join(isolated_dir, "uninstall.sh")
        shutil.copy2(UNINSTALL_SH, solo_uninstall)

        res = subprocess.run(
            ["bash", solo_uninstall, "--restore-stock"],
            env=st["env"],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertNotEqual(res.returncode, 0)
        self.assertIn("left", res.stderr)
        self.assertEqual(self.read_text(st["hyprland_lua"]), original)
        self.assertTrue(os.path.exists(st["lua_entry"]))
        self.assertTrue(os.path.exists(st["lua_sub_dir"]))
        self.assertTrue(os.path.exists(st["plugin_dir"]))
        self.assertTrue(os.path.exists(st["windaase_json"]))
        self.assertEqual(self.read_text(toml_path), "[bar]\nsize-horizontal = 40\n")
        self.assertEqual(glob.glob(f"{st['hyprland_lua']}.bak-uninstall-*"), [])

    def test_uninstall_sh_keeps_lua_module_when_strip_fails_on_custom_wrapper(self):
        custom = 'if require("hypr.windaase") then\n  print("x")\nend\n'
        st = self._setup_fake_install_state(custom)

        res = subprocess.run(["bash", UNINSTALL_SH], env=st["env"], capture_output=True, text=True, check=False)
        self.assertNotEqual(res.returncode, 0)
        self.assertEqual(self.read_text(st["hyprland_lua"]), custom)
        self.assertTrue(os.path.exists(st["lua_entry"]))
        self.assertTrue(os.path.exists(st["lua_sub_dir"]))
        self.assertTrue(os.path.exists(st["plugin_dir"]))
        self.assertEqual(glob.glob(f"{st['hyprland_lua']}.bak-uninstall-*"), [])

    def test_uninstall_sh_keeps_lua_module_when_helper_missing(self):
        original = 'require("hypr.windaase").setup()\n'
        st = self._setup_fake_install_state(original, installed_helper_body=None)

        isolated_dir = os.path.join(self.home, "alone-missing")
        os.makedirs(isolated_dir, exist_ok=True)
        solo_uninstall = os.path.join(isolated_dir, "uninstall.sh")
        shutil.copy2(UNINSTALL_SH, solo_uninstall)

        res = subprocess.run(["bash", solo_uninstall], env=st["env"], capture_output=True, text=True, check=False)
        self.assertNotEqual(res.returncode, 0)
        self.assertEqual(self.read_text(st["hyprland_lua"]), original)
        self.assertTrue(os.path.exists(st["lua_entry"]))
        self.assertTrue(os.path.exists(st["lua_sub_dir"]))
        self.assertTrue(os.path.exists(st["plugin_dir"]))

    def test_uninstall_sh_handles_commented_out_require_cleanly(self):
        commented = '-- require("hypr.windaase").setup()\no.bind("SUPER + Q", "Close", "x")\n'
        st = self._setup_fake_install_state(commented)

        res = subprocess.run(["bash", UNINSTALL_SH], env=st["env"], capture_output=True, text=True, check=False)
        self.assertEqual(res.returncode, 0, res.stderr + res.stdout)
        self.assertEqual(self.read_text(st["hyprland_lua"]), commented)
        self.assertEqual(glob.glob(f"{st['hyprland_lua']}.bak-uninstall-*"), [])
        self.assertFalse(os.path.exists(st["lua_entry"]))
        self.assertFalse(os.path.exists(st["lua_sub_dir"]))
        self.assertFalse(os.path.exists(st["plugin_dir"]))

    def test_install_sh_in_place_from_plugin_dir_preserves_git_and_installs_hypr(self):
        stub_dir = self._make_stub_bin()
        hypr_dir = os.path.join(self.home, ".config", "hypr")
        plugin_dir = os.path.join(self.home, ".config", "omarchy", "plugins", "riisager.windaase")
        os.makedirs(hypr_dir, exist_ok=True)
        os.makedirs(os.path.dirname(plugin_dir), exist_ok=True)

        shutil.copytree(REPO_ROOT, plugin_dir, ignore=shutil.ignore_patterns(".git", "docs"))
        git_dir = os.path.join(plugin_dir, ".git")
        os.makedirs(git_dir, exist_ok=True)
        with open(os.path.join(git_dir, "HEAD"), "w", encoding="utf-8") as handle:
            handle.write("ref: refs/heads/main\n")

        hyprland_lua = os.path.join(hypr_dir, "hyprland.lua")
        with open(hyprland_lua, "w", encoding="utf-8") as handle:
            handle.write("-- Existing user config\n")

        env = self.env.copy()
        env["PATH"] = f"{stub_dir}:{env['PATH']}"
        env["XDG_STATE_HOME"] = os.path.join(self.home, ".local", "state")

        res = subprocess.run(
            ["bash", os.path.join(plugin_dir, "install.sh")],
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res.returncode, 0, res.stderr + res.stdout)

        # In-place install must preserve git checkout and companion sources inside PLUGIN_DEST
        self.assertEqual(self.read_text(os.path.join(git_dir, "HEAD")), "ref: refs/heads/main\n")
        self.assertTrue(os.path.exists(os.path.join(plugin_dir, "install.sh")))
        self.assertTrue(os.path.exists(os.path.join(plugin_dir, "hypr", "windaase.lua")))
        self.assertTrue(os.path.exists(os.path.join(plugin_dir, "SnapAssistCard.qml")))
        self.assertTrue(os.path.exists(os.path.join(plugin_dir, "ProfileAvatar.qml")))

        # Hyprland companion must be installed and wired into hyprland.lua
        self.assertTrue(os.path.exists(os.path.join(hypr_dir, "windaase.lua")))
        self.assertTrue(os.path.exists(os.path.join(hypr_dir, "windaase", "snap.lua")))
        self.assertTrue(os.path.exists(os.path.join(hypr_dir, "windaase", "snap_resize.lua")))
        self.assertTrue(os.path.exists(os.path.join(hypr_dir, "windaase", "layouts.json")))
        lua_content = self.read_text(hyprland_lua)
        self.assertIn('require("hypr.windaase").setup()', lua_content)
        self._luac_ok(lua_content)

    def test_browser_window_profiles_resolution(self):
        chrome_dir = os.path.join(self.home, ".config", "google-chrome")
        os.makedirs(os.path.join(chrome_dir, "Default", "Sessions"), exist_ok=True)
        os.makedirs(os.path.join(chrome_dir, "Profile 1", "Sessions"), exist_ok=True)

        pic_default = os.path.join(chrome_dir, "Default", "Google Profile Picture.png")
        with open(pic_default, "wb") as handle:
            handle.write(b"png")

        with open(os.path.join(chrome_dir, "Default", "Sessions", "Session_100"), "wb") as handle:
            handle.write(b"hdr" + "Inbox - Personal".encode("utf-16le") + b"tail")
        with open(os.path.join(chrome_dir, "Profile 1", "Sessions", "Session_200"), "wb") as handle:
            handle.write(b"hdr" + "Admin Dashboard".encode("utf-16le") + b"tail")

        local_state = {
            "profile": {
                "last_used": "Default",
                "last_active_profiles": ["Default", "Profile 1"],
                "info_cache": {
                    "Default": {
                        "name": "Personal",
                        "gaia_picture_file_name": "Google Profile Picture.png",
                        "active_time": 200.0,
                    },
                    "Profile 1": {
                        "name": "Work",
                        "gaia_picture_file_name": "../escaped.png",
                        "active_time": 100.0,
                    },
                    "../evil": {
                        "name": "Evil",
                        "active_time": 999.0,
                    },
                    "Guest Profile": {
                        "name": "Guest",
                    },
                },
            }
        }
        with open(os.path.join(chrome_dir, "Local State"), "w", encoding="utf-8") as handle:
            json.dump(local_state, handle)

        # Brave with only 1 profile must be skipped completely
        brave_dir = os.path.join(self.home, ".config", "BraveSoftware", "Brave-Browser")
        os.makedirs(brave_dir, exist_ok=True)
        with open(os.path.join(brave_dir, "Local State"), "w", encoding="utf-8") as handle:
            json.dump({"profile": {"info_cache": {"Default": {"name": "Only"}}}}, handle)

        # Chromium with 2 configured profiles but only 1 active profile
        chromium_dir = os.path.join(self.home, ".config", "chromium")
        os.makedirs(chromium_dir, exist_ok=True)
        with open(os.path.join(chromium_dir, "Local State"), "w", encoding="utf-8") as handle:
            json.dump(
                {
                    "profile": {
                        "last_used": "Default",
                        "last_active_profiles": ["Default"],
                        "info_cache": {
                            "Default": {"name": "Main", "active_time": 10.0},
                            "Profile 1": {"name": "Alt", "active_time": 5.0},
                        },
                    }
                },
                handle,
            )

        payload = [
            {"address": "0xAAA1", "appKey": "google-chrome", "title": "(3) Inbox - Personal – Google Chrome", "initialTitle": "", "activated": False},
            {"address": "0xAAA2", "appKey": "google-chrome", "title": "Admin Dashboard – Google Chrome", "initialTitle": "", "activated": False},
            {"address": "0xAAA3", "appKey": "google-chrome", "title": "Admin Dashboard (Incognito) – Google Chrome", "initialTitle": "", "activated": True},
            {"address": "0xAAA4", "appKey": "google-chrome", "title": "Ny fane – Google Chrome", "initialTitle": "", "activated": False},
            {"address": "0xAAA5", "appKey": "google-chrome", "title": "Ny fane – Google Chrome", "initialTitle": "", "activated": True},
            {"address": "0xBBB1", "appKey": "chromium", "title": "Waiting tab – Chromium", "initialTitle": "", "activated": False},
            {"address": "0xBBB2", "appKey": "chromium", "title": "Private (Guest) – Chromium", "initialTitle": "", "activated": True},
            {"address": "0xCCC1", "appKey": "brave-browser", "title": "Docs – Brave", "initialTitle": "", "activated": True},
        ]

        res = self.run_helper("browser-window-profiles", json.dumps(payload))
        self.assertEqual(res.returncode, 0, res.stderr)
        out = json.loads(res.stdout)

        self.assertEqual(out["0xaaa1"]["dir"], "Default")
        self.assertEqual(out["0xaaa1"]["name"], "Personal")
        self.assertEqual(out["0xaaa1"]["picturePath"], pic_default)
        self.assertTrue(out["0xaaa1"]["confident"])

        # Path traversal in gaia_picture_file_name must resolve to empty string
        self.assertEqual(out["0xaaa2"]["dir"], "Profile 1")
        self.assertEqual(out["0xaaa2"]["picturePath"], "")
        self.assertTrue(out["0xaaa2"]["confident"])

        # Incognito skipped; unfocused generic Ny fane skipped; focused Ny fane gets fallback
        self.assertNotIn("0xaaa3", out)
        self.assertNotIn("0xaaa4", out)
        self.assertEqual(out["0xaaa5"]["dir"], "Default")
        self.assertFalse(out["0xaaa5"]["confident"])

        # Chromium single active profile fallback succeeds (and Guest window skipped)
        self.assertEqual(out["0xbbb1"]["dir"], "Default")
        self.assertEqual(out["0xbbb1"]["name"], "Main")
        self.assertTrue(out["0xbbb1"]["confident"])
        self.assertNotIn("0xbbb2", out)

        # Single-profile Brave is skipped
        self.assertNotIn("0xccc1", out)

    def test_vivaldi_edge_firefox_and_zen_window_profiles(self):
        import importlib.util

        spec = importlib.util.spec_from_file_location("windaase_config", SCRIPT_PATH)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)

        # Vivaldi (2 profiles, session match)
        vivaldi_dir = os.path.join(self.home, ".config", "vivaldi")
        os.makedirs(os.path.join(vivaldi_dir, "Default", "Sessions"), exist_ok=True)
        os.makedirs(os.path.join(vivaldi_dir, "Profile 1", "Sessions"), exist_ok=True)
        with open(os.path.join(vivaldi_dir, "Default", "Sessions", "Session_1"), "wb") as h:
            h.write(b"v" + "Home Feed".encode("utf-16le"))
        with open(os.path.join(vivaldi_dir, "Profile 1", "Sessions", "Session_2"), "wb") as h:
            h.write(b"v" + "Sprint Board".encode("utf-16le"))
        with open(os.path.join(vivaldi_dir, "Local State"), "w", encoding="utf-8") as h:
            json.dump(
                {
                    "profile": {
                        "last_used": "Default",
                        "last_active_profiles": ["Default", "Profile 1"],
                        "info_cache": {
                            "Default": {"name": "Home", "active_time": 20.0},
                            "Profile 1": {"name": "Office", "active_time": 10.0},
                        },
                    }
                },
                h,
            )

        # Microsoft Edge (2 profiles, Edge Profile Picture.png fallback + title segment + InPrivate)
        edge_dir = os.path.join(self.home, ".config", "microsoft-edge")
        os.makedirs(os.path.join(edge_dir, "Default", "Sessions"), exist_ok=True)
        os.makedirs(os.path.join(edge_dir, "Profile 1", "Sessions"), exist_ok=True)
        edge_pic = os.path.join(edge_dir, "Profile 1", "Edge Profile Picture.png")
        with open(edge_pic, "wb") as h:
            h.write(b"png")
        with open(os.path.join(edge_dir, "Local State"), "w", encoding="utf-8") as h:
            json.dump(
                {
                    "profile": {
                        "last_used": "Default",
                        "last_active_profiles": ["Default", "Profile 1"],
                        "info_cache": {
                            "Default": {"name": "Personal", "active_time": 10.0},
                            "Profile 1": {"name": "Work", "active_time": 30.0},
                        },
                    }
                },
                h,
            )

        # Firefox (~/.mozilla/firefox/profiles.ini + fake /proc cmdline & fd symlinks)
        ff_dir = os.path.join(self.home, ".mozilla", "firefox")
        ff_p1 = os.path.join(ff_dir, "aaa111.default")
        ff_p2 = os.path.join(ff_dir, "bbb222.work")
        os.makedirs(ff_p1, exist_ok=True)
        os.makedirs(ff_p2, exist_ok=True)
        with open(os.path.join(ff_dir, "profiles.ini"), "w", encoding="utf-8") as h:
            h.write(
                "[Install123]\n"
                "Default=aaa111.default\n\n"
                "[Profile0]\n"
                "Name=default-release\n"
                "IsRelative=1\n"
                "Path=aaa111.default\n\n"
                "[Profile1]\n"
                "Name=Work\n"
                "IsRelative=1\n"
                "Path=bbb222.work\n\n"
                "[Profile2]\n"
                "Name=BadTraversal\n"
                "IsRelative=1\n"
                "Path=../../etc\n"
            )

        # Zen Browser (~/.zen/profiles.ini)
        zen_dir = os.path.join(self.home, ".zen")
        zen_p1 = os.path.join(zen_dir, "111.main")
        zen_p2 = os.path.join(zen_dir, "222.dev")
        os.makedirs(zen_p1, exist_ok=True)
        os.makedirs(zen_p2, exist_ok=True)
        with open(os.path.join(zen_dir, "profiles.ini"), "w", encoding="utf-8") as h:
            h.write(
                "[Profile0]\n"
                "Name=Main\n"
                "IsRelative=1\n"
                "Path=111.main\n"
                "Default=1\n\n"
                "[Profile1]\n"
                "Name=Dev\n"
                "IsRelative=1\n"
                "Path=222.dev\n"
            )

        proc_root = os.path.join(self.home, "fakeproc")
        # pid 1001: Firefox launched with -P Work
        os.makedirs(os.path.join(proc_root, "1001", "fd"), exist_ok=True)
        with open(os.path.join(proc_root, "1001", "cmdline"), "wb") as h:
            h.write(b"firefox\x00-P\x00Work\x00")
        # pid 1002: Firefox default instance detected via fd symlink
        os.makedirs(os.path.join(proc_root, "1002", "fd"), exist_ok=True)
        with open(os.path.join(proc_root, "1002", "cmdline"), "wb") as h:
            h.write(b"firefox\x00")
        os.symlink(os.path.join(ff_p1, "places.sqlite"), os.path.join(proc_root, "1002", "fd", "7"))
        # pid 2001: Zen launched with --profile <zen_p2>
        os.makedirs(os.path.join(proc_root, "2001", "fd"), exist_ok=True)
        with open(os.path.join(proc_root, "2001", "cmdline"), "wb") as h:
            h.write(b"zen-browser\x00--profile=" + zen_p2.encode("utf-8") + b"\x00")

        payload = [
            {"address": "0x1111", "appKey": "vivaldi-stable", "title": "Sprint Board - Vivaldi", "initialTitle": "", "activated": False},
            {"address": "0x2221", "appKey": "microsoft-edge", "title": "Docs and 3 more pages - Work - Microsoft\u200b Edge", "initialTitle": "", "activated": False},
            {"address": "0x2222", "appKey": "microsoft-edge", "title": "New tab - InPrivate - Microsoft\u200b Edge", "initialTitle": "", "activated": True},
            {"address": "0x3331", "appKey": "firefox", "pid": 1001, "title": "PR Review — Mozilla Firefox", "initialTitle": "", "activated": False},
            {"address": "0x3332", "appKey": "firefox", "pid": 1002, "title": "News — Mozilla Firefox", "initialTitle": "", "activated": True},
            {"address": "0x3333", "appKey": "firefox", "pid": 1001, "title": "Docs — Mozilla Firefox Private Browsing", "initialTitle": "", "activated": True},
            {"address": "0x4441", "appKey": "zen-browser", "pid": 2001, "title": "Repo — Zen Browser", "initialTitle": "", "activated": True},
        ]

        out = mod.resolve_browser_window_profiles(payload, home_dir=self.home, proc_root=proc_root)
        self.assertEqual(out["0x1111"]["dir"], "Profile 1")
        self.assertEqual(out["0x1111"]["name"], "Office")
        self.assertTrue(out["0x1111"]["confident"])

        self.assertEqual(out["0x2221"]["dir"], "Profile 1")
        self.assertEqual(out["0x2221"]["name"], "Work")
        self.assertEqual(out["0x2221"]["picturePath"], edge_pic)
        self.assertTrue(out["0x2221"]["confident"])
        self.assertNotIn("0x2222", out)

        self.assertEqual(out["0x3331"]["name"], "Work")
        self.assertEqual(out["0x3331"]["initial"], "W")
        self.assertTrue(out["0x3331"]["confident"])
        self.assertEqual(out["0x3332"]["name"], "default-release")
        self.assertTrue(out["0x3332"]["confident"])
        self.assertNotIn("0x3333", out)

        self.assertEqual(out["0x4441"]["name"], "Dev")
        self.assertTrue(out["0x4441"]["confident"])

    def _run_install_with_mv_wrapper(self, fail_rollback=False):
        stub_dir = self._make_stub_bin()
        real_mv = shutil.which("mv")
        self.assertTrue(real_mv, "Expected mv binary in PATH")

        plugin_dest = os.path.join(self.omarchy_dir, "plugins", "riisager.windaase")
        os.makedirs(plugin_dest, exist_ok=True)
        with open(os.path.join(plugin_dest, "manifest.json"), "w", encoding="utf-8") as handle:
            handle.write('{"id":"riisager.windaase"}\n')
        marker = os.path.join(plugin_dest, "custom-local-note.txt")
        with open(marker, "w", encoding="utf-8") as handle:
            handle.write("keep-me\n")

        mv_wrapper = os.path.join(stub_dir, "mv")
        rollback_block = (
            'if [[ "${fail_rollback}" == "1" && "${src}" == *.old.* && "${dst}" == */riisager.windaase ]]; then\n'
            '  exit 1\n'
            'fi\n'
        )
        with open(mv_wrapper, "w", encoding="utf-8") as handle:
            handle.write(
                "#!/bin/bash\n"
                'src="${1:-}"\n'
                'dst="${2:-}"\n'
                f'fail_rollback="{1 if fail_rollback else 0}"\n'
                'if [[ "${src}" == *.staging.* && "${dst}" == */riisager.windaase ]]; then\n'
                '  exit 1\n'
                'fi\n'
                + rollback_block
                + f'exec "{real_mv}" "$@"\n'
            )
        os.chmod(mv_wrapper, os.stat(mv_wrapper).st_mode | stat.S_IXUSR)

        env = self.env.copy()
        env["PATH"] = f"{stub_dir}:{env['PATH']}"
        res = subprocess.run(
            ["bash", INSTALL_SH, "--shell-only"],
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        return res, plugin_dest, marker

    def test_install_sh_restores_previous_plugin_when_staged_swap_fails(self):
        res, plugin_dest, marker = self._run_install_with_mv_wrapper(fail_rollback=False)
        install_tmp_root = os.path.join(self.omarchy_dir, ".windaase-install")
        self.assertNotEqual(res.returncode, 0)
        self.assertIn("restored previous plugin", res.stderr)
        self.assertTrue(os.path.exists(marker))
        self.assertEqual(self.read_text(marker), "keep-me\n")
        self.assertEqual(glob.glob(f"{plugin_dest}.staging.*"), [])
        self.assertEqual(glob.glob(f"{plugin_dest}.old.*"), [])
        self.assertEqual(glob.glob(os.path.join(install_tmp_root, "riisager.windaase.staging.*")), [])
        self.assertEqual(glob.glob(os.path.join(install_tmp_root, "riisager.windaase.old.*")), [])

    def test_install_sh_preserves_recovery_dir_when_rollback_also_fails(self):
        res, plugin_dest, marker = self._run_install_with_mv_wrapper(fail_rollback=True)
        install_tmp_root = os.path.join(self.omarchy_dir, ".windaase-install")
        self.assertNotEqual(res.returncode, 0)
        self.assertIn("previous plugin preserved at", res.stderr)
        self.assertFalse(os.path.exists(marker))
        self.assertEqual(glob.glob(f"{plugin_dest}.staging.*"), [])
        self.assertEqual(glob.glob(f"{plugin_dest}.old.*"), [])
        self.assertEqual(glob.glob(os.path.join(install_tmp_root, "riisager.windaase.staging.*")), [])
        preserved_dirs = glob.glob(os.path.join(install_tmp_root, "riisager.windaase.old.*"))
        self.assertEqual(len(preserved_dirs), 1)
        preserved_marker = os.path.join(preserved_dirs[0], "custom-local-note.txt")
        self.assertTrue(os.path.exists(preserved_marker))
        self.assertEqual(self.read_text(preserved_marker), "keep-me\n")

    def test_nautilus_menu_enable_disable_status_and_pycache_cleanup(self):
        ext_path = os.path.join(
            self.home, ".local", "share", "nautilus-python", "extensions", "windaase_context_menu.py"
        )
        pycache_dir = os.path.join(os.path.dirname(ext_path), "__pycache__")

        res = self.run_helper("nautilus-menu", "status")
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(res.stdout.strip(), "not-installed")

        res = self.run_helper("nautilus-menu", "on")
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertTrue(os.path.isfile(ext_path))
        self.assertFalse(os.path.islink(ext_path))
        self.assertEqual(stat.S_IMODE(os.stat(ext_path).st_mode), 0o644)
        self.assertIn("# Managed by Omarchy-windåse (riisager.windaase)", self.read_text(ext_path))

        res = self.run_helper("nautilus-menu", "status")
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(res.stdout.strip(), "installed")

        os.makedirs(pycache_dir, exist_ok=True)
        pyc_file = os.path.join(pycache_dir, "windaase_context_menu.cpython-313.pyc")
        unrelated_pyc = os.path.join(pycache_dir, "localsend.cpython-313.pyc")
        with open(pyc_file, "wb") as handle:
            handle.write(b"pyc")
        with open(unrelated_pyc, "wb") as handle:
            handle.write(b"keep")

        res = self.run_helper("nautilus-menu", "off")
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertFalse(os.path.lexists(ext_path))
        self.assertFalse(os.path.exists(pyc_file))
        self.assertTrue(os.path.exists(unrelated_pyc))

        res = self.run_helper("nautilus-menu", "status")
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(res.stdout.strip(), "not-installed")

    def test_nautilus_menu_refuses_unmanaged_file_and_symlink(self):
        ext_dir = os.path.join(self.home, ".local", "share", "nautilus-python", "extensions")
        os.makedirs(ext_dir, exist_ok=True)
        ext_path = os.path.join(ext_dir, "windaase_context_menu.py")

        # Unmanaged regular file must not be overwritten or deleted.
        with open(ext_path, "w", encoding="utf-8") as handle:
            handle.write("# custom user extension\n")
        for action in ("on", "off"):
            res = self.run_helper("nautilus-menu", action)
            self.assertNotEqual(res.returncode, 0)
            self.assertEqual(self.read_text(ext_path), "# custom user extension\n")
        res = self.run_helper("nautilus-menu", "status")
        self.assertEqual(res.stdout.strip(), "not-installed")
        os.unlink(ext_path)

        # Symlink (even dangling) must not be followed, overwritten, or deleted.
        target = os.path.join(self.home, "outside-target.py")
        os.symlink(target, ext_path)
        for action in ("on", "off"):
            res = self.run_helper("nautilus-menu", action)
            self.assertNotEqual(res.returncode, 0)
            self.assertTrue(os.path.islink(ext_path))
            self.assertFalse(os.path.exists(target))
        res = self.run_helper("nautilus-menu", "status")
        self.assertEqual(res.stdout.strip(), "not-installed")

    def test_install_stages_nautilus_without_auto_enable_and_refreshes_when_enabled(self):
        stub_dir = self._make_stub_bin()
        env = self.env.copy()
        env["PATH"] = f"{stub_dir}:{env['PATH']}"

        plugin_dest = os.path.join(self.omarchy_dir, "plugins", "riisager.windaase")
        ext_dir = os.path.join(self.home, ".local", "share", "nautilus-python", "extensions")
        ext_path = os.path.join(ext_dir, "windaase_context_menu.py")

        # Fresh install stages nautilus/windaase_context_menu.py without enabling it.
        res = subprocess.run(["bash", INSTALL_SH, "--shell-only"], env=env, capture_output=True, text=True, check=False)
        self.assertEqual(res.returncode, 0, res.stderr + res.stdout)
        staged_ext = os.path.join(plugin_dest, "nautilus", "windaase_context_menu.py")
        self.assertTrue(os.path.isfile(staged_ext))
        self.assertFalse(os.path.lexists(ext_path))

        # When already opt-in enabled with outdated managed content, install refreshes it.
        os.makedirs(ext_dir, exist_ok=True)
        with open(ext_path, "w", encoding="utf-8") as handle:
            handle.write("# Managed by Omarchy-windåse (riisager.windaase)\n# stale version\n")

        res = subprocess.run(["bash", INSTALL_SH, "--shell-only"], env=env, capture_output=True, text=True, check=False)
        self.assertEqual(res.returncode, 0, res.stderr + res.stdout)
        self.assertEqual(self.read_text(ext_path), self.read_text(staged_ext))

    def test_uninstall_removes_nautilus_ext_but_keeps_localsend(self):
        stub_dir = self._make_stub_bin()
        env = self.env.copy()
        env["PATH"] = f"{stub_dir}:{env['PATH']}"

        res = subprocess.run(["bash", INSTALL_SH, "--shell-only"], env=env, capture_output=True, text=True, check=False)
        self.assertEqual(res.returncode, 0, res.stderr + res.stdout)

        res = self.run_helper("nautilus-menu", "on")
        self.assertEqual(res.returncode, 0, res.stderr)

        ext_dir = os.path.join(self.home, ".local", "share", "nautilus-python", "extensions")
        windaase_ext = os.path.join(ext_dir, "windaase_context_menu.py")
        localsend_ext = os.path.join(ext_dir, "localsend.py")
        with open(localsend_ext, "w", encoding="utf-8") as handle:
            handle.write("# keep localsend\n")

        res = subprocess.run(["bash", UNINSTALL_SH], env=env, capture_output=True, text=True, check=False)
        self.assertEqual(res.returncode, 0, res.stderr + res.stdout)
        self.assertFalse(os.path.lexists(windaase_ext))
        self.assertTrue(os.path.isfile(localsend_ext))
        self.assertEqual(self.read_text(localsend_ext), "# keep localsend\n")

    def test_nautilus_context_menu_pure_helpers(self):
        import importlib.util

        nautilus_py = os.path.join(REPO_ROOT, "nautilus", "windaase_context_menu.py")
        spec = importlib.util.spec_from_file_location("windaase_context_menu", nautilus_py)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)

        # format_paths_payload
        self.assertEqual(
            mod.format_paths_payload(["/a/one.txt", "", "   ", "/a/one.txt", "/b/two.txt"]),
            "/a/one.txt\n/b/two.txt",
        )
        self.assertEqual(mod.format_paths_payload([]), "")

        # build_terminal_command
        stub_map = {
            "uwsm-app": "/usr/bin/uwsm-app",
            "xdg-terminal-exec": "/usr/bin/xdg-terminal-exec",
            "omarchy-launch-editor": "/usr/share/omarchy/bin/omarchy-launch-editor",
        }
        self.assertEqual(
            mod.build_terminal_command("/tmp/my folder", which_fn=stub_map.get),
            ["/usr/bin/uwsm-app", "--", "/usr/bin/xdg-terminal-exec", "--dir=/tmp/my folder"],
        )
        no_uwsm = {"xdg-terminal-exec": "/usr/bin/xdg-terminal-exec"}
        self.assertEqual(
            mod.build_terminal_command("/tmp/dir", which_fn=no_uwsm.get),
            ["/usr/bin/xdg-terminal-exec", "--dir=/tmp/dir"],
        )
        self.assertIsNone(mod.build_terminal_command("/tmp/dir", which_fn={}.get))

        # build_editor_command
        self.assertEqual(
            mod.build_editor_command(["/a.txt", "", "/b.txt"], which_fn=stub_map.get),
            ["/usr/share/omarchy/bin/omarchy-launch-editor", "/a.txt", "/b.txt"],
        )
        self.assertIsNone(mod.build_editor_command(["/a.txt"], which_fn={}.get))
        self.assertIsNone(mod.build_editor_command([], which_fn=stub_map.get))

        # create_new_text_file uniqueness and symlink/overwrite safety
        work_dir = os.path.join(self.home, "folder")
        os.makedirs(work_dir, exist_ok=True)
        first = mod.create_new_text_file(work_dir)
        self.assertEqual(first, os.path.join(work_dir, "Untitled.txt"))
        with open(first, "w", encoding="utf-8") as handle:
            handle.write("do-not-clobber")

        # Dangling symlink at Untitled 2.txt must also not be followed or overwritten.
        dangling = os.path.join(work_dir, "Untitled 2.txt")
        escaped_target = os.path.join(self.home, "should-not-exist.txt")
        os.symlink(escaped_target, dangling)

        second = mod.create_new_text_file(work_dir)
        self.assertEqual(second, os.path.join(work_dir, "Untitled 3.txt"))
        self.assertEqual(self.read_text(first), "do-not-clobber")
        self.assertFalse(os.path.exists(escaped_target))
        self.assertIsNone(mod.create_new_text_file(os.path.join(work_dir, "missing")))

        # is_plugin_installed tracks presence of installed riisager.windaase manifest.json
        self.assertFalse(mod.is_plugin_installed(home_dir=self.home))
        plugin_root = os.path.join(self.omarchy_dir, "plugins", "riisager.windaase")
        os.makedirs(plugin_root, exist_ok=True)
        with open(os.path.join(plugin_root, "manifest.json"), "w", encoding="utf-8") as handle:
            handle.write('{"id":"riisager.windaase"}\n')
        self.assertTrue(mod.is_plugin_installed(home_dir=self.home))

        # load_labels locale resolution + traversal rejection
        plugin_i18n = os.path.join(self.omarchy_dir, "plugins", "riisager.windaase", "i18n")
        os.makedirs(plugin_i18n, exist_ok=True)
        shutil.copy2(os.path.join(REPO_ROOT, "i18n", "da.json"), os.path.join(plugin_i18n, "da.json"))
        shutil.copy2(os.path.join(REPO_ROOT, "i18n", "pt-BR.json"), os.path.join(plugin_i18n, "pt-BR.json"))

        with open(os.path.join(self.omarchy_dir, "language"), "w", encoding="utf-8") as handle:
            handle.write("pt-BR\n")
        pt_labels = mod.load_labels(home_dir=self.home)
        self.assertEqual(pt_labels["nautilus.copyPath"], "Copiar como caminho")

        # Traversal attempt falls back safely to defaults
        with open(os.path.join(self.omarchy_dir, "language"), "w", encoding="utf-8") as handle:
            handle.write("../../../etc/passwd\n")
        fallback_labels = mod.load_labels(home_dir=self.home, lang_env="")
        self.assertEqual(fallback_labels["nautilus.copyPath"], "Copy as path")

        # Missing language file falls back to lang_env (e.g. da_DK.UTF-8 -> da)
        os.unlink(os.path.join(self.omarchy_dir, "language"))
        da_labels = mod.load_labels(home_dir=self.home, lang_env="da_DK.UTF-8")
        self.assertEqual(da_labels["nautilus.copyPath"], "Kopiér som sti")
        self.assertEqual(da_labels["nautilus.newTextDocument"], "Nyt tekstdokument")

    def test_concurrent_hypr_set_preserves_all_keys(self):
        keys = (
            "aero_snap",
            "snap_layouts",
            "snap_assist",
            "snap_resize",
            "auto_raise",
            "hover_scroll",
        )
        procs = [
            subprocess.Popen(
                [sys.executable, SCRIPT_PATH, "hypr-set", key, "false", "--no-reload"],
                env=self.env,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
            )
            for key in keys
        ]
        for proc in procs:
            out, err = proc.communicate(timeout=10)
            self.assertEqual(proc.returncode, 0, err or out)

        data = json.loads(self.read_text(os.path.join(self.omarchy_dir, "windaase.json")))
        for key in keys:
            self.assertIs(data.get(key), False, f"Concurrent update lost key: {key}")

    def _load_helper_module(self):
        spec = importlib.util.spec_from_file_location("windaase_config", SCRIPT_PATH)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        return mod

    def test_monitor_match_keys_sync_lua_and_clamshell_protection(self):
        mod = self._load_helper_module()
        raw = [
            {
                "id": 0,
                "name": "eDP-1",
                "description": "Sharp Corporation 0x15C3",
                "width": 1920,
                "height": 1200,
                "refreshRate": 120.0,
                "x": 3840,
                "y": 0,
                "scale": 1.25,
                "transform": 0,
                "disabled": False,
                "mirrorOf": "none",
                "availableModes": ["1920x1200@120.00Hz", "1920x1200@120.00Hz"],
            },
            {
                "id": 1,
                "name": "DP-1",
                "description": "Dell Inc. DELL U2412M YPPY091S1W7B",
                "width": 1920,
                "height": 1200,
                "refreshRate": 59.95,
                "x": 0,
                "y": 0,
                "scale": 1,
                "transform": 0,
                "disabled": False,
                "mirrorOf": "none",
                "availableModes": ["1920x1200@59.95Hz", "1920x1080@60.00Hz"],
            },
            {
                "id": 2,
                "name": "DP-2",
                "description": "Dell Inc. DELL U2412M YPPY091S1W1B",
                "width": 1920,
                "height": 1200,
                "refreshRate": 59.95,
                "x": 1920,
                "y": 0,
                "scale": 1,
                "transform": 0,
                "disabled": False,
                "mirrorOf": "none",
                "availableModes": ["1920x1200@59.95Hz"],
            },
            {
                "id": 9,
                "name": "FALLBACK",
                "description": "FALLBACK",
                "width": 1920,
                "height": 1080,
                "x": 0,
                "y": 0,
                "scale": 1,
                "disabled": False,
                "mirrorOf": "none",
            },
        ]

        items, profile_id = mod.resolve_monitor_match_keys(raw)
        self.assertEqual([it["name"] for it in items], ["eDP-1", "DP-2", "DP-1"])
        self.assertEqual(items[0]["matchKey"], "eDP-1")
        self.assertEqual(items[1]["matchKey"], "desc:Dell Inc. DELL U2412M YPPY091S1W1B")
        self.assertIn(" | ", profile_id)

        # Duplicate external description without unique serial falls back to connector name
        dup_raw = [
            {"name": "DP-3", "description": "Generic Monitor", "mirrorOf": "none"},
            {"name": "DP-4", "description": "Generic Monitor", "mirrorOf": "none"},
        ]
        dup_items, _ = mod.resolve_monitor_match_keys(dup_raw)
        self.assertEqual([it["matchKey"] for it in dup_items], ["DP-3", "DP-4"])

        # Migration of existing monitors.lua creates backup, updates GDK_SCALE, stays single-line, and is idempotent
        hypr_dir = os.path.join(self.home, ".config", "hypr")
        os.makedirs(hypr_dir, exist_ok=True)
        mon_lua = os.path.join(hypr_dir, "monitors.lua")
        legacy_lua = (
            'local omarchy_monitor_scale = "auto"\n'
            'hl.monitor({ output = "", mode = "preferred", position = "auto", scale = omarchy_monitor_scale })\n'
            'hl.monitor({ output = "DP-5", mode = "preferred", position = "auto", scale = 1.25 })\n'
            'local last_edp_pos = nil\n'
            'local function update_edp_position(gone_name)\n'
            '  hl.monitor({ output = "eDP-1", mode = "preferred", position = "0x0", scale = 1.25 })\n'
            'end\n'
            'hl.on("monitor.removed", function(monitor)\n'
            '  update_edp_position()\n'
            'end)\n'
            'local omarchy_gdk_scale = 2\n'
            'hl.env("GDK_SCALE", tostring(omarchy_gdk_scale))\n'
        )
        with open(mon_lua, "w", encoding="utf-8") as handle:
            handle.write(legacy_lua)

        rules = [
            {"name": "DP-1", "matchKey": "desc:Dell Inc. DELL U2412M YPPY091S1W7B", "enabled": True, "mode": "preferred", "x": 0, "y": 0, "scale": 1, "transform": 0},
            {"name": "DP-2", "matchKey": "desc:Dell Inc. DELL U2412M YPPY091S1W1B", "enabled": True, "mode": "preferred", "x": 1920, "y": 0, "scale": 1, "transform": 0},
            {"name": "eDP-1", "matchKey": "eDP-1", "enabled": True, "mode": "preferred", "x": 3840, "y": 0, "scale": 1.25, "transform": 0},
        ]
        changed = mod.sync_monitors_lua(mon_lua, rules, 1)
        self.assertTrue(changed)
        backups = glob.glob(mon_lua + ".bak-windaase-*")
        self.assertEqual(len(backups), 1)
        synced = self.read_text(mon_lua)
        self.assertIn(mod.MONITORS_BLOCK_BEGIN, synced)
        self.assertIn('hl.monitor({ output = "eDP-1", mode = "preferred", position = "3840x0", scale = 1.25 })', synced)
        self.assertIn('hl.monitor({ output = "desc:Dell Inc. DELL U2412M YPPY091S1W7B", mode = "preferred", position = "0x0", scale = 1 })', synced)
        self.assertIn("local omarchy_gdk_scale = 1", synced)
        self.assertNotIn("local last_edp_pos", synced)
        self.assertNotIn('output = "DP-5"', synced)
        # Idempotent second write returns False
        self.assertFalse(mod.sync_monitors_lua(mon_lua, rules, 1))
        # Enabled rules are always written before disabled rules so Hyprland never hits 0 monitors mid-reload
        disabled_first_rules = [
            {"name": "eDP-1", "matchKey": "eDP-1", "enabled": False, "mode": "preferred", "x": 0, "y": 0, "scale": 1.25, "transform": 0},
            {"name": "DP-1", "matchKey": "desc:Dell Inc. DELL U2412M YPPY091S1W7B", "enabled": True, "mode": "preferred", "x": 0, "y": 0, "scale": 1, "transform": 0},
        ]
        self.assertTrue(mod.sync_monitors_lua(mon_lua, disabled_first_rules, 1))
        ordered_text = self.read_text(mon_lua)
        self.assertLess(
            ordered_text.index('output = "desc:Dell Inc. DELL U2412M YPPY091S1W7B"'),
            ordered_text.index('output = "eDP-1", disabled = true'),
        )
        # Clean strip leaves user catch-all & GDK_SCALE intact
        self.assertTrue(mod.strip_monitors_lua_block(mon_lua))
        stripped = self.read_text(mon_lua)
        self.assertNotIn(mod.MONITORS_BLOCK_BEGIN, stripped)
        self.assertIn('output = ""', stripped)

    def test_monitor_preview_commit_revert_apply_and_validation(self):
        mod = self._load_helper_module()
        raw = [
            {
                "id": 0, "name": "eDP-1", "description": "Sharp 15C3",
                "width": 1920, "height": 1200, "refreshRate": 120.0,
                "x": 0, "y": 0, "scale": 1.25, "transform": 0,
                "disabled": False, "mirrorOf": "none",
                "availableModes": ["1920x1200@120.00Hz"],
            },
            {
                "id": 1, "name": "DP-1", "description": "Dell U2415 ABC",
                "width": 1920, "height": 1200, "refreshRate": 59.95,
                "x": 1536, "y": 0, "scale": 1, "transform": 0,
                "disabled": False, "mirrorOf": "none",
                "availableModes": ["1920x1200@59.95Hz"],
            },
        ]
        runtime_dir = os.path.join(self.home, ".run")
        eval_calls = []

        # Preview writes lock, sends enabled before disabled, and suppresses monitors-apply
        mod.monitors_preview_action(
            raw,
            {
                "monitors": [
                    {"name": "eDP-1", "matchKey": "eDP-1", "enabled": False, "mode": "preferred", "x": 0, "y": 0, "scale": 1.25, "transform": 0},
                    {"name": "DP-1", "matchKey": "desc:Dell U2415 ABC", "enabled": True, "mode": "preferred", "x": 0, "y": 0, "scale": 1, "transform": 1},
                ]
            },
            home_dir=self.home,
            runtime_dir=runtime_dir,
            lid_paths=[],
            hypr_eval=eval_calls.append,
        )
        self.assertTrue(os.path.exists(mod.monitors_preview_lock_path(runtime_dir=runtime_dir, home_dir=self.home)))
        self.assertIn('output = "DP-1", disabled = false', eval_calls[0])
        self.assertIn('output = "eDP-1", disabled = true', eval_calls[1])
        self.assertIn('pcall(require, "hypr.windaase")', eval_calls[-1])
        self.assertIn("rescue_offscreen_windows", eval_calls[-1])

        skip_calls = []
        skip_res = mod.monitors_apply_action(raw, home_dir=self.home, runtime_dir=runtime_dir, lid_paths=[], hypr_eval=skip_calls.append)
        self.assertEqual(skip_res.get("skipped"), "preview-active")
        self.assertEqual(skip_calls, [])

        # Revert restores original snapshot and clears lock
        rev_calls = []
        rev_res = mod.monitors_revert_action(raw_monitors=raw, home_dir=self.home, runtime_dir=runtime_dir, lid_paths=[], hypr_eval=rev_calls.append)
        self.assertTrue(rev_res.get("reverted"))
        self.assertFalse(os.path.exists(mod.monitors_preview_lock_path(runtime_dir=runtime_dir, home_dir=self.home)))
        self.assertGreaterEqual(len(rev_calls), 2)

        # Clamshell commit keeps eDP-1 off at runtime while preserving enabled=True open-lid rule in windaase-monitors.json
        lid_file = os.path.join(self.home, "lid-state")
        with open(lid_file, "w", encoding="utf-8") as handle:
            handle.write("state:      closed\n")
        commit_calls = []
        raw_closed = [dict(raw[0], disabled=True), dict(raw[1], x=0)]
        mod.monitors_commit_action(
            raw_closed,
            {
                "monitors": [
                    {"name": "eDP-1", "matchKey": "eDP-1", "enabled": False, "mode": "preferred", "x": 0, "y": 0, "scale": 1.25, "transform": 0},
                    {"name": "DP-1", "matchKey": "desc:Dell U2415 ABC", "enabled": True, "mode": "preferred", "x": 0, "y": 0, "scale": 1, "transform": 0},
                ]
            },
            home_dir=self.home,
            runtime_dir=runtime_dir,
            lid_paths=[lid_file],
            hypr_eval=commit_calls.append,
        )
        db = self.read_json(mod.monitors_profiles_path(home_dir=self.home))
        saved_edp = [m for m in next(iter(db["profiles"].values()))["monitors"] if m["name"] == "eDP-1"][0]
        self.assertTrue(saved_edp["enabled"])
        self.assertTrue(any('output = "eDP-1", disabled = true' in c for c in commit_calls))
        self.assertTrue(os.path.exists(os.path.join(self.omarchy_dir, ".windaase.lock")))

        # Auto-apply updates live Hyprland monitors without rewriting monitors.lua (avoids auto-reload storms)
        mon_lua_path = mod.monitors_lua_path(home_dir=self.home)
        before_text = self.read_text(mon_lua_path)
        before_mtime = os.stat(mon_lua_path).st_mtime_ns
        raw_shifted = [dict(raw[0], x=120), dict(raw[1], x=1999)]
        apply_calls = []
        apply_res = mod.monitors_apply_action(
            raw_shifted,
            home_dir=self.home,
            runtime_dir=runtime_dir,
            lid_paths=[],
            hypr_eval=apply_calls.append,
        )
        self.assertTrue(apply_res.get("applied"))
        self.assertGreaterEqual(len(apply_calls), 1)
        self.assertEqual(self.read_text(mon_lua_path), before_text)
        self.assertEqual(os.stat(mon_lua_path).st_mtime_ns, before_mtime)

        # Apply recovery when unplugging dock leaves all connected displays disabled
        solo_disabled = [dict(raw[0], disabled=True)]
        rec_calls = []
        rec_res = mod.monitors_apply_action(solo_disabled, home_dir=self.home, runtime_dir=runtime_dir, lid_paths=[lid_file], hypr_eval=rec_calls.append)
        self.assertTrue(rec_res.get("recovered"))
        self.assertTrue(any('output = "eDP-1", disabled = false' in c for c in rec_calls))
        self.assertIn('pcall(require, "hypr.windaase")', rec_calls[-1])

        # Injection / unsafe input validation
        with self.assertRaises(ValueError):
            mod.validate_connector_name('eDP-1"; os.execute("id")')
        with self.assertRaises(ValueError):
            mod.validate_monitor_mode('1920x1080";bad')
        self.assertEqual(mod.safe_desc_selector('Dell"; os.execute("pwn")'), "")

    def test_uninstall_sh_removes_staging_dir_and_runtime_state_files(self):
        st = self._setup_fake_install_state('o.bind("SUPER + Return", "Term", { term = "foot" })\n')
        install_tmp_dir = os.path.join(self.omarchy_dir, ".windaase-install")
        os.makedirs(os.path.join(install_tmp_dir, "riisager.windaase.staging.123"), exist_ok=True)
        runtime_files = [
            os.path.join(self.runtime_dir, "omarchy-windaase-snap.json"),
            os.path.join(self.runtime_dir, "omarchy-windaase-alttab.json"),
            os.path.join(self.runtime_dir, "omarchy-windaase-monitor-preview.json"),
            os.path.join(self.runtime_dir, "omarchy-windaase-dim.json"),
            os.path.join(self.cache_dir, "omarchy-windaase-snap.json"),
            os.path.join(self.cache_dir, "omarchy-windaase-alttab.json"),
            os.path.join(self.cache_dir, "omarchy-windaase-monitor-preview.json"),
            os.path.join(self.cache_dir, "omarchy-windaase-dim.json"),
        ]
        for path in runtime_files:
            with open(path, "w", encoding="utf-8") as handle:
                handle.write('{"open":false}\n')

        res = subprocess.run(["bash", UNINSTALL_SH], env=st["env"], capture_output=True, text=True, check=False)
        self.assertEqual(res.returncode, 0, res.stderr + res.stdout)
        self.assertFalse(os.path.exists(install_tmp_dir))
        for path in runtime_files:
            self.assertFalse(os.path.exists(path), f"Expected {path} to be removed")

    def test_floating_only_hypr_set_and_enforce_workspace_layouts(self):
        layouts_dir = os.path.join(self.state_home, "omarchy", "workspace-layouts")
        os.makedirs(layouts_dir, exist_ok=True)
        default_lua = os.path.join(layouts_dir, "default.lua")
        ws21 = os.path.join(layouts_dir, "21.lua")
        ws22 = os.path.join(layouts_dir, "22.lua")
        ws23 = os.path.join(layouts_dir, "23.lua")

        with open(default_lua, "w", encoding="utf-8") as handle:
            handle.write('o.workspace_mode({ default = "dwindle" })\n')
        with open(ws21, "w", encoding="utf-8") as handle:
            handle.write('o.workspace_mode({ workspace = "21", mode = "scrolling" })\n')
        with open(ws22, "w", encoding="utf-8") as handle:
            handle.write('o.workspace_mode({ workspace = "22", mode = "floating" })\n')
        with open(ws23, "w", encoding="utf-8") as handle:
            handle.write('o.workspace_mode({ workspace = "23", mode = "dwindle" })\n')

        # --no-reload persists config without mutating existing workspace overrides
        res = self.run_helper("hypr-set", "floating_only", "true", "--no-reload")
        self.assertEqual(res.returncode, 0, res.stderr)
        cfg_path = os.path.join(self.omarchy_dir, "windaase.json")
        self.assertTrue(self.read_json(cfg_path).get("floating_only"))
        self.assertTrue(os.path.exists(ws21))

        # Targeting workspace 21 updates default.lua, removes non-floating 21.lua, preserves 22.lua & 23.lua
        res = self.run_helper("enforce-floating-workspace", "21")
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(self.read_text(default_lua), 'o.workspace_mode({ default = "floating" })\n')
        self.assertFalse(os.path.exists(ws21))
        self.assertTrue(os.path.exists(ws22))
        self.assertTrue(os.path.exists(ws23))

        # No-arg enforce cleans remaining non-floating workspace overrides while keeping floating ones
        res = self.run_helper("enforce-floating-workspace", "--no-toast")
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertFalse(os.path.exists(ws23))
        self.assertTrue(os.path.exists(ws22))

        # Invalid workspace IDs and unknown flags are rejected
        self.assertNotEqual(self.run_helper("enforce-floating-workspace", "../evil").returncode, 0)
        self.assertNotEqual(self.run_helper("enforce-floating-workspace", "0").returncode, 0)
        self.assertNotEqual(self.run_helper("enforce-floating-workspace", "--bogus").returncode, 0)

        # Full hypr-set floating_only true (without --no-reload) also cleans non-floating overrides
        stub_dir = self._make_stub_bin()
        with open(default_lua, "w", encoding="utf-8") as handle:
            handle.write('o.workspace_mode({ default = "dwindle" })\n')
        with open(ws21, "w", encoding="utf-8") as handle:
            handle.write('o.workspace_mode({ workspace = "21", mode = "dwindle" })\n')
        env = self.env.copy()
        env["PATH"] = f"{stub_dir}:{env['PATH']}"
        res = subprocess.run(
            [sys.executable, SCRIPT_PATH, "hypr-set", "floating_only", "true"],
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertTrue(self.read_json(cfg_path).get("floating_only"))
        self.assertEqual(self.read_text(default_lua), 'o.workspace_mode({ default = "floating" })\n')
        self.assertFalse(os.path.exists(ws21))
        self.assertTrue(os.path.exists(ws22))

    def test_reset_floating_default_and_uninstall_restore_stock(self):
        st = self._setup_fake_install_state('o.bind("SUPER + Return", "Term", { term = "foot" })\n')
        layouts_dir = os.path.join(self.state_home, "omarchy", "workspace-layouts")
        os.makedirs(layouts_dir, exist_ok=True)
        default_lua = os.path.join(layouts_dir, "default.lua")

        # Direct reset-floating-default restores dwindle when floating is set
        with open(default_lua, "w", encoding="utf-8") as handle:
            handle.write('o.workspace_mode({ default = "floating" })\n')
        res = self.run_helper("reset-floating-default")
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(self.read_text(default_lua), 'o.workspace_mode({ default = "dwindle" })\n')

        # Non-floating custom default (e.g. scrolling) is left untouched
        with open(default_lua, "w", encoding="utf-8") as handle:
            handle.write('o.workspace_mode({ default = "scrolling" })\n')
        res = self.run_helper("reset-floating-default")
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(self.read_text(default_lua), 'o.workspace_mode({ default = "scrolling" })\n')

        # uninstall.sh --restore-stock resets floating default back to dwindle
        with open(default_lua, "w", encoding="utf-8") as handle:
            handle.write('o.workspace_mode({ default = "floating" })\n')
        res = subprocess.run(
            ["bash", UNINSTALL_SH, "--restore-stock"],
            env=st["env"],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res.returncode, 0, res.stderr + res.stdout)
        self.assertEqual(self.read_text(default_lua), 'o.workspace_mode({ default = "dwindle" })\n')

    def test_offline_uninstall_restore_stock_cleans_shell_json_and_resets_clock(self):
        st = self._setup_fake_install_state('o.bind("SUPER + Return", "Term", { term = "foot" })\n')
        shell_json_path = os.path.join(self.omarchy_dir, "shell.json")
        with open(shell_json_path, "w", encoding="utf-8") as handle:
            json.dump(
                {
                    "bar": {
                        "position": "bottom",
                        "layout": {
                            "left": [
                                {"id": "omarchy.workspaces"},
                                {"id": "riisager.windaase", "uncombine": ["google-chrome"]},
                            ],
                            "right": [
                                {"id": "omarchy.clock", "format": "HH:mm\ndd-MM-yyyy"},
                            ],
                        },
                    },
                    "disabledPlugins": ["omarchy.dock", "riisager.windaase"],
                    "plugins": [{"id": "riisager.windaase"}],
                },
                handle,
            )

        # Offline uninstall (no omarchy / omarchy-shell on isolated PATH)
        isolated_bin = os.path.join(self.home, "empty-bin")
        os.makedirs(isolated_bin, exist_ok=True)
        env = self.env.copy()
        env["PATH"] = f"{isolated_bin}:/usr/bin:/bin"

        res = subprocess.run(
            ["bash", UNINSTALL_SH, "--restore-stock"],
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res.returncode, 0, res.stderr + res.stdout)

        cfg = self.read_json(shell_json_path)
        self.assertEqual(cfg["bar"]["position"], "top")
        self.assertEqual([e["id"] for e in cfg["bar"]["layout"]["left"]], ["omarchy.workspaces"])
        self.assertEqual(cfg["bar"]["layout"]["right"][0]["format"], "dddd HH:mm")
        self.assertEqual(cfg["disabledPlugins"], [])
        self.assertEqual(cfg["plugins"], [])

        # Custom user clock format must not be overwritten by --restore-stock
        with open(shell_json_path, "w", encoding="utf-8") as handle:
            json.dump(
                {
                    "bar": {
                        "position": "bottom",
                        "layout": {"right": [{"id": "omarchy.clock", "format": "HH:mm:ss"}]},
                    },
                    "disabledPlugins": ["omarchy.dock"],
                },
                handle,
            )
        res2 = self.run_helper("uninstall-shell-cleanup", "--restore-stock")
        self.assertEqual(res2.returncode, 0, res2.stderr)
        cfg2 = self.read_json(shell_json_path)
        self.assertEqual(cfg2["bar"]["layout"]["right"][0]["format"], "HH:mm:ss")
        self.assertEqual(cfg2["bar"]["position"], "top")

    def test_shell_only_then_in_place_companion_then_self_uninstall_and_no_dup_baks(self):
        stub_dir = self._make_stub_bin()
        hypr_dir = os.path.join(self.home, ".config", "hypr")
        os.makedirs(hypr_dir, exist_ok=True)
        hyprland_lua = os.path.join(hypr_dir, "hyprland.lua")
        with open(hyprland_lua, "w", encoding="utf-8") as handle:
            handle.write("-- Start\n")

        env = self.env.copy()
        env["PATH"] = f"{stub_dir}:{env['PATH']}"
        env["XDG_STATE_HOME"] = os.path.join(self.home, ".local", "state")

        # 1. --shell-only + repeat --bar-height 40 must not create duplicate unchanged TOML backups
        res1 = subprocess.run(
            ["bash", INSTALL_SH, "--shell-only", "--bar-height", "40"],
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res1.returncode, 0, res1.stderr + res1.stdout)
        res2 = subprocess.run(
            ["bash", INSTALL_SH, "--shell-only", "--bar-height", "40"],
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res2.returncode, 0, res2.stderr + res2.stdout)
        self.assertEqual(glob.glob(os.path.join(self.omarchy_dir, "shell.toml.bak-*")), [])

        plugin_dest = os.path.join(self.omarchy_dir, "plugins", "riisager.windaase")
        self.assertTrue(os.path.isfile(os.path.join(plugin_dest, "install.sh")))
        self.assertTrue(os.path.isfile(os.path.join(plugin_dest, "uninstall.sh")))
        self.assertTrue(os.path.isfile(os.path.join(plugin_dest, "hypr", "windaase.lua")))

        # 2. Add Hyprland companion directly from PLUGIN_DEST (as after deleting git clone)
        res_comp = subprocess.run(
            ["bash", os.path.join(plugin_dest, "install.sh")],
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res_comp.returncode, 0, res_comp.stderr + res_comp.stdout)
        self.assertTrue(os.path.exists(os.path.join(hypr_dir, "windaase.lua")))
        self.assertIn('require("hypr.windaase").setup()', self.read_text(hyprland_lua))

        # 3. Uninstall directly via ${PLUGIN_DEST}/uninstall.sh (self-deletion test)
        res_un = subprocess.run(
            ["bash", os.path.join(plugin_dest, "uninstall.sh"), "--restore-stock"],
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res_un.returncode, 0, res_un.stderr + res_un.stdout)
        self.assertFalse(os.path.exists(plugin_dest))
        self.assertFalse(os.path.exists(os.path.join(hypr_dir, "windaase.lua")))
        self.assertFalse(os.path.exists(os.path.join(hypr_dir, "windaase")))
        self.assertFalse(os.path.exists(os.path.join(self.omarchy_dir, ".windaase.lock")))
        self.assertFalse(os.path.exists(os.path.join(self.omarchy_dir, "shell.toml")))

    def test_install_disables_stock_dock_default_offline_and_keep_dock(self):
        stub_dir = self._make_stub_bin()
        hypr_dir = os.path.join(self.home, ".config", "hypr")
        os.makedirs(hypr_dir, exist_ok=True)
        with open(os.path.join(hypr_dir, "hyprland.lua"), "w", encoding="utf-8") as handle:
            handle.write("-- Clean start\n")

        log_path = os.path.join(self.home, "omarchy-calls.log")
        fail_disable_stub = os.path.join(stub_dir, "omarchy")
        with open(fail_disable_stub, "w", encoding="utf-8") as handle:
            handle.write(
                "#!/bin/bash\n"
                f'printf "%s\\n" "$*" >> "{log_path}"\n'
                'if [[ "${1:-} ${2:-}" == "plugin validate" ]]; then\n'
                '  [[ -f "${3:-}/manifest.json" ]] || exit 1\n'
                "fi\n"
                'if [[ "${1:-} ${2:-} ${3:-}" == "plugin disable omarchy.dock" ]]; then\n'
                "  exit 1\n"
                "fi\n"
                "exit 0\n"
            )
        os.chmod(fail_disable_stub, 0o755)

        env = self.env.copy()
        env["PATH"] = f"{stub_dir}:{env['PATH']}"
        env["XDG_STATE_HOME"] = os.path.join(self.home, ".local", "state")

        # 1. Default install with no shell.json and failing CLI falls back cleanly without duplicating
        res1 = subprocess.run(["bash", INSTALL_SH], env=env, capture_output=True, text=True, check=False)
        self.assertEqual(res1.returncode, 0, res1.stderr + res1.stdout)
        shell_json_path = os.path.join(self.omarchy_dir, "shell.json")
        self.assertEqual(self.read_json(shell_json_path).get("disabledPlugins"), ["omarchy.dock"])

        res2 = subprocess.run(["bash", INSTALL_SH], env=env, capture_output=True, text=True, check=False)
        self.assertEqual(res2.returncode, 0, res2.stderr + res2.stdout)
        self.assertEqual(self.read_json(shell_json_path).get("disabledPlugins"), ["omarchy.dock"])

        # 2. --keep-dock leaves omarchy.dock enabled
        with open(shell_json_path, "w", encoding="utf-8") as handle:
            json.dump({"disabledPlugins": []}, handle)
        res3 = subprocess.run(
            ["bash", INSTALL_SH, "--shell-only", "--keep-dock"],
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res3.returncode, 0, res3.stderr + res3.stdout)
        self.assertEqual(self.read_json(shell_json_path).get("disabledPlugins"), [])

        # 3. Enabling floating_only without --no-reload also ensures stock dock fallback disable
        res_hypr = subprocess.run(
            [sys.executable, SCRIPT_PATH, "hypr-set", "floating_only", "true"],
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res_hypr.returncode, 0, res_hypr.stderr + res_hypr.stdout)
        self.assertEqual(self.read_json(shell_json_path).get("disabledPlugins"), ["omarchy.dock"])

        # 4. Live omarchy CLI path invokes `plugin disable omarchy.dock`
        with open(log_path, "w", encoding="utf-8") as handle:
            handle.write("")
        with open(fail_disable_stub, "w", encoding="utf-8") as handle:
            handle.write(
                "#!/bin/bash\n"
                f'printf "%s\\n" "$*" >> "{log_path}"\n'
                'if [[ "${1:-} ${2:-}" == "plugin validate" ]]; then\n'
                '  [[ -f "${3:-}/manifest.json" ]] || exit 1\n'
                "fi\n"
                "exit 0\n"
            )
        os.chmod(fail_disable_stub, 0o755)
        res4 = subprocess.run(["bash", INSTALL_SH], env=env, capture_output=True, text=True, check=False)
        self.assertEqual(res4.returncode, 0, res4.stderr + res4.stdout)
        self.assertIn("plugin disable omarchy.dock", self.read_text(log_path))

    def test_border_color_cli_persists_live_keywords_and_theme_reset(self):
        stub_dir = self._make_stub_bin()
        hypr_log = os.path.join(self.home, "hyprctl-calls.log")
        hyprctl_stub = os.path.join(stub_dir, "hyprctl")
        with open(hyprctl_stub, "w", encoding="utf-8") as handle:
            handle.write(f'#!/bin/bash\nprintf "%s\\n" "$*" >> "{hypr_log}"\nexit 0\n')
        os.chmod(hyprctl_stub, 0o755)

        env = self.env.copy()
        env["PATH"] = f"{stub_dir}:{env['PATH']}"
        env["HYPRLAND_INSTANCE_SIGNATURE"] = "test-sig"

        def run_border(*args, custom_env=None):
            return subprocess.run(
                [sys.executable, SCRIPT_PATH, "border-color", *args],
                env=custom_env or env,
                capture_output=True,
                text=True,
                check=False,
            )

        cfg_path = os.path.join(self.omarchy_dir, "windaase.json")
        res = run_border("#22C55E")
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(self.read_json(cfg_path).get("active_border_color"), "#22c55e")
        calls = self.read_text(hypr_log).splitlines()
        self.assertTrue(
            any(c.startswith("eval ") and 'active_border = "rgb(22c55e)"' in c and 'border_active = "rgb(22c55e)"' in c for c in calls)
        )

        with open(hypr_log, "w", encoding="utf-8") as handle:
            handle.write("")
        res_grad = run_border("#F97316 #EC4899 135deg")
        self.assertEqual(res_grad.returncode, 0, res_grad.stderr)
        self.assertEqual(self.read_json(cfg_path).get("active_border_color"), "#f97316 #ec4899 135deg")
        grad_calls = self.read_text(hypr_log).splitlines()
        self.assertTrue(
            any(
                c.startswith("eval ")
                and 'colors = { "rgb(f97316)", "rgb(ec4899)" }' in c
                and "angle = 135" in c
                for c in grad_calls
            )
        )

        with open(hypr_log, "w", encoding="utf-8") as handle:
            handle.write("")
        res_off = run_border("none")
        self.assertEqual(res_off.returncode, 0, res_off.stderr)
        self.assertEqual(self.read_json(cfg_path).get("active_border_color"), "none")
        off_calls = self.read_text(hypr_log).splitlines()
        self.assertTrue(
            any(c.startswith("eval ") and 'active_border = "rgba(00000000)"' in c and 'border_active = "rgba(00000000)"' in c for c in off_calls)
        )

        with open(hypr_log, "w", encoding="utf-8") as handle:
            handle.write("")
        res_theme = run_border("theme")
        self.assertEqual(res_theme.returncode, 0, res_theme.stderr)
        self.assertNotIn("active_border_color", self.read_json(cfg_path))
        self.assertIn("reload", self.read_text(hypr_log).splitlines())

        # Offline / unset HYPRLAND_INSTANCE_SIGNATURE falls back to --instance 0
        env_offline = env.copy()
        env_offline.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
        with open(hypr_log, "w", encoding="utf-8") as handle:
            handle.write("")
        self.assertEqual(run_border("#22C55E", custom_env=env_offline).returncode, 0)
        self.assertEqual(run_border("theme", custom_env=env_offline).returncode, 0)
        offline_calls = self.read_text(hypr_log).splitlines()
        self.assertTrue(any(c.startswith("--instance 0 eval ") and 'active_border = "rgb(22c55e)"' in c for c in offline_calls))
        self.assertIn("--instance 0 reload", offline_calls)

        for bad in ("red", "#123", "#gggggg", "#112233 45deg", "#112233 #445566 400deg", "#111111 #222222 #333333 #444444 #555555"):
            self.assertNotEqual(run_border(bad).returncode, 0)

    def test_idle_dim_minutes_and_brightness_lifecycle(self):
        cfg_path = os.path.join(self.omarchy_dir, "windaase.json")
        res = self.run_helper("idle-dim-minutes", "5")
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(self.read_json(cfg_path).get("idle_dim_minutes"), 5)

        res_off = self.run_helper("idle-dim-minutes", "0")
        self.assertEqual(res_off.returncode, 0, res_off.stderr)
        self.assertNotIn("idle_dim_minutes", self.read_json(cfg_path))

        for bad in ("-1", "61", "abc", "5.5"):
            self.assertNotEqual(self.run_helper("idle-dim-minutes", bad).returncode, 0)

        mod = self._load_helper_module()
        self.assertEqual(mod.compute_dim_target(1000, 1000), 150)
        self.assertEqual(mod.compute_dim_target(500, 1000), 150)
        self.assertEqual(mod.compute_dim_target(200, 1000), 100)
        self.assertEqual(mod.compute_dim_target(100, 1000), 50)
        self.assertIsNone(mod.compute_dim_target(50, 1000))
        self.assertIsNone(mod.compute_dim_target(0, 1000))
        self.assertIsNone(mod.compute_dim_target(1, 10))
        self.assertEqual(mod.parse_brightnessctl_machine("intel_backlight,backlight,120000,62%,192000\n"), (120000, 192000))

        stub_dir = self._make_stub_bin()
        level_file = os.path.join(self.home, "mock_backlight_level")
        with open(level_file, "w", encoding="utf-8") as handle:
            handle.write("192000\n")

        hw_disp = os.path.join(stub_dir, "omarchy-hw-display")
        with open(hw_disp, "w", encoding="utf-8") as handle:
            handle.write("#!/bin/bash\nprintf 'intel_backlight\\n'\n")
        os.chmod(hw_disp, 0o755)

        bctl = os.path.join(stub_dir, "brightnessctl")
        with open(bctl, "w", encoding="utf-8") as handle:
            handle.write(
                f"#!/bin/bash\n"
                f'if [[ "$*" == *" -m"* ]]; then\n'
                f'  curr=$(cat "{level_file}")\n'
                f'  printf "intel_backlight,backlight,%s,62%%,192000\\n" "$curr"\n'
                f'elif [[ "${{3:-}}" == "set" ]]; then\n'
                f'  printf "%s\\n" "$4" > "{level_file}"\n'
                f"fi\n"
            )
        os.chmod(bctl, 0o755)

        env = self.env.copy()
        env["PATH"] = f"{stub_dir}:{env['PATH']}"

        def run_dim(action):
            return subprocess.run(
                [sys.executable, SCRIPT_PATH, "idle-dim", action],
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )

        # Stay Awake skips dimming cleanly
        stay_awake = os.path.join(self.state_home, "omarchy", "indicators", "stay-awake")
        os.makedirs(os.path.dirname(stay_awake), exist_ok=True)
        with open(stay_awake, "w", encoding="utf-8") as handle:
            handle.write("")
        res_sa = run_dim("dim")
        self.assertEqual(res_sa.returncode, 0, res_sa.stderr)
        self.assertEqual(json.loads(res_sa.stdout).get("status"), "stay-awake")
        self.assertEqual(self.read_text(level_file).strip(), "192000")
        os.unlink(stay_awake)

        # Normal dim, double-dim guard, and restore
        res_d1 = run_dim("dim")
        self.assertEqual(res_d1.returncode, 0, res_d1.stderr)
        p1 = json.loads(res_d1.stdout)
        self.assertEqual(p1.get("status"), "dimmed")
        self.assertEqual(p1.get("saved"), 192000)
        self.assertEqual(p1.get("dimmed"), 28800)
        self.assertEqual(self.read_text(level_file).strip(), "28800")

        res_d2 = run_dim("dim")
        self.assertEqual(res_d2.returncode, 0, res_d2.stderr)
        self.assertEqual(json.loads(res_d2.stdout).get("status"), "already-dimmed")
        self.assertEqual(self.read_text(level_file).strip(), "28800")

        res_st = run_dim("status")
        self.assertEqual(res_st.returncode, 0, res_st.stderr)
        st_payload = json.loads(res_st.stdout)
        self.assertTrue(st_payload.get("supported"))
        self.assertTrue(st_payload.get("dimmed"))
        self.assertEqual(st_payload.get("saved"), 192000)

        res_r1 = run_dim("restore")
        self.assertEqual(res_r1.returncode, 0, res_r1.stderr)
        self.assertEqual(json.loads(res_r1.stdout).get("status"), "restored")
        self.assertEqual(self.read_text(level_file).strip(), "192000")

        # Manual brightness raise during dim is preserved on restore
        with open(level_file, "w", encoding="utf-8") as handle:
            handle.write("100000\n")
        self.assertEqual(json.loads(run_dim("dim").stdout).get("status"), "dimmed")
        with open(level_file, "w", encoding="utf-8") as handle:
            handle.write("150000\n")
        res_kept = run_dim("restore")
        self.assertEqual(json.loads(res_kept.stdout).get("status"), "kept")
        self.assertEqual(self.read_text(level_file).strip(), "150000")

        # Unsupported desktop (no backlight device) degrades cleanly
        empty_bl = os.path.join(self.home, "empty_backlight")
        os.makedirs(empty_bl, exist_ok=True)
        with open(hw_disp, "w", encoding="utf-8") as handle:
            handle.write("#!/bin/bash\nexit 1\n")
        env_desk = env.copy()
        env_desk["OMARCHY_BACKLIGHT_PATH"] = empty_bl
        res_desk = subprocess.run(
            [sys.executable, SCRIPT_PATH, "idle-dim", "dim"],
            env=env_desk,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res_desk.returncode, 0, res_desk.stderr)
        self.assertEqual(json.loads(res_desk.stdout).get("status"), "unsupported")

        # Symlinked windaase.json must be refused across hypr-set, border-color, and idle-dim-minutes
        victim = os.path.join(self.home, "victim.json")
        with open(victim, "w", encoding="utf-8") as handle:
            handle.write('{"keep":true}\n')
        os.unlink(cfg_path)
        os.symlink(victim, cfg_path)
        for bad_args in (
            ("hypr-set", "aero_snap", "false", "--no-reload"),
            ("border-color", "#ff0000", "--no-reload"),
            ("idle-dim-minutes", "5"),
        ):
            self.assertNotEqual(self.run_helper(*bad_args).returncode, 0)
            self.assertEqual(self.read_text(victim), '{"keep":true}\n')

    def test_file_chooser_portal_config_lifecycle_and_safety(self):
        from configlib import portal_cfg

        # Direct tests for full portals.conf(5) precedence and multi-desktop resolution
        fake_cfg_home = os.path.join(self.home, "cfg-home")
        fake_cfg_dir = os.path.join(self.home, "cfg-dir")
        fake_etc = os.path.join(self.home, "fake-etc")
        fake_data_home = os.path.join(self.home, "data-home")
        fake_data_dir = os.path.join(self.home, "data-dir")
        fake_share = os.path.join(self.home, "fake-share")

        cands = list(
            portal_cfg.effective_portal_candidates(
                config_home=fake_cfg_home,
                config_dirs=[fake_cfg_dir],
                sysconf_dir=fake_etc,
                data_home=fake_data_home,
                data_dirs=[fake_data_dir],
                sysdata_dir=fake_share,
                desktops=["Budgie", "GNOME"],
            )
        )
        expected_bases = [fake_cfg_home, fake_cfg_dir, fake_etc, fake_data_home, fake_data_dir, fake_share]
        expected_cands = [
            os.path.join(base, "xdg-desktop-portal", fname)
            for base in expected_bases
            for fname in ("budgie-portals.conf", "gnome-portals.conf", "portals.conf")
        ]
        self.assertEqual(cands, expected_cands)

        # sysconf_dir (/etc) wins over XDG_DATA_HOME even when XDG_CONFIG_DIRS is explicitly set
        def _write_conf(base, fname, text):
            p = os.path.join(base, "xdg-desktop-portal", fname)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "w", encoding="utf-8") as handle:
                handle.write(text)
            return p

        _write_conf(fake_share, "hyprland-portals.conf", "[preferred]\ndefault=share\n")
        _write_conf(fake_data_dir, "hyprland-portals.conf", "[preferred]\ndefault=datadir\n")
        data_home_conf = _write_conf(fake_data_home, "hyprland-portals.conf", "[preferred]\ndefault=datahome\n")
        etc_conf = _write_conf(fake_etc, "hyprland-portals.conf", "[preferred]\ndefault=sysconf\n")

        self.assertEqual(
            portal_cfg.read_effective_portal_config(
                config_home=fake_cfg_home,
                config_dirs=[fake_cfg_dir],
                sysconf_dir=fake_etc,
                data_home=fake_data_home,
                data_dirs=[fake_data_dir],
                sysdata_dir=fake_share,
                desktops=["hyprland"],
            ),
            "[preferred]\ndefault=sysconf\n",
        )
        os.unlink(etc_conf)

        # XDG_DATA_HOME wins over XDG_DATA_DIRS and sysdata_dir (/usr/share)
        self.assertEqual(
            portal_cfg.read_effective_portal_config(
                config_home=fake_cfg_home,
                config_dirs=[fake_cfg_dir],
                sysconf_dir=fake_etc,
                data_home=fake_data_home,
                data_dirs=[fake_data_dir],
                sysdata_dir=fake_share,
                desktops=["hyprland"],
            ),
            "[preferred]\ndefault=datahome\n",
        )
        os.unlink(data_home_conf)

        # Empty input must NOT fabricate default= or Secret=
        minimal = portal_cfg.set_file_chooser_content("", "gtk")
        self.assertEqual(minimal, "[preferred]\norg.freedesktop.impl.portal.FileChooser=gtk\n")
        self.assertNotIn("default=", minimal)
        self.assertNotIn("Secret=", minimal)

        # Subprocess CLI tests
        data_home = os.path.join(self.home, "xdg-data-home")
        cfg_dirs = os.path.join(self.home, "xdg-cfg-dirs")
        env = self.env.copy()
        env.pop("XDG_CONFIG_HOME", None)
        env["XDG_DATA_HOME"] = data_home
        env["XDG_CONFIG_DIRS"] = cfg_dirs
        env["XDG_DATA_DIRS"] = os.path.join(self.home, "xdg-data-dirs")
        env["XDG_CURRENT_DESKTOP"] = "Hyprland"
        env["WINDASE_SKIP_PORTAL_RESTART"] = "1"

        def run_fc(*args, custom_env=None):
            return subprocess.run(
                [sys.executable, SCRIPT_PATH, "file-chooser", *args],
                env=custom_env or env,
                capture_output=True,
                text=True,
                check=False,
            )

        portal_conf = os.path.join(self.home, ".config", "xdg-desktop-portal", "hyprland-portals.conf")

        # XDG_DATA_HOME config is preserved on first write (beating XDG_DATA_DIRS and /usr/share)
        _write_conf(
            data_home,
            "hyprland-portals.conf",
            "[preferred]\ndefault=hyprland;kde\norg.freedesktop.impl.portal.Secret=kwallet\n",
        )
        self.assertEqual(run_fc("status").stdout.strip(), "gtk")
        res_folio = run_fc("folio", "--no-restart")
        self.assertEqual(res_folio.returncode, 0, res_folio.stderr)
        inherited_text = self.read_text(portal_conf)
        self.assertIn("default=hyprland;kde\n", inherited_text)
        self.assertIn("org.freedesktop.impl.portal.Secret=kwallet\n", inherited_text)
        self.assertIn("org.freedesktop.impl.portal.FileChooser=folio;gtk\n", inherited_text)
        self.assertEqual(run_fc("status").stdout.strip(), "folio")

        # XDG_CONFIG_DIRS beats XDG_DATA_HOME on first write
        os.unlink(portal_conf)
        _write_conf(
            cfg_dirs,
            "hyprland-portals.conf",
            "[preferred]\ndefault=hyprland;gtk\norg.freedesktop.impl.portal.Secret=oo7\n",
        )
        self.assertEqual(run_fc("gtk").returncode, 0)
        cfg_dirs_text = self.read_text(portal_conf)
        self.assertIn("org.freedesktop.impl.portal.Secret=oo7\n", cfg_dirs_text)
        self.assertIn("org.freedesktop.impl.portal.FileChooser=gtk\n", cfg_dirs_text)

        # User portals.conf beats XDG_CONFIG_DIRS when hyprland-portals.conf is absent
        os.unlink(portal_conf)
        user_generic_portal = os.path.join(self.home, ".config", "xdg-desktop-portal", "portals.conf")
        with open(user_generic_portal, "w", encoding="utf-8") as handle:
            handle.write("[preferred]\ndefault=wlr;gtk\norg.freedesktop.impl.portal.FileChooser=folio;gtk\n")
        self.assertEqual(run_fc("status").stdout.strip(), "folio")
        self.assertEqual(run_fc("gtk").returncode, 0)
        self.assertIn("default=wlr;gtk\n", self.read_text(portal_conf))
        self.assertIn("org.freedesktop.impl.portal.FileChooser=gtk\n", self.read_text(portal_conf))
        os.unlink(user_generic_portal)

        # Preserves comments, other sections, and deduplicates duplicate FileChooser lines
        with open(portal_conf, "w", encoding="utf-8") as handle:
            handle.write(
                "# user comment\n"
                "[preferred]\n"
                "default=hyprland;gtk\n"
                "org.freedesktop.impl.portal.FileChooser=folio;gtk\n"
                "org.freedesktop.impl.portal.FileChooser=gtk\n"
                "org.freedesktop.impl.portal.Secret=gnome-keyring\n"
                "\n"
                "[custom]\n"
                "foo=bar\n"
            )
        self.assertEqual(run_fc("gtk").returncode, 0)
        updated = self.read_text(portal_conf)
        self.assertIn("# user comment\n", updated)
        self.assertIn("[custom]\nfoo=bar\n", updated)
        self.assertEqual(updated.count("org.freedesktop.impl.portal.FileChooser="), 1)
        self.assertIn("org.freedesktop.impl.portal.FileChooser=gtk\n", updated)

        # Inserts into existing [preferred] without FileChooser= and detects custom backends
        with open(portal_conf, "w", encoding="utf-8") as handle:
            handle.write("[preferred]\ndefault=hyprland;gtk\n")
        self.assertEqual(run_fc("folio").returncode, 0)
        self.assertEqual(
            self.read_text(portal_conf),
            "[preferred]\norg.freedesktop.impl.portal.FileChooser=folio;gtk\ndefault=hyprland;gtk\n",
        )

        with open(portal_conf, "w", encoding="utf-8") as handle:
            handle.write("[preferred]\norg.freedesktop.impl.portal.FileChooser=kde;gtk\n")
        self.assertEqual(run_fc("status").stdout.strip(), "custom")

        # Respects XDG_CONFIG_HOME
        custom_xdg = os.path.join(self.home, "xdg-custom")
        env_xdg = env.copy()
        env_xdg["XDG_CONFIG_HOME"] = custom_xdg
        self.assertEqual(run_fc("folio", custom_env=env_xdg).returncode, 0)
        self.assertEqual(run_fc("status", custom_env=env_xdg).stdout.strip(), "folio")
        self.assertTrue(os.path.isfile(os.path.join(custom_xdg, "xdg-desktop-portal", "hyprland-portals.conf")))

        # Invalid arguments fail cleanly
        self.assertNotEqual(run_fc("kde").returncode, 0)
        self.assertNotEqual(run_fc().returncode, 0)
        self.assertNotEqual(run_fc("gtk", "folio").returncode, 0)

        # Symlink target must be refused
        victim = os.path.join(self.home, "victim.conf")
        with open(victim, "w", encoding="utf-8") as handle:
            handle.write("[preferred]\nkeep=yes\n")
        os.unlink(portal_conf)
        os.symlink(victim, portal_conf)
        self.assertNotEqual(run_fc("gtk").returncode, 0)
        self.assertEqual(self.read_text(victim), "[preferred]\nkeep=yes\n")

    def test_nightlight_persistence_status_restore_and_safety(self):
        env = self.env.copy()
        env["WINDASE_SKIP_HYPRSUNSET"] = "1"
        cfg_path = os.path.join(self.omarchy_dir, "windaase.json")
        marker_path = os.path.join(self.runtime_dir, "omarchy-windaase-nightlight-applied")

        def run_nl(*args, custom_env=None):
            return subprocess.run(
                [sys.executable, SCRIPT_PATH, "nightlight", *args],
                env=custom_env or env,
                capture_output=True,
                text=True,
                check=False,
            )

        # Persist active temperature and gamma
        res_set = run_nl("set", "2800", "80", "--no-apply")
        self.assertEqual(res_set.returncode, 0, res_set.stderr)
        data = self.read_json(cfg_path)
        self.assertEqual(data.get("nightlight_temp"), 2800)
        self.assertEqual(data.get("nightlight_gamma"), 80)
        self.assertTrue(os.path.isfile(marker_path))

        # Clamp low temperature to 1800K; off/6500 resets temp=0 and gamma=100
        self.assertEqual(run_nl("set", "1200", "70", "--no-apply").returncode, 0)
        self.assertEqual(self.read_json(cfg_path).get("nightlight_temp"), 1800)
        self.assertEqual(self.read_json(cfg_path).get("nightlight_gamma"), 70)

        self.assertEqual(run_nl("set", "off", "70", "--no-apply").returncode, 0)
        self.assertEqual(self.read_json(cfg_path).get("nightlight_temp"), 0)
        self.assertEqual(self.read_json(cfg_path).get("nightlight_gamma"), 100)

        self.assertEqual(run_nl("set", "6500", "--no-apply").returncode, 0)
        self.assertEqual(self.read_json(cfg_path).get("nightlight_temp"), 0)
        self.assertEqual(self.read_json(cfg_path).get("nightlight_gamma"), 100)

        # Validation failures
        for bad in (("set", "-1"), ("set", "2800", "40"), ("set", "2800", "110"), ("set", "abc"), ("bogus",)):
            self.assertNotEqual(run_nl(*bad).returncode, 0)

        # Status probe with mocked hyprctl binary on PATH
        bin_dir = os.path.join(self.home, "bin")
        os.makedirs(bin_dir, exist_ok=True)
        hyprctl_mock = os.path.join(bin_dir, "hyprctl")
        state_file = os.path.join(self.home, "hyprsunset_mock.json")
        with open(state_file, "w", encoding="utf-8") as handle:
            json.dump({"rc": 0, "temp": 2800, "gamma": 80, "calls": []}, handle)
        with open(hyprctl_mock, "w", encoding="utf-8") as handle:
            handle.write(
                "#!/usr/bin/env python3\n"
                "import json, os, sys\n"
                f"sf = {state_file!r}\n"
                "st = json.load(open(sf))\n"
                "st['calls'].append(sys.argv[1:])\n"
                "if len(sys.argv) == 3 and sys.argv[1] == 'hyprsunset' and sys.argv[2] == 'temperature':\n"
                "    json.dump(st, open(sf, 'w'))\n"
                "    if st['rc'] != 0: sys.exit(st['rc'])\n"
                "    print(st['temp'])\n"
                "elif len(sys.argv) == 3 and sys.argv[1] == 'hyprsunset' and sys.argv[2] == 'gamma':\n"
                "    json.dump(st, open(sf, 'w'))\n"
                "    if st['rc'] != 0: sys.exit(st['rc'])\n"
                "    print(st['gamma'])\n"
                "else:\n"
                "    if len(sys.argv) == 4 and sys.argv[1] == 'hyprsunset' and sys.argv[2] == 'temperature':\n"
                "        st['temp'] = int(sys.argv[3])\n"
                "    elif len(sys.argv) == 4 and sys.argv[1] == 'hyprsunset' and sys.argv[2] == 'gamma':\n"
                "        st['gamma'] = int(sys.argv[3])\n"
                "    json.dump(st, open(sf, 'w'))\n"
            )
        os.chmod(hyprctl_mock, 0o755)

        pgrep_mock = os.path.join(bin_dir, "pgrep")
        with open(pgrep_mock, "w", encoding="utf-8") as handle:
            handle.write("#!/bin/sh\nexit 0\n")
        os.chmod(pgrep_mock, 0o755)

        omarchy_shell_mock = os.path.join(bin_dir, "omarchy-shell")
        with open(omarchy_shell_mock, "w", encoding="utf-8") as handle:
            handle.write("#!/bin/sh\nexit 0\n")
        os.chmod(omarchy_shell_mock, 0o755)

        env_mock = env.copy()
        env_mock["PATH"] = f"{bin_dir}:{env_mock.get('PATH', '')}"

        res_st1 = run_nl("status", custom_env=env_mock)
        self.assertEqual(res_st1.returncode, 0, res_st1.stderr)
        self.assertEqual(json.loads(res_st1.stdout), {"enabled": True, "temperature": 2800, "gamma": 80})

        with open(state_file, "w", encoding="utf-8") as handle:
            json.dump({"rc": 0, "temp": 6500, "gamma": 100, "calls": []}, handle)
        self.assertEqual(
            json.loads(run_nl("status", custom_env=env_mock).stdout),
            {"enabled": False, "temperature": 6500, "gamma": 100},
        )

        with open(state_file, "w", encoding="utf-8") as handle:
            json.dump({"rc": 1, "temp": 0, "gamma": 100, "calls": []}, handle)
        self.assertEqual(
            json.loads(run_nl("status", custom_env=env_mock).stdout),
            {"enabled": False, "temperature": 6500, "gamma": 100},
        )

        # Verify apply_nightlight_live drives mocked hyprctl for active and off states
        from configlib import nightlight_cfg

        old_path = os.environ.get("PATH", "")
        try:
            os.environ["PATH"] = f"{bin_dir}:{old_path}"
            with open(state_file, "w", encoding="utf-8") as handle:
                json.dump({"rc": 0, "temp": 4000, "gamma": 100, "calls": []}, handle)
            nightlight_cfg.apply_nightlight_live(2500, 80)
            st_after_on = self.read_json(state_file)
            self.assertEqual(st_after_on["temp"], 2500)
            self.assertEqual(st_after_on["gamma"], 80)

            nightlight_cfg.apply_nightlight_live(0, 100)
            st_after_off = self.read_json(state_file)
            self.assertEqual(st_after_off["temp"], 6500)
            self.assertEqual(st_after_off["gamma"], 100)
            self.assertIn(["hyprsunset", "identity"], st_after_off["calls"])
        finally:
            os.environ["PATH"] = old_path

        # restore-session creates marker once and is idempotent
        os.unlink(marker_path)
        self.assertEqual(run_nl("restore-session").returncode, 0)
        self.assertTrue(os.path.isfile(marker_path))
        self.assertEqual(run_nl("restore-session").returncode, 0)

        # Symlinked windaase.json must be refused
        victim = os.path.join(self.home, "nl_victim.json")
        with open(victim, "w", encoding="utf-8") as handle:
            handle.write('{"keep":true}\n')
        os.unlink(cfg_path)
        os.symlink(victim, cfg_path)
        self.assertNotEqual(run_nl("set", "2500", "80", "--no-apply").returncode, 0)
        self.assertEqual(self.read_text(victim), '{"keep":true}\n')

    def test_monitor_commit_and_apply_sync_omarchy_persist(self):
        from configlib.monitors import monitors_apply_action, monitors_commit_action

        raw_monitors = [
            {
                "name": "eDP-1",
                "description": "BOE Internal",
                "width": 1920,
                "height": 1200,
                "refreshRate": 60.0,
                "x": 0,
                "y": 0,
                "scale": 1.0,
                "transform": 0,
                "disabled": False,
                "availableModes": ["1920x1200@60.00Hz", "1680x1050@60.00Hz"],
            },
            {
                "name": "DP-1",
                "description": "Dell Inc. DELL U2723QE ABC123",
                "width": 2560,
                "height": 1440,
                "refreshRate": 60.0,
                "x": 0,
                "y": 0,
                "scale": 1.0,
                "transform": 0,
                "disabled": False,
                "availableModes": ["2560x1440@60.00Hz", "1920x1080@60.00Hz"],
            },
        ]

        # Open lid path with no closed flag
        open_lid = os.path.join(self.home, "lid_open")
        with open(open_lid, "w", encoding="utf-8") as handle:
            handle.write("state: open\n")

        payload = {
            "monitors": [
                {
                    "name": "eDP-1",
                    "enabled": True,
                    "mode": "preferred",
                    "x": 2560,
                    "y": 0,
                    "scale": 1.25,
                    "transform": 0,
                },
                {
                    "name": "DP-1",
                    "enabled": False,
                    "mode": "2560x1440@60.00",
                    "x": 0,
                    "y": 0,
                    "scale": 1.0,
                    "transform": 0,
                },
            ]
        }

        persist_calls = []
        eval_calls = []
        monitors_commit_action(
            raw_monitors,
            payload,
            home_dir=self.home,
            runtime_dir=self.runtime_dir,
            lid_paths=[open_lid],
            hypr_eval=eval_calls.append,
            persist_runner=persist_calls.append,
        )
        self.assertEqual(
            persist_calls,
            [["omarchy-hyprland-monitor-persist", "eDP-1", "1.25", "1920x1200@60.00", "2560x0", "0"]],
        )

        # monitors_apply_action syncs persist when live monitors differ from saved profile
        apply_persist_diff = []
        res_diff = monitors_apply_action(
            raw_monitors,
            home_dir=self.home,
            runtime_dir=self.runtime_dir,
            lid_paths=[open_lid],
            hypr_eval=eval_calls.append,
            persist_runner=apply_persist_diff.append,
        )
        self.assertTrue(res_diff.get("applied"))
        self.assertEqual(
            apply_persist_diff,
            [["omarchy-hyprland-monitor-persist", "eDP-1", "1.25", "1920x1200@60.00", "2560x0", "0"]],
        )

        # monitors_apply_action does not call persist when live monitors already match
        matching_monitors = [
            dict(raw_monitors[0], x=2560, y=0, scale=1.25, transform=0, disabled=False),
            dict(raw_monitors[1], disabled=True),
        ]
        apply_persist_match = []
        res_match = monitors_apply_action(
            matching_monitors,
            home_dir=self.home,
            runtime_dir=self.runtime_dir,
            lid_paths=[open_lid],
            hypr_eval=eval_calls.append,
            persist_runner=apply_persist_match.append,
        )
        self.assertFalse(res_match.get("applied"))
        self.assertEqual(apply_persist_match, [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
