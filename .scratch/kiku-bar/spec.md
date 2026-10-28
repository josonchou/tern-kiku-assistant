# Kiku Bar 快速查看与切换

Status: resolved

## 授权与来源

用户于 2026-10-28 通过 `grill-with-docs` 确认设计，随后调用 `implement-spec` 授权按本规范实施。产品与交互决定全文见 `docs/design.md` 的“Kiku Bar 快速查看与切换（2026-10-28，设计已确认，暂不实现）”一节（下文简称“设计记录”）；术语见 `GLOSSARY.md`；本地跟踪规则见 `docs/agents/issue-tracker.md`。

不推送、不建 PR；不覆盖用户 `config.json` 的既有值，只新增默认键。

## 完整范围

1. 新命令 `plugin.kiku.kiku_bar`，标题“Kiku：快速切换工作窗格”，默认键 `ctrl+cmd+k`（配置项 `barKeybinding`，空字符串表示不绑定键、只用命令面板），不依赖 Git、lazygit 或 `realpath`。
2. 打开时一次性采集当前窗口：`hosts`、`sessions`、`tabs`、`panes`、`agents`。每个工作窗格一条（排除 Carly 与 Kiku 侧栏自身）；包含已停放与已退出但仍存在的窗格；不覆盖其他 Tern 窗口。
3. 只列出本机与 `state == "connected"` 远程 host 的窗格；未连接 host 的窗格不出现，也不尝试连接。
4. `label` 单行组合 panel 标题、tab 标题、Git 分支与 cwd basename，按需补充 host 与 `parked`，超出原生宽度时按原生规则整体省略；空标题用类型／程序＋窗格编号回退。`detail` 按 `状态 · session name` 展示，状态在前、session 在后，超长随行尾省略；session 不再参与原生过滤。停放项不编造原 session／tab；完全重复的 label 按展示顺序追加消歧序号。
5. 排序：需要输入的 Agent → 明确报错的 Agent → 其他 Agent → 普通窗格；同级按 current host → current session → tab 位置 → pane id。
6. “明确报错”只取 `PaneInfo.error` 或 `AgentBlock.delivery_error` 非空。`exited` 只显示“已退出”，不算失败；`idle` 不显示“完成”；未知不伪装为空闲。
7. 确认选择时重新采集并核验：窗格仍存在、host 归属未变、远程仍连接；普通目标只聚焦，停放目标按 ticket 03 的受管工具恢复或原生恢复处理。
8. 取消、仅移动选中项、空候选、重复唤出、目标迁移与失败报告遵循设计记录的“已确认的交互约定”。
9. 不改变既有快捷键与命令行为；配置中出现未知字段仍报错。

## 共享实现契约

- `lib/bar_view.luau`（新，纯函数，不 `require("tern")`）：`M.build(opts) -> {Item}`；opts 见 ticket 01。禁止读／写 kv、启动 timer、访问 `cx`。
- `lib/bar.luau`（新）：`M.register(config, configError)` 注册命令；`M.open(cx)` 供测试直接调用。负责采集、picker、核验、导航与恢复分派；只使用传入的 `cx`，不注册常驻定时器或事件。
- `lib/tools.luau`（改）：新增 `M.restoreSelected(cx, paneId) -> ("restored" | "unmanaged" | "fallback" | "failed", string?)`。受管恢复会先进入所属 session 并核实；exited 窗格或无可用布局落点返回 `fallback`，由 `lib/bar.luau` 交给原生 unpark。
- `lib/config.luau` 与 `config.json`：新增 `barKeybinding`，默认 `ctrl+cmd+k`。
- `window.luau`：在 `toolsModule.register(...)` 之后同步 `require("./lib/bar").register(config, configError)`；`plugin.toml` 不变（没有新 Block）。
- Item 字段（picker 透传与核验身份）：`label`、`detail`、`icon`、`current`、`pane`、`hostId`、`hostKind`、`sessionId`、`tab`、`parked`、`priority`、`agent`。核验只能依赖这些字段与实时 SDK 快照，不得依赖 label 文本或列表位置。

## 不变量

- 不重启程序、不创建终端或标签页、不结束任务、不移动未停放的窗格。
- 不自动连接、重连或处理主机信任；不把远程窗格搬到本机。
- 同一次打开最多一个 picker；命令回调保持在 50 ms 内（一次 O(panes + tabs + sessions + hosts) 采集，无异步等待）。
- 失败保留现场；不静默重试，也不伪报完成。

## TDD 与验收接口

