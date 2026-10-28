# 03 受管工具定向恢复

Status: claimed
Type: task
Blocked by: none
Spec: ../spec.md

## 目标

在 `lib/tools.luau` 增加“按已选定的 pane 定向恢复”入口，供 Kiku Bar 使用；不改动既有 picker 流程。

## 文件边界

拥有 `lib/tools.luau`、`tests/tool_code.luau`、`tests/code_validation.py`。不修改 bar 模块、配置或文档。

## 契约

```lua
function M.restoreSelected(cx, paneId): ("restored" | "unmanaged" | "failed", string?)
```

- 先执行既有 `adoptRecords(cx)`（幂等）。`byPane[paneId]` 为空 → `("unmanaged", nil)`，不得 toast、不得动作。
- 受管但 `managedNow` 为假 → `("failed", "工具身份未确认；未恢复或移动任何工具。")` 并 toast error。
- 窗格不存在、`exited ~= nil` 或 `parked ~= true` → `("failed", <原因>)`，不动作。
- 目标 tab：`tool.originTab` 仍存在且属于 `tool.session` 时用它；否则用当前聚焦窗格的 tab（`cx.session:tab_of(cx.session:focused())`）；再否则用当前 session 的第一个 tab。都没有 → `("failed", "没有可承载工具的标签页")`，不新建 tab、不移动其他窗格。
- 冲突：`tools[tupleKey(destination, tool.cwd, tool.kind)]` 存在、不等于本工具且仍存活 → `("failed", "该归属已有同类工具")`；不打开另一个实例，也不改记录。
- 没有可用 `tiledTarget(destination, tool.pane, preferred)` → `("failed", ...)`；不创建新分屏。
- 归属变化时先删除旧 `tools` 键，更新 `tool.key`、`tool.originTab`，再写回索引；随后调用既有 `displayTool`。
- `displayTool` 成功 → `persist(tool)`，返回 `("restored", nil)`；失败 → `("failed", <该步原因>)`，保留已 unpark 的现场：不回滚、不重新停放、不关闭、不重试。
- `restore_tools` 的既有 picker、冲突选择与结果保持不变。

## 验收

在 `tests/code_validation.py` 的 `CASES` 与 `tests/tool_code.luau` 增加：

- `bar_restore_managed_tool_returns_origin_tab`：原 tab 存在 → 回原 tab、右下角 PiP、聚焦。
- `bar_restore_orphan_reassigns_tab`：原 tab 消失 → 当前 tab 恢复，归属键与 originTab 更新并持久化。
- `bar_restore_conflict_stops_without_switching`：新归属已有同类工具 → `failed`，两个实例都保持原状。
- `bar_restore_unmanaged_pane_reports_unmanaged`：普通已停放窗格 → `unmanaged`，无 toast、无 unpark。
- `bar_restore_identity_change_preserves_site`：`managedNow` 失败 → `failed`，不 unpark／移动／结束。
- `bar_restore_partial_failure_keeps_pane`：unpark 成功但 float 失败 → `failed`，窗格保持已恢复现场、不关闭、不重停。

断言要求：`state.samples == 0`、未创建程序、未 park/close/end 非目标窗格。

`python3 tests/code_validation.py --luau /opt/homebrew/bin/luau` 全绿，既有 42 个场景不回归。

## 实施

先读取 `tdd` 与 `../spec.md`，复用 `displayTool`、`tiledTarget`、`tupleKey`、`persist`，不要复制第三份恢复逻辑。

## Result

- 新增 `M.restoreSelected(cx, paneId)`，先认领受管记录并以 `byPane` 判定 unmanaged；未受管窗格返回 `("unmanaged", nil)`，不 toast、不 unpark。
- 目标标签页优先使用仍属于工具 session 的 `originTab`；否则使用当前聚焦窗格标签页，再否则当前 session 的首个标签页；没有可用标签页时失败，不创建 tab。
- 冲突的存活同类工具会导致 `failed`，不改变双方现场。身份不匹配、已退出／未停放、无 tiled target 或展示步骤失败均保留现状；展示部分失败不回滚已 unpark 状态，不关闭、重停或重试。成功后持久化。原 `restore_tools` picker 行为未改。
- 新增 CASES：`bar_restore_managed_tool_returns_origin_tab`、`bar_restore_orphan_reassigns_tab`、`bar_restore_conflict_stops_without_switching`、`bar_restore_unmanaged_pane_reports_unmanaged`、`bar_restore_identity_change_preserves_site`、`bar_restore_partial_failure_keeps_pane`。
- 验证：`python3 tests/code_validation.py --luau /opt/homebrew/bin/luau` 全绿，48 个场景通过（原有 42 个及新增 6 个）；新增场景均断言 `state.samples == 0`、未创建程序，非目标窗格未被停放或关闭。
- 已知限制：本 ticket 的验证使用 SDK fixture；未覆盖原生 GUI、远程 session 与真实 Tern 布局故障。
