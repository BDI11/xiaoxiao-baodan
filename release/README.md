# Release Files

`update.json` 是小小爆单后续自动更新功能读取的版本清单。

发布流程：

1. 运行 `scripts/build_desktop.ps1`
2. 运行 `scripts/package_release.ps1 -Version <version> -Owner BDI11 -Repo xiaoxiao-baodan`
3. 创建 GitHub Release，例如 `v0.1.0`
4. 上传 `release/xiaoxiao-baodan-<version>.zip`
5. 提交更新后的 `release/update.json`

