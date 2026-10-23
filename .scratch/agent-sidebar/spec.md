# Kiku 助手 Agent 侧栏

Status: resolved

## 授权与来源

用户于 2026-10-23 完成 grill-with-docs 访谈并选择“进入规范与实施”。决定全文见 `docs/design.md` 的“Herdr Agent 侧栏迁移（2026-10-23，设计已确认，待实施）”；领域定义见 `GLOSSARY.md`，本地跟踪规则见 `docs/agents/issue-tracker.md`。不提交、不推送、不建 PR，不覆盖用户 config.json。

## 完整范围

1. 新增插件 Block `kiku.agents`，在每台本机 host 的每个标签页左侧显示侧栏；列表覆盖全部窗格（Agent、普通 shell、Git/File/Board 等原生 block，排除侧栏自身与 Carly）。远程 host 的标签页不注入，但列表仍展示远程窗格并允许跳转。
2. 窗口半部每秒采样 `cx.agents:list()`，把完整展示模型写入 `tern.kv`；Block 半部每 500 ms 读取并重绘。点击/按键意图由 Block 写 kv，窗口半部每 500 ms 处理。
3. 分组为 host（仅多 host 时）→ session；同一 session 下所有窗格同层并排，不按 tab 分组。窗格行缩进显示并按类别分行：主行（图标＋标题＋状态）、工作树行、模型行；组头不可跳转；j/k 跳过分组头与详情行，左右键折叠，Enter 跳转。Agent 用 Tern 状态，shell 用 busy/running/exited，其他 block 记为“面板”。
4. 状态映射与组内排序：等待输入 > 工作 > 未读完成 > 空闲 > 已退出；同状态按活动时间降序。保留 host／session 分组，组顺序固定，不随组内状态或活动变化重排。
5. 已见：该 Agent 窗格所在标签页成为当前显示标签页，或该窗格获得焦点。等待输入只在状态离开时清除。
6. 活动时间由窗口半部观测并持久化；首次无历史按状态兜底；窗口关闭期间的完成按「上次 working、当前 idle」推断。
7. 陈旧：2 分钟 / 1 小时 / 24 小时三档，只改变颜色，不新增分组、不自动删除、不显示时长文本。本轮仅调整热度标题颜色，参考 herdr-radar；保留其余样式与现有阈值。
8. 启用命令补齐本机 host 所有 session 的标签页并在新标签页继承；停用命令只关闭 kv 登记过的侧栏 Block。
9. 初始宽度：新建后收缩到最小再放宽到约 34 列（经验系数，实测最小 8 列、`+16` 得 32 列）；只应用一次，之后尊重用户拖动。
10. 多窗口：任意窗口写模型，最后写入者胜；意图带目标 pane，各窗口只处理自己窗口内的 pane。
11. 配置：`config.json` 保存用户可调项；`tern.kv` 只保存运行态。默认键 `ctrl+b>shift+a` 切换、`ctrl+b>a` 下一个需要关注。

## 共享实现契约

- `lib/agent_view.luau`：kv 键、状态排序/标签/tone、图标、`basename`、工作树标签、陈旧分档。纯函数，不依赖窗口 cx。
- `lib/agent_block.luau`：host 半部 BlockDef。读取 `agents.model`，维护折叠与选中；写 `agents.intent`；不使用 `cx.agents` 或布局 API。
- `lib/agents.luau`：窗口半部控制器。提供 `register(config, configError)`；负责采样、模型、已见、活动、Git 标签缓存、注入、登记、停用、跳转、意图和命令。
- kv 键：`agents.model`、`agents.enabled`、`agents.panes`、`agents.seen`、`agents.activity`、`agents.intent`、`agents.handled`。
- Block 标题固定 `Agents`；插件卸载前必须先停用，残留 Block 由 Tern 显示“块类型不存在”。
- 已知限制：`BlockCx.cols/rows` 不可靠，宽度只能经验收缩；远程标签页不能承载侧栏；`cx.agents` 是否包含远程 Agent 待实测。

## TDD 与验收接口

用户已确认真实 Tern 命令/按键/Block 为测试 seam。先写一个纵向失败场景并交主线程跑 red，再实现该行为，主线程跑 green。原生烟测使用隔离配置、daemon、控制 socket 与临时目录，不触碰日常窗口；headless `tern serve` 不加载插件，必须用带 `--control` 的真实窗口。

最终必须实际验证：启用后每标签页出现侧栏且焦点不变；五种状态呈现；短暂间隙不产生完成；等待输入持续；已见清除未读完成；分组与中文长标题对齐；三档陈旧只变色；本机与跨 session/host 跳转；停用只关登记的 Block；桥接延迟与预算。

## 任务图

- [01 共享视图与侧栏 Block](issues/01-agent-block.md)：无依赖。
- [02 窗口控制器与配置](issues/02-window-controller.md)：依赖 01。
- [03 使用文档](issues/03-docs.md)：依赖 02。
- [04 代码级与原生验证](issues/04-verification.md)：依赖 02。

## 完成规则

全部 tickets 解决并完成原生烟测后，将本规范标记为 resolved。实现或验证未覆盖的部分必须在 Result 中明确说明，不得把 macOS 单次烟测表述为完整回归。
