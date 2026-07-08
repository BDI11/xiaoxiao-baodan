import React, { FormEvent, useEffect, useMemo, useState } from "react";
import { createRoot } from "react-dom/client";
import {
  Boxes,
  CheckCircle2,
  Download,
  ExternalLink,
  FolderOpen,
  Gauge,
  LayoutGrid,
  Link2,
  PackageSearch,
  Plug,
  Plus,
  RefreshCw,
  Search,
  Settings2,
  ShieldCheck,
  Sparkles,
  TriangleAlert,
  Wrench
} from "lucide-react";
import "./styles.css";

type Tab = "tools" | "plugins" | "modules" | "safety";

type PluginEntry = {
  name: string;
  version: string;
  sourceType: string;
  status: string;
  packageable: boolean;
  reason: string;
  error: string;
  path: string;
  skillsCount: number;
  hasMcp: boolean;
  hasApps: boolean;
};

type ModuleEntry = {
  id: string;
  name: string;
  kind: string;
  description: string;
  entry: string;
  status: string;
  tags: string[];
  path: string;
};

type ModelConfig = {
  provider: string;
  baseUrl: string;
  model: string;
  hasApiKey: boolean;
};

type DiagnosticCheck = {
  id: string;
  label: string;
  status: "ok" | "warn" | "error";
  detail: string;
};

type ApiResult<T> = T & { ok: boolean; error: string };

type DesktopApi = {
  scanPlugins: () => Promise<ApiResult<{ plugins: PluginEntry[] }>>;
  listModules: () => Promise<ApiResult<{ modules: ModuleEntry[] }>>;
  createModule: (id: string, name: string, kind: string) => Promise<ApiResult<{ module: ModuleEntry }>>;
  openPath: (path: string) => Promise<ApiResult<{ path: string }>>;
  openCodexPlugin: () => Promise<ApiResult<{ url: string }>>;
  openCodexApp: () => Promise<ApiResult<{ path?: string; url?: string }>>;
  openOfficialCodexDownload: () => Promise<ApiResult<{ url: string }>>;
  installCodexApp: () => Promise<ApiResult<{ command: string[]; output?: string }>>;
  getModelConfig: () => Promise<ApiResult<{ config: ModelConfig }>>;
  saveModelConfig: (provider: string, baseUrl: string, model: string) => Promise<ApiResult<{ config: ModelConfig }>>;
  runDiagnostics: () => Promise<ApiResult<{ status: "ok" | "warn"; checks: DiagnosticCheck[] }>>;
};

declare global {
  interface Window {
    pywebview?: { api: DesktopApi };
  }
}

const fallbackPlugins: PluginEntry[] = [
  {
    name: "xiaoxiao-baodan",
    version: "0.1.0",
    sourceType: "PersonalLocal",
    status: "Ready",
    packageable: true,
    reason: "本地个人插件，可以继续扩展。",
    error: "",
    path: "",
    skillsCount: 1,
    hasMcp: false,
    hasApps: false
  }
];

const fallbackModules: ModuleEntry[] = [
  {
    id: "example",
    name: "示例功能",
    kind: "skill",
    description: "以后新功能可以放在 modules 里。",
    entry: "./SKILL.md",
    status: "enabled",
    tags: ["local"],
    path: ""
  }
];

const emptyModelConfig: ModelConfig = {
  provider: "openai-compatible",
  baseUrl: "",
  model: "",
  hasApiKey: false
};

const fallbackApi: DesktopApi = {
  async scanPlugins() {
    return { ok: true, plugins: fallbackPlugins, error: "" };
  },
  async listModules() {
    return { ok: true, modules: fallbackModules, error: "" };
  },
  async createModule(id, name, kind) {
    return {
      ok: true,
      module: {
        id,
        name,
        kind,
        description: `${name} module.`,
        entry: kind === "skill" ? "./SKILL.md" : "./README.md",
        status: "enabled",
        tags: ["local"],
        path: ""
      },
      error: ""
    };
  },
  async openPath(path) {
    return { ok: Boolean(path), path, error: path ? "" : "桌面 API 未连接。" };
  },
  async openCodexPlugin() {
    return { ok: true, url: "codex://plugins/xiaoxiao-baodan", error: "" };
  },
  async openCodexApp() {
    return { ok: true, url: "codex://", error: "" };
  },
  async openOfficialCodexDownload() {
    return { ok: true, url: "https://developers.openai.com/codex/app/windows", error: "" };
  },
  async installCodexApp() {
    return { ok: true, command: ["winget", "install", "Codex", "-s", "msstore"], output: "", error: "" };
  },
  async getModelConfig() {
    return { ok: true, config: emptyModelConfig, error: "" };
  },
  async saveModelConfig(provider, baseUrl, model) {
    return { ok: true, config: { provider, baseUrl, model, hasApiKey: false }, error: "" };
  },
  async runDiagnostics() {
    return {
      ok: true,
      status: "warn",
      checks: [{ id: "desktop-api", label: "桌面桥接", status: "warn", detail: "当前是浏览器预览模式。" }],
      error: ""
    };
  }
};

