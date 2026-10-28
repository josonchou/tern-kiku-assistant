# 03 受管工具定向恢复

Status: resolved
Type: task
Blocked by: none
Spec: ../spec.md

## 目标

在 `lib/tools.luau` 增加“按已选定的 pane 定向恢复”入口，供 Kiku Bar 使用；不改动既有 picker 流程。

## 文件边界

拥有 `lib/tools.luau`、`tests/tool_code.luau`、`tests/code_validation.py`。不修改 bar 模块、配置或文档。

## 契约

```lua
function M.restoreSelected(cx, paneId): ("restored" | "unmanaged" | "fallback" | "failed", string?)
```

- 先执行既有 `adoptRecords(cx)`（幂等）。`byPane[paneId]` 为空 → `("unmanaged", nil)`，不得 toast、不得动作。
- 受管工具若当前 session 不等于 `tool.session`，先 `cx.sessions:switch(tool.session)` 并核实当前 session；切换失败 → `failed`，不得在错误 session 下继续。
- 窗格 `exited ~= nil` → `fallback`，交给调用方原生 `unpark` 查看，不执行 Restart；未停放则 `failed`。
- 目标 tab：`tool.originTab` 仍存在且属于 `tool.session` 时用它；否则用当前聚焦窗格的 tab，再否则所属 session 的首个 tab。无 tab 或无可用 `tiledTarget` → `fallback`，不新建 tab、不移动其他窗格。
- 同归属已有另一工具实例 → `failed`，不换实例、不改记录。
- 归属变化先暂存旧 `key/originTab`，按新归属调用 `displayTool`。成功后更新索引并 `persist`；失败时按实际落点收敛：选中 pane 已在目标 tab 则保留新归属并 `persist`，否则恢复旧 `key/originTab` 与索引且不持久化；不通过布局操作回滚。
- `restore_tools` 的既有 picker、冲突选择与结果保持不变。

## 验收

`tests/code_validation.py` 与 `tests/tool_code.luau` 覆盖：

- `bar_restore_managed_tool_returns_origin_tab`、`bar_restore_orphan_reassigns_tab`、`bar_restore_conflict_stops_without_switching`、`bar_restore_unmanaged_pane_reports_unmanaged`、`bar_restore_identity_change_preserves_site`、`bar_restore_partial_failure_keeps_pane`：保留原有六个 Bar 场景。
- 跨 session 先切换再恢复；session 切换未到位时停止。
- 无可用 tab／tiledTarget 返回 `fallback` 且工具函数不 unpark；已退出停放工具返回 `fallback` 且不 Restart。
- float 失败但实际已移动到目标 tab 时归属新记录持久化；未移动到目标 tab 时恢复旧归属且不持久化。

断言要求：`state.samples == 0`、未创建程序、未 park/close/end 非目标窗格。新回归断言须针对旧行为能失败。

## 实施

复用 `displayTool`、`tiledTarget`、`tupleKey`、`persist`，不要复制第三份恢复逻辑。

## Result

- `M.restoreSelected` 返回 `restored` / `unmanaged` / `fallback` / `failed` 四态；跨 session 先切换并核实。exited 与无落点交原生恢复；冲突不改记录。
- 归属变更经 `displayTool` 后依实际 pane tab 收敛：已经落目标 tab 则持久化新归属，未落则恢复旧 key/originTab 与索引且不持久化，不回滚布局。原 `restore_tools` picker 行为未改。
- 保留原有六个 Bar 场景并新增跨 session、切换失败、无落点、exited 与两种 float 失败收敛场景。
- 验证：tool suite 51 场景／383 checks 通过；四套代码级套件合计 633 checks 全绿。隔离原生 GUI smoke 通过（既有 `tests/bar_native.py` 场景，不覆盖本轮新增分支），见 `/private/tmp/kiku-bar-native-rzk3onkr/`。
- 审查修复说明：跨 session 先切换并核实；exited 与无落点交 Bar 原生 unpark；展示失败根据 pane 实际落点持久化新归属或回滚旧归属索引，内存与持久记录保持一致。
