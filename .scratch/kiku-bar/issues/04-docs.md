# 04 使用文档

Status: ready-for-agent
Type: task
Blocked by: 02, 03
Spec: ../spec.md

## 目标

让 README 与设计记录准确反映已实现的 Kiku Bar。

## 文件边界

拥有 `README.md`、`docs/design.md`。不改 `docs/verification.md`（由 ticket 05 负责）、不改 `GLOSSARY.md` 定义、不改代码。

## 契约

- `README.md` 新增“Kiku Bar 快速切换”小节：命令与默认键 `Ctrl+Cmd+K`、`barKeybinding` 配置（空字符串＝不绑定键）、命令面板入口；覆盖当前窗口全部本机与已连接远程工作窗格（含停放，排除 Carly 与侧栏）；搜索字段与排序；普通目标只聚焦、受管工具回原归属 tab＋PiP、其他停放窗格原生恢复；不自动重连、不重启程序、单飞与打开时快照。
- `docs/design.md` 的 Kiku Bar 标题改为“已实现”，并在该节末尾追加实施落点（`lib/bar_view.luau`、`lib/bar.luau`、`lib/tools.luau` 的 `restoreSelected`、`barKeybinding`）与未验证项；不得改写已确认决定。
- 文档使用简体中文；不得承诺未实现能力（参考图尺寸、实时刷新、未读完成、跨窗口、自动重连）。
- 已知限制按实现实际写作，不复制推断。

## 验收

- README 与命令、默认键、配置项、排序、恢复行为一致；不改动其他既有说明。
- 设计记录的已确认决定保持原文，只更新状态与实施信息。
- 无代码改动；`git diff` 只含上述两份文档。
