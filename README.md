# agy-progress-tracker

一个用于 **T3 Code（Antigravity）** 和 **Google Antigravity CLI / IDE** 的原生插件（**Rule + `PreInvocation` Hook**），让 Agent 在执行多步骤任务时实时汇报阶段进度与关键细节，并通过轻量级 Hook 防止长任务中遗忘汇报。

## 效果示例

```markdown
**[AGY_PROGRESS|15%|调研前端框架与凭据模块结构]**

先查看现有前后端目录结构、状态管理与构建配置，确认接入新功能的改动范围。
```

```markdown
**[AGY_PROGRESS|55%|实现核心加密与切号守护逻辑]**

已完成底层配置解析，正在修改 `CredentialStore.ts` 与相关调用方，随后执行编译与自测。
```

## 核心特性

- **原生 Antigravity 插件结构**：独立目录安装，不污染或覆盖你现有的 `GEMINI.md` 与 `hooks.json`。
- **Markdown 友好排版**：加粗标题 + 空行分段，在 T3 Code 与 Antigravity UI 中都能清晰换行展示。
- **智能防遗忘 `PreInvocation` Hook**：
  - 读取当前会话 `transcript.jsonl` 尾部，仅分析当前用户回合；
  - 简单单轮问答或近期已汇报进度时直接返回 `{}`，不刷屏、不浪费上下文；
  - 连续多轮工具调用且超过 2 轮未汇报时注入防遗忘提醒，并自动提示上次汇报的百分比与阶段名，保持百分比单调递增；
  - 自带冷却机制与异常安全兜底，永不阻塞会话。

## 前置要求

- 已安装 **Node.js 18+**（确保 `node` 在 `PATH` 中可用）
- 在 T3 Code 中已至少登录过一次 Antigravity 账号

## 安装方法

先克隆本仓库到本地：

```bash
git clone https://github.com/oppfx/agy-progress-tracker.git
cd agy-progress-tracker
```

### Windows（PowerShell）

```powershell
.\install.ps1
```

可选参数：
- `.\install.ps1 -Target T3Code`：仅安装到 T3 Code 的 Antigravity 配置目录
- `.\install.ps1 -Target Standalone`：仅安装到独立版 `~/.gemini/config`
- `.\install.ps1 -Target All`：同时安装到上述两处
- `.\install.ps1 -Uninstall`：一键卸载

### macOS / Linux

```bash
chmod +x ./install.sh
./install.sh
```

可选参数：
- `./install.sh --target t3code` / `--target standalone` / `--target all`
- `./install.sh --uninstall`：一键卸载

### 原生 Antigravity CLI（可选）

如果本机装有独立 `agy` CLI，也可以直接用官方插件命令安装：

```bash
agy plugin install .
```

### 项目级共享（可选）

如果只想在某个 Git 仓库里对团队生效，直接把本目录放到该仓库的 `.agents/plugins/agy-progress-tracker/` 即可。

## 生效与开关

- 安装完成后，**重启 T3 Code 或新开一个 Antigravity 线程**即可生效。
- 如需临时关闭插件，可在对应 `config.json` 中添加：

```json
{
  "plugins": {
    "agy-progress-tracker": {
      "enabled": false
    }
  }
}
```

## 目录结构

```text
agy-progress-tracker/
├── plugin.json                   # Antigravity 原生插件清单
├── hooks.json                    # PreInvocation 生命周期钩子配置
├── hooks/
│   └── progress-reminder.mjs     # 零依赖 Node.js 防遗忘提醒脚本
├── rules/
│   └── AGENTS.md                 # 进度汇报格式与触发规范
├── install.ps1                   # Windows 一键安装/卸载脚本
├── install.sh                    # macOS/Linux 一键安装/卸载脚本
├── LICENSE
└── README.md
```
