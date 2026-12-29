# Kiku 助手（Kiku Assistant）

仓库名称：`tern-kiku-assistant`。稳定插件 ID 为 `kiku`；本地目录和远端仓库名称不因本说明而变更。本插件目前只支持 macOS/Linux 本机操作，不支持远程环境；远程功能留待后续统一实现。

Kiku 助手在 Tern 中创建、发现和管理 Git 工作树，并安全关闭对应的标签页工作环境；提供按标签页与启动目录复用的 lazygit 与临时终端画中画、基于当前目录的 tiled nvim 编辑窗格、**Kiku Bar v2** 双栏窗格快速切换面板，以及实时展示 Antigravity 订阅额度的 **`kiku/agy-usage`** Widget 小组件。

## 安装

需要支持 **Tern 0.9.58+**（命名 UI `[ui.bar]` / `[ui.dialog]`、`overlay.modal`、以及 `--modal-fill` / `--fill-*` / `--*-tint` 主题语义变量）。工作树创建、打开和管理需要本机 Git；移除及强制移除另需本机 `realpath`。lazygit 仅供 lazygit 工具使用，缺失时不影响工作树操作、临时终端或 nvim；nvim 仅用于打开编辑器窗格，缺失时该命令隐藏，其他功能不受影响；`kiku/agy-usage` 小组件需本机可执行 `agy usage --json`（可通过 `executables.agy` 或 `~/.local/bin/agy` / `PATH` 解析）。lazygit 启动环境还须能使用 Git。依赖按功能独立门控，不自动安装程序。Git、lazygit、nvim、realpath 和 agy 均可在插件配置中指定单个可执行文件路径；配置路径不可用时会回退本机 `PATH`，两者均不可用才停用相应功能。Tern 由 Finder／daemon 启动时继承的 `PATH` 可能不含用户 shell 配置里的目录（例如 Homebrew）；插件会用本机**交互登录 shell**（`SHELL -ilc`，包含 `.zshrc` 等交互配置）读取用户 `PATH`，并把结果并入 lazygit 启动路径与依赖解析；结果按本次插件运行缓存。显式配置始终优先。临时终端使用 Tern 默认 shell，不另设 shell 配置。

交互面板（工作树创建、管理、重名复用选择及各级安全确认）均已全量迁移至 `[ui.dialog]` + `overlay.modal` 原生 Liquid Glass 模态框。

```bash
tern plugin link ~/Workspace/tern-kiku-assistant
```

这是本地开发目录示例，请替换为实际仓库路径。本仓库采用官方独立插件分发布局：仓库根目录本身就是插件包，Tern 直接链接并热加载该目录。开发链接会监听目录变化，`.git` 元数据刷新也可能触发重载；重载后插件会按记录认领 pane 仍存在的工具，pane 已消失的旧记录不再授予归属。此布局不消除热重载这一已知限制。使用 `tern plugin list` 查看加载状态，命令面板的 **Reload plugins** 可手动重载。

## 快捷工具

快捷键均可配置，默认值如下：

| 操作 | 快捷键 |
| --- | --- |
| 打开 lazygit | **Ctrl+B → Option+G** |
| 打开临时终端 | **Ctrl+B → t** |
| 打开 nvim | **Ctrl+B → Ctrl+E** |
| 结束当前工具浮窗 | **Ctrl+B → Shift+Q** |

**lazygit** 与**临时终端**都默认在来源窗格右下角打开 Tern 原生 PiP，使用同一套创建、复用、恢复和结束流程。启动目录取当前聚焦 block 的可靠绝对 `PaneInfo.cwd`，包括 OMP/agent、Git、File 等非终端 block；不追溯最初来源，也不强制切到 Git 根目录。目录未知时拒绝，不把原生 block 的 file/root `path` 猜作目录。非 Git 目录仍可打开临时终端；lazygit 会在创建任何 pane 前执行 `git rev-parse --is-inside-work-tree`，不是 Git 仓库时直接提示并停止，不启动 lazygit，也不会自动执行 `git init`。

**单实例按“创建时的 tab + 启动目录 + 工具类型”区分**。同一 tab、同一启动目录下，lazygit 和临时终端各保留一个受管实例；从该 tab 内另一个同目录窗格打开，会复用同一个对应工具。两种工具可以同时显示，不自动收起对方。不同 tab 或不同启动目录互不混用。目录采用 Tern 继承到的绝对路径，不额外合并符号链接别名。

**nvim block 是当前标签页内的 tiled 编辑窗格**，不浮动、不进入 PiP：以聚焦 pane 的绝对 `cwd` 为启动目录（并作为目录参数传给 nvim，等价于 `nvim <目录>`），在来源窗格右侧分屏并聚焦。同一 tab + 启动目录再次打开会聚焦已有窗格；记录写入插件 kv，插件重载后仍可复用，不同 tab 或目录各开一个。nvim 退出后由 Tern 原生关闭该窗格，插件通过 `pane_closed` 清除记录，不轮询 pane 状态；用户原生关闭时同样清除。它不参与 Shift+Q 结束、Park 恢复或重载认领，生命周期交给 Tern 原生；在 Agent 侧栏与 Kiku Bar 中按原生「终端 · nvim」出现。不带文件参数，也不提供额外启动参数配置。

启动目录和创建 tab 是固定归属：从 A 启动的终端 `cd` 到 B 后，从 A 再打开仍找回它，不重置其内部目录。手动将工具移到另一 tab 后，从原 tab 再打开会带回原实例。每次打开恢复默认形态——两者都回到右下角 PiP、应用配置尺寸并聚焦——而不是保留手动拖动、缩放或停靠位置；不会重启程序或重排无关 block。`lazygitSize` 与 `terminalSize` 分别配置宽高比例，默认均为 `[1, 1]`，请求所属窗格区域内宿主允许的最大尺寸。

两种工具都使用原生 PiP 的聚焦放大、失焦小卡片、调整尺寸、拖动、展开、贴边隐藏和停靠。尺寸使用 Tern 的 `FloatOpts.size`，设置的是 glance 尺寸，聚焦仍由原生放大；宿主会裁限实际尺寸，因此默认尽量放大，但不保证全屏或覆盖整个 tab。插件不自动调用 Zoom；原生展开仍由用户操作，且只填满所属窗格区域。原生 **stash** 贴边隐藏仍留边缘标签；Tern 原生的 **Park pane** 使用 **park** 收进会话牌堆，二者不同，插件不再提供自己的收起快捷键。停放保留程序与任务，再次打开可以恢复原实例。

