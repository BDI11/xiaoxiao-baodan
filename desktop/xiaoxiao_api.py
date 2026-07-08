from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path
from typing import Any
from urllib.parse import quote, urlparse


MODULE_ID_RE = re.compile(r"^[a-z0-9][a-z0-9-]{1,63}$")
MODULE_KINDS = {"skill", "script", "link", "tool"}
CODEX_DOWNLOAD_URL = "https://developers.openai.com/codex/app/windows"
CODEX_WINGET_COMMAND = [
    "winget",
    "install",
    "--id",
    "9PLM9XGG6VKS",
    "-s",
    "msstore",
    "--exact",
    "--accept-package-agreements",
    "--accept-source-agreements",
]
CONFIG_DIR_NAME = ".xiaoxiao"
MODEL_CONFIG_NAME = "model-config.json"


@dataclass(frozen=True)
class XiaoXiaoPaths:
    plugin_root: Path
    codex_home: Path
    agents_home: Path

    @classmethod
    def from_plugin_root(
        cls,
        plugin_root: Path | None = None,
        codex_home: Path | None = None,
        agents_home: Path | None = None,
    ) -> "XiaoXiaoPaths":
        root = plugin_root or Path(__file__).resolve().parents[1]
        home = Path.home()
        return cls(
            plugin_root=root.resolve(),
            codex_home=(codex_home or home / ".codex").resolve(),
            agents_home=(agents_home or home / ".agents").resolve(),
        )


