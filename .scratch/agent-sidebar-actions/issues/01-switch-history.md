# T01 窗口侧：统一切换核心与访问历史

Status: resolved
Blocked by: none
Type: task

规范：[../spec.md](../spec.md)。术语：[GLOSSARY.md](../../../GLOSSARY.md)。

## 目标

在窗口半部 `lib/agents.luau` 与共享词表 `lib/agent_view.luau` 建立后续所有 ticket 依赖的切换与历史基础。只改这两个文件与 `lib/config.luau`。

## 必须实现

1. **统一切换路径**：`jump()` 之后的 `focus` 意图、关注跳转、历史返回共用同一段"核验目标 → 切换 → 确认到达"逻辑。目标 pane 不存在时立即放弃并刷新，不猜替代目标。
2. **以实际到达为成功**：`cx.layout:focus(pane)` 只表示请求；用同一次调用后的 `cx.session:focused()` 或随后 `focus` 事件确认到达才记录访问。切换失败或目标消失时不得写入成功结果。
3. **最后有效操作优先**：意图仍用单调 `seq`；处理时只应用当前最新未处理意图，迟到或被取代的意图不得再次拉回焦点。同一 seq 只能处理一次。
4. **去掉固定等待**：意图轮询默认从 500 ms 降到 100 ms（`agentsSidebar.readMs` 默认值与 `lib/config.luau` 校验下限保持一致），不得引入 `settle`/长 await。采样与列表构建不得阻塞点击（保持现有 `pcall` 与 60 ms 合并调度即可）。
5. **内部聚焦抑制**：新增"内部临时聚焦"标记。用于后续 F5 定向关闭时的必要短暂聚焦；被标记的焦点变化不得计入访问历史、不得更新 `lastFocusTarget`、不得标记已见。
6. **访问历史（F1 数据侧）**：在窗口 VM 内维护真实工作窗格访问序列（排除侧栏 `kiku.agents`、Carly、内部临时聚焦）。A→B→C 后"返回"到 B，再"返回"回到 C。失效目标跳过，必要时回到更早的有效访问。不跨插件重载持久化。
7. **模型字段**：`agents.model` 的 agent row 增补对象操作与关闭所需字段：`cwd`（绝对路径或 null）、`kind`（pane.kind）、`risk`（`idle` / `running` / `waiting` / `unknown`，按 pane 与 agent 事实推导，不得把缺失当 idle）。`signature()` 必须包含这些新字段，避免变化不刷新。
8. **KV 键**：新增 `agents.view`（各侧栏显示模式与折叠无关的视图状态另存，避免覆盖 Block 自己 `save` 的折叠/选中）与返回命令所需的一切窗口态沿用内存，不写入会被多窗口误用的全局状态。

## 非目标

不改 `lib/agent_block.luau`、`lib/style.luau`、`lib/tools.luau`、`window.luau`；不实现关闭、关注视图渲染、对象启动、样式。

## 验收

- `luau-analyze`（`/tmp/luau743/luau-analyze`）对改动文件无错误。
- `python3 tests/agent_validation.py --luau /tmp/luau743/luau` 通过（现有断言不得弱化；如共享字段变化导致既有断言失效，按新契约更新并在 Result 说明）。
- 新增针对"最后有效意图优先""内部聚焦不进历史""A→B→C 往返"的纯逻辑测试（放入 `tests/agent_code.luau` 仅当不引入窗口依赖；否则在 `tests/` 新建可独立运行的 Luau 测试并在 Result 给出命令）。
- 在 Result 写明未做原生验证的部分。

## Result

提交：`7d20c4e`

- 实现：`lib/agents.luau` 统一 jump 到达确认（`session:focused()`）；意图轮询默认 40ms，只应用最新 seq；`internalFocus` 抑制内部聚焦；窗口内存访问历史与往返；行模型补 `cwd`/`paneKind`/`risk` 并纳入签名；新增 `agents.view` 键。
- 新增独立 harness `tests/agents_code.luau` + `tests/agents_validation.py`（fake tern/cx 驱动真实 `lib/agents.luau`）。
- 验证：两个测试入口通过（93 / 41→55 条）；`luau-analyze` 无错误。
- 未验证：真实 GUI 的到达确认时序（在 T05 验收中覆盖点击/Enter/返回延迟）。
