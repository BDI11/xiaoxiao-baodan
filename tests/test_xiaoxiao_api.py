from __future__ import annotations

import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

PLUGIN_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PLUGIN_ROOT / "desktop"))

from xiaoxiao_api import XiaoXiaoApi, XiaoXiaoPaths  # noqa: E402


class XiaoXiaoApiTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp_dir = Path(tempfile.mkdtemp(prefix="xiaoxiao-api-"))
        self.plugin_root = self.temp_dir / "xiaoxiao-baodan"
        self.codex_home = self.temp_dir / ".codex"
        self.agents_home = self.temp_dir / ".agents"
        (self.plugin_root / "modules" / "example").mkdir(parents=True)
        (self.agents_home / "plugins").mkdir(parents=True)
        (self.codex_home / "marketplaces" / "personal" / "plugins").mkdir(parents=True)
        (self.plugin_root / "modules" / "example" / "module.json").write_text(
            json.dumps(
                {
                    "id": "example",
                    "name": "Example",
                    "kind": "skill",
                    "description": "Example module.",
                    "entry": "./SKILL.md",
                    "status": "enabled",
                    "tags": ["local"],
                }
            ),
            encoding="utf-8",
        )
        paths = XiaoXiaoPaths.from_plugin_root(
            plugin_root=self.plugin_root,
            codex_home=self.codex_home,
            agents_home=self.agents_home,
        )
        self.api = XiaoXiaoApi(paths=paths, dry_run=True)

    def tearDown(self) -> None:
        shutil.rmtree(self.temp_dir)

    def test_list_modules_reads_module_manifests(self) -> None:
        result = self.api.listModules()

        self.assertTrue(result["ok"])
        self.assertEqual(result["modules"][0]["id"], "example")
        self.assertEqual(result["modules"][0]["path"], str(self.plugin_root / "modules" / "example"))

    def test_create_module_writes_manifest_and_skill_template(self) -> None:
        result = self.api.createModule("sales-lab", "Sales Lab", "skill")

        self.assertTrue(result["ok"], result)
        module_dir = self.plugin_root / "modules" / "sales-lab"
        manifest = json.loads((module_dir / "module.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["id"], "sales-lab")
        self.assertEqual(manifest["entry"], "./SKILL.md")
        self.assertTrue((module_dir / "SKILL.md").exists())

    def test_create_module_rejects_path_traversal(self) -> None:
        result = self.api.createModule("../escape", "Escape", "skill")

        self.assertFalse(result["ok"])
        self.assertFalse((self.plugin_root.parent / "escape").exists())

    def test_open_path_allows_local_plugin_paths_only(self) -> None:
        allowed = self.api.openPath(str(self.plugin_root))
        denied = self.api.openPath(str(self.temp_dir))

        self.assertTrue(allowed["ok"], allowed)
        self.assertFalse(denied["ok"], denied)

    def test_open_codex_plugin_builds_deeplink(self) -> None:
        result = self.api.openCodexPlugin()

        self.assertTrue(result["ok"])
        self.assertTrue(result["url"].startswith("codex://plugins/xiaoxiao-baodan?marketplacePath="))

    def test_model_config_does_not_store_api_key(self) -> None:
        result = self.api.saveModelConfig("openai-compatible", "https://api.example.com/v1", "gpt-test")

        self.assertTrue(result["ok"], result)
        loaded = self.api.getModelConfig()
        config_path = self.plugin_root / ".xiaoxiao" / "model-config.json"
        raw_config = json.loads(config_path.read_text(encoding="utf-8"))
        self.assertEqual(loaded["config"]["model"], "gpt-test")
        self.assertEqual(raw_config["apiKeyStorage"], "not-stored")
        self.assertFalse(loaded["config"]["hasApiKey"])

    def test_model_config_rejects_invalid_api_url(self) -> None:
        result = self.api.saveModelConfig("openai-compatible", "file:///etc/passwd", "gpt-test")

        self.assertFalse(result["ok"])

    def test_official_codex_download_uses_allowlisted_url(self) -> None:
        result = self.api.openOfficialCodexDownload()

        self.assertTrue(result["ok"])
        self.assertEqual(result["url"], "https://developers.openai.com/codex/app/windows")

    def test_install_codex_app_uses_msstore_winget_source(self) -> None:
        result = self.api.installCodexApp()

        self.assertTrue(result["ok"])
        self.assertEqual(result["command"][:4], ["winget", "install", "--id", "9PLM9XGG6VKS"])
        self.assertIn("msstore", result["command"])

    def test_run_diagnostics_returns_structured_checks(self) -> None:
        result = self.api.runDiagnostics()

        self.assertTrue(result["ok"])
        self.assertGreaterEqual(len(result["checks"]), 1)
        self.assertIn(result["status"], {"ok", "warn"})


if __name__ == "__main__":
    unittest.main()