class XiaoXiaoApi:
    def __init__(self, paths: XiaoXiaoPaths | None = None, dry_run: bool = False) -> None:
        self.paths = paths or XiaoXiaoPaths.from_plugin_root()
        self.dry_run = dry_run

    @property
    def modules_root(self) -> Path:
        return self.paths.plugin_root / "modules"

    @property
    def scan_script(self) -> Path:
        return self.paths.plugin_root / "scripts" / "scan_plugins.ps1"

    def scanPlugins(self) -> dict[str, Any]:
        if not self.scan_script.exists():
            return {"ok": False, "plugins": [], "error": f"Missing scan script: {self.scan_script}"}

        completed = subprocess.run(
            [
                "powershell",
                "-NoProfile",
                "-ExecutionPolicy",
                "Bypass",
                "-File",
                str(self.scan_script),
                "-Json",
            ],
            cwd=str(self.paths.plugin_root),
            text=True,
            capture_output=True,
            encoding="utf-8",
        )
        if completed.returncode != 0:
            return {
                "ok": False,
                "plugins": [],
                "error": (completed.stderr or completed.stdout).strip(),
            }

        try:
            plugins = json.loads(completed.stdout or "[]")
        except json.JSONDecodeError as exc:
            return {"ok": False, "plugins": [], "error": f"Invalid scan JSON: {exc}"}

        return {"ok": True, "plugins": plugins if isinstance(plugins, list) else [plugins], "error": ""}

    def getModelConfig(self) -> dict[str, Any]:
        config_path = self._model_config_path()
        if not config_path.exists():
            return {
                "ok": True,
                "config": {
                    "provider": "openai-compatible",
                    "baseUrl": "",
                    "model": "",
                    "hasApiKey": False,
                },
                "error": "",
            }

        try:
            config = json.loads(config_path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001 - surfaced to the desktop UI.
            return {"ok": False, "config": {}, "error": f"Invalid model config: {exc}"}

        return {
            "ok": True,
            "config": {
                "provider": str(config.get("provider", "openai-compatible")),
                "baseUrl": str(config.get("baseUrl", "")),
                "model": str(config.get("model", "")),
                "hasApiKey": False,
            },
            "error": "",
        }

    def saveModelConfig(self, provider: str, base_url: str, model: str) -> dict[str, Any]:
        provider = (provider or "openai-compatible").strip()[:80]
        base_url = (base_url or "").strip()
        model = (model or "").strip()[:120]

        if base_url:
            parsed = urlparse(base_url)
            if parsed.scheme not in {"http", "https"} or not parsed.netloc:
                return {"ok": False, "config": {}, "error": "API address must start with http:// or https://."}

        config = {
            "provider": provider,
            "baseUrl": base_url,
            "model": model,
            "apiKeyStorage": "not-stored",
        }
        config_path = self._model_config_path()
        config_path.parent.mkdir(parents=True, exist_ok=True)
        config_path.write_text(json.dumps(config, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        return {
            "ok": True,
            "config": {
                "provider": provider,
                "baseUrl": base_url,
                "model": model,
                "hasApiKey": False,
            },
            "error": "",
        }

    def openOfficialCodexDownload(self) -> dict[str, Any]:
        return self._open_safe_url(CODEX_DOWNLOAD_URL)

    def installCodexApp(self) -> dict[str, Any]:
        if self.dry_run:
            return {"ok": True, "command": CODEX_WINGET_COMMAND, "error": ""}

        if shutil.which("winget") is None:
            return {
                "ok": False,
                "command": CODEX_WINGET_COMMAND,
                "error": "winget was not found on this Windows system.",
            }

        script = (
            "$Host.UI.RawUI.WindowTitle = 'Xiao Xiao Baodan - Codex installer'; "
            "winget install --id 9PLM9XGG6VKS -s msstore --exact --accept-package-agreements --accept-source-agreements; "
            "Write-Host ''; "
            "Write-Host 'Codex install command finished. You can close this window.'"
        )
        process = subprocess.Popen(
            ["powershell", "-NoExit", "-ExecutionPolicy", "Bypass", "-Command", script],
            cwd=str(Path.home()),
            creationflags=getattr(subprocess, "CREATE_NEW_CONSOLE", 0),
        )

        return {
            "ok": True,
            "command": CODEX_WINGET_COMMAND,
            "pid": process.pid,
            "output": "Installer window opened.",
            "error": "",
        }

    def openCodexApp(self) -> dict[str, Any]:
        candidates = [
            Path.home() / "Desktop" / "\u5c0f\u9e21 Codex.lnk",
            Path.home() / "Desktop" / "Codex.lnk",
        ]
        target = next((candidate for candidate in candidates if candidate.exists()), None)
        if target is not None:
            if not self.dry_run:
                os.startfile(str(target))  # type: ignore[attr-defined]
            return {"ok": True, "path": str(target), "error": ""}

        return self._open_safe_url("codex://")

    def listModules(self) -> dict[str, Any]:
        if not self.modules_root.exists():
            return {"ok": True, "modules": [], "error": ""}

        modules: list[dict[str, Any]] = []
        errors: list[str] = []
        for manifest_path in sorted(self.modules_root.glob("*/module.json")):
            try:
                manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
                manifest["path"] = str(manifest_path.parent)
                modules.append(manifest)
            except Exception as exc:  # noqa: BLE001 - surface module-level errors to the UI.
                errors.append(f"{manifest_path}: {exc}")

        return {"ok": len(errors) == 0, "modules": modules, "error": "; ".join(errors)}

    def createModule(self, module_id: str, name: str, kind: str = "skill") -> dict[str, Any]:
        module_id = (module_id or "").strip().lower()
        name = (name or "").strip()
        kind = (kind or "skill").strip().lower()

        if not MODULE_ID_RE.match(module_id):
            return {
                "ok": False,
                "error": "Module id must be 2-64 chars: lowercase letters, numbers, and hyphens only.",
            }
        if not name:
            return {"ok": False, "error": "Module name is required."}
        if kind not in MODULE_KINDS:
            return {"ok": False, "error": f"Unsupported module kind: {kind}"}

        module_dir = (self.modules_root / module_id).resolve()
        if not self._is_below(module_dir, self.modules_root.resolve()):
            return {"ok": False, "error": "Module path escaped the modules directory."}
        if module_dir.exists():
            return {"ok": False, "error": f"Module already exists: {module_id}"}

        module_dir.mkdir(parents=True, exist_ok=False)
        entry = "./SKILL.md" if kind == "skill" else "./README.md"
        manifest = {
            "id": module_id,
            "name": name,
            "kind": kind,
            "description": f"{name} module.",
            "entry": entry,
            "status": "enabled",
            "tags": ["local"],
        }
        (module_dir / "module.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        (module_dir / "README.md").write_text(f"# {name}\n\nLocal module: `{module_id}`.\n", encoding="utf-8")
        if kind == "skill":
            (module_dir / "SKILL.md").write_text(
                f"---\nname: {module_id}\ndescription: Local Xiao Xiao Baodan module: {name}.\n---\n\n# {name}\n",
                encoding="utf-8",
            )

        return {"ok": True, "module": manifest | {"path": str(module_dir)}, "error": ""}

    def openPath(self, path: str) -> dict[str, Any]:
        target = Path(path).expanduser()
        if not target.exists():
            return {"ok": False, "error": f"Path does not exist: {target}"}

        resolved = target.resolve()
        if not any(self._is_below(resolved, allowed) for allowed in self._allowed_open_roots()):
            return {"ok": False, "error": "Only Xiao Xiao Baodan and local plugin directories can be opened."}

        if not self.dry_run:
            os.startfile(str(resolved))  # type: ignore[attr-defined]
        return {"ok": True, "path": str(resolved), "error": ""}

    def openCodexPlugin(self) -> dict[str, Any]:
        marketplace = self.paths.agents_home / "plugins" / "marketplace.json"
        url = "codex://plugins/xiaoxiao-baodan?marketplacePath=" + _url_escape(str(marketplace))
        return self._open_safe_url(url)

    def runDiagnostics(self) -> dict[str, Any]:
        checks = [
            self._check_path("plugin-root", "\u5c0f\u5c0f\u7206\u5355\u76ee\u5f55", self.paths.plugin_root, "dir"),
            self._check_json("plugin-json", "Codex \u63d2\u4ef6\u6e05\u5355", self.paths.plugin_root / ".codex-plugin" / "plugin.json"),
            self._check_path("scan-script", "\u63d2\u4ef6\u626b\u63cf\u811a\u672c", self.scan_script, "file"),
            self._check_path("frontend-dist", "\u524d\u7aef\u9875\u9762", self.paths.plugin_root / "frontend" / "dist" / "index.html", "file"),
            self._check_path("installed-exe", "\u684c\u9762\u8f6f\u4ef6", self._installed_exe_path(), "file"),
            self._check_path("desktop-shortcut", "\u684c\u9762\u5feb\u6377\u65b9\u5f0f", Path.home() / "Desktop" / "\u5c0f\u5c0f\u7206\u5355.lnk", "file"),
        ]

        module_result = self.listModules()
        checks.append(
            {
                "id": "modules",
                "label": "\u529f\u80fd\u6a21\u5757",
                "status": "ok" if module_result["ok"] else "warn",
                "detail": f"{len(module_result.get('modules', []))} modules" if module_result["ok"] else module_result["error"],
            }
        )

        scan_result = self.scanPlugins()
        ready_count = 0
        if scan_result["ok"]:
            ready_count = len([plugin for plugin in scan_result.get("plugins", []) if plugin.get("status") == "Ready"])
        checks.append(
            {
                "id": "plugin-scan",
                "label": "\u63d2\u4ef6\u626b\u63cf",
                "status": "ok" if scan_result["ok"] else "warn",
                "detail": f"{ready_count} ready plugins" if scan_result["ok"] else scan_result["error"],
            }
        )

        codex_shortcut = Path.home() / "Desktop" / "\u5c0f\u9e21 Codex.lnk"
        checks.append(
            {
                "id": "codex-app",
                "label": "Codex \u5165\u53e3",
                "status": "ok" if codex_shortcut.exists() else "warn",
                "detail": str(codex_shortcut) if codex_shortcut.exists() else "Codex shortcut was not found on the desktop.",
            }
        )

        overall = "ok" if all(check["status"] == "ok" for check in checks) else "warn"
        return {"ok": True, "status": overall, "checks": checks, "error": ""}

    def _allowed_open_roots(self) -> list[Path]:
        return [
            self.paths.plugin_root.resolve(),
            (self.paths.agents_home / "plugins").resolve(),
            (self.paths.codex_home / "marketplaces" / "personal" / "plugins").resolve(),
        ]

    def _model_config_path(self) -> Path:
        return self.paths.plugin_root / CONFIG_DIR_NAME / MODEL_CONFIG_NAME

    def _installed_exe_path(self) -> Path:
        app_name = "\u5c0f\u5c0f\u7206\u5355"
        return Path(os.environ.get("LOCALAPPDATA", str(Path.home() / "AppData" / "Local"))) / "Programs" / app_name / f"{app_name}.exe"

    def _open_safe_url(self, url: str) -> dict[str, Any]:
        parsed = urlparse(url)
        allowed = (
            parsed.scheme == "codex"
            or (
                parsed.scheme == "https"
                and parsed.hostname in {"developers.openai.com", "openai.com", "help.openai.com"}
            )
        )
        if not allowed:
            return {"ok": False, "url": url, "error": "URL is not on the allowlist."}
        if not self.dry_run:
            os.startfile(url)  # type: ignore[attr-defined]
        return {"ok": True, "url": url, "error": ""}

    def _check_path(self, check_id: str, label: str, path: Path, kind: str) -> dict[str, str]:
        exists = path.is_dir() if kind == "dir" else path.is_file()
        return {
            "id": check_id,
            "label": label,
            "status": "ok" if exists else "warn",
            "detail": str(path) if exists else f"Missing: {path}",
        }

    def _check_json(self, check_id: str, label: str, path: Path) -> dict[str, str]:
        if not path.is_file():
            return {"id": check_id, "label": label, "status": "warn", "detail": f"Missing: {path}"}
        try:
            json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001 - surfaced to the desktop UI.
            return {"id": check_id, "label": label, "status": "warn", "detail": str(exc)}
        return {"id": check_id, "label": label, "status": "ok", "detail": str(path)}

    @staticmethod
    def _is_below(path: Path, parent: Path) -> bool:
        try:
            path.relative_to(parent)
            return True
        except ValueError:
            return path == parent


def _url_escape(value: str) -> str:
    from urllib.parse import quote

    return quote(value, safe="")
