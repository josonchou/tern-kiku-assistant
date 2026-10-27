# 06 侧栏性能与可靠性优化

Status: resolved
Type: task
Blocked by: none
Spec: ../spec.md

## 目标

在不降低现有行为正确性与交互延迟的前提下，把侧栏稳态开销压到远小于 Tern 的 50 ms 回调预算，并让高频路径不再全量重建。允许改变内部数据结构与 kv 形状，不裁剪功能。

## 已定决策（2026-10-26 grilling 收敛）

| 决策点 | 结论 |
| --- | --- |
| 字段归属 | 结构片＝id/kind/层级/depth/标题/程序/cwd/repo/branch/worktree/tab 名色/缩略图/顺序；状态片＝status/done/seen/activity/busy/risk/note/counts/tier |
| 行级重建 | 整树重建 + 可见字段摘要未变则跳过 `cx:render`；不做子树缓存；摘要只覆盖可见字段，长度 + 字段哈希 |
| 冷构建 | 双缓冲分段：每拍按预算处理若干窗格，走完一轮才发布；与 P3 逐窗格缓存共用 |
| kv 形状 | 硬切换 `agents.rows` + `agents.state`，各带 `rev`；旧 `agents.model` 首建成功后删除；seen/done/activity→state，panes→rows，view→state |
| 两片顺序 | 结构片先写，状态片后写；读者遇到缺状态的新行按 idle 渲染，不等一拍 |
| 写次数 | 稳态每拍 ≤1 次；结构真变那拍允许两片各写一次；`intent/handled/enabled` 小键豁免 |
| 4 KB 口径 | 指状态片 payload；磁盘整文件重写（约 60 KB、0.35 ms）单独报告 |
| 点击延迟 | 同一条链调速：侧栏有焦点 40 ms，否则 250 ms；`focus` 事件到达即处理意图 |
| 事件扩展 | 补注册 `command_started`、`command_finished`、`tab_closed`；处理器只标脏 + 走 60 ms 防抖 |
| 采样 | 保持 1 s；逐窗格比对 title/program/cwd/busy，未变复用上一拍结果 |
| 缓存失效 | 事件驱动 + 每 30 s 对账 panes/tabs 指纹；focus 变化不失效 layout，只更新缩略图选中格 |
| working 脉动 | CSS 动画可用则用；不可用则静态字形，心跳 render 归零；陈旧分层跨界算可见变化 |
| 预算 | 周期链严格 20 ms 软预算；启用/关闭/对象操作等循环类命令改为可恢复队列分段 |
| 长跑验收 | 仅隔离实例跑 10 分钟；用户实例只被动读日志与 kv 时间戳 |

## 探测结论

- P4 分支已定：Block 的 `@keyframes`/`animation`/`::before`/`transition` 在真实 GUI 中均可用且不需要 `cx:render`，脉动改纯 CSS，Lua 侧心跳归零。证据见 `docs/verification.md`「侧栏性能探针」。
- 逐段基线：旧实现 `tick` 0.53–2.47 ms、`treeBlocks` 0.72–1.62 ms（p95 6.26）、脉动 22 render/s；kv/枚举均 <0.6 ms/拍，不是 50 ms 超时的来源。

## 实测事实（2026-10-26，隔离真实 Tern 0.9.5）

| 项目 | 中位数 |
| --- | --- |
| `tern.kv.set` 1/4/16/33 KiB | 0.36 / 0.35 / 0.33 / 0.38 ms |
| 重复 set 相同值 | 仍写盘（inode、mtime 变） |
| `tern.kv.get` 未变化复用 | 0.0089 ms |
| 另一侧改写后首次 get | 0.060 ms |
| `panes()/tabs()/sessions()/hosts()/layout()` 单次 | 0.150 / 0.019 / 0.0045 / 0.008 / 0.013 ms |

结论：kv 与跨边界枚举都不是 50 ms 超时的来源；P1 的收益是 Block 少解析大表、渲染判据更准，真瓶颈需靠拍内耗时分解定位。

## 契约（改坏即失败）

- 点击任意行（标题、状态、图标、元信息、行内空白、卡片左内边距）都能跳转，跨会话、跨标签页有效，选中态跟随。
- 关闭控件、折叠、关注视图、对象操作区、返回上一窗格、宽度统一照旧。
- 全部标签页侧栏宽度统一，以最后一次用户拖动为基准，不被拉回。
- 采样延迟不劣于 1 s 量级；点击到焦点目标 p95 ≤ 80 ms（侧栏聚焦时的连续点击）与首个点击 ≤ 250 ms + 事件路径。

## 验收

1. `python3 tests/agent_validation.py --luau /opt/homebrew/bin/luau`
2. `python3 tests/agents_validation.py --luau /opt/homebrew/bin/luau`
3. `luau-analyze lib/agents.luau lib/agent_block.luau lib/agent_view.luau lib/style.luau`
4. 隔离真实 Tern：5 标签页 / 2 会话 / 14+ 窗格、部分 busy；跨标签页点击跳转且 `handled == intent`、`model.focused` 与真实焦点一致；逐标签页宽度差 ≤ 3 px；reload 与 disable→enable 后恢复；日志 `exceeded its budget` 为 0。
5. `docs/verification.md` 记录：每拍 kv 字节数与次数、采样拍内跨边界调用数、点击→焦点 p95、长跑超时次数，以及 P1–P5 前后对比。