function getApi(): DesktopApi {
  return window.pywebview?.api ?? fallbackApi;
}

function App() {
  const [activeTab, setActiveTab] = useState<Tab>("tools");
  const [query, setQuery] = useState("");
  const [plugins, setPlugins] = useState<PluginEntry[]>([]);
  const [modules, setModules] = useState<ModuleEntry[]>([]);
  const [checks, setChecks] = useState<DiagnosticCheck[]>([]);
  const [modelConfig, setModelConfig] = useState<ModelConfig>(emptyModelConfig);
  const [statusText, setStatusText] = useState("就绪");
  const [isBusy, setIsBusy] = useState(false);
  const [moduleId, setModuleId] = useState("");
  const [moduleName, setModuleName] = useState("");
  const [moduleKind, setModuleKind] = useState("skill");

  const refresh = async () => {
    setIsBusy(true);
    setStatusText("正在扫描");
    const api = getApi();
    const [pluginResult, moduleResult, modelResult] = await Promise.all([
      api.scanPlugins(),
      api.listModules(),
      api.getModelConfig()
    ]);

    if (pluginResult.ok) setPlugins(pluginResult.plugins);
    if (moduleResult.ok) setModules(moduleResult.modules);
    if (modelResult.ok) setModelConfig(modelResult.config);

    const errors = [pluginResult.error, moduleResult.error, modelResult.error].filter(Boolean);
    setStatusText(errors.length ? errors.join(" / ") : "就绪");
    setIsBusy(false);
  };

  useEffect(() => {
    refresh();
    window.addEventListener("pywebviewready", refresh);
    return () => window.removeEventListener("pywebviewready", refresh);
  }, []);

  const filteredPlugins = useMemo(() => {
    const term = query.trim().toLowerCase();
    if (!term) return plugins;
    return plugins.filter((plugin) =>
      [plugin.name, plugin.sourceType, plugin.status, plugin.reason, plugin.path].some((value) =>
        String(value).toLowerCase().includes(term)
      )
    );
  }, [plugins, query]);

  const filteredModules = useMemo(() => {
    const term = query.trim().toLowerCase();
    if (!term) return modules;
    return modules.filter((module) =>
      [module.id, module.name, module.kind, module.description, module.status].some((value) =>
        String(value).toLowerCase().includes(term)
      )
    );
  }, [modules, query]);

  const summary = useMemo(() => {
    return {
      local: plugins.filter((plugin) => plugin.sourceType === "PersonalLocal").length,
      packageable: plugins.filter((plugin) => plugin.packageable).length,
      review: plugins.filter((plugin) => plugin.status !== "Ready").length,
      modules: modules.length
    };
  }, [plugins, modules]);

  const createModule = async (event: FormEvent) => {
    event.preventDefault();
    setIsBusy(true);
    const result = await getApi().createModule(moduleId, moduleName, moduleKind);
    if (result.ok) {
      setModuleId("");
      setModuleName("");
      await refresh();
      setActiveTab("modules");
      setStatusText(`已创建 ${result.module.id}`);
    } else {
      setStatusText(result.error);
    }
    setIsBusy(false);
  };

  const openPluginRoot = async () => {
    const local = plugins.find((plugin) => plugin.sourceType === "PersonalLocal" && plugin.name === "xiaoxiao-baodan");
    if (!local?.path) return;
    const result = await getApi().openPath(local.path);
    setStatusText(result.ok ? "已打开目录" : result.error);
  };

  const runDiagnostics = async () => {
    setIsBusy(true);
    setStatusText("正在诊断");
    const result = await getApi().runDiagnostics();
    if (result.ok) {
      setChecks(result.checks);
      setStatusText(result.status === "ok" ? "诊断通过" : "发现需要查看的项目");
      setActiveTab("tools");
    } else {
      setStatusText(result.error);
    }
    setIsBusy(false);
  };

  const saveModelConfig = async (event: FormEvent) => {
    event.preventDefault();
    setIsBusy(true);
    const result = await getApi().saveModelConfig(modelConfig.provider, modelConfig.baseUrl, modelConfig.model);
    if (result.ok) {
      setModelConfig(result.config);
      setStatusText("模型配置已保存");
    } else {
      setStatusText(result.error);
    }
    setIsBusy(false);
  };

  const openAllowedPath = async (path: string) => {
    const result = await getApi().openPath(path);
    setStatusText(result.ok ? "已打开" : result.error);
  };

  const runAction = async (action: () => Promise<ApiResult<Record<string, unknown>>>, okText: string) => {
    setIsBusy(true);
    const result = await action();
    setStatusText(result.ok ? okText : result.error);
    setIsBusy(false);
  };

  return (
    <main className="app-shell">
      <header className="topbar">
        <div className="brand">
          <img src="./assets/xiaoxiao-baodan-logo-transparent.png" alt="" />
          <div>
            <h1>小小爆单</h1>
            <span>{statusText}</span>
          </div>
        </div>
        <div className="top-actions">
          <label className="search-box">
            <Search size={18} aria-hidden="true" />
            <input value={query} onChange={(event) => setQuery(event.target.value)} placeholder="搜索插件、模块、来源" />
          </label>
          <button className="icon-button" type="button" onClick={refresh} disabled={isBusy}>
            <RefreshCw size={18} aria-hidden="true" />
            <span>刷新</span>
          </button>
          <button className="icon-button" type="button" onClick={openPluginRoot}>
            <FolderOpen size={18} aria-hidden="true" />
            <span>目录</span>
          </button>
        </div>
      </header>

      <section className="metric-row" aria-label="Overview">
        <Metric icon={<PackageSearch size={18} />} label="本地插件" value={summary.local} />
        <Metric icon={<CheckCircle2 size={18} />} label="可打包" value={summary.packageable} />
        <Metric icon={<TriangleAlert size={18} />} label="需审查" value={summary.review} />
        <Metric icon={<Boxes size={18} />} label="功能模块" value={summary.modules} />
      </section>

      <nav className="tabs" aria-label="Workbench sections">
        <TabButton active={activeTab === "tools"} icon={<Sparkles size={18} />} label="工具中心" onClick={() => setActiveTab("tools")} />
        <TabButton active={activeTab === "plugins"} icon={<LayoutGrid size={18} />} label="插件库" onClick={() => setActiveTab("plugins")} />
        <TabButton active={activeTab === "modules"} icon={<Wrench size={18} />} label="功能模块" onClick={() => setActiveTab("modules")} />
        <TabButton active={activeTab === "safety"} icon={<ShieldCheck size={18} />} label="安全来源" onClick={() => setActiveTab("safety")} />
      </nav>

      {activeTab === "tools" && (
        <section className="tools-layout">
          <div className="tool-grid">
            <ToolCard
              icon={<Download size={21} />}
              title="直接下载安装 Codex"
              text="通过 Windows 官方 winget / Microsoft Store 安装 Codex。"
              action="下载安装"
              onClick={() => runAction(() => getApi().installCodexApp(), "Codex 安装窗口已打开")}
            />
            <ToolCard
              icon={<ExternalLink size={21} />}
              title="打开 Codex"
              text="打开本机 Codex 入口，登录仍由官方窗口完成。"
              action="打开"
              onClick={() => runAction(() => getApi().openCodexApp(), "已打开 Codex")}
            />
            <ToolCard
              icon={<Plug size={21} />}
              title="安装小小爆单插件"
              text="跳到 Codex 插件页，由用户确认安装，不读取账号密码。"
              action="安装"
              onClick={() => runAction(() => getApi().openCodexPlugin(), "已打开插件页")}
            />
            <ToolCard
              icon={<Gauge size={21} />}
              title="一键诊断"
              text="检查插件、桌面入口、前端页面、模块清单。"
              action="诊断"
              onClick={runDiagnostics}
            />
            <ToolCard
              icon={<ShieldCheck size={21} />}
              title="汉化状态"
              text="检查小小爆单界面、插件清单和本地入口是否正常。"
              action="检查"
              onClick={runDiagnostics}
            />
          </div>
          <ModelPanel config={modelConfig} setConfig={setModelConfig} onSubmit={saveModelConfig} disabled={isBusy} />
          <DiagnosticsPanel checks={checks} />
        </section>
      )}

      {activeTab === "plugins" && <PluginTable plugins={filteredPlugins} onOpenPath={openAllowedPath} />}
      {activeTab === "modules" && (
        <section className="split-panel">
          <ModuleList modules={filteredModules} onOpenPath={openAllowedPath} />
          <form className="module-form" onSubmit={createModule}>
            <h2>新建功能</h2>
            <label>
              <span>模块 ID</span>
              <input value={moduleId} onChange={(event) => setModuleId(event.target.value)} placeholder="sales-lab" />
            </label>
            <label>
              <span>模块名称</span>
              <input value={moduleName} onChange={(event) => setModuleName(event.target.value)} placeholder="爆单实验室" />
            </label>
            <label>
              <span>类型</span>
              <select value={moduleKind} onChange={(event) => setModuleKind(event.target.value)}>
                <option value="skill">skill</option>
                <option value="script">script</option>
                <option value="link">link</option>
                <option value="tool">tool</option>
              </select>
            </label>
            <button className="primary-button" type="submit" disabled={isBusy}>
              <Plus size={18} aria-hidden="true" />
              <span>创建</span>
            </button>
          </form>
        </section>
      )}
      {activeTab === "safety" && <SafetyPanel />}
    </main>
  );
}