命令面板的“恢复收起的工具”列出按 pane 归属仍然有效的停放 lazygit 与临时终端（包括插件重载后按记录认领的实例）：原归属 tab 存在时回到原 tab；原 tab 已消失时，显式恢复到当前 tab 并重新建立归属。若已有同键实例，先选择打开已有实例或取消，原停放实例保持原样，不自动关闭任意一个。来源窗格单独关闭不再主动收起或结束工具；关闭整个 tab、会话或宿主仍遵循 Tern 原生规则，插件不复活已结束的进程。

**Shift+Q 结束当前工具浮窗，包括 lazygit 与临时终端，不操作普通窗格**。收起交给 Tern 原生 **Park pane**：插件按 pane 归属继续管理已停放的实例，不要求由插件触发停放。结束需确认，默认取消，确认框展示该窗格实时的标题、目录与前台命令（或“无前台命令”），不再写死程序名。确认后按 pane ID 关闭，不删除终端中创建的文件。裸 **Esc／Ctrl+C** 交给程序，插件不拦截；lazygit 自身的切换、关闭和退出仍使用原生操作。

**block 外观完整沿用 Tern 原生样式**：插件不再为激活 block 安装自定义描边，也不隐藏原生顶部渐变线；tiled、PiP、float／studio 与 zoom 状态的边框、发光和焦点提示均由 Tern 自己绘制。

**启动不显示内部命令**：临时终端沿用 Tern 默认交互 shell（登录参数与 shell integration 不变），插件通过私有启动目录和宿主 `spawn` 钩子在该 shell 启动前静默记录 PID，供排障与记录使用，不再向终端键入 `printf`／标记。lazygit 直接用 `Launch.command` 在创建时启动，不向 shell 键入命令，因此创建流程不等待提示符。其 `PATH` 来自交互登录 shell 并前置私有 Git bridge，因此 lazygit 启动的编辑器、diff／合并工具与普通终端使用同一套程序路径。默认 shell 不是受支持形态时，插件保留窗格并提示原因，不静默降级。

**安全模式**：工具归属只由「记录时的 pane ID + 主机、会话、归属 tab、启动目录」决定；pane 仍存在且是 terminal／agent 窗格即管理，不再校验 PID、父进程或启动代次。因此原生 Restart 后的同一 pane 仍可复用、被原生停放和结束，插件重载后也会按记录认领仍存在的 pane；pane 不存在时不认领任何对象。代价是：重启后的空 shell 仍可被停放／关闭，Shift+Q 关闭的可能已不是原来的 lazygit 或终端任务；确认框以实时 pane 信息呈现。不承诺多个窗口并发打开时全局唯一。

重载前已停放的旧终端，可从 Tern 原生 **Parked panes**（默认 **Ctrl+Shift+↑**）恢复；这是原生视图恢复，不会重新执行启动命令。

工具创建调用抛异常时，插件不会因“暂未看到新窗格”就自动重试。存在候选时等待其确认关闭后解除占位；没有可观察候选时保留“不确定结果”状态，请先通过原生界面检查，再重载插件解除。这样避免重复启动，但不承诺异常自动回滚。

插件仅在确认来源属于本机且目录可知时执行本机操作；远程上下文、主机或来源目录未知时拒绝，不把远程路径当成本机路径。配置的可执行程序路径应指向单个可执行文件，而不是 shell 命令；显式路径存在且可执行时优先，未配置、失效或不可执行时回退到本机 `PATH`，并说明实际使用路径；两者均不可用时停用相应功能并说明本机、程序、配置位置及原因。独立的 `realpath` 缺失只影响移除与强制移除，不影响创建、打开或快捷工具；`nvim` 缺失只隐藏 nvim 命令，其余功能不受影响。命令面板会按依赖隐藏不可用的启动项；快捷键或直接调用仍会检查依赖并提示，不会先创建终端再报告缺失。

快捷键动作 ID：`plugin.kiku.open_lazygit`、`plugin.kiku.open_terminal`、`plugin.kiku.open_nvim`、`plugin.kiku.end_tool`、`plugin.kiku.restore_tools`、`plugin.kiku.kiku_bar`。程序路径配置的键为 `executables.git`、`executables.lazygit`、`executables.nvim`、`executables.realpath`、`executables.agy`。原有 `defaultPath`、`keybinding`、`manageKeybinding` 语义及用户覆盖保持不变；新增 `worktreesPath` 作为集中默认目录，新增 `barKeybinding` 与 `agyUsage` 配置块。以下示例展示可配置字段，不要求覆盖现有用户配置：

```json
{
  "worktreesPath": "~/.tern-kiku/worktrees",
  "defaultPath": "../app-worktrees",
  "keybinding": "ctrl+b>shift+g",
  "manageKeybinding": "",
  "barKeybinding": "ctrl+alt+k",
  "lazygitKeybinding": "ctrl+b>alt+g",
  "terminalKeybinding": "ctrl+b>t",
  "nvimKeybinding": "ctrl+b>ctrl+e",
  "endToolKeybinding": "ctrl+b>shift+q",
  "lazygitSize": [1, 1],
  "terminalSize": [1, 1],
  "executables": {
    "git": "",
    "lazygit": "",
    "nvim": "",
    "realpath": "",
    "agy": ""
  },
  "agyUsage": {
    "enabled": true,
    "intervalSec": 300,
    "manualCooldownSec": 30,
    "timeoutMs": 15000,
    "maxBackoffSec": 1800,
    "rateLimitMinBackoffSec": 900
  },
  "agentsSidebar": {
    "columns": 34,
    "sampleMs": 1000,
    "readMs": 40,
    "visibleRows": 30,
    "showModel": true,
    "toggleKeybinding": "ctrl+b>shift+a",
    "nextKeybinding": "ctrl+b>a",
    "staleRecentMs": 120000,
    "staleIdleMs": 3600000,
    "staleOldMs": 86400000
  }
}
```

路径留空时使用本机 `PATH`。`worktreesPath`、`defaultPath`、`keybinding` 和 `manageKeybinding` 的说明见下方“配置”。

## Kiku Bar v2 快速切换

