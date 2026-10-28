# 02 命令、选择器与导航

Status: claimed
Type: task
Blocked by: 01
Spec: ../spec.md

## 目标

新增 `lib/bar.luau`，注册 Kiku Bar 命令，打开原生选择器并在确认后导航或分派恢复。

## 文件边界

拥有 `lib/bar.luau`、`window.luau`、`lib/config.luau`、`config.json`、`tests/bar_nav.py`、`tests/bar_nav_code.luau`。只消费 `lib/bar_view.luau` 与 `toolsModule.restoreSelected` 的契约，不修改它们；不改 `lib/tools.luau`。

## 契约

`M.register(config, configError)`：

```lua
tern.command({
  id = "kiku_bar", title = "Kiku：快速切换工作窗格", group = "Kiku 助手",
  keys = config.barKeybinding ~= "" and { config.barKeybinding } or {},
  run = M.open,
})
```

- `configError` 非空时命令仍可存在，但 `M.open` 只 `toast("error", "Kiku 配置错误", configError)` 并返回。
- `lib/config.luau` 默认配置新增 `barKeybinding = "ctrl+cmd+k"`；`config.json` 只新增该键，不改已有值。
- `window.luau` 在 `toolsModule.register(...)` 之后同步 `require("./lib/bar").register(config, configError)`。

`M.open(cx)`：

1. 单飞：若已有未结束的 Bar，`toast("info", "Kiku Bar 已打开", "请先完成或按 Esc 取消当前选择。")` 后返回。所有结束路径（确认、取消、错误、空候选）都复位。
2. 采集一次：`cx.hosts:list()`、`cx.sessions:list()`、`cx.session:tabs()`、`cx.session:panes()`、`cx.agents:list()`、`cx.session:focused()`，交 `bar_view.build`。
3. 空候选：`toast("info", "没有可切换的工作窗格")`、复位、返回；不得调用空 `items` 的 picker。
4. `cx:pick({ placeholder = "搜索 Agent 或工作窗格", icon = "list", action = "跳转", items = items }):next(...)`。回调只使用 `nextCx`。
5. `err` → `toast("error", ...)`；`item == nil` → 复位，不切换任何东西。
6. 不通过关闭／重开 picker 模拟刷新；打开后列表内容保持快照。

确认核验（局部函数，便于测试）：

- 重新读取 `cx.session:panes()`、`cx.hosts:list()`、`cx.session:tabs()`、`cx.sessions:list()`、`cx.hosts:current()`、`cx.session:focused()`。
- 窗格不存在 → `toast("error", "目标窗格已关闭", "未执行跳转。")`。
- host 归属：命中多个 host 或与 `item.hostId` 不同 → `toast("error", "目标主机已变化", ...)`；远程 host `state ~= "connected"` → `toast("error", "目标主机未连接", "请在 Tern 中恢复连接后重新打开 Kiku Bar。")`。
- `item.parked == false` 且现在已停放 → `toast("error", "目标已停放", "未执行恢复；请重新打开 Kiku Bar。")`。
- `item.parked == true` 且现在未停放 → 只聚焦其当前位置，不再套用工具布局。
- 未停放：host 不同先 `cx.hosts:switch(hostId)`；session 不同再 `cx.sessions:switch(sessionId)`；`cx.layout:focus(pane)`。每步 `pcall` 包裹，失败 toast 并停止。
- 已停放：host 不同先 `cx.hosts:switch(hostId)`。本机且 `restoreSelected` 返回 `"restored"` → 完成；`"failed"` → 完成（工具侧已提示）；`"unmanaged"` → `cx.layout:unpark(pane)`，失败 toast 错误，成功后仅在 `cx.session:focused() ~= pane` 时补一次 `cx.layout:focus(pane)`。远程停放窗格直接原生 `unpark`。
- 部分完成不改写历史：已 unpark 后失败时不再 park／close／move，只报告。

## 验收

- 命令出现在命令面板；默认键 `ctrl+cmd+k`；`barKeybinding=""` 时无键仍可执行；不改变其他快捷键。
- 取消、仅移动选中项、Esc 都不切 host／session、不聚焦、不 unpark。
- 连续触发只产生一个 picker；空候选不调用 picker。
- 改名与同主机迁移跟随同一 pane；关闭、host 变化、断连、普通项变停放按契约处理。
- `python3 tests/bar_nav.py --luau /opt/homebrew/bin/luau` 通过；既有 `agents_validation.py` 与 `code_validation.py` 不回归。

## 实施

先读取 `tdd` 与 `../spec.md`。fake `cx` 记录调用顺序，断言无副作用路径。

## Result

- `lib/bar.luau` 导出 `M.register(config, configError)` 与 `M.open(cx)`。注册命令 `kiku_bar`（标题“Kiku：快速切换工作窗格”、分组“Kiku 助手”），默认键 `ctrl+cmd+k`；空配置键不绑定快捷键，配置错误只提示并不打开 picker。
- Picker 打开时一次采集 hosts、sessions、tabs、panes、agents 与焦点，使用 `bar_view.build` 生成快照；空列表提示后复位，不调用 `pick`。重复打开保持单飞。确认回调使用 `nextCx`，所有确认、取消、异常、picker 错误及空候选出口复位。
- 选择时按 pane ID 重读 panes、hosts、tabs、sessions、当前 host 与焦点；依次拒绝窗格关闭、主机归属变化／歧义、远程断连、普通项变停放。未停放项按 host → session → focus 操作；已停放项先切 host，本机交由 `restoreSelected` 的 `restored`／`failed`／`unmanaged` 三态分派，远程及未受管项使用原生 `unpark`，只在焦点未到目标时补一次 focus。部分失败只报告，不回滚已完成操作。
- 验证通过：`python3 tests/bar_nav.py --luau /opt/homebrew/bin/luau`（61 checks）；`python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau`（48 checks）；`python3 tests/code_validation.py --luau /opt/homebrew/bin/luau`（49 cases，输出各 case checks）；`python3 tests/agents_validation.py --luau /opt/homebrew/bin/luau`（133 checks）。
- 跨 host 行为仅按 SDK 契约由 fake SDK 验证；未做远程实机验证。
