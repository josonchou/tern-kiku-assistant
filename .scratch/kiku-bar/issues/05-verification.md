# 05 代码级与原生验证

Status: resolved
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

## Result

- 代码级四项全绿：bar model 48 checks、bar navigation 61 checks、tool suite 46 场景／348 checks、agents 133 checks，共 590 checks。
- 隔离原生 GUI 通过：选择器唤出（3 行候选，含真实 Git block）、过滤后 Esc 无副作用、跨 tab 聚焦不新建 tab、停放恢复同 pane 且 zsh PID `92062` 不变、连续触发单飞。驱动包含 21 项场景状态断言，ctl 与 Carly helper 各另有 1 项调用成功断言。
- 原生空候选提示未验证：真实窗口始终保留至少一个可选择 shell；相关代码级空候选通过。远程／跨 host 与 Linux 未验证。
- 未修复生产缺陷；原生验证细节、实际命令、截图与状态树路径见 `docs/verification.md` 的“Kiku Bar 代码级与隔离原生验收（2026-10-28）”及 `/private/tmp/kiku-bar-native-g02p5qop/`。
- 本轮审查修复回归：Bar model 48 checks、Bar navigation 69 checks、tool suite 52 场景／394 checks、agents 133 checks，合计 644 checks 全绿。隔离原生 `python3 tests/bar_native.py` 通过，产物 `/private/tmp/kiku-bar-native-rzk3onkr/`；该 smoke 未覆盖本轮新增跨 session、exited、无落点及归属收敛分支，故新增分支只记录为代码级验证，既有原生结论不变。
- 已按要求以 `git merge feat/kiku-bar --no-edit` 快进同步；变更与验证在同步后复核。