function Metric({ icon, label, value }: { icon: React.ReactNode; label: string; value: number }) {
  return (
    <div className="metric">
      <span className="metric-icon">{icon}</span>
      <span className="metric-value">{value}</span>
      <span className="metric-label">{label}</span>
    </div>
  );
}

function TabButton({ active, icon, label, onClick }: { active: boolean; icon: React.ReactNode; label: string; onClick: () => void }) {
  return (
    <button className={active ? "tab active" : "tab"} type="button" onClick={onClick} aria-pressed={active}>
      {icon}
      <span>{label}</span>
    </button>
  );
}

function ToolCard({
  icon,
  title,
  text,
  action,
  onClick
}: {
  icon: React.ReactNode;
  title: string;
  text: string;
  action: string;
  onClick: () => void;
}) {
  return (
    <article className="tool-card">
      <span className="tool-icon">{icon}</span>
      <div>
        <h2>{title}</h2>
        <p>{text}</p>
      </div>
      <button className="ghost-button" type="button" onClick={onClick}>
        <span>{action}</span>
      </button>
    </article>
  );
}

function ModelPanel({
  config,
  setConfig,
  onSubmit,
  disabled
}: {
  config: ModelConfig;
  setConfig: (config: ModelConfig) => void;
  onSubmit: (event: FormEvent) => void;
  disabled: boolean;
}) {
  return (
    <form className="model-panel" onSubmit={onSubmit}>
      <div className="panel-title">
        <Settings2 size={19} aria-hidden="true" />
        <h2>API / 模型配置</h2>
      </div>
      <label>
        <span>服务类型</span>
        <select value={config.provider} onChange={(event) => setConfig({ ...config, provider: event.target.value })}>
          <option value="openai-compatible">OpenAI 兼容接口</option>
          <option value="local">本地模型接口</option>
          <option value="custom">自定义接口</option>
        </select>
      </label>
      <label>
        <span>API 地址</span>
        <input value={config.baseUrl} onChange={(event) => setConfig({ ...config, baseUrl: event.target.value })} placeholder="https://api.example.com/v1" />
      </label>
      <label>
        <span>模型名</span>
        <input value={config.model} onChange={(event) => setConfig({ ...config, model: event.target.value })} placeholder="gpt-5-mini" />
      </label>
      <p className="quiet-note">第一版只保存地址和模型名，不保存 API Key；密钥后面接 Windows 凭据库。</p>
      <button className="primary-button" type="submit" disabled={disabled}>
        <Link2 size={18} aria-hidden="true" />
        <span>保存配置</span>
      </button>
    </form>
  );
}

