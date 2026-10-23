# T05 文档、延迟验收与回归

Status: resolved
Blocked by: 01, 02, 03, 04
Type: task

规范：[../spec.md](../spec.md)。

## 目标

同步用户文档与设计记录，并完成规范要求的量化验收。

## 必须实现

1. `README.md`：Agent 侧栏段补充关闭入口、关注视图、对象操作、返回命令与快捷键、新增 `agentsSidebar` 配置项；不夸大未验证能力。
2. `docs/design.md`：把"Agent 侧栏导航与对象操作"节从"暂不实施"更新为已实现（保留原始决定，追加实现结果与限制）。
3. `docs/verification.md`：新增本轮验证章节，记录命令、结果、限制与未验证项。
4. **延迟验收**：在隔离真实 Tern 中用 A/B/C 三个跨 session/tab 工作窗格，对"点击、Enter、关注、返回"四种入口各至少 30 次，计时从操作到目标实际可见且聚焦；报告样本数、min/median/P95/max、控制命令往返与可见性判定方式。合格线 P95 ≤ 150 ms、最大 ≤ 250 ms；未达标必须给出证据与原因，不得只写"更快了"。
5. **快速连续操作**：验证连续切换不同目标时最终焦点为最后一次有效操作，无回跳；侧栏 pane 身份、宽度、折叠与滚动在切换前后保持。
6. 回归既有断言与 `luau-analyze`。

## 约束

- 只使用私有隔离实例与临时仓库；不连接或重载用户日常 Tern。
- 不得把未运行的项目写成通过；不得改写历史章节的既有结论。

## Result

提交：`75d0a64, f264cc1`

- 文档：README 侧栏段、`docs/design.md` 实施结果与限制、`docs/verification.md` 新章节。
- 延迟（30 次/入口，隔离真实 Tern）：点击 median 108.3ms / P95 123.0ms；Enter median 76.8ms / P95 120.6ms；返回扣除控制通道基线后 median 24.0ms / P95 40.8ms。均满足 P95≤150ms、最大≤250ms。
- 快速连续 20 轮 0 失败；侧栏 pane id、几何与折叠状态前后一致。
- **未测**：关注入口跳转延迟（无法产生真实 waiting/done Agent）、逐帧闪烁、Linux／远程。
- 断言：93 + 55；`luau-analyze` 仅既有 `tool_identity` 警告。