**Kiku: Jump to Pane**（默认 **Ctrl+Alt+K**）打开基于 Tern 0.9.58 命名 UI（`[ui.bar]` + `overlay.modal`）构建的 **Liquid Glass 双栏模态命令条**；也可从命令面板运行，或在 Tern `settings.json` 中通过 `keybinds` 重绑定 `plugin.kiku.kiku_bar`（配置项 `barKeybinding` 设为空字符串可取消默认绑定）。样式全面适配 Tern 0.9.58 主题语义变量（`--modal-fill`、`--modal-filter`、`--fill-*`、`--*-tint` 等）与原生线性图标。

### 0ms 瞬开、自动定位与分组展示

- **全覆盖候选**：列出当前窗口下本机及已连接远程主机上的全部工作窗格（终端、Agent、原生 Git / 文件 / 浏览器 / 看板 / 数据库 / 画布等面板，以及已停放和已退出但仍存在的窗格）；仅排除 Carly、已下线的 Kiku 侧栏自身、其他 Tern 窗口及未连接的远程主机。
- **0ms 瞬开 + 异步 Git 补全 + 实时刷新**：打开时不阻塞等待 Git 查询，先以即时快照挂载并在异步 `cx.git:repo` 返回后原地补全分支与项目名；打开期间每 1.5s 自动刷新运行状态与右侧预览。
- **打开即定位当前正激活 block**：空搜索态默认选中并自动 `scroll_into_view` 滚动到当前聚焦的窗格（带 `当前` 标）；若之前切换过窗格，也会保留 `上次`（MRU）标记方便回跳。
- **无重复分层展示**：Tab 分组头仅保留 `[Tab 色点] Tab · Session` 与计数（绝不在组头猜测或重复堆砌分支）；每个 block 行第一行展示标题、简称模型胶囊（如 `Neon` / `Opus` / `Codex`）或原生面板类型胶囊（如 `Git` / `文件` / `浏览器`），第二行用线性图标展示各自的 `branch`、`folder (cwd)`、`box (project ≠ cwd)`、`parked` 与 `globe (host)`。
- **精准图标识别**：`claude` / `codex` / `hermes` / `omp` 使用各自应用图标；AGY 与其他未识别 Agent 统一使用通用 `sparkle` 图标，不再误标为 `omp`。

### 搜索、分类过滤与右侧实时预览

- **6 个分类标签**：顶部提供 `全部`、`待处理`、`Agent`、`终端`、`面板`（涵盖 Git / 文件 / 浏览器等全部非终端、非 Agent 原生块）与 `已停放`，支持点击或 **`⌘]` / `⌘[`** 循环切换。
- **高级搜索语法**：支持 `@w`/`@wait`（待处理）、`@a`/`@agent`、`@t`/`@term`（终端）、`@g`/`@git`、`@f`/`@file`、`@b`/`@browser`、`@o`/`@panel`、`@r`/`@remote`、`@p`/`@parked`、`#分支`、`~项目`，解析后在搜索栏生成语义胶囊；搜索过程中保持 Tab / Session 分组结构并对命中子串做 `.kb-hl` 高亮。
- **Pane ID 反查与多 Agent 协作**：完整保留 13 位精准 integer Pane ID 并纳入检索（支持直接输入数字或 `#<PaneID>` 反搜）；按 **`⌘I`** 复制纯 Pane ID 并自动关闭，按 **`⇧⌘I`** 复制极简协作引用（`Tern pane <ID> (<cwd>@<branch>)`）并自动关闭，也可直接点击右侧预览头部的 `#<PaneID>` 胶囊复制。
- **右侧只读预览栏**：同步读取选中窗格的真实内容——Agent 最近对话摘要（`cx.agents:transcript`）、终端尾部输出、文件内容、浏览器 URL/错误与 Git HEAD/暂存未暂存变更统计（`< 780px` 窄窗自动折叠）；支持行内快回与原地操作（见下表）。

### 快捷键一览

| 快捷键 | 功能 | 说明 |
| --- | --- | --- |
| **`⌃N` / `⌃P`**（或 **`↓` / `↑`**） | 上下选择 | 在主列表或 `⌘K` 菜单中循环移动选中项并同步右侧预览 |
| **`⌘]` / `⌘[`** | 切换分类 | 在 `全部 / 待处理 / Agent / 终端 / 面板 / 已停放` 间切换 |
| **`↵`** 或 **`⌘1–9`** | 跳转 / 编号直达 | 聚焦原窗格（若已停放则原位/原归属恢复），不改变无关布局 |
| **`⌘I`** | 复制 Pane ID | 复制纯数字 Pane ID 到剪贴板并自动关闭 Kiku Bar |
| **`⇧⌘I`** | 复制 Agent 协作引用 | 复制 `Tern pane <ID> (<cwd>@<branch>)`（无目录时回退短标题，多主机补 host）并自动关闭 |
| **`⌘R`** | 行内快回 Agent | 展开输入框直接调用 `cx.agents:ask` 回复，不离开当前窗格 |
| **`⌘D`** | 清除未读提醒 | 调用 `cx.session:clear_alert` 原地消红点 |
| **`⌘P`** | 原地停放 / 恢复 | 调用 `park` / `unpark` 原地切换并刷新状态 |
| **`⌘.`** | 中断运行中 Agent | 发送 `cx.agents:interrupt`（Ctrl+C） |
| **`⌘⌫`** | 关闭选中窗格 | 原地关闭窗格并刷新列表 |
| **`⌘K`** | 更多窗格操作 | 打开次级动作菜单（支持复制目录路径、停放、中断、关闭等） |
| **`Esc`** | 逐层退出 / 关闭 | 优先退出行内快回或 `⌘K` 菜单，再按关闭 Kiku Bar 并保持原焦点不变 |

## AGY 订阅用量小组件（`kiku/agy-usage`）

当 `config.json` 中 `agyUsage.enabled` 为 `true`（默认开启）时，Host 侧单源轮询模块（`lib/agy_widget.luau` + `lib/agy_usage.luau`）会通过本机 `agy usage --json` 采集 Antigravity 订阅剩余配额并注册为 Tern 原生 Widget（`kiku/agy-usage`），窗口侧（`lib/agy_chrome_css.luau` + `ui/kiku.css`）同步渲染动态底轨与卡片样式：