function DiagnosticsPanel({ checks }: { checks: DiagnosticCheck[] }) {
  if (checks.length === 0) {
    return (
      <section className="diagnostics-panel empty-diagnostics">
        <Gauge size={24} aria-hidden="true" />
        <strong>还没有诊断结果</strong>
      </section>
    );
  }

  return (
    <section className="diagnostics-panel">
      <div className="panel-title">
        <Gauge size={19} aria-hidden="true" />
        <h2>诊断结果</h2>
      </div>
      {checks.map((check) => (
        <article className="diagnostic-row" key={check.id}>
          <Badge tone={check.status === "ok" ? "green" : "amber"}>{check.status === "ok" ? "正常" : "查看"}</Badge>
          <strong>{check.label}</strong>
          <span>{check.detail}</span>
        </article>
      ))}
    </section>
  );
}

function PluginTable({ plugins, onOpenPath }: { plugins: PluginEntry[]; onOpenPath: (path: string) => void }) {
  if (plugins.length === 0) {
    return <EmptyState title="没有匹配插件" />;
  }

  return (
    <section className="table-panel">
      <div className="table-header plugin-grid">
        <span>名称</span>
        <span>来源</span>
        <span>能力</span>
        <span>状态</span>
        <span>操作</span>
      </div>
      {plugins.map((plugin) => {
        const canOpen = plugin.sourceType === "PersonalLocal" || plugin.sourceType === "MarketplaceManagedReview";
        return (
          <article className="table-row plugin-grid" key={`${plugin.sourceType}-${plugin.path}`}>
            <div className="title-cell">
              <strong>{plugin.name}</strong>
              <span>{plugin.version || "no version"}</span>
            </div>
            <Badge tone={sourceTone(plugin.sourceType)}>{plugin.sourceType}</Badge>
            <div className="capability-cell">
              <span>{plugin.skillsCount} skills</span>
              <span>{plugin.hasMcp ? "MCP" : "No MCP"}</span>
              <span>{plugin.hasApps ? "App" : "No App"}</span>
            </div>
            <div className="status-cell">
              <Badge tone={plugin.status === "Ready" ? "green" : plugin.error ? "red" : "amber"}>{plugin.status}</Badge>
              <small>{plugin.error || plugin.reason}</small>
            </div>
            <button className="ghost-button" type="button" disabled={!canOpen || !plugin.path} onClick={() => onOpenPath(plugin.path)}>
              <FolderOpen size={17} aria-hidden="true" />
              <span>打开</span>
            </button>
          </article>
        );
      })}
    </section>
  );
}

