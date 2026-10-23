# 04 代码级与原生验证

Status: resolved
Type: task
Blocked by: 02
Spec: ../spec.md

## 目标

为侧栏补充可重复的代码级场景与一次隔离原生烟测，并把证据写入 `docs/verification.md`。

## 文件边界

拥有 `tests/agent_code.luau`、`tests/agent_fixture.luau`、`tests/code_validation.py` 的接入和 `docs/verification.md` 的验证记录。不得改生产契约。

## 契约

- 代码级场景覆盖：状态映射与排序、已见、等待输入持续、完成推断、陈旧分档、分组、多主机标签、停用清理、意图处理、宽度调用。
- 原生烟测使用私有 `TERN_CONFIG_DIR`、`TERN_DAEMON_SOCKET`、控制 socket 与真实窗口，验证 Block 创建、键位、点击、kv 桥与停用。
- 明确记录未验证项（远程 Agent 可见性、多窗口并发、Linux）。

## 验收

- 代码级场景可重复通过；原生烟测结果有命令、截图或树证据；不改用户日常会话。

## Result

- 新增 `tests/agent_validation.py` + `tests/agent_code.luau`：48 条断言通过。
- 既有 `tests/code_validation.py`：42 个场景通过，无回归。
- 隔离原生 GUI 证据与限制写入 `docs/verification.md`“Herdr Agent 侧栏（2026-10-23）”。
- 合成模型截图：`.scratch/agent-sidebar/evidence/agents-model.png`。
- 未覆盖：真实 `waiting_input`/`done` 回合、远程 Agent、多窗口并发、Linux、完整 integration/dependencies 套件。
