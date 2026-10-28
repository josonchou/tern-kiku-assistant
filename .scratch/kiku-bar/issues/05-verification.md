# 05 代码级与原生验证

Status: ready-for-agent
Type: task
Blocked by: 02, 03
Spec: ../spec.md

## 目标

在集成分支上运行代码级套件与隔离原生 GUI 场景，证明 Kiku Bar 的实际行为，并把证据写入 `docs/verification.md`。

## 文件边界

拥有 `docs/verification.md`、`tests/bar_native.py`（如需要新增原生驱动）。修复缺陷只能在所属模块最小范围内进行，并在 Result 说明；不要删除既有断言。

## 代码级

```sh
python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau
python3 tests/bar_nav.py --luau /opt/homebrew/bin/luau
python3 tests/code_validation.py --luau /opt/homebrew/bin/luau
python3 tests/agents_validation.py --luau /opt/homebrew/bin/luau
```

记录场景数与断言数，任何回归先修实现而不是改断言。

## 原生隔离场景

用 `tests/native_window.py` 起私有 daemon 与 GUI（私有 config、短 socket、临时目录、真实 `plugin link` 与 `reload_plugins`），不触碰日常窗口。至少验证：

1. 多窗格（不同 tab、至少一个 Agent 或原生 Block）下执行 `plugin.kiku.kiku_bar`，选择器出现且行数与候选一致。
2. 输入过滤后只剩匹配项；`Esc` 取消后焦点与可见 tab 不变。
3. 选中另一 tab 的窗格，Enter 后焦点落到该窗格、tab 可见；未发生 unpark、未新建 tab。
4. 停放一个窗格后重开 Bar，选中并确认：窗格恢复且聚焦；对受管工具还须验证回到原归属 tab 并呈 PiP；`pane` id 与程序进程未变（未重启）。
5. 连续两次触发只出现一个选择器。
6. 空候选（仅剩一个不可选来源或全部被排除）时提示且不出现非法 picker。
7. 远程／跨 host：本地无远程环境时明确记录“未验证”，不得写成通过。

若 GUI 无法启动（例如锁屏导致渲染阻塞），保留日志，在 Result 中写明未验证项，不得把失败当作通过。

## 验收

- `docs/verification.md` 新增章节，包含日期、基线提交、实际命令、场景结果、断言数、截图或 ctl 证据路径与限制。
- 所有代码级套件全绿；原生场景中未执行或失败的项目单列。
- Result 中如实说明 macOS 单次验证不能代表远程或 Linux。
