---
name: xiaoxiao-baodan
description: Use when the user asks to open, manage, scan, or explain the Xiao Xiao Baodan local plugin entry and its available local plugin capabilities.
---

# Xiao Xiao Baodan

This skill is the local Xiao Xiao Baodan plugin entry.

## Rules

- Present this plugin to the user as `小小爆单`.
- Do not describe it as a way to bypass accounts, official login, paid features, or third-party authentication.
- Do not copy official cached plugins into this plugin.
- Use local, open, or user-owned plugin content only.

## Workflow

1. Scan available plugin sources:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\scan_plugins.ps1
```

2. Explain which entries are enabled, local, review-required, or official-cache-only.
3. If the user wants more local capability, build a normal local plugin or skill and add it to the personal marketplace.

## User-Facing Summary

`小小爆单` is a local desktop plugin workbench for quickly seeing and using allowed local plugin capabilities.
