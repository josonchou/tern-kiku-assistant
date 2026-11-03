# 01 项目名显示与解析

Status: resolved
Blocked by: none

## 目标

在 Kiku Bar 第二行当前目录后显示跨 worktree 一致的项目名，并保证主工作树不重复、无法可靠识别时省略。

## 验收

1. linked worktree 的 `.git` 文件指向 `<main>/.git/worktrees/<name>` 时，项目名为 `<main>` 的目录名。
2. 主工作树（`.git` 为目录）与子模块／独立 Git 目录（`.git` 文件不指向 worktrees）取 root 目录名。
3. 目录名等于项目名时只显示一份。
4. 非 Git、缺少 `.git` 或仓库查询失败时不显示项目名，也不报错。
5. 不新增进程；解析在既有 `cx.git:repo` 回调内完成，300 ms 上限不变。

## Result

- 实现：`lib/bar.luau` 新增 `projectName(root)`，复用 `repo.root` 与同步 `tern.fs` 读取 `.git`；结果写入 `snapshot.projects`。`lib/bar_view.luau` 在 label 中目录之后输出项目名，并做同名去重。
- 代码级：`tests/bar_validation.py` 104 checks、`tests/bar_nav.py` 69 checks 通过；`tests/code_validation.py`、`tests/agents_validation.py` 回归通过。
- 原生：私有 Tern 窗口验证 linked worktree 子目录 `src · probe-branch · src · instance`、主工作树 `instance · master · instance`、主工作树子目录 `sub · master · sub · instance`。
- 证据：`/private/tmp/kiku-project-native-nru8axho/project-name-report.json`。
- 未验证：远程窗格不显示项目名（按范围省略）；bare 仓库按范围省略。
