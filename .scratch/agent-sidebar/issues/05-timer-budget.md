# 05 定时器预算与点击不跳转

Status: resolved
Type: bug
Blocked by: none
Spec: ../spec.md

## 现象

侧栏开启较长时间后，点击条目（标题、元信息、行内空白都试过）不再跳转到目标窗格；过一段时间又会自行恢复。现场日志显示该现象与插件定时器被停用同时发生。

## 根因

Tern 0.9.5 给每个插件回调 50 ms 预算；超时会中止回调并**停用该插件的整个 `timer` 钩子，直到重载**：

```text
WARN stencil_plugins: plugin hook exceeded its budget; disabled until reload plugin="kiku" hook="timer"
WARN stencil_tern: plugin handler failed plugin="kiku" hook="timer" error=runtime error: tern: timer exceeded 50 ms
```

采样（`tick`）、意图轮询（`intentTick`）与 Block 心跳共用这个钩子。钩子被停用后，Block 仍会响应点击并写入 `agents.intent`，但窗口半部不再轮询意图，表现为“能点、不跳转”；重载插件后恢复。`load` 钩子同样有 50 ms 预算。

## 变更

`lib/agents.luau`

- `build(cx, budgetMs)`：默认 20 ms 预算，逐窗格检查；超时整体放弃这一拍（不写入半份模型），下一拍重试。`closeOrphanTabs` 移出每秒采样，只在 `pane_closed` 与关闭流程里执行。
- `schedule` 承担跳转后的重建；`jump`、`processIntent`、`closeTarget`、`processClose` 不再在意图回调里同步 `build`。
- 新增独立宽度对齐链（`startAligning`/`alignTick`/`alignStep`，1 s）：每拍每个标签页最多一格 `resize`；`alignTab` 改为单步；`applyWidth` 不再先把分隔线收到最小值；新建立/移动过的标签页在定型窗口内不参与“用户拖动”的基准采纳。
- 补侧栏一次最多 3 个 `split`（`SIDEBARS_PER_PASS`），余下由采样拍接力；`agents.panes` 注册表按脏标记落盘。
- 每条定时器链先排下一拍再干活，并带自增 chain token，重新注册后旧链下一拍自行退出；`ensureTimers` 在 `focus`/`title` 事件里检测停摆并尝试重新注册。
- `writeSeenActivity` 改为 3 s 防抖。

`lib/agent_block.luau`

- 心跳每拍只读一次 kv 比对 `seq`；`renderModel` 记录 `busy`，工作字形最多 5 Hz 重建（原先 25 Hz）；`intent` 的 kv 读写加 `pcall`；`refresh` 失败不再截断链。

## 验收与证据

- `tests/agent_validation.py` 156 条、`tests/agents_validation.py` 111 条通过；`luau-analyze` 无错误。
- 隔离真实 Tern 0.9.5（私有 config/daemon/control + 本仓库 link）：14 窗格、6 标签页、2 会话；跨标签页点击跳转、`handled == intent`、模型跟随；`reload_plugins` 后仍可跳转；`disable`/`enable` 后模型重建；整段场景 `exceeded its budget` 0 次。
- 详细表格见 `docs/verification.md`「侧栏定时器预算与点击不跳转」；设计约束见 `docs/design.md` 同名小节。

## 遗留

- `disable` → `enable` 后个别标签页的侧栏可能停在最小宽度：`cx.layout:resize` 对该窗格返回 true 却不移动分隔线（0.9.5 实测），拖动分隔线可恢复；对齐链已避免对该情况反复叠加。
- 冷启动偶发 `load exceeded 50 ms`（`window.luau` 的 require 图）；本次未改动加载结构。
- Tern 会热载 `plugin link` 的插件，修复保存后用户实例已自行加载；实测跨会话点击 `intent 517 / handled 517`、`model.focused` 0.3 s 内跟随。其它机器上若仍是旧行为，`tern plugin reload` 或重启 Tern 即可。