- **原生 `tern.chrome.widget` 体验**：在 Tern Widget 栏配置 `kiku/agy-usage` 即可启用，完整支持小组件编辑态拖拽排序、右上角 `×` 原生移除、悬停卡片以及 `text / ring / bar / graph` 四种原生样式切换。
- **双池胶囊与双色底轨**：胶囊以 Antigravity 图标起头，采用 `Gemini 80% 71%   Claude 89% 94%` 空格呼吸排版（优先依据 `description` 判断池内模型，当前账号无 GPT 模型时不误标 `/GPT`），底部附带 2px Gemini 蓝 / Claude 橙双段进度轨，低余额（≤25% / ≤10%）自动切换黄/红告警。
- **352px 分组进度条悬停卡**：悬停展开原生卡片，按模型池分组展示 Gemini 蓝星 / Claude 橘星品牌图标与实际可用模型清单，每条桶位左列展示 `5h / 7d` 及本地化 UTC 重置倒计时、右列对齐加粗百分比，并附带 4px 蓝/橙横向进度条与底部原地一键刷新。
- **防风控调度与可切换刷新频率**：Session Daemon 单源轮询（多窗口共享同一份 `tern.kv` 持久化缓存）、单飞防重入、**默认 30s 手动刷新冷却**以及针对限流（429）/超时的指数退避（默认 900s 起、上限 1800s）。卡片底部内置原生分段切换条（`5m / 10m / 15m / 30m / 1h / 手动`），点击即生效并跨重启持久化；修改 `config.json` 的 `agyUsage.intervalSec` 后重载会自动采用新配置。
- **路径解析**：优先读取 `config.json` 的 `executables.agy`，其次回退 `~/.local/bin/agy` 与本机 `PATH`。

## Agent 侧栏

> **状态：已下线（2026-10-27）。** 侧栏 Block、命令、事件与采样定时器都不再注册，`agentsSidebar` 配置项保留但当前不生效；实现与测试完整保留。重新启用需在 `lib/features.luau` 把 `agentsSidebar` 设为 `true`，并在 `plugin.toml` 恢复 `[[blocks]]`（`id = "agents"`）声明，两者必须同时生效。以下为下线前的行为说明。

**Kiku：切换 Agent 侧栏**（默认 **Ctrl+B → Shift+A**）在本机每个标签页左侧打开或关闭侧栏；**Kiku：跳到下一个需要关注的 Agent**（默认 **Ctrl+B → A**）依次聚焦“等待输入”或“完成未读”的 Agent。快捷键可在 `agentsSidebar` 配置中覆盖，不抢占裸 `Esc`／`Ctrl+C`。

- 侧栏不显示全局标题或计数栏，直接展示会话树。列表覆盖全部会话与标签页的**所有窗格**：Agent、普通 shell，以及 Git／File／Board 等原生 block；侧栏自身与 Carly 不列出。层级为 host（存在多个 host 时）→ session → tab（仅当同一 tab 有多个窗格）→ 窗格；单窗格 tab 不额外加层，直接以普通行显示。tab 头可折叠：左侧箭头、原生 tab 颜色点、tab 名（用户命名优先，否则取布局首块标题）、共享工作树／分支（仅当组内一致）、15px 分屏缩略图与右对齐块数。窗格行挂在组头下的缩进列里，用一条 1px 竖轨表示归属，自身不带描边盒子；同 tab 内按布局左／上先排序，标题重复且共享元信息时收成单行类型／程序行，不再重复标题与工作树。选中行使用主题色的 2px 内条加淡色底，与 Tern 自带列表一致；行距比 Tern 的 16px 区块间隔紧凑（组头间距 10px、行间 1px）。点击任意一行都跳转；侧栏的选中态跟随 Tern 当前聚焦的 block，而不是侧栏自己的内部状态。
- 版式跟随 Tern 自身的设计词汇：标题与状态用界面字体（`--sans`），工作树、分支与模型用等宽字体（`--mono`），颜色全部取自主题 token（`--t1`～`--t4`、`--l1`～`--l3`、`--chip-bg`、`--accent`），亮度层级由实测计算样式确认，深浅主题都按同一套规则渲染。
- Agent 使用 Tern 的五种状态；普通 shell 与原生 block 用窗格类型和前台程序区分（终端 · zsh、终端 · pnpm dev、文件、Git、插件、浏览器等），不再一律显示“就绪／面板”。工作中的 Agent 行以旋转字形脉冲与主题色区分。
- host／session 组的位置固定；session 内的 tab 单元按组内最高状态（等待输入 > 工作中 > 完成未读 > 空闲 > 已退出）排序，同状态按原生 tab 顺序，不按活动时间跳动；tab 内窗格按布局屏位排序。关注视图仍是跨 tab 的全局视图，等待输入优先，完成按活动时间排序。
- 分屏缩略图用嵌套 row／col 表示右／下分屏，15px 内等分格子（真实比例会产生不足 1px 的格子），当前选中／焦点块用主题色标出；选中块在其他 tab 或缩略图外时，退回该 tab 的布局焦点。缩略图只读，点击它仍然折叠 tab。
- 热度沿用 2 分钟／1 小时／24 小时分档：标题从近期的主文字色与更重的字重，逐步转成更淡的两级灰。热度只影响标题明度与字重；不额外分组、不自动删除。行距、内边距等紧凑度属于独立的外观要求（见上一条），不随热度变化。
- 完成状态一直保留到该 Agent 所在标签页成为当前标签页或该窗格获得焦点；“等待输入”只在 Agent 恢复工作后清除。
- 侧栏内 `j`/`k` 移动并跳过分组头，`Enter` 跳转，`←`/`→` 或 `h`/`l` 折叠／展开分组；鼠标点击组头同样折叠／展开，组头的折叠箭头（展开朝下、折叠朝右）与计数保持不变。点击窗格行跳转。跳转会切换到目标 session，必要时先切换 host。
- 侧栏只注入本机 host 的标签页。远程会话的 Agent 仍可显示并跳转，但远程标签页不会出现侧栏（需要在该机器安装本插件）。
- 窗口半部每 1 秒采样、Block 默认每 500 ms 读取（配置 `readMs` 达到 100 ms 时 Block 沿用该值）；点击/Enter/关注/返回四类跳转共用同一「核验目标 → 切换 → 确认到达」路径，意图轮询默认 40 ms。隔离实测（macOS，控制通道开销已计入/扣除）见 `docs/verification.md`。
- 每行窗格右侧有一个独立的 **× 关闭**入口，悬停该行或选中时出现（未激活时不占视觉、也不可点），与跳转区域分开：空闲窗格直接关闭；运行中、等待输入或状态未知时先弹默认取消的风险确认。确认后仍走 Tern 原生关闭，未保存内容继续由原生「保存／不保存／取消」保护。关闭成功后清理关注与访问历史；失败保留条目，不误报成功，也不删除工作树、目录或分支。
- 底部固定 **关注** 与 **操作** 两个入口（也可用 `a` / `o`）。**关注**切换紧凑视图，只列「等待输入」与「完成未读」，不受树折叠影响，空态可切回完整树；模式按各自侧栏分别记住，跳到其他标签页不强制切换。**操作**显示当前对象并可改选（不会跳转），再提供新 omp、临时终端、lazygit、打开 nvim 与「查看详情」；新 omp 在对象所属会话新建标签页，临时终端、lazygit 与 nvim 沿用既有实例复用与安全规则，均只支持本机对象，目录未知或远程对象会说明原因。
- **Kiku：返回上一个工作窗格**记录本次运行中当前窗口的真实访问历史（含原生点击与快捷键，不含侧栏与内部临时聚焦）。A→B→C 后返回到 B，再返回到 C；失效目标跳过。默认不绑定快捷键，可在 `agentsSidebar.previousKeybinding` 配置，命令面板始终可用。
- 新建侧栏时以布局树最左上方的普通窗格为锚点，不再跟随当前焦点；已有侧栏不自动归位。侧栏仍是普通分屏，复杂上下布局不保证整列通高，原生移动和 zoom 仍可改变其位置或可见性。
- **跨标签页宽度统一**：Tern 没有设置窗格宽度的 API，插件按分屏比例统一所有标签页（含其他 session）的侧栏宽度。启用时以当前标签页的侧栏为基准，之后每 2 秒纠偏一次、切到某标签页时也会立即校正；侧栏在布局树的任意层级都能定位（含上下分屏、嵌套分屏），按它占整窗的比例对齐。
- **拖动即新基准**：手动拖动某个侧栏后，这个宽度会成为新的统一基准——被拖动的标签页保持不动，其余标签页在约 2 秒内跟到这个宽度；连续拖动以最后一次为准。拖动不会被拽回。
- 精度：Tern 的 `resize` 接受小数列（实测 0.5 列有效），实测三个标签页可完全一致（比例差 0）。浮动窗格没有分隔线，不参与对齐；窗口整体缩放时保持的是比例而不是固定列数。
- 命令 **Kiku：统一所有标签页的侧栏宽度** 以你当前标签页的侧栏为基准，立即对齐其余标签页；改完宽度后执行一次即可重设基准。
- 初始宽度约 34 列：Tern 不提供窗格列数，插件在创建时按经验收缩一次，之后可自由拖动分隔线。
- 标签页里除侧栏外的最后一个块被关闭后，侧栏不保留空标签页：插件会关闭该侧栏，标签页随之消失；仍有浮窗或其他块时保持标签页。
- 运行态（模型、已见、完成、活动时间、侧栏 pane 登记、意图序号）写入 `tern.kv`；用户可调项在 `config.json`。
- **卸载插件前先执行“切换 Agent 侧栏”停用**，关闭已登记的侧栏 Block；未停用就卸载会留下 Tern 原生的“块类型不存在”占位视图。

