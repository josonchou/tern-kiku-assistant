# Kiku Bar 项目名

Status: resolved

## 授权与来源

用户于 2026-11-03 通过 `grill-with-docs` 确认需求，随后调用 `implement` 授权实施。术语见 `GLOSSARY.md` 的“项目名（Project name）”；本地跟踪规则见 `docs/agents/issue-tracker.md`。

## 完整范围

1. 本机 Git 窗格在 Kiku Bar 第二行的当前目录后追加项目名；第二行顺序为 `分支 · 当前目录 · 项目名`，按需继续补充 `parked` 与主机。
2. 项目名取同一仓库主工作树的目录名，因此同一项目下的所有工作树显示相同名称；linked worktree 通过其 `.git` 文件指向的 common dir 解析。
3. 当前目录名与项目名相同时只显示一份，主工作树不重复。
4. 项目名进入 label，沿用原生搜索；不改变 tab/session 分组、排序、状态 detail 或导航。
5. 仅沿用本机 Git 探测范围：非 Git、远程、无有效 cwd、bare 或无法确定主工作树时省略，不猜名称。
6. 项目名解析复用已有的 `cx.git:repo` 结果与同步 `tern.fs` 读取，不新增进程，也不延长打开时的 300 ms 等待上限。

## 共享实现契约

- `lib/bar.luau`：`projectName(root)` 从 `repo.root` 的 `.git` 布局解析；linked worktree 的 `gitdir: <main>/.git/worktrees/<name>` 取 `<main>` 的目录名，其余布局取 root 目录名。结果写入 `snapshot.projects[cwd]`。
- `lib/bar_view.luau`：纯函数读取 `opts.projects[cwd]`，在 label 中目录之后输出；目录与项目名相同时只保留一份。

## 不变量

- 不启动 Git 子进程，不访问网络，不改变现有分支查询与 300 ms 上限。
- 不把当前工作树目录名冒充项目名；解析失败只省略该段。
- 不改变候选身份、组标题、排序或确认后的安全复核。

## 验收

- `python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau`
- `python3 tests/bar_nav.py --luau /opt/homebrew/bin/luau`
- 真实 Tern 私有窗口：linked worktree、主工作树与子目录三种 cwd 的 label 断言。

## 任务图

- [01 项目名显示与解析](issues/01-project-name.md)：无依赖。

## 完成记录

- 代码：`lib/bar.luau` 的 `projectName` 与 `snapshot.projects`；`lib/bar_view.luau` 的 `_project` 与 label 拼装。
- 文档：`README.md`、`docs/design.md`、`docs/verification.md`、`GLOSSARY.md`。
- 验证结果见 ticket 01 的 `## Result` 与 `docs/verification.md`。
