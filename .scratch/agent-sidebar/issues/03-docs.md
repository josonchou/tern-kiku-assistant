# 03 使用文档

Status: resolved
Type: task
Blocked by: 02
Spec: ../spec.md

## 目标

在 README 中加入 Agent 侧栏的启用、停用、快捷键、配置项、远程限制与卸载前清理说明。

## 文件边界

只修改 `README.md` 的 Agent 侧栏相关章节；不改代码与既有命令说明。

## 验收

- 覆盖启用/停用命令、两个默认键、config.json 字段、kv 运行态边界、远程与宽度限制、卸载前先停用。
- 与 `docs/design.md` 的已确认决定一致，不写入未实现能力。

## Result

README 新增“Agent 侧栏”章节与 `agentsSidebar` 配置说明，覆盖两个命令/快捷键、状态与陈旧规则、已见语义、分组与交互、远程与宽度限制、kv 运行态边界、卸载前先停用。