## 工作树使用与安全

默认创建快捷键：先按 **Ctrl+B**，松开后再按 **Shift+G**（大写 G）。也可以在命令面板搜索 **Kiku 助手: 新建 Git worktree** 或 **Kiku 助手: 管理 Git worktree**。

1. 在本机 Tern 中进入项目或任一已有 worktree，聚焦对应终端。
2. 依次按 **Ctrl+B → Shift+G**，选择创建方式：
   - **新分支 + worktree**：先选择创建基准，再输入新分支名。
   - **已有分支 + worktree**：筛选本地分支或已获取的远程跟踪分支；已检出的本地分支不显示。远程分支会先让你确认本地跟踪分支名。
   - **Detached worktree**：先选择创建基准，再输入工作树名称，不增加分支。
3. 选择完整目标路径，或选 **其他目录…** 自行输入；新分支与 Detached 的目录选择框会显示所选基准及提交短哈希。
4. 选择打开位置，默认 **新标签页**，也可选 **当前标签页**；确认后开始创建。当前标签页模式在发起操作时的来源窗格右侧新增终端并聚焦，保留原有窗格、程序和标签页名称。

创建基准默认是**发起操作时的当前 HEAD**，也可筛选本地分支或已获取的远程跟踪分支。已在其他 worktree 检出的分支仍可作为基准。选择分支后会固定其当时的提交，后续分支移动或路径重试不会改变创建起点；这不会切换来源分支，也不会为新分支建立 upstream。需要跟踪远程分支时，请使用“已有分支 + worktree”。

选择框支持输入筛选、上下键选择、回车确认。选择框或输入框中按 **Esc** 取消整个创建流程，包括最后的打开位置选择；位置确认前不会执行 `git worktree add`。打开位置每次重新选择，不记忆上次选择；Git 执行中请等待完成。

分支名中的 ASCII 空格会转为 `-`，`/` 保留。例如 `feature/login page` 变成 `feature/login-page`，对应嵌套目录。名称会先通过 Git 校验。

原目录的未提交修改留在原处；新目录使用已提交内容。插件不自动 fetch，不复制 `.env`，不安装依赖，也不执行额外初始化脚本。Git 自身配置的 hooks、过滤器仍按 Git 正常行为运行。

### 管理已有 worktree

从本机仓库内的命令面板运行 **Kiku 助手: 管理 Git worktree**，或配置独立的 `manageKeybinding` 快捷键。选择当前仓库中 Git 登记的 worktree 后，可选择 **打开／切换**、**关闭工作环境**、**移除** 或 **强制移除**。目录已不存在的登记改为 **清理失效登记**。列表包括 Git 或其他工具直接创建的 worktree；插件根据 Git 仓库身份和本机 pane cwd 发现有效标签页，优先复用，若有多个匹配项则让你选择。仅在没有可复用环境时，打开操作才询问 **新标签页／当前标签页**，默认新标签页；关闭时没有有效绑定则拒绝，不会新建标签页。

打开／关闭前会核对实际 Git root 与所选登记路径；目标 `.git` 失效而回退到父仓库时拒绝，不误用父工作环境。新建结果也会检查目标本身仍是 Git 根，打开失败时保留已创建的 worktree。合法符号链接父目录仍受支持，按 Git 登记的规范路径打开。

