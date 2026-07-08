# 小小爆单

小小爆单是一个本地 Windows 桌面工作台，用来管理你自己的 Codex 插件入口、功能模块、诊断工具和后续更新通道。

它可以：

- 展示本地插件库、功能模块和安全来源
- 创建 `modules/` 下的新功能模板
- 打开 Codex 和小小爆单插件入口
- 通过 Windows 官方 `winget / Microsoft Store` 安装 OpenAI Codex
- 保存模型接口地址和模型名
- 运行一键诊断，检查桌面入口、插件清单、前端页面和模块状态

它不会：

- 复制 OpenAI 官方缓存插件
- 绕过 OpenAI 账号登录、付费功能或第三方服务认证
- 保存 API Key 到源码仓库
- 自动读取用户 Codex 登录缓存

## 开发

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\build_desktop.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install_shortcut.ps1
```

## 测试

```powershell
python -m unittest discover -s tests
```

如果系统 `python`、`node` 或 `pnpm` 不在 PATH 里，使用 Codex bundled runtime。

## 发布

生成发布包和 `release/update.json`：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\package_release.ps1 -Version 0.1.0 -Owner BDI11 -Repo xiaoxiao-baodan
```

生成后，把 `release/xiaoxiao-baodan-<version>.zip` 上传到 GitHub Release，并把 `release/update.json` 保持在仓库里，后续小小爆单的更新中心会读取这个文件。

