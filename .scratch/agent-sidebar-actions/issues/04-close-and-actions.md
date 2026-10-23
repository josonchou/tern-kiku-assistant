# T04 定向安全关闭与对象上下文启动

Status: resolved
Blocked by: 01
Type: task

规范：[../spec.md](../spec.md) 的 F5 窗口侧与 F3 窗口侧。

## 目标

改 `lib/agents.luau` 的意图分支、`lib/tools.luau`，以及 `window.luau` 中注册命令的入口。不做 Block 渲染（T02 负责写意图）。

## 必须实现

1. **定向关闭（F5）**：处理 `act = "close"` 意图时，只关闭该意图指定的 pane。
   - 目标必须是当前窗口存在、且与意图记录的 pane/host/session/tab 一致的窗格；否则放弃、刷新，不猜测。
   - 必须走原生保护路径：`layout:focus(target)` → `cx:command("close_pane")` → 恢复原焦点；不得用 `layout:close` 代替有未保存内容的面板。
   - 这段内部聚焦必须使用 T01 的"内部聚焦抑制"标记，不得计入访问历史、不得更新 `lastFocusTarget`、不得标记已见。
   - 关闭成功以"目标 pane 实际消失"为依据（查询 `cx.session:pane` 或 `pane_closed` 事件）；未消失时保留列表并给出失败说明，不误报成功。
   - 取消（原生对话框）时不清理任何状态、不写成功。
   - 成功后清理该 pane 的活动/已见/完成/关闭风险记录，并刷新列表；最后一个内容 block 关闭沿用既有孤儿侧栏清理，浮窗仍计入标签页内容。
   - 不移除工作树、目录或分支。
2. **对象上下文启动（F3）**：处理 `act = "tool"` 意图（`tool = "omp" | "terminal" | "lazygit"`），以**意图记录的对象**（host/session/tab/cwd）为上下文，而不是当前焦点：
   - 新 omp：在对象所属会话新建标签页，cwd 用对象的实时绝对目录，创建成功后进入；不替换、不分割既有窗格。
   - 临时终端／lazygit：复用 `lib/tools.luau` 现有按"创建时 tab + 启动目录 + 工具类型"的实例与安全规则，只把来源上下文替换为对象。仍只支持本机 macOS/Linux，远程或不支持时明确拒绝。
   - 不新增执行通路、不安装依赖；异步回调不得把用户拉回旧工作区或覆盖用户后续操作。
3. **命令**：为"返回上一个工作窗格"注册命令与可配置快捷键（沿用 `config.json` 的 `agentsSidebar` 新键，默认空绑定或遵循既有命名惯例），行为使用 T01 的历史语义。

## 约束

- 窗口侧每次调用只有 50 ms 预算；不得引入长 `settle`/`await`。
- 不改变既有工具身份判定（以 pane 生命周期为准）、复用键、依赖门控与结束确认规则。
- 不把远程 cwd 当本机路径执行。

## 验收

- `luau-analyze` 无错误；`python3 tests/agent_validation.py --luau /tmp/luau743/luau` 通过。
- 隔离真实 Tern（私有配置/daemon/control socket/临时目录）至少验证：无未保存内容时关闭只影响目标且焦点回到原处；含未保存内容的 file pane 取消保留目标、保存后关闭目标；目标已消失时意图被安全忽略；`act=tool` 的 omp 新标签页 cwd 正确。
- 全部证据写入 Result，附临时实例已关闭的说明。

## Result

提交：`a95678a`

- 实现：`act="close"` 核验 pane/host/session/tab 后 `focus → close_pane → 恢复焦点`，内部聚焦被抑制；成功以 pane 消失为准并清理活动/已见/完成；`act="tool"` 以显式对象上下文启动；返回命令 `previous_agent_pane` 与 `previousKeybinding`。
- 修复（审查后，f264cc1）：跨 session 对象先 `sessions:switch` 再创建；关闭失败明确提示；对象目录改用 `PaneInfo.cwd`。
- 原生验证：guarded close 目标消失且焦点恢复；dirty file pane 的 Save/Don't Save/Cancel 均按预期；跨 session omp 新标签页落在对象会话且 cwd 正确；临时终端同样在对象会话。
- 未验证：跨 host；多窗口并发。