当前标签页指发起本次操作时所在的标签页，而不是异步操作完成时的焦点位置。来源窗格关闭、移走或归属失效时停止打开，不改在其他位置或新标签页打开；已创建的工作树保留，并提示其路径。新终端从目标工作树根目录启动，不向已有终端发送 `cd`；已有有效环境始终优先，不重复创建或搬动其他标签页中的窗格。

关闭只作用于选定的绑定标签页，并检查其中全部 tiled／floating pane。只有各窗格当前均可确认属于目标工作树时才允许继续；混合工作树、非 Git 目录或归属不明的标签页需要手动关闭窗格，不能按最初启动目录认领。终端和 agent 还必须明确空闲；锁定的会话、未保存文件、运行或排队的 Notebook、无法确认安全状态的工具都会被拒绝。Database 等没有充分可核验运行状态的原生面板需要手动关闭。

确认列表默认选取消，明确显示目标 session／tab ID，并逐项列出将关闭的 pane。选择“查看 pane”可检查完整位置信息；预览里的输入不会修改文件或关闭对象，回车返回原确认列表，Esc 取消整个关闭流程。最终确认后重新检查环境身份、pane 集合和安全状态；预览期间的变化不会被返回操作重新认可。

关闭不移除 worktree、目录或分支，不提供强制关闭。预期的安全拒绝直接显示原因及手动处理建议；部分关闭失败时报告已关闭的 pane 并停止，不继续扩大操作范围。

移除仅针对身份已确认、未锁定且干净的 linked worktree；主工作树通过最新 Git 登记中的主工作树项识别，与发起操作的来源 worktree 分开。界面检查 tracked、untracked、ignored 文件、隐藏索引标记、Detached HEAD 的本地／远程分支及标签保护、未完成 Git 操作及其恢复状态，以及当前窗口内 tiled、floating、parked pane 的 cwd、原生 path 和本机 file URL。可见本机 pane 缺少可核实位置、host 归属不明、身份不符或安全状态不完整时拒绝；pane 的位置已不存在（目录或文件已删除）不阻塞移除，其原始路径仍参与目标包含关系判断；远程 pane 不按本机路径误判。确认弹窗（`[ui.dialog]` + `overlay.modal`）完整展示目标路径（带复制按钮）并默认聚焦 **取消**；最终确认会重新审查 Git 登记、仓库身份、文件／索引／refs、未完成 Git 操作和可见 pane；状态变化即停止。成功后只移除目标目录及 Git 登记，保留分支和其他工作树。

强制移除用于明确放弃目标工作树中的本地修改、未跟踪文件、忽略文件、未解决冲突、未完成 Git 操作及其恢复数据（包括 autostash），或无分支／标签保护的 Detached 提交。整个流程在同一个 Liquid Glass 模态对话框内分三步完成，不再额外打开下方分屏 Canvas 窗格：

1. **审阅只读风险清单**：按类别分组、可滚动展示目标中的本地修改、未跟踪与忽略文件、未解决冲突、未完成 Git 操作及恢复数据，以及未受分支或标签保护的 Detached 提交，超长清单会明示截断与余量；滚动不会误关弹窗。
2. **完整路径核验**：点击 **继续：输入完整目标路径** 后切换至路径输入步骤，输入框初始为空，必须输入与目标完全一致的完整路径；路径不符会在弹窗内原位报错并允许重试或返回清单。
3. **最终外部确认**：默认聚焦 **取消**，明确确认无外部环境使用后才执行移除。

任一步按 Esc 或点击取消均不执行移除。最终确认前插件会重新检查 Git 登记、仓库身份、HEAD／分支、风险清单、refs、未完成 Git 操作标记与当前窗口可见 pane；相关状态变化会取消本次操作并要求重新审阅。

强制入口只在上述复查一致时执行一次 `git worktree remove --force -- <path>`，保留对应分支；它不会自动关闭程序，也不会越过主工作树、锁定或目录仍存在的失效登记、仍被可见环境使用、嵌套 worktree／子模块、路径身份不符或状态无法确认等硬保护。不自动 unlock、删除分支、清理登记或重试。Git 移除失败或超时可能已部分删除目标内容或登记；提示不代表事务回滚。不要据此认定目录／登记完整保留，也不要自动补救或重试，请先检查目录与 `git worktree list` 的实际状态。

目录已不存在的失效登记（Git 标记 PRUNABLE 且目标路径不存在）在管理菜单中以 **清理失效登记** 取代移除／强制移除。确认前重新核对登记、来源仓库、嵌套关系与 refs；确认后只执行一次 `git worktree remove -- <path>`，删除 Git 登记并保留分支，不删除任何文件或目录，也不顺带清理其他失效登记。锁定、bare、主工作树、目录仍存在或身份无法确认的登记仍拒绝。

Worktree 管理操作面板与各安全确认弹窗均由 `[ui.dialog]` 原生承载，**强制移除** 及危险确认按钮直接使用原生危险态视觉样式（`--bad`），不再依赖旧版 `picker-danger` 固定下标 CSS 规则。

插件仅能检查当前窗口可见的本机会话；其他窗口、外部终端及其他工具的使用情况仍须由操作者确认。它不保证检测所有外部进程或跨窗口原子性，也不会自动关闭这些外部环境。完整真实验证记录见 [`docs/verification.md`](docs/verification.md)。

无法完整审查的嵌套仓库、子模块、嵌套 worktree、无效或锁定登记、隐藏索引标记及身份未知状态均拒绝移除。普通移除拒绝未解决冲突，以及目标 worktree 中未完成的 merge／autostash、cherry-pick、revert、rebase、sequencer 或 bisect 状态；可以先保存内容并手动结束或中止操作，也可以通过**强制移除**明确放弃冲突及操作恢复数据。强制入口不自动执行 abort／continue，不把已识别的冲突或操作标记视为未知状态；格式异常或无法读取的状态仍拒绝。审查需要 Git 支持 `for-each-ref --include-root-refs`，且能读取目标 worktree 的 private Git 状态；不支持或无法确认时拒绝移除，不作隐式降级。安全状态读取以及移除／强制移除前的最终 Git 检查，均以命令级 `core.fsmonitor=false` 绕过陈旧文件监视缓存，不改写 Git 配置；路径安全检查依赖系统 `realpath`（macOS/Linux），命令不可用或身份无法确认时拒绝移除。

## worktree 目录规则

