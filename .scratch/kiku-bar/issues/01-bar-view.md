# 01 候选模型与排序

Status: resolved
Type: task
Blocked by: none
Spec: ../spec.md

## 目标

新增 `lib/bar_view.luau`：把一次 SDK 快照映射成 picker items，纯函数、无副作用。

## 文件边界

拥有 `lib/bar_view.luau`、`tests/bar_code.luau`、`tests/bar_validation.py`。不得修改 `lib/agents.luau`、`lib/agent_view.luau`、`window.luau`、`lib/config.luau`、`lib/tools.luau`。

## 契约

`M.build(opts) -> {Item}`；`opts`：

```lua
{
  panes = { PaneInfo }, agents = { AgentBlock }, tabs = { TabInfo },
  sessions = { ManagedSession }, hosts = { ManagedHost }, focusedPane = number?,
}
```

归属推导（不得猜）：

- pane → host：遍历 `hosts[*].panes`。同一 pane id 命中多个 host 时视为未知主机，不取其一。
- pane → tab：`pane.tab`；tab → session：`tabs[*].session`；session 名：`sessions[*].name`；host 名／kind／state：`hosts[*]`。
- current host：`hosts[*].current == true`；current session：`sessions[*].current == true`。
- 排除 `pane.kind == "carly"` 与 `pane.block == "kiku.agents"`。
- 只保留 host kind 为 `local`、或 host `state == "connected"` 的窗格；host 未知的窗格仍保留并显示“未知主机”。

Item 字段：`label`、`detail`、`icon`、`current`、`pane`、`hostId`、`hostKind`、`sessionId`、`tab`、`parked`、`priority`、`agent`。

`label` 组成：`标题 · 类型／程序 · 主机／会话／标签页`。

- 停放项第三段为 `主机／已停放`，不写 session 或 tab。
- 类型／程序：Agent 为 `Agent`（有 `command` 时 `Agent · <basename(command)>`）；terminal 为 `<basename(program)>`（缺省 `终端`）；原生 Block 为 `<pane.kind>`（缺省 `面板`）。
- 第三段优先 `session.name` 与 `tab.name`，其次 `tab.title`、`#<tab.position>`；未知写 `未知会话`／`未知标签页`；分隔符用 `／`。
- 标题为空时用 `<类型／程序> #<pane>`。
- 两项以上 label 完全相同时，这些项统一追加 ` · #<pane>`。

`detail`：`<状态>`，`cwd` 非空时追加 ` · <cwd>`，停放项追加 ` · 已停放`。

状态文字：

- Agent：`waiting_input` → 等待输入；`working` → 工作中；`idle` → 空闲；`exited` → 已退出；未知 → 状态未知。
- 终端：`exited` → 已退出；`busy` 或 `running` → 运行中；否则空闲；字段缺失 → 状态未知。
- 原生 Block：面板。

`priority`：`1` 需要输入的 Agent；`2` Agent 且 `pane.error` 或 `agent.delivery_error` 非空；`3` 其他 Agent；`4` 非 Agent。同级排序：current host 优先 → current session 优先 → 未停放优先 → `tab.position` 升序 → pane id 升序。

`icon`：Agent 有 command 时按 claude／codex／hermes／omp 映射（缺省 `app-omp`）；终端 `terminal`；原生 kind 映射 `git`／`file`／`globe`／`notebook`／`database` 等，未知 `puzzle`。不得 `require("./agent_view")` 或 `require("tern")`，保持纯函数。

## 验收

- 每个窗格一条，含停放与已退出；Carly 与 `kiku.agents` 不出现；未连接远程 host 的窗格不出现。
- label 可搜索到标题、类型／程序、host、session、tab；重名追加窗格编号。
- 排序与 priority 符合契约；字段缺失不伪造成空闲或完成。
- `python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau` 通过，并保留可读的检查数输出。

## 实施

先读取 `tdd` 与 `../spec.md`。测试用假快照直接调用纯函数，不加载 `tern`。

## Result

- 新增文件：`lib/bar_view.luau`、`tests/bar_code.luau`、`tests/bar_validation.py`。
- `M.build(opts)` 输入一次性快照：`panes`、`agents`、`tabs`、`sessions`、`hosts` 与可选 `focusedPane`；输出按 picker 契约排列的 item 列表，包含 label/detail/icon/current 及窗格、主机、会话、标签页、停放、priority、Agent 等身份字段。模块不 require Tern 或 `agent_view`，不修改输入。
- 排序按 priority → current host → current session → 未停放 → tab position → pane id；相同 pane ID 在多个不同 host 中出现时主机身份留空，不猜测。
- 验证：`python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau` 输出 `checks=48`；`python3 tests/agents_validation.py --luau /opt/homebrew/bin/luau` 输出 `checks=133`；`python3 tests/code_validation.py --luau /opt/homebrew/bin/luau` 全部列出的 40 个场景通过。Bar 测试覆盖过滤、歧义归属、连接状态、停放与退出、展示文本、图标、priority、同级排序、身份缺失与空输入，并回归终端运行记录及缺少 AgentBlock 的 agent pane 状态。
- 后续缺陷修正提交：`ae3a4f6`（`fix(bar): 修正窗格运行状态映射`）。
- 已知限制：验证使用假快照，不代表 Tern 原生 picker 或远程 host 的实机验收；停放窗格没有 tab/session 信息时仅显示 host 与“已停放”，不推断其原归属。