function ModuleList({ modules, onOpenPath }: { modules: ModuleEntry[]; onOpenPath: (path: string) => void }) {
  if (modules.length === 0) {
    return <EmptyState title="没有匹配模块" />;
  }

  return (
    <section className="module-list">
      {modules.map((module) => (
        <article className="module-item" key={module.id}>
          <div>
            <strong>{module.name}</strong>
            <span>{module.id}</span>
          </div>
          <p>{module.description}</p>
          <div className="module-meta">
            <Badge tone="blue">{module.kind}</Badge>
            <Badge tone={module.status === "enabled" ? "green" : "amber"}>{module.status}</Badge>
            <span>{module.entry}</span>
          </div>
          <button className="ghost-button" type="button" disabled={!module.path} onClick={() => onOpenPath(module.path)}>
            <FolderOpen size={17} aria-hidden="true" />
            <span>打开</span>
          </button>
        </article>
      ))}
    </section>
  );
}

function SafetyPanel() {
  const rows = [
    ["PersonalLocal", "可用", "用户本地插件目录"],
    ["MarketplaceManagedReview", "只读", "个人 marketplace 管理副本"],
    ["ImportedLocalReview", "审查", "导入内容和许可证"],
    ["OfficialCache", "只读", "官方缓存内容"],
    ["UnknownReview", "审查", "未知来源"]
  ];

  return (
    <section className="safety-panel">
      {rows.map(([source, status, note]) => (
        <article className="safety-row" key={source}>
          <Badge tone={status === "可用" ? "green" : status === "只读" ? "blue" : "amber"}>{source}</Badge>
          <strong>{status}</strong>
          <span>{note}</span>
        </article>
      ))}
    </section>
  );
}

function EmptyState({ title }: { title: string }) {
  return (
    <section className="empty-state" role="status">
      <PackageSearch size={28} aria-hidden="true" />
      <strong>{title}</strong>
    </section>
  );
}

function Badge({ children, tone }: { children: React.ReactNode; tone: "green" | "amber" | "red" | "blue" | "slate" }) {
  return <span className={`badge ${tone}`}>{children}</span>;
}

function sourceTone(source: string): "green" | "amber" | "blue" | "slate" {
  if (source === "PersonalLocal") return "green";
  if (source === "OfficialCache") return "blue";
  if (source.includes("Review")) return "amber";
  return "slate";
}

createRoot(document.getElementById("root")!).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>
);