新建 worktree 的默认目录是 `~/.tern-kiku/worktrees/<项目名>-<分支名>`；分支名中的 `/` 会在目录名里转成 `-`，默认目录只占一层。`worktreesPath` 可覆盖，兄弟目录候选仍然保留。选择目录时按以下顺序生成候选：

1. `worktreesPath`（默认 `~/.tern-kiku/worktrees`）下直接拼 `<项目名>-<分支名或工作树名称>`。项目名取主工作树的目录名，裸仓库会去掉结尾的 `.git`；名称中的 `/` 全部换成 `-`。
2. 列出已有 linked worktree 的父目录；从 linked worktree 发起时优先其父目录。这些候选只拼 `<分支名或工作树名称>`，同样把 `/` 换成 `-`，不再按仓库名分层。
3. 加入 `config.json` 中的 `defaultPath`，去重；同样只拼扁平名称。
4. 如果以上都没有候选，使用主仓库的上一级目录。
5. 自动候选已存在时从 `-2` 起追加序号，列表展示最终路径；目录名超过 240 字节时按 UTF-8 字符边界截断并追加 `-<8 位十六进制>` 稳定哈希。

例如主仓库为 `/Users/you/Workspace/app`，还没有其他 worktree，新分支为 `feature/login`：

```text
~/.tern-kiku/worktrees/
└── app-feature-login/       # 新分支 feature/login
```

`worktreesPath` 和 `defaultPath` 的相对路径以主仓库目录解析；“其他目录”输入的相对路径以来源工作树的根目录解析。三者均支持绝对路径及 `~/`。`worktreesPath` 设为空字符串时关闭集中默认目录。

第 2 步与 lazygit **0.65.1** 对齐，源码固定在 commit `17cb09fa7b08bc96d9f0e81b91f4720fc1a36700`。

## 配置

编辑插件包根目录的 `config.json`；从源码链接安装时，对应仓库根目录的 `config.json`：

```json
{
  "worktreesPath": "~/.tern-kiku/worktrees",
  "defaultPath": "../app-worktrees",
  "keybinding": "ctrl+b>shift+g",
  "manageKeybinding": ""
}
```

- `worktreesPath`：新建 worktree 的集中默认目录，默认 `~/.tern-kiku/worktrees`。其下直接生成 `<项目名>-<分支名或工作树名称>` 单层目录，名称中的 `/` 转为 `-`；空字符串关闭该候选。
- `defaultPath`：额外的候选父目录，排在集中默认目录和已有 worktree 父目录之后。空字符串表示不添加。
- `keybinding`：创建 worktree 的快捷键。`>` 分隔先后按下的组合键，`+` 表示同时按下；空字符串回退到 `ctrl+b>shift+g`。
- `manageKeybinding`：管理 worktree 的独立快捷键，格式相同；空字符串表示不绑定，仍可从命令面板运行。
- `barKeybinding`：打开 Kiku Bar 的快捷键；默认 `ctrl+alt+k`，空字符串表示不绑定快捷键。
- `lazygitKeybinding`、`terminalKeybinding`、`nvimKeybinding`、`endToolKeybinding`：对应快捷操作的快捷键；默认分别为 `ctrl+b>alt+g`、`ctrl+b>t`、`ctrl+b>ctrl+e`、`ctrl+b>shift+q`。收起使用 Tern 原生 **Park pane**，不再有插件键位。
- `lazygitSize`、`terminalSize`：对应工具 PiP 的 `[宽度比例, 高度比例]`，默认均为 `[1, 1]`，请求所属窗格区域内宿主允许的最大尺寸。两个数都必须大于 `0` 且不超过 `1`，例如 `[0.8, 0.7]`；新建、复用和停放恢复时都会应用。实际尺寸受 Tern 限制，不保证精确百分比或全屏，不修改 nvim 分屏尺寸。
- `executables.git`、`executables.lazygit`、`executables.nvim`、`executables.realpath`、`executables.agy`：对应程序的本机可执行文件路径；留空或路径不可用时从本机默认目录 / `PATH` 回退查找。Git、lazygit、nvim、realpath、agy 各按依赖门控对应功能，不会自动安装程序。
- `agyUsage`：AGY 订阅用量小组件配置。`enabled` 启用开关（默认 `true`）；`intervalSec` 默认轮询间隔秒数（`0` 表示仅手动刷新，或 `60–86400`，默认 `300`，也可在悬停卡片底部的分段开关中随时切换 `5m / 10m / 15m / 30m / 1h / 手动`）；`manualCooldownSec` 手动刷新冷却秒数（`10–600`，默认 `30`）；`timeoutMs` 命令超时毫秒（`3000–60000`，默认 `15000`）；`maxBackoffSec` 指数退避上限秒数（默认 `1800`）；`rateLimitMinBackoffSec` 限流最小退避秒数（默认 `900`）。
- `agentsSidebar`：Agent 侧栏配置。`columns` 是目标列数（只影响新建侧栏，之后尊重拖动）；`sampleMs` 是窗口采样间隔，`readMs` 是意图轮询间隔（Block 读取默认 500 ms，配置值达到 100 ms 时沿用）；`visibleRows` 是列表最大可见行；`showModel` 控制工作树标签后是否附加模型；`toggleKeybinding`／`nextKeybinding` 对应两个动作；`staleRecentMs`／`staleIdleMs`／`staleOldMs` 是 2 分钟、1 小时、24 小时三档，必须递增；`previousKeybinding` 是“返回上一个工作窗格”的快捷键，空字符串表示只用命令面板。
- 原有配置字段仍按原语义读取，新增字段采用默认值；不必将示例完整复制到已有配置中。未知字段或字段类型错误会明确报错，并阻止新工具启动，不会静默使用默认配置。`hideToolKeybinding` 已随收起动作移除；旧配置若保留该字段会被当作未知配置项，需要删除。

修改后在 Tern 命令面板执行 **Reload plugins**。Tern 用户 `keybinds` 可以绑定动作 `plugin.kiku.create_worktree`；用户设置优先于插件快捷键。如果插件快捷键与 Tern 内置键位冲突，Tern 会忽略该绑定，命令面板入口仍可使用。macOS 的 `cmd+alt+w` 已用于关闭标签页。

## 错误处理与边界