- 模型：`python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau`（读 `lib/bar_view.luau` 与 `tests/bar_code.luau`）。
- 导航：`python3 tests/bar_nav.py --luau /opt/homebrew/bin/luau`（读 `lib/bar.luau`、`lib/bar_view.luau` 与 fake `tern`／`cx`）。
- 工具恢复：`python3 tests/code_validation.py --luau /opt/homebrew/bin/luau [--case NAME]`。
- 原生：`tests/native_window.py` 的隔离 GUI（私有配置、daemon 与控制 socket、真实 `plugin link` 与 `reload_plugins`），不触碰日常窗口。
- 每个 ticket 先写失败场景，再实现到 green；不得删除或弱化既有断言，不得把未运行项写成通过。

## 任务图

- [01 候选模型与排序](issues/01-bar-view.md)：无依赖。
- [02 命令、选择器与导航](issues/02-command-navigation.md)：依赖 01。
- [03 受管工具定向恢复](issues/03-targeted-tool-restore.md)：无依赖。
- [04 使用文档](issues/04-docs.md)：依赖 02、03。
- [05 代码级与原生验证](issues/05-verification.md)：依赖 02、03。

## 完成规则

全部 tickets 解决并完成代码级与可行的原生验证后，将本规范标记为 `Status: resolved`。远程实机、跨主机与屏幕锁定等未覆盖项必须在对应 ticket 的 Result 中明确说明。

## 完成记录

- 集成分支 `feat/kiku-bar` 合并全部 tickets 与代码审查修复；实现落点为 `lib/bar_view.luau`、`lib/bar.luau`、`lib/tools.luau` 的 `restoreSelected`、`lib/config.luau` 与 `config.json` 的 `barKeybinding`、`window.luau` 的注册。
- 最终代码级验证：`tests/bar_validation.py` 48 checks、`tests/bar_nav.py` 69 checks、`tests/code_validation.py` 51 场景／383 checks、`tests/agents_validation.py` 133 checks，合计 633 checks 全绿。
- 原生验证：`tests/bar_native.py` 在隔离 Tern GUI 中通过选择器唤出、过滤后 Esc、跨 tab 导航、停放恢复（同 pane、同 zsh PID 未重启）与单飞；审查修复后再次运行同一驱动通过。证据见 `docs/verification.md`。
- 代码审查修复：跨 session 受管工具先切换并核实所属 session；已退出或无布局落点交原生恢复；展示失败按实际落点持久化或回滚归属记录。
- 未验证：远程／跨 host 导航与恢复、Linux、原生空候选提示，以及受管工具在 GUI 中的跨 session／exited／无落点分支（仅代码级覆盖）。

## Comments

- 2026-10-28 默认键位调整：真实 Tern 日志显示 `ctrl+cmd+k` 被默认层 `switch_session` 占用，插件绑定被丢弃（`plugin bind left out`），动作因此在 Settings › Keyboard 不可见。用户要求默认键不与原生冲突；默认改为 `ctrl+alt+k`，隔离 GUI 实测可绑定。详见 `docs/design.md` 的“默认键位调整（2026-10-28）”。

- 2026-10-28 视觉与国际化：命令标题 `Kiku: Jump to Pane`；选择器窗口居中；条目单行 `tab · ▸ panel · ○ session · ⎇ branch`，状态固定右侧，选中改卡片底色、隐藏对钩；分支通过 `cx.git:repo` 异步收集（300 ms 上限）。验证见 `docs/verification.md`。

- 2026-10-28 原型确认后的实施选择：隔离实测确认原生 picker 只有两个纯文本槽，且不支持 `::first-line`／`:has`；用户明确选择“保留原生，接受兼容版”。当前实现改为 panel 标题第一行、tab／分支／目录末段／session 合并辅助行，统一字号与主题色，状态固定右侧并隐藏 unknown；hover 沿用 sidebar 激活态，原生选中项为中性底色，不画整圈描边。完整 HTML 的独立文本层级与逐项标题状态色不在兼容版中提供。详见 `docs/design.md` 与 `docs/verification.md`。

- 2026-10-28 曾实施的单行自定义样式：用户查看 `style-native.png` 与 `style-native-narrow.png` 后曾授权实施。label 单行省略；detail 合并状态与 session；来源 current 灰底独立于导航选中；hover 暖底、2px 左内条、6px 圆角。**其中样式部分已按用户后续要求撤回，字段与排序部分保留**，见下条。

- 2026-10-28 恢复官方样式：用户要求撤回 `cx:pick` 的 CSS 覆盖。删除 `lib/style.luau` 的 `M.kikuBar` 与 `window.luau` 的 `tern.css("kiku-bar", …)` 注册，入口图标回到原生 `list`；只保留 label／detail 字段组装及既有排序、导航、恢复逻辑。选择器的外观、尺寸、位置与亮／暗主题均由 Tern 决定，也不再连带影响其他插件。验证见 `docs/verification.md`。