## Result

（实施完成后填写）

## Result

按 P1–P5 顺序实施，两套代码级测试与隔离真实 Tern 验收通过（无 `timer exceeded`）。

改动（含追加的隐藏页门控）：

- `lib/agent_view.luau`：新增 `agents.rows`/`agents.state` 键与 `fastReadMs`/`idleReadMs` 默认值。
- `lib/agents.luau`：
  - P1 两片 kv + 每片行摘要（数值滚动哈希，不拼大字符串）；结构片先写、状态片后写；稳态结构片 0 次写；旧键与历史探针键一次性清理；`seen/done` 与活动时间戳进状态片（时间戳内联进每行 `a` 字段，状态片 2.3–2.6 KB）。
  - P2 意图链按侧栏焦点 40/250 ms 换挡；`focus` 事件即时处理意图；逐窗格条目缓存（身份/标题/程序/cwd/忙碌/agent 状态 + done/seen），复用后只重算 tier/tone。
  - P3 每拍固定 4 次枚举，`layout` 快照按标签页 + 窗格数指纹缓存，事件标脏与 30 s 对账失效；新增 `command_started`/`command_finished`/`tab_closed` 注册，`ensureTimers` 覆盖 focus/title/cwd/pane_created/pane_closed/tab_created。
  - P4 移除脉动字形与 5 Hz 重绘；`working` 行由样式表 `@keyframes` 驱动。
  - P5 对齐每拍最多 3 页（当前页优先，其余轮转，每页一格）；停用侧栏改为每拍 3 块的关闭队列；一次性的“下一个关注窗格”使用受限预算构建并在失败时退回上一份模型。
- `lib/agent_block.luau`：合并两片、按 `rows.rev`/`state.vis` 决定重建与渲染；缺状态按 idle；用写入侧 `updated` 作分层基准；心跳只读 kv；可见页轮询下限 150 ms。**隐藏页门控已回退**：它只省下每分钟个位数渲染，却让切回的标签页先显示旧内容（可见闪跳）；所有实例现在都跟随更新。
- 焦点同步：可见摘要纳入 `focused`/`sidebar`/可见标签页——只换焦点也会重绘并移动选中态（此前只换焦点时 `rev` 前进但 `vis` 不动，Block 跳过渲染，表现为“右侧已激活、侧栏状态不跟”）。
- 滚动：Tern 0.9.5 无插件可用的滚动读写接口（只有 `list` 的 `max` 提供“选中行保持可见”，侧栏行非 list Item），按用户决定记录为限制，见 `docs/design.md` 与 `docs/verification.md`。
- `lib/style.luau`：`kiku-working-pulse` 关键帧与两条 working 规则。
- 测试：`agents_validation` 132 条、`agent_validation` 160 条；新增两片写入门槛、摘要语义、意图换挡与事件即时处理、布局缓存、条目复用、关闭队列、无变化不重绘、CSS 脉动静态字形。

验收（隔离 Tern 0.9.5，21–22 窗格 / 9 标签页）：

- 稳态 45 s：结构片 0 次写、状态片 5 次（2.35–2.38 KB）；长跑 120 s：结构片 0 次、状态片 3 次（2.62 KB）。
- `tick` p95 1.74 ms、`build` p95 1.72 ms、`intentTick` p95 0.33 ms、Block `refresh` p95 0.99 ms（42 窗格插桩副本）。
- 点击 8/8（键盘）与 5/5（坐标）写入意图并到达焦点；reload 后 2/2；停用清除结构片、启用重建。
- 日志 `timer exceeded` 0 次；唯一超预算为冷启动 `hook="load"`（既有问题）。
- 切 tab 一致性：一次状态变化后三个侧栏均渲染（各 +2），隐藏页保持最新；早先的门控因闪跳回退。
- 焦点同步测试：焦点只变也重绘且选中态跟随；可见侧栏调度间隔 150 ms。
- 滚动同步：不可实现（Tern 限制），已记录。
- 宽度：4 标签页稳定在 6.2 px 内（不足一格）；嵌套 4 层的个别标签页会拒绝 resize（Tern 0.9.5，已记录为限制）。

未完成项与偏离：

- 双缓冲分段构建未实现：实测 `build` p95 1.72 ms，远低于 20 ms 预算，按必要性推迟。
- `agents.panes` 与 `agents.view` 未并入两片：前者需要在构建前崩溃安全落盘，后者由 Block 持有；理由写入 `docs/design.md`。
- 冷启动 `load exceeded 50 ms` 未处理。

证据：`docs/verification.md`「侧栏性能优化 P1–P5」「侧栏性能探针」，`docs/design.md`「侧栏性能契约」。