- 已存在的目录不会覆盖，即使它是空目录；可保留输入并改路径重试。
- 已存在的新分支名不会覆盖；可修改名称或改为“已有分支”方式。
- 执行前重新检查分支占用，Git 仍负责最终的并发冲突检查。
- Git 返回失败或超时后不自动删除目录、分支或 Git 留下的记录；必要时先运行 `git worktree list` 检查实际结果。
- worktree 创建成功但标签页打开失败时，保留 worktree 并通过提示显示路径。
- 创建过程中切换 Tern 会话，结果仍在原来的本机会话打开；若原会话已关闭，则保留 worktree 并报路径。
- 仅支持 macOS / Linux 本机仓库；Tern 管理的远程会话会被拒绝。Windows、iOS、web 不支持。普通终端里手动运行的 SSH 嵌套会话不在支持范围内；远程功能留待后续统一实现。
- 没有首个提交的仓库没有可用 HEAD；插件会显示 Git 错误。先完成首次提交再使用。
- 普通终端需要正常报告当前目录（Tern 默认 shell integration）；其他来源 block 的目录以 `PaneInfo.cwd` 为准。
- 外部程序缺失时按功能停用并说明：`executables.<name>` 无效会回退 `PATH`；进程 `PATH` 未命中时还会经本机交互登录 shell 解析一次。交互登录 `PATH` 也会并入 lazygit 启动路径，确保其外部编辑器与合并工具可用；仍找不到才提示不可用。

## 开发和验证

插件无需构建；Python、Node 不是运行依赖。运行时需要 Tern/Luau，各功能独立检查程序：工作树操作需要 Git，移除／强制移除另需系统 `realpath`，lazygit 工具需要 lazygit 和 Git；临时终端只沿用 Tern 默认 shell。Python 3 用于代码级和原生集成验证。

```bash
# 为编辑器生成与本机 Tern 匹配的声明文件（已 gitignore）
tern plugin types .

# 不启动 Tern 的隔离逻辑验证（先自行提供 Luau CLI 路径）
python3 tests/code_validation.py --luau /path/to/luau
python3 tests/code_validation.py --luau /path/to/luau --case same_tab_different_source_reuses
python3 tests/bar_validation.py --luau /path/to/luau
python3 tests/bar_nav.py --luau /path/to/luau
python3 tests/agy_usage_validation.py --luau /path/to/luau

# 真实 Tern/Git 工作树与 Kiku Bar 原生 GUI 回归
python3 tests/integration.py
python3 tests/integration.py --worktree-native
python3 tests/bar_native.py

# 依赖隔离与快捷工具（工具组包含独立 serve Restart 回归）
python3 tests/integration.py --dependencies-only
python3 tests/integration.py --tools-only
python3 tests/integration.py --lazygit-only
python3 tests/integration.py --lazygit-non-git-only
python3 tests/integration.py --lazygit-config-errors-only
python3 tests/integration.py --lazygit-missing-git-only
python3 tests/integration.py --lazygit-missing-lazygit-only
```

测试使用独立 Tern 配置、测试插件副本和临时 Git 仓库，不修改日常 Tern 配置。快捷工具与 `--worktree-native` 使用正常 GUI 与私有 daemon；macOS 验收期间需保持本机桌面解锁。worktree 原生定向回归显式把 `worktreesPath` 设为测试临时目录，避免使用日常工作树目录。lazygit 的真实 wrapper 显式使用私有配置目录，不能只依赖宿主环境变量隔离其配置。测试结束会关闭实例；报告、截图和日志保留在打印出的临时目录。Linux 需要可运行 Tern 的图形环境，尚未实测。

代码级验证在隔离的 Tern SDK 边界替身中执行生产 Luau 命令／事件逻辑，不能证明真实 Tern 的布局、焦点、shell 握手及生命周期时序；实际执行的代码级与原生检查及其限制见 [验证记录](docs/verification.md)。

目录结构：

```text
plugin.toml              # 插件清单（窗口、宿主入口与 ui.bar / ui.dialog 声明）
window.luau              # 原生创建／管理流程、异步 Git 操作及工作树标签页绑定
host.luau                # 宿主 spawn 钩子（记录工具 PID）与 agy-usage 小组件启动入口
ui/
  bar.luau               # Kiku Bar v2 双栏 Liquid Glass 模态 UI
  dialog.luau            # 统一的 pick / prompt / actions / confirm / risk 原生模态 UI
  kiku.css               # Tern 0.9.58 主题语义变量样式表
lib/config.luau          # 配置字段与默认值
lib/features.luau        # 功能开关（当前关闭 Agent 侧栏，实现保留）
lib/executables.luau     # 本机外部程序解析、探测和功能门控
lib/bar.luau             # Kiku Bar v2 数据收集、MRU/实时预览与原地动作分发
lib/bar_view.luau        # Kiku Bar 候选排序、分组、Pane ID / 模型 / 类型标签格式化
lib/dialog.luau          # window 侧统一 [ui.dialog] 弹窗会话封装
lib/agy_usage.luau       # AGY 订阅用量 JSON 解析、UTC 重置倒计时与退避策略
lib/agy_widget.luau      # Host 侧 AGY 用量小组件单源轮询与 kv 缓存
lib/tools.luau           # 固定 tab/启动目录实例、pane 归属与两类工具 PiP/停放管理
lib/tool_identity.luau   # 工具记录、私有启动交接目录与 pane 归属的持久化
lib/lazygit_launch.luau  # 私有 Git 执行桥与 lazygit 启动环境
lib/style.luau           # 样式定义与测试断言兼容基线
lib/worktree.luau        # Git porcelain 解析、路径和创建参数
lib/manager.luau         # 本机跨会话 pane 与工作树身份匹配
lib/removal.luau         # 共用的移除审查与路径边界检查
config.json              # 用户可编辑配置
README.md                # 安装、使用与开发说明
tests/                   # SDK 边界逻辑验证、Luau 断言与真实 Tern/Git 集成测试
GLOSSARY.md              # 已确认的领域术语
docs/design.md           # 已确认的设计
docs/verification.md     # 验证记录
```

卸载链接，不删除项目文件：

```bash
tern plugin unlink kiku
```

## 参考

- [Tern Window API](https://docs.stencil.so/tern/reference/api-window.html)
- [Tern Shared API](https://docs.stencil.so/tern/reference/api-shared.html)
- [Tern 插件包与清单](https://docs.stencil.so/tern/concepts/packages.html)
- [lazygit 0.65.1 worktree 创建流程](https://github.com/jesseduffield/lazygit/blob/17cb09fa7b08bc96d9f0e81b91f4720fc1a36700/pkg/gui/controllers/helpers/worktree_helper.go)
