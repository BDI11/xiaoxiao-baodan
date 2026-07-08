from __future__ import annotations

import argparse
import os
import sys
import traceback
from pathlib import Path

from xiaoxiao_api import XiaoXiaoApi, XiaoXiaoPaths


APP_NAME = "\u5c0f\u5c0f\u7206\u5355"


def _bundled_root() -> Path:
    if getattr(sys, "frozen", False):
        return Path(getattr(sys, "_MEIPASS", Path(sys.executable).resolve().parent)).resolve()
    return Path(__file__).resolve().parents[1]


def _frontend_entry(plugin_root: Path, bundled_root: Path) -> str:
    candidates = [
        plugin_root / "frontend" / "dist" / "index.html",
        bundled_root / "frontend" / "dist" / "index.html",
        plugin_root / "frontend" / "index.html",
        bundled_root / "frontend" / "index.html",
    ]
    target = next((candidate for candidate in candidates if candidate.exists()), candidates[0])
    return target.resolve().as_uri()


def _parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Xiao Xiao Baodan desktop workbench")
    parser.add_argument("--plugin-root", type=Path, default=None)
    return parser.parse_args()


def main() -> int:
    args = _parse_args()
    bundled_root = _bundled_root()
    plugin_root = (args.plugin_root or bundled_root).resolve()
    api = XiaoXiaoApi(paths=XiaoXiaoPaths.from_plugin_root(plugin_root=plugin_root))

    try:
        import webview
    except ImportError:
        print("pywebview is not installed. Run scripts/build_desktop.ps1 to prepare the desktop runtime.", file=sys.stderr)
        return 1

    window_kwargs = {
        "title": APP_NAME,
        "url": _frontend_entry(plugin_root, bundled_root),
        "js_api": api,
        "width": 1180,
        "height": 760,
        "min_size": (920, 620),
    }

    webview.create_window(**window_kwargs)
    webview.start(debug=False)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception:
        log_path = Path(os.environ.get("TEMP", ".")) / "xiaoxiao-baodan-error.log"
        log_path.write_text(traceback.format_exc(), encoding="utf-8")
        raise
