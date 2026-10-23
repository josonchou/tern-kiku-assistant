# 01 共享视图与侧栏 Block

Status: resolved
Type: task
Blocked by: none
Spec: ../spec.md

## 目标

提供窗口与 host 半部共用的展示模型约定，并实现能独立运行的侧栏 Block。

## 文件边界

拥有 `lib/agent_view.luau`、`lib/agent_block.luau`、`host.luau`、`plugin.toml` 的 `[[blocks]]` 声明。不得修改 `window.luau`、`lib/agents.luau`、`config.json` 或既有工具逻辑。

## 契约

- `agent_view` 提供 kv 键、状态 rank/标签/tone、Agent 图标、`basename`、工作树标签、陈旧分档；不依赖窗口 cx。
- Block 读取 `agents.model`（窗口半部生成的平铺行：分组头 + Agent 行，含 `path` 祖先链），维护折叠与选中，写 `agents.intent`。
- 300 ms / 500 ms 读取节奏由模型中的 `readMs` 决定；没有模型时显示空状态。
- 只使用 Block API：`tern.kv`、`tern.timer`、`tern.pane.list`、`tern.ui`、`cx:render`。
- `plugin.toml` 声明 `[[blocks]] id="agents" title="Agents" icon="sidebar" palette=false`。

## 验收

- Block 在真实窗口可创建、显示分组与 Agent 行、响应 j/k、Enter、左右折叠与列表点击。
- 模型更新后 500 ms 内重绘；窗格消失后定时器停止。
- 无模型、空列表、长中文标题、多个分组时不报错。

## 实施

先读取 `tdd` 与 spec 约定。实现后由主线程在隔离窗口验证，不在此 ticket 运行测试命令。

## Result

- `lib/agent_view.luau`：kv 键、五态映射、排序、陈旧三档、图标、工作树标签、basename。
- `lib/agent_block.luau`：BlockDef 读取 `agents.model`、折叠/选中、j/k、Enter、左右折叠、列表点击写 `agents.intent`；分组头不因自身折叠而消失。
- `host.luau` 注册 `kiku.agents`，`plugin.toml` 声明 `[[blocks]] palette=false icon="sidebar"`。
- 代码级 48 条断言覆盖状态、分档、标签、分组、选中、按键、意图与模型更新；隔离原生窗口验证渲染、按键与点击。
