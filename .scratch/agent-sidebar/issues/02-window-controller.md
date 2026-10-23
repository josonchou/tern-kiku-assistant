# 02 窗口控制器与配置

Status: resolved
Type: task
Blocked by: 01
Spec: ../spec.md

## 目标

实现窗口半部的采样、模型、已见、活动时间、Git 标签、注入、停用、跳转、意图与命令，并接入配置与 `window.luau`。

## 文件边界

拥有 `lib/agents.luau`、`lib/config.luau`、`config.json`、`window.luau` 的接线。不得修改 Block 渲染或既有 worktree/tools 语义。

## 契约

- `agents.register(config, configError)` 注册 `toggle_agents_sidebar`、`next_agent_attention` 命令及默认键；不抢占 `Esc`/`Ctrl+C`。
- 启用时补齐本机 host 所有 session 的标签页；新标签页继承；停用只关闭 `agents.panes` 登记的 Block。
- 采样 1 秒写 `agents.model`（仅签名变化时递增 seq）；意图 500 ms；活动与已见写 `agents.seen`/`agents.activity`。
- 工作树标签使用 `cx.git:repo(cwd)` 并按 cwd 缓存，异步结果返回后重建模型；远程 cwd 只显示目录名。
- 跳转：本机 `layout:focus`；跨 host 依次 `hosts:switch`、`sessions:switch`、`layout:focus`。
- 宽度：创建后 `resize(pane,"right",-1000)` 再按经验系数放宽；失败不阻断创建。

## 验收

- 单窗口与多窗口均不重复注入；停用后无本插件 Block 残留。
- 状态、已见、活动与排序符合设计；点击意图约 500 ms 内跳转。
- 无配置时默认值可用；未知配置项与错误类型仍报错。

## 实施

先读取 `tdd` 与 spec 约定。主线程负责 red/green 与原生烟测。

## Result

- `lib/agents.luau`：1 s 采样、500 ms 读取意图、模型签名去重、已见/完成/活动时间持久化、Git 标签缓存、本机全标签页注入、宽度经验收缩、停用清理、跨 host/session 跳转、两个命令。
- `lib/config.luau` 新增 `agentsSidebar` 校验；`config.json` 增加默认值；`window.luau` 通过 0 ms 定时器延迟加载控制器，避免窗口入口超过 50 ms。
- 隔离原生窗口验证：启用/停用/再次启用、每标签页注入、模型桥接、Enter/点击跳转、h/l 折叠、停用只关登记 Block。
- 已知限制：宽度 34–37 列近似；`BlockCx.cols` 不可靠；远程标签页不注入；远程 Agent 可见性未实测。
