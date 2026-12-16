# 验证记录

日期：2026-10-21。

## 环境

- macOS arm64
- Tern 0.9.5 (2863c37)
- 系统 Git
- Python 3 仅用于驱动集成测试

## 当前管理功能验收

**完整验收已通过，01–04及 spec 均已解决。** 最终验收代码提交为 `964ec9c7e7b3af23eec691edead1e41fc9bf0f9c`，集成分支为 `integration/worktree-management`。

2026-10-21，在上述环境执行 `PYTHONDONTWRITEBYTECODE=1 python3 tests/integration.py`，完整83组通过，覆盖已有创建／基准分支、发现与复用、安全关闭、普通与危险移除、身份退化、Git 操作恢复保护及错误后重入。报告：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-kqycomoe/report.json`。

已查看该次 `shots/serve/` 中的 `base-picker.png`、`management-close-confirm.png`、`normal-removal-confirm.png`、`dangerous-removal-risk-preview.png` 和 `dangerous-removal-truncated-risk-preview.png`。本次通过不表示历史宿主50ms限制的根因已被解决；没有提高时限、自动重载或失败重试。


2026-11-23，同一命令完整88组通过，新增“可见 pane 的 cwd 已不存在时不阻塞无关移除”。报告：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-kc8dg9zo/report.json`。移除审查用真实 Tern 会话先复现：会话中任一可见 pane 的 cwd 被删除后，普通移除在 `realpath` 处失败，且原生通知只显示“realpath 路径解析失败”第一行，看不到路径与 stderr（`kiku-repro-wwm5x_kh`）；改为对不存在的位置按原路径参与目标包含判断后，同一场景可确认并移除目标、陈旧 pane 保留（`kiku-repro-4h9vbl8t`），损坏索引的失败通知也已同行显示 Git 详情（`kiku-repro-nz80q7uk`）。
2026-11-26，改造强制移除风险预览：来源窗格下方打开聚焦、可滚动的只读 Canvas，按类别分组列出将丢弃的内容，底部「取消 / 继续：输入完整目标路径」经 `canvas_action` 驱动。真实会话中滚轮滚动清单不会关闭流程；取消或关闭 pane 恢复原 pane 集合，继续后仍须空输入完整路径并外部确认，末次复查前关闭清单。此前同一交互用模态 picker 时，滚轮会关闭确认（证据 `tern-canvas-probe-yc3_0z3k`），故改为聚焦清单。完整回归 88 组通过（含 staged rename/copy 双路径披露），报告：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-t_h7ieoj/report.json`。原生截图与交互：`kiku-risk-view-lb_g_plk`（滚轮、取消、外部确认前取消）及 `kiku-risk-view-y8brsag4`。

### 最终审查修复验证

- **Standards**：原1项P2已修复并经原审查者复核；拒绝等待改为可见错误 alert，不依赖完整提示文案，文件、refs、登记、tab／pane、安全状态及流程重入断言未削弱。
- **Spec**：原1项P2及其遗漏的创建入口已修复并经原审查者复核；管理时核对实际 root 与登记路径，创建后先确认目标本身仍是 Git 根，再发现或复用环境。合法嵌套目标和符号链接父目录仍可正常打开。
- **删除安全**：独立安全审查未发现达到报告门槛的缺陷。这不替代原生验证。

修复后的局部原生验证全部通过，报告均位于 `/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/` 下：

| 验证范围 | 通过组数 | 报告 |
| --- | ---: | --- |
| 创建后身份丢失与合法符号链接父目录 | 4 | `tern-kiku-test-gj86r63n/report.json` |
| 来源会话关闭后的完整路径披露及非 Git 错误恢复 | 4 | `tern-kiku-test-vymxs916/report.json` |
| 完整管理模块，含打开／复用／关闭及身份边界 | 15 | `tern-kiku-test-mr9jal09/report.json` |
| 完整普通移除模块 | 28 | `tern-kiku-test-7u51xxao/report.json` |
| 完整危险移除模块 | 19 | `tern-kiku-test-k_8libot/report.json` |
| 未完成 Git 操作及恢复状态保护 | 9 | `tern-kiku-test-5g0f82_n/report.json` |
| 真实 Git 部分删除失败及剩余现场保留 | 3 | `tern-kiku-test-rtgbxx9g/report.json` |

每次局部启动均包含2组初始化检查，不能相加为独立用例总数，也不替代完整回归。管理身份先在 `tern-kiku-test-1godi9a9` 取得真实 red：目标 `.git` 丢失后错误列出父环境；创建身份先在 `tern-kiku-test-dwo7d1gj` 取得真实 red：post-checkout hook 移除指针后错误聚焦父环境。两次日志均无50ms超限或插件错误。修正后，目标内容、登记、refs、环境身份及焦点保持断言通过，流程可以重新发起。

原生截图检查先发现 `tern-kiku-test-rkv7_60f` 的创建失败通知把长路径置前，原因和处理建议被截断。原因前置后，`tern-kiku-test-stv7g8p2` 的身份提示已可见，但集成到 `af57bce` 后的完整回归 `tern-kiku-test-hxn721cx` 通过16组即在既有完整路径断言失败：Tern 实际通知树没有保留换行后的路径；该次日志无50ms超限。

最终将原因中的 CR/LF 合并为空格，把原因与完整目标路径放在同一消息行，不依赖第二行展示；保留原有完整路径、HEAD 和流程重入断言，来源会话关闭及非 Git 目录也改用语义错误状态等待。`tern-kiku-test-vymxs916` 恢复了原路径披露契约，`tern-kiku-test-gj86r63n` 同时验证身份拒绝及合法符号链接创建。已查看两次截图：原因／处理建议可见，完整路径通过原生通知树断言；长路径仍可能视觉省略，不宣称截图首屏完整显示任意路径。Standards 与 Spec 原审查者均已只读复核此限定修复，无残余问题；没有新增交互或自动修复。

### 集成过程验证

- 02集成时，创建、发现/复用打开及安全关闭的完整原生回归通过30组。记录：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-ytvddzqn/report.json`。已查看关闭确认和pane预览截图。
- 共享Git操作保护加入后，普通移除模块全部原生场景通过28组记录（含加载及原生helpers）：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-y0btow2_/report.json`。包括普通成功/取消、全部文件及索引风险、独立引用保护、确认期间变化、嵌套/失效/替换身份、fsmonitor、floating/parked/native path 使用者和真实Git读取错误后的数据保留与重入。这是模块整组通过，不替代创建/管理全流程回归。
- 此前一次完整运行 `PYTHONDONTWRITEBYTECODE=1 python3 tests/integration.py` 在旧创建流程通过12组后，被 `process exceeded 50 ms` 中断，尚未进入新增移除流程。证据：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-evmeqxnq/logs/tern-serve.log:10-11`。
- 04首个真实 red 精确命中尚缺的危险入口：筛选 `危险移除 worktree` 后picker为0行；该次日志没有宿主超限。证据目录：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-0vgaryo2`。它不是功能通过记录。
- 共享Git操作保护加入后，04危险移除模块通过19组记录（含加载及原生helpers）：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-td1_dmuo/report.json`。覆盖tracked、独立ignored-only、独立无保护Detached、主动路径与外部确认、只读预览不授权、各级取消和错路径改正；200项纯untracked清单下，完整风险项可查看，未展示的新文件使旧授权失效；main/bare/locked/prunable、隐藏索引和最终pane/HEAD/symbolic-ref/路径替换/新增锁定保护均已实际执行。真实staged rename/copy的两条NUL路径都能完整预览，其他checkout与refs保持。长风险预览先在`tern-kiku-test-nriquast`获得真实red，再修正；已查看首屏截断声明截图。此前R/C夹具遍历不存在prunable路径的问题已修正，仍保留全部登记和路径状态断言。
- 真实Git部分失败烟测先失败再通过，并在当前实现上复验通过3组：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-9hdq8969/report.json`。不可变文件令单次 `--force` 失败，但其他文件及worktree登记已被删除；已查看原生截图，“目录或登记可能已部分移除，请手动核查”完整可见，refs、残留 `.git` 与保护文件均未被进一步清理。最初修正前后证据为`tern-kiku-test-vcpyl6wg`、`tern-kiku-test-o1mahflw`。此烟测使用自建临时文件并在finally清除不可变标志，没有把Git删除顺序或提示文案固化为永久测试。

普通回归过程中修正了测试驱动的确认项漏选和对提示空格的依赖。另一次等待误把 `ctl tree` 中的常驻 `Git  ⌥⌘G` 工具栏 tooltip 当成 Git 错误，导致夹具过早恢复索引；证据为 `tern-kiku-test-tnrhqphq`。最终审查后改为匹配 `role="alert"`、`toast`／`err` 类及非零可见矩形，同时要求 picker 已关闭；新操作先清除旧通知，等待新错误期间不执行会清掉通知的 Lua 查询。不再钉完整文案，仍验证索引字节、refs、登记与流程重入；没有修改生产保护来迎合测试。

另外用真实 `git merge --autostash --no-commit --no-ff` 构造已开始但尚未结束的同树合并：工作目录、索引、HEAD和普通refs均保持原审查值，未提交内容只存在于`MERGE_AUTOSTASH`。修正前原生流程仍删除了目标与恢复指针，证据目录 `tern-kiku-test-zwnbo0zh`。共享审查现验证目标private Git目录/backpointer，同时检查目录标记及目标自己的root refs；files/reftable后端的真实Git实验确认二者不能互相替代。新增原生回归通过9组记录：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-wu2fp1g8/report.json`，覆盖两入口初审与末次拒绝、恢复内容保留、其他pending worktree不误阻止安全目标、合法relative backpointer以及普通`MERGE_HEAD`同名分支。相对metadata先在`tern-kiku-test-wsbchvj0`获得真实red；现按private Git目录解析相对路径，并用目录名/root-ref精确识别操作状态，避免`rev-parse MERGE_HEAD`误命中普通分支。根引用查询复用现有命令步骤，不在成功路径拼接整段refs输出作为错误提示。已查看拒绝截图，原因与“先保存内容，再手动完成或中止”的建议可见。

### 历史宿主阻塞的隔离证据

只加载真实Tern SDK、不加载业务模块且不启用trace的最小探针，对同一路径调用真实realpath：callback接口完成200次；awaitable接口在第174次提交边界触发同类50ms上限。证据：`/private/tmp/twm-process-probe-z0bbzteo/outcomes.json` 与其 `await/logs/tern-serve.log:525-530`。这些证据尚不能细分SDK原生调用、系统调度或临时日志的影响；不能把猜测写成根因。

没有放大hook时限、自动重载或失败重试，也没有停止用户应用。局部场景通过临时原生启动器执行，保留原有真实断言和finally清理，不修改永久回归的通过标准，不替代完整运行。

## 历史：创建与基准分支回归

创建与基准分支调整完成时，`python3 tests/integration.py` 全部通过20组检查，其中包含24条在Tern原生Luau运行时执行的辅助函数断言。以下是该历史阶段的记录，不代表当前管理功能的整套验收已通过。

1. 插件清单和入口加载成功，动作及默认快捷键注册成功。
2. 24 条 Luau 断言：Git NUL 分隔输出、含引号/换行/中文的路径、主工作树与 linked worktree 候选目录、配置路径、名称清理和 Git argv。
3. 实际快捷键启动，非法名称可重填；嵌套分支名成功创建；新标签页命名、聚焦和目录正确；原工作树修改及 .env 保留原处。
4. 从 linked worktree 创建，使用它独有的 HEAD 提交，候选目录符合规则。
5. 创建方式、名称、目录三个阶段取消，均不增加工作树或分支。
6. 已有本地分支创建后仍附着该分支。
7. 远程跟踪分支创建本地跟踪分支，upstream 正确，无 fetch。
8. Detached 工作树成功，未创建同名分支。
9. 已有目录冲突保留输入，重试到含空格、单引号和中文的路径成功；原目录文件未改动。
10. 同名分支冲突可改名重试。
11. 选择分支后被另一个工作树占用，执行前能检测并拒绝重复检出。
12. 从 linked worktree 发起时，配置相对目录仍以主仓库为基准。
13. Git checkout hook 延迟期间关闭来源 Tern 会话，成功创建的工作树被保留，并报告路径及标签页失败。
14. 非 Git 目录报错后能重新发起流程；未遗留流程锁。
15. config.json 改为 `ctrl+b>shift+h` 后，原生组合键可以触发命令。
16. keybinding 为空时回退到 `ctrl+b>shift+g`，原生组合键可以触发命令。
17. 已在其他 worktree 检出的本地分支可作为基准；存在同名 tag 时仍选择正确分支。选择后移动基准分支并触发路径冲突，重试创建的工作树仍使用已固定的提交。
18. 远程跟踪分支可作为新分支的基准，目标提交正确，不建立 upstream，也不额外创建远程分支同名的本地分支。
19. 新分支与 Detached 的基准选择阶段均可取消，Git refs 和工作树列表不变，随后可重新发起流程。
20. Detached 使用指定分支基准的提交，不创建同名分支。

实际检查了原生基准选择框和目录选择框截图。测试完全使用隔离配置与临时仓库；未在用户项目中创建测试分支或 worktree。

基准分支选择调整后的完整 20 组测试记录：
`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-9d6g0vo2/report.json`

该目录包含 `shots/`、`logs/`、`last-state.json`、`last-tree.json`，属于可清理的临时测试产物。

验证期间修正了测试驱动的分支选取方式：Tern 的 `picker.selected` 会拼接 label 与 detail，且名称子串可能命中其他分支；现在按行末完整 ref 选择，避免误选。修正后完整测试通过。

## 验证边界

没有宣称已验证 Linux、Windows、远程 SSH、iOS 或 web。未安装额外 Luau 静态分析器；入口及模块已由本机 Tern 加载执行，行为通过原生运行时和真实 Git 验证。

## Kiku 助手：依赖与命名阶段验收

`PYTHONDONTWRITEBYTECODE=1 python3 tests/integration.py --dependencies-only` 在 macOS / Tern 0.9.5 通过6组原生场景。证据：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-ud5i4urz/dependency-report.json`。

- PATH 不含 Git 时，含空格的显式程序路径仍能实际创建并登记正确 worktree。
- 显式路径失效可回退 PATH；插件加载／重载后，未调用命令也能完成依赖探测并显示入口。
- 缺 realpath 不禁用创建与打开，只隐藏移除选项。
- 配置路径含 shell 特殊字符时仍为单个可执行文件，不产生注入文件。
- Git 两种解析来源均失效时，快捷键明确拒绝且 pane、refs、登记不变；依赖恢复并重载后流程可再次使用。

测试夹具将显式程序目录与 PATH 目录分离，避免回退掩盖错误；macOS 系统 Git 启动器保留 `git` basename。重载入口曾实际保持不可用，现改为加载时直接启动非阻塞探测，不依赖只触发一次的 `window_start`。

已观察真实命令面板的“Kiku 助手”分组：`/tmp/kas-eHG7Dx/shots/serve/kiku-assistant-palette-ready.png`。这仅为依赖与命名阶段证据，不替代后续快捷工具生命周期与完整 worktree 回归。

### 依赖集成后的完整 worktree 回归

2026-10-21，在 macOS / Tern 0.9.5 上，以禁写字节码及独立 `pycache_prefix` 运行 `tests/integration.py`，完整通过83组原生场景。证据目录：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-ne_dq4zz/`。覆盖创建、跨会话管理、安全关闭、正常／危险移除、确认期间变更、fsmonitor、未完成 Git 操作与全部既有保护；不代表快捷工具或 Linux 已验收。

此前正常移除未出现确认框，原生错误通知捕获于 `tern-kiku-test-zbkg02t2/observed-error-303.json`；实际原因是 `removeWorktree` 仍引用已移除的 `activePrograms` 全局。现使用该流程的 `flow.programs.paths.realpath`，与审查和执行使用同一依赖快照。管理快捷键夹具在重载后先等待真实依赖就绪，再区分未绑定快捷键与暂时不可用状态，没有取消安全断言或放宽超时。

### 快捷工具安全模式的决定依据

`tern-kiku-test-z6g4pw39` 的真实回归证明：恢复扫描将仅展示旧工具 prefix 文本的普通终端误认成工具。后续只读审查确认，数字 PID／精确握手文本仍不能证明候选 pane 与旧进程的绑定。用户明确取消本轮跨重载自动接管，改为旧实例及代次未知的失败卡片交由 Tern 原生管理；此处记录授权边界，不宣称安全模式代码已经验收。

在 `serve`／无 daemon 的来源关闭探针中，Carly `cx.layout:close` 和原生 `Cmd+W` 都未发出所期待的 `pane_closed` 通知；真实来源 shell 执行 `exit 0` 则会产生事件。证据分别为 `tern-kiku-test-f_ni9nzw`、`tern-kiku-test-7idjkmqa` 与 `tern-kiku-test-oj0hrj7w`。这不代表正常 GUI 的全部事件行为；不能只用 `exit 0` 替代原生关闭验收，也不能跳过进程身份验证来收起工具。

安全模式候选的6组原生场景已通过 `tern-kiku-test-_td7qtk_`；原生停放恢复另见 `tern-kiku-test-dbvpp867/native-parked-fallback.json`：重载后旧pane6仍收起、任务PID26803存活，经原生卡片恢复后pane/PID/cwd保持。已查看 `tern-kiku-test-z3pabwwn/shots/serve/native-hand-expanded.png` 的展开卡片。这些记录不替代来源消失观察器与lazygit的最终验收。

随后在独立正常 GUI＋私有 daemon 中，原生 `Cmd+W` 关闭来源后，观察器已将工具 pane9 收起，真实前台任务 PID71910 仍存活。证据：`/tmp/kigu-rwhugdp9/native-close-evidence.json`。同版本 `serve` 的定时回调只在启动阶段触发，不能作为该观察器的验收环境；完整工具生命周期改用独立原生 GUI。GUI 必须处于解锁桌面，锁屏会阻塞渲染相关回调。

Tern 0.9.5 的 daemon 模式另有独立限制：已解锁的全新私有实例中，普通非插件终端 `exit 7` 后，Enter 与官方 `restart` 动作均未启动新 shell，见 `/private/tmp/kign-rcz6p9xf/failure-state.json`。因此 Restart 的进程代次防护保留为独立真实 `serve` 回归，其他生命周期用 GUI 验证；`--tools-only` 必须执行两者，不删除或放宽 Restart 断言。

### 临时终端阶段验收

提交 `5fc44a828bb3396718a85cb969be84d8240e9f85` 已集成。macOS / Tern 0.9.5 共通过11组工具场景：

- `tern-kiku-test-onvqrfq8`：正常 GUI＋私有 daemon 的9组生命周期场景，包含真实前台任务保活、同源复用／跨源隔离、结束取消与确认、来源退出、原生 Cmd+W、独立恢复保持、旧记录清理边界、重载后标记及跨会话未知实例拒绝。
- `tern-kiku-test-64b9nach`：独立 `serve` 的1组 Restart 代次回归；原生重启后的新 shell 不会被旧工具记录打开、收起或结束。
- `tern-kiku-test-i26qo4z8`：正常 GUI 的1组非本机上下文拒绝；使用 Tern 自带 loopback 宿主，不连接真实 SSH 主机。

上述目录均位于 `/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/`。已查看此前同路径通过场景的原生浮窗图 `tern-kiku-test-xxxnmqib/target/shots/tern/live/scratch-terminal-restored.png`。本阶段不宣称 lazygit、真实远端或 Linux 已验收。

### 集成回归的预算复核

当前无插桩分支的完整回归在 `tern-kiku-test-c9sv1jtm` 首次普通移除确认前被宿主 `process exceeded 50 ms` 中断；实际日志位于 `logs/tern-serve.log:15-16`。没有据此修改既有移除保护。

仅在隔离诊断 checkout 增加同步边界日志后，`tern-kiku-test-19s5mzlu` 全83组通过，耗时246.24秒。`budget-summary.json` 中，7782次 `physicalPath` 回调的最大同步耗时为22.004 ms，其中提交本机进程的最大耗时为20.872 ms；`manager.visiblePanes` 最大7.996 ms。该次测量没有重现超限，不能据此认定先前中断的具体根因；日志本身也有测量扰动。诊断代码不合入，未放宽预算、添加自动重载／重试或减少断言；最终无插桩集成回归仍须单独记录。

### lazygit 原生夹具与通知边界

正常 GUI 的私有 daemon 环境不会把任意 `CONFIG_DIR` 传入默认 shell；SDK `process.run` 则会继承该变量及 `PATH`。证据：`/private/tmp/kas-_98ebh4f/lazy-native-env-va89q1v8/evidence.json` 与 `lazy-sdk-env-7ojk1z12/evidence.json`。因此 lazygit 夹具通过透明 wrapper 执行真实程序，并显式传入私有 `--use-config-dir`；包括缺 Git 场景中的可用 lazygit。仅给宿主设置环境变量不构成配置隔离证据。

lazygit 的真实 `--version` 探测也会调用 Git，不能把第一条 Git 日志当作 TUI 使用了指定 Git；实际启动证据须匹配本次执行桥、真实父进程与私有仓库状态。macOS `/usr/bin/git` 启动器另依赖 `git` basename；将其软链命名为 `configured git` 会实际返回72，不能把该夹具算作“Git 可用”。

依赖错误的原生 `tree`、`tree .toast` 和 `a11y` 均在120字符处截断通知正文，证据为 `/private/tmp/kas-_98ebh4f/lazy-toast-xkmucv7d/evidence.json`。程序、配置键与关键原因须放在长路径之前；不能承诺任意长路径完整进入通知树，也不使用整句提示文案作为安全结果的验收依据。

`tern-kiku-test-dh56wuef` 已通过真实 lazygit 界面、指定 Git、同源双工具切换／正常退出、跨来源隔离、PATH 回退及非 Git 拒绝的5组场景；`tern-kiku-test-66v00pns` 另通过缺 Git 的独立门控。后续生命周期与最终整分支验收仍须单独记录，这些结果不替代它们。

现有 worktree 入口也修复了同类提示缺项：非空的 `errors.git` 原先遮蔽了含 `executables.git` 的备用提示。临时原生探针在 `tern-kiku-test-q6jo_yxu` 实际失败；改为先显示依赖摘要再附具体原因后，`tern-kiku-test-7nodb7bz` 通过配置位置、PATH 和零新增 pane 断言。没有增加永久措辞锁定测试。

### lazygit 阶段验收

提交 `e5f908a27dbf22675c8f34388c7716444efa9593` 已集成。macOS / Tern 0.9.5 / lazygit 0.65.1 共通过12组真实场景：

- `tern-kiku-test-qhi4qcky`：正常 GUI 的9组场景，包括含空格与 shell 特殊字符的程序路径、实际 Git 执行桥、双工具切换、跨源隔离、路径回退、非 Git 拒绝、双工具来源关闭后独立恢复且不抢焦点、失败卡片、重载后旧 lazygit／执行桥保持，以及配置程序文件消失后的同进程收起、恢复、结束。
- `tern-kiku-test-u24es6ey`：独立 `serve` 的 Restart 场景。此前 `tern-kiku-test-nxuo6k9t` 证明，拒绝操作未知同源实例前仍创建了一个新终端；现改为创建前预检，实际收起前仍重新核验，最终拒绝不新增 pane、不触碰重启后的代次。
- `tern-kiku-test-b4shmxg2` 与 `tern-kiku-test-e0_zsvj1`：分别缺 Git、缺 lazygit；只报告实际缺失项，不创建工具 pane。

已读取原生截图 `tern-kiku-test-751_5vlf/target/shots/tern/live/lazygit-real-tui.png`：右下角是真实 lazygit，包含隔离仓库的文件列表与未提交差异。上述结果不替代集成后的临时终端／完整 worktree 回归，也不代表 Linux 已验收。

### 集成后的完整验收（固定基线审查前）

在 `e5f908a` 加工作区依赖提示修正的实际代码上，无诊断插桩运行完成：

| 范围 | 通过组数 | 证据目录 |
| --- | ---: | --- |
| 临时终端 Restart | 1 | `tern-kiku-test-hb0phwp2` |
| 临时终端 GUI 与非本机拒绝 | 10 | `tern-kiku-test-8wdgg_vi` |
| 外部程序独立解析与门控 | 6 | `tern-kiku-test-5l5rik_b` |
| 完整 worktree 创建、管理、正常／危险移除 | 83 | `tern-kiku-test-b6snyubr` |

结合上一节的12组 lazygit 场景，共112组通过。最后两组命令的串行总耗时248.32秒；本次完整 worktree 运行没有重现此前50ms预算中断，不据此声称已定位或修复宿主预算问题。固定基线审查及其修正仍须单独完成。

已另外查看 `tern-kiku-test-qhi4qcky/target/shots/tern/live/lazygit-failure-retained.png`：失败的原生卡片、Restart／Close 控件以及原先 lazygit 输出均保留可查看。

### 固定基线审查与最终修正

固定基线为 `4f63305a76ebd4f0831a54837cd4a7b7ed620eef`，首次审查 HEAD 为 `b2229e0`；修正以 `04ce13004a4920b993fc727345e3bbf0a65a6f8e` 集成：

- **Standards**：首次与增量复查均为0项。
- **Spec**：两项 P2 已修正。非 Git 目录不再被插件预拒绝，仓库交互交给真实 lazygit；配置读取错误传递至两个新工具入口，拒绝新建但不阻断已确认实例的管理。
- **Security**：一项 P2 已静态复核修正。双工具切换改为先验证目标、再验证上一实例，在同一回调同步复核并立即收起上一实例，之后重新验证目标才显示；收起授权不再跨越另一次异步验证。精确竞态间隙未动态复现，真实切换、Restart、失败卡片场景不能冒充该精确时序的回归证明。

上文历史记录中的“非 Git 拒绝”是此次发现的规格偏差，不是最终验收行为。真实 red `tern-kiku-test-fbfgxcy8` 未能启动程序；修正后的原生截图 `tern-kiku-test-9nm8nid7/target/shots/tern/live/lazygit-non-git.png` 已由主线程查看：真实程序在来源目录询问是否创建 Git 仓库（y/N），插件没有自动初始化。完整与独立入口的最终通过证据见下表。

配置错误的 red `tern-kiku-test-o5sefiji` 也有实际副作用证据：启动前只有 pane4294967298／7300，失败状态却聚焦新增 pane4294967302，且已执行工具身份初始化。测试最初通过 Carly 调用动作，其关闭会清除新守卫的同步错误提示；最终改为真实原生快捷键，不给生产提示添加延时或截断。

增量复查另发现非 Git 共用测试误把累计日志当作本次启动，并在 PATH 回退后仍期待失效的配置路径。`tern-kiku-test-3p9o_pw3` 实际暴露了4条累计启动记录；改为记录启动前基线、仅验证新增记录及该场景应使用的 wrapper，保留后续生命周期断言。复查后 Standards、Spec 均为0项，安全复查无新增问题。

| 最终验证范围 | 通过情况 | 证据目录 |
| --- | --- | --- |
| 外部程序解析与独立门控 | 6组 | `tern-kiku-test-fo7hqi9m` |
| 完整 worktree 创建、管理、正常／危险移除 | 83组 | `tern-kiku-test-38z4p3s0` |
| 临时终端、Restart、来源关闭与非本机拒绝 | 11组 | `tern-kiku-test-rid2bfbb`、`tern-kiku-test-ygdi08qj` |
| lazygit 完整 GUI、Restart、独立缺 Git／缺 lazygit | 12组 | `tern-kiku-test-l2fd92c1`、`tern-kiku-test-3iusn2bb`、`tern-kiku-test-enxvqamk`、`tern-kiku-test-osjgn8_k` |
| 未知字段／错误类型 × 两个新工具入口 | 4种组合 | `tern-kiku-test-x_o5rlyy` |
| 独立非 Git 入口 | 1组，与完整 lazygit 场景共用行为验证 | `tern-kiku-test-2gtgsrjq` |

上述最终工具候选与 `04ce130` 中对应文件已逐字节核对一致。终端批次耗时160.96秒；最终完整 lazygit 与独立非 Git 批次耗时148.01秒。所有结果均来自 macOS 的真实 Tern／进程，不代表 Linux 或真实远程主机已验收。

依赖与完整 worktree 在集成分支 `04ce130` 上串行通过，合计239.14秒，没有诊断插桩。结合工具场景，共112组核心回归及额外4种配置错误组合通过；独立非 Git 入口不重复计入核心组数。本次未重现此前宿主50ms预算中断，不据此声称已定位其根因。

已另行查看最终 `tern-kiku-test-l2fd92c1/target/shots/tern/live/` 下的 `lazygit-real-tui.png` 和 `lazygit-failure-retained.png`：真实仓库差异、右下角浮窗、失败卡片及原生 Restart／Close 控件均实际可见。

规范及01–04任务均已关闭。本轮8个独立实施 clone、1个临时 linked worktree 已清理，另5个历史 checkout 此前已不存在；保留原生测试产物与日志。用户 `.gitignore` 的暂存状态、`config.json` 和忽略的 `TODO.md` 均保持原样；未推送、未创建 PR、未实际重命名本地目录或远端仓库。

## 快捷工具布局与固定归属复用（2026-10-21，仅代码级验收）

用户在完成设计访谈后授权实施，随后明确选择“静态检查加隔离逻辑测试”，不做新版真机验收。本节取代旧记录对当前工具布局／复用行为的描述，但不改写历史112组原生回归的事实；历史结果不能证明这次改造通过原生验收。

### 实现与验证范围

- lazygit 右侧普通 block，临时终端右下角原生 PiP；固定创建 tab／启动目录／类型去重，重复打开恢复默认形态，不重启程序；仅临时终端保留 park／结束／恢复入口。
- 执行实际 `lib/tools.luau`、`lib/tool_identity.luau` 和 `lib/lazygit_launch.luau`，替身只提供 Tern SDK 的布局、事件、进程采样、文件及选择器边界；没有把生产身份函数改成恒真。split tree、PiP owner/corner、采样代次、异步回调及定时器在边界内可观察、可推进。
- 官方 Luau `0.743` 工具包只放在临时目录，没有全局安装或改项目工具链。新增公开运行入口：`python3 tests/code_validation.py --luau /path/to/luau`，可用 `--case` 单独选择场景。

| 验证 | 实际结果 |
| --- | --- |
| 工具代码级场景 | 26场景、116条断言全部通过 |
| 原有工作树／路径／移除纯逻辑 | 48条断言通过；未运行 Git／Tern 集成 |
| `window.luau`、全部 `lib/*.luau`、Luau 夹具与场景编译 | 通过 |
| 独立 `luau-analyze` | 0错误；1条原有 `tool_identity.luau:25` 的 `TableOperations` 类型推断告警（经相对／绝对路径重复显示） |
| `tests/code_validation.py`、`tests/tools.py`、`tests/lazygit.py` Python语法 | 通过 |
| 公开命令烟测（SDK边界替身） | 创建终端 → 停放 → 打开 lazygit → 恢复同一终端；观察到终端身份保持、lazygit仍为tiled、PiP为`br`且承载者为lazygit |
| 规格与安全只读审查 | 所有可行动项已修正并复核，无未解决阻断项 |

独立分析器使用其默认非严格模式，Tern 原生模块仍有动态类型；该结果不等同于完整 SDK 严格类型检查。实际布局／进程方法签名已与本机 Tern `0.9.5 (2863c37)` 导出声明逐项对照。没有添加类型忽略来清除原有告警。

### 关键先红后绿证据

- 未改实现的“同 tab、同启动目录、不同来源窗格”场景实际产生两个工具，断言 `2 != 1`；改造后复用同一 pane。
- 异步身份核验期间来源目录变化，旧候选实现仍抢回工具焦点；新增场景失败 `31 != 1` 后补齐上下文重核。
- 工具 Restart 后从新目录再发起打开，候选实现创建第二个工具；新增场景失败 `2 != 1` 后补齐来源身份门禁。
- 确认结束的最后父进程查询等待期间发生 Restart，原检查顺序关闭了新代次；回归失败 `false != true` 后改成父进程先验、子代次最后核验。
- token 准备等待期间来源 Restart，候选实现继续创建；回归失败 `2 != 1` 后在最后准备完成处重新核验来源。
- 复用目标工具等待期间来源 Restart，候选实现切换焦点到目标；回归失败 `32 != 31` 后增加来源／目标的联合最终采样，同时拒绝截断库存。
- 创建抛异常且未观察到 pane 时，候选实现释放占位，后续请求重新创建；回归失败 `1 != 0` 后区分正常 `nil` 与异常无候选。此为代码契约回归，不是实证的 Tern 晚到 pane 缺陷。

完整场景还覆盖目录／类型／tab隔离、固定归属、工具内部当前目录继承、跨tab找回、单键并发、防止重置cwd、source关闭不park、原tab消失后的恢复及冲突取消、明确失败释放、候选关闭后定时观察释放、默认右侧／`br`布局与无关分屏保持。

### 证据与限制

- 结果与最终代码指纹：`/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/kiku-code-proof-2n9p5j3f/`，包含 `validation_summary.json`、各命令结果、`existing_helpers_result.json`、`tool_smoke.json` 和 `metadata.json`。临时执行脚本已删除，保留证据 JSON。
- `tests/tools.py`、`tests/lazygit.py` 已同步新契约，并保留真实 PID、cwd、lazygit TUI／Git bridge、Restart、重载及普通 pane 不可认领的原生断言。静态审查发现的缺失导入、非 ASCII 路径转义、过期 pane 快照及 reveal 参数已修正。
- 用户选择代码验证后，没有启动真实 Tern GUI／serve／daemon，也没有运行原生套件、浏览器自动化或 Linux 验收。此前官方 PiP 的隔离调查见设计文档，只证明旧版宿主能力。
- 真实布局、焦点、shell 握手、进程采样时序和原生关闭／Restart仍待后续实机验收；代码边界替身不能代替这些证据。SDK进程采样也不构成原子OS身份保证。
- 用户配置与既有 worktree 运行代码未改；未提交、未推送。

## OMP／Git 等 block 来源修复（2026-10-22，仅代码级验证）

用户报告激活 OMP 或 Git 等 block 时两类工具均拒绝，截图为“无法确定本机终端来源及其工作目录”。根因是 `ownerFor` 将**来源**也限制为 `terminal`，即使有有效目录仍提前拒绝。

- 去除来源 kind 门禁，继续要求可靠绝对 `PaneInfo.cwd`、本机及有效标签页；缺失目录不将 file/root `path` 或 tab cwd 猜作兜底。
- `liveTool`、`managedNow` 与身份模块仍只管理已验证的 terminal 工具；来源 block 不会变为受管工具。固定归属键、single-flight、联合进程采样及异步上下文复核未变。
- 新增来源回归先红后绿：修复前 agent 来源实际创建 0 个工具，预期 1，断言 `0 != 1`；修复后从 agent／Git 启动、交叉复用及 Git 来源 park／restore 通过。其余新增场景覆盖空／缺失 cwd 即使有 path 仍拒绝、非本机拒绝、原生来源异步变更 cwd 时中止并允许重新发起。

| 检查 | 实际结果 |
| --- | --- |
| `python3 tests/code_validation.py --luau <官方 Luau 0.743>` | 30 个场景、151 条断言通过 |
| 生产公开命令的 SDK 边界烟测 | agent／Git 目录正确；同一 scratch 被复用及恢复；普通 Git block 上管理动作保留两个工具；未向 agent／Git 来源注入命令 |
| Luau 编译 | window、lib、helper、fixture 和场景脚本通过 |
| Luau 静态分析 | 0 错误；保留 `tool_identity.luau:25` 的 1 条原有 `TableOperations` 告警，同一文件以两个路径显示 |
| Python 语法 | 修改后的代码验证 runner 通过 |

只读审查未发现本轮可行动缺陷。证据与最终执行代码指纹：`/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/kiku-block-source-proof-ps4xv8yk/`，包含 `validation_summary.json`、分项命令结果、`public_command_smoke.json` 和 `metadata.json`；临时烟测执行脚本已删除。

继续遵循用户选择：未启动 Tern GUI／serve／daemon，未运行原生或浏览器测试，没有重载用户插件。SDK 边界替身不证明真实 block 的 cwd 报告、原生布局、焦点或进程时序；旧版真机证据也不作为本轮新版验收。用户配置及其他 worktree 行为未改，未提交、未推送。

## 工具终端静默启动（2026-10-22，代码级 + 一次获准的隔离原生验证）

用户截图确认旧实现把 `/bin/sh -c 'printf "KIKU_TOOL_V1:…" "$PPID"'` 及标记输出留在新终端里。根因是 `cx:run` 的公开语义就是“像键入一样”写入 PTY，身份采集只能移到进程启动阶段。

### 修复

- `lib/tool_identity.luau`：新增 `launch(token, cwd)` 与 `spawn(spec)`。前者为每次启动创建 `<plugin data>/tool-start/<标记>/request.json`；后者在宿主 `spawn` 钩子中只认这个私有目录，把 `cwd` 还原为真实目录，并用一次性初始 shell 在 `exec` 原 `program`／`args` 前静默写入 `$$`。删除旧的 `command` 输出与 `cx:run` 注入。
- `host.luau` + `plugin.toml`：注册宿主半部。非本插件启动的 pane 原样返回；插件块不经过该钩子。
- `lib/tools.luau`：创建时以私有启动目录作为 `split` 的 `cwd`；等待 prompt 后从 `pid` 文件取身份，不再检查或输入终端内容；创建失败或异常路径删除该标记目录。`liveTool`／`managedNow`／身份核验链保持 terminal-only 与进程代次检查。
- 默认 shell 不受支持时写 `error` 并以 125 退出，窗口显示原因；不降级成无身份工具。

### 隔离原生验证（zsh，真实 Tern 0.9.5）

使用私有 `TERN_CONFIG_DIR`、私有 daemon、独立控制 socket 与临时目录，链接本工作区的插件副本；未连接或重载用户日常 Tern。

| 观察 | 实际结果 |
| --- | --- |
| 工具窗格 | `kind = terminal`、`program = zsh`、`floating = true`、到达真实 prompt |
| 启动目录 | 等于来源目录 |
| 回滚内容 | 只有提示行；无 `KIKU_TOOL`，也无 `/bin/sh -c` 握手 |
| 进程身份 | `tool-start/<标记>/pid` 的 PID 为存活 zsh，父进程是本次私有 daemon |
| 收起／恢复 | `q` 后 `parked = true`；恢复后同一 pane 回到浮动、聚焦，输出仍无握手 |
| 结束 | 确认后 pane 关闭，该标记的 `tools/<标记>.json` 与 `tool-start/<标记>/` 一并删除 |

进程身份取自 `ps -p <pid> -o pid=,ppid=,comm=`：`comm = /bin/zsh`，父进程 PID 等于本次私有 daemon（`pid_is_daemon_child = true`），不是滚动区文本推断。

跨 `reload_plugins` 之前创建的工具，其记录与启动目录按安全模式保留、不自动认领；本轮用插件自身的结束动作验证清理，未把重载前的旧实例算作清理失败。

### 代码级与真实 shell 验证

| 检查 | 实际结果 |
| --- | --- |
| `python3 tests/code_validation.py --luau <Luau 0.743>` | 32 个场景、165 条断言通过；新增“静默记录身份且不键入任何内容”和“默认 shell 不支持时不接管” |
| `python3 tests/startup_code.py <luau>` | 用生产过滤器生成的真实命令行在 zsh、bash、sh、dash、ksh 中静默退出码 0、无 stdout/stderr、PID 与最终 shell 一致、原参数原样传递；重跑同一规格不覆盖首代次 PID。fish 未安装，未验证 |
| Luau 编译 | `window.luau`、`host.luau`、lib、fixture 与场景脚本通过 |
| Luau 静态分析 | 0 错误；仅剩 `tool_identity.luau` 那条原有 `TableOperations` 告警 |
| Python 语法 | `code_validation.py`、`startup_code.py`、`tools.py` 通过 |

`tests/tools.py` 的原生契约已同步：工具到达 prompt 后在清屏前断言回滚区没有内部标记或握手；旧“回滚区标记认领”探针改用私有记录中的标记，仍验证普通 pane 打印同样文本不能被采纳。

### 证据与限制

- 证据目录：`/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/kiku-quiet-start-proof-4db6z39a/`：`native_spawn_probe.json`（钩子收到的启动规格）、`native_exec_probe.json`（早期裸执行探针）、`native_red_before.json`（修复前可见标记）、`native_silent_tool_verification.json`（工具 pane、回滚区、pid 与 `ps` 父子关系）、`native_silent_tool_lifecycle.json`（收起／恢复／结束与清理）、`startup_code.json`、`final_summary.json`、`metadata.json`（文件指纹）。隔离原生实例与私有 daemon 均已关闭，临时目录未清理以供复核。
- 修复前同一驱动在真实插件上读到可见 `KIKU_TOOL_V1` 已完成命令；修复后同一路径无该内容。
- 本机默认 shell 为 zsh，原生只验证 zsh。bash／fish 的 Tern 集成参数是在钩子前后由宿主添加，其顺序公开资料未说明；bash 的 `--posix` 与 `ENV` 由 bootstrap 依据钩子可见环境补齐，属于代码级验证，未做原生确认；fish 无安装，完全未验证。
- 宿主半部是该机制的前提；缺失时工具身份无法确认，插件安全拒绝而不是无身份启动。SDK 进程采样仍不是原子 OS 身份操作。
- 未提交、未推送；用户配置与其他 worktree 行为未改。

## 依赖解析回退登录 PATH（2026-10-22）

用户截图报告打开 lazygit 提示“executables.lazygit 与本机 PATH 均不可用”。本机 lazygit 只存在于 `/opt/homebrew/bin/lazygit`，而依赖探测读取的是宿主进程 `PATH`；Finder／daemon 启动的 Tern 不继承 shell 配置里的 Homebrew 目录，`/usr/bin/git` 仍存在，因此只有 lazygit 被判缺失。

### 修复

- `lib/executables.luau`：解析顺序仍为显式 `executables.<name>` → 进程 `PATH`；仍未命中时用本机登录 shell 执行一次 `printf` 读取用户 `PATH`（`$SHELL -l -c`，缺失或非绝对路径时按平台取 `/bin/zsh`／`/bin/sh`），只重试缺失项并按插件 VM 缓存。
- 回退成功时启动环境使用“登录 PATH + 进程 PATH”（登录目录在前），显式配置与显式路径的优先／回退提示不变；登录 shell 不可用或输出异常时沿用原缺失提示。缺失的 `executables` 配置项按空处理。

### 验证

| 检查 | 实际结果 |
| --- | --- |
| 最小 PATH 的真实 Tern（隔离实例） | 私有 daemon 以 `PATH=/usr/bin:/bin:/usr/sbin:/sbin` 启动：`command -v lazygit` 为空，登录 shell 解析到 `/opt/homebrew/bin/lazygit`；插件成功打开 lazygit，pane 运行 `exec /usr/bin/env PATH='<私有 git 目录>:<登录 PATH>:<进程 PATH>' /opt/homebrew/bin/lazygit`，无错误提示 |
| 代码级场景 | 34 场景、177 断言通过；新增“进程 PATH 缺失、登录 PATH 命中时使用登录目录并只探测一次”和“两处都缺失仍报错” |
| 编译／分析／Python 语法 | 通过；仅剩 `tool_identity.luau` 那条原有告警 |

证据：`/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/kiku-quiet-start-proof-4db6z39a/native_lazygit_login_path.json`、`final_summary_with_login_path.json`。隔离实例已关闭，未连接或重载用户日常 Tern；未提交、未推送。

## PiP glance 下临时终端快捷键失效（2026-10-22）

用户截图报告：打开的临时终端浮层停留一段时间后，`Ctrl+B → q` 与 `Ctrl+B → Shift+Q` 失效，报“工具身份未确认／未识别当前窗格：未执行结束操作”。

### 根因

隔离原生实例（私有配置、daemon、控制 socket 与临时目录）复现了同一状态：pane 仍存活、身份记录仍在、进程代次未变，变化的是焦点。

- 工具刚打开时 PiP 为 `mode = focus`，`cx.session:focused()` 即工具 pane。
- 窗口失焦或点击底层 pane 后，Tern 把同一 PiP 降为 `mode = glance`（缩小、倾斜），并把聚焦交回 owner pane。
- 旧实现只按 `byPane[cx.session:focused()]` 取 leader 目标，因此 glance 状态下必然查不到工具，直接命中“未识别当前窗格”的拒绝分支。

原生观测（修复前，`/private/tmp/kiku-glance-c1mvlm8s/evidence.json`）：`mode` 由 `focus` 变 `glance`、`focused` 回到 `4294967300`；随后 `Ctrl+B q` 出现 error toast（`role=alert`、`class` 含 `toast err`），`parked = false`，pane 仍在。

### 修复

`lib/tools.luau` 新增 `leaderTool(cx)`：

1. 先按聚焦 pane 命中（原有行为不变）。
2. 未命中时，在当前 host／session 内枚举本插件登记、且 `floating`、`tab` 等于当前标签页、未 `parked`、未 `exited` 的临时终端。
3. 唯一候选作为 `q`／`Shift+Q` 的目标；多个候选不猜测，提示先点击目标浮层；零候选或聚焦 pane 无 tab 时保留原拒绝提示。

身份校验、`park` 保活、`Shift+Q` 二次确认、异步上下文核对均未放宽。

### 验证

| 检查 | 实际结果 |
| --- | --- |
| 原生修复前（红） | glance 后 `Ctrl+B q` 出现 error toast，`parked = false`；随后 `restore_tools` 无 picker（从未停放） |
| 原生修复后（绿） | glance 后 `Ctrl+B q` 无 error toast 且 `parked = true`；`restore_tools` 恢复 `floating = true` 并聚焦；再次 glance 后 `Ctrl+B Shift+Q` 弹出“取消／结束此临时终端”确认，选结束后 pane 消失 |
| 代码级场景 | 37 场景、193 断言通过；新增 `glance_pip_keeps_leader_actions`、`glance_ambiguous_pip_refuses_to_guess`、`glance_other_tab_keeps_pip`（先红后绿已核对） |
| 原生工具套件 | 11 组 PASS，含 hide／restore、确认结束、来源关闭与跨 tab 恢复，无回归 |

证据：`/private/tmp/kiku-glance-c1mvlm8s/`（修复前）、`/private/tmp/kiku-glance-p7uqn50b/`、`/private/tmp/kiku-glance-w9656_5y/`（修复后，含 `evidence.json`）、`/private/tmp/kiku-stale-sp231thk/evidence.json`（空闲 40 秒后自动掉为 glance 的时间线）。隔离实例与私有 daemon 均已关闭，未连接或重载用户日常 Tern；未提交、未推送。

## 创建即浮动：工具不再先以分屏出现（2026-10-22）

用户询问“打开临时终端是否必须先开一个 panel 再转成 PiP”。核查后的结论是：Tern 0.9.5 没有“直接创建终端 PiP”的入口，`Launch` 只有 `cwd`／`command`／`block`／`args`，`LayoutCx` 只提供 `new_tab`／`split` 创建 pane，`float(pane, over, corner)` 仅转换已有 pane；内置命令只有 `new_browser_pip` 能从零创建 PiP，终端只有 `pip`（弹出聚焦的 split pane）。因此保留“先 split 再 float”，但把 `float` 提前到身份握手之前。

### 修复

`lib/tools.luau` 的 `create()` 在 `split` 成功后立即 `cx.layout:float(pane, owner.anchor, "br", { focus = false })`：

- 焦点保持在来源 pane，因为 `handshake`／`requestValid` 全程要求 `cx.session:focused() == request.pane`；
- 失败时提示“工具已创建但未能浮动”，继续握手，`presentTool` 会再次尝试；
- 握手完成后 `displayTool` 仍按原逻辑 `float` 并显式 `focus`，重复 `float` 已验证为幂等。

### 验证

| 检查 | 实际结果 |
| --- | --- |
| SDK 语义探针（隔离 GUI，私有窗口） | `split` 后立即 `float(source, "br", { focus = false })` 返回 `ok = true`，PiP 出现且 `mode = glance`，`focused` 仍为来源 pane；再次 `float(..., { focus = true })` 不产生重复 PiP，也不改变焦点；显式 `cx.layout:focus(pane)` 后 `mode = focus` |
| 暴露时间线对照（~40 ms 采样 + Carly 触发） | 修复前：9 个“仅分屏、无 PiP”采样，跨度 316 ms，首个 PiP 在 358 ms 后出现；修复后：0 个该采样，PiP 直接出现（先 `glance`，握手后 `focus`） |
| 真实插件端到端（隔离 GUI） | 打开工具后 `pips` 立即出现，最终 `pips[0].mode = focus`、`focused` 等于工具 pane、`panes` 保持 2 |
| 代码级场景 | 38 场景、204 断言通过；新增 `creation_floats_before_identity_handshake`（创建阶段 `floating` 已为真、`focused` 仍是来源、记录未验证，flush 后 PiP 保持且取得焦点） |

限制：`tests/integration.py --tools-only` 在本机未能完成，首次创建时 Tern 禁用插件 `process` hook（`plugin hook exceeded its budget`／`tern: process exceeded 50 ms`），随后不再执行插件命令。临时移除本次改动后运行同一场景得到相同的超时与空 `pips`，确认该阻塞与本次改动无关，属于既有的宿主预算问题；原生结论以上述隔离 GUI 探针与代码级场景为准。

证据：`/tmp/pip_probe_observations.json`（SDK 语义）、`/tmp/kiku_exposure_red.json` 与 `/tmp/kiku_exposure_green.json`（暴露时间线）、`/tmp/kiku_float_probe.json`（真实插件端到端）。隔离实例与私有 daemon 均已关闭，未连接或重载用户日常 Tern；未提交、未推送。

## 工具统一浮动与激活描边（2026-10-22）

用户要求 lazygit 与临时终端使用同一套 PiP 交互，并为主题色激活 block 增加圆角描边、去掉原有顶部渐变线；随后补充希望 PiP 自动最大化。

### 实现

- `lib/tools.luau`：`displayTool` 对两种工具都调用 `float(pane, target, "br", { focus = true })`，不再为 lazygit 走 `dock`／`move`。`hide`、`endTool`、`restore` 去掉 terminal-only 限制，共用 single-flight、身份核验、park／unpark 和冲突处理路径；恢复列表按工具类型显示 lazygit 或终端，结束确认区分两者。
- 创建阶段仍先 `split` 再立即 `float`（`focus = false`），握手完成后再次浮动并聚焦；lazygit 的 Git bridge、进程身份和原生退出清理未改。
- `lib/style.luau` + `window.luau`：插件加载时注册全局样式 `plugin:local:kiku:active-block`。激活 block 使用 `--accent` 色的 2px 圆角描边和轻微内发光，隐藏 Tern 原顶部 1px 渐变线；float／studio 布局按 4px 内边距对齐卡片；PiP 聚焦时也绘制主题色描边。
- lazygit 仓库预检：依赖检查通过后，用已解析的 Git 执行 `-C <启动目录> rev-parse --is-inside-work-tree`；非仓库、超时或来源变化时不创建 pane、不启动 lazygit，只显示错误提示。临时终端仍可用于非 Git 目录。
- PiP 尺寸：Tern 0.9.5 窗口插件 API 没有 `expand`／`resize`，`pip expand` 只存在于场景脚本，`cx:action`／`cx.actions:run` 均返回 unknown action；因此插件只能以 `focus` 模式打开（原生最大标准尺寸），没有用固定视口尺寸的 CSS 覆盖伪造最大化。

### 验证

| 检查 | 实际结果 |
| --- | --- |
| 原生 lazygit 套件 `python3 tests/integration.py --lazygit-only` | 9 组 PASS：真实 lazygit 以浮动、聚焦的 PiP 打开；同源复用／跨 tab 带回；与临时终端共存；第二个 tab 独立实例；配置路径回退；非 Git 来源拒绝且临时终端仍可打开；失败卡片；重载不接管；可执行文件移除后 q 停放、再次打开恢复、Shift+Q 弹确认并取消、原生关闭清理进程与 bridge |
| 隔离原生 GUI（私有 config／daemon／socket） | `tern ctl css` 列出 `plugin:local:kiku:active-block`，5 条规则；light 与 dark 主题截图均显示圆角主题色描边，原顶部渐变线不再出现 |
| 原生非 Git 来源 `python3 tests/integration.py --lazygit-non-git-only` | PASS：lazygit 拒绝创建 pane、未启动真实 lazygit、未初始化仓库；同一目录的临时终端仍正常打开 |
| 代码级 | 40 场景、221 条断言通过（`tests/code_validation.py --luau`），含非 Git 拒绝与仓库检查期间来源变化中止 |
| Luau 编译／静态分析 | 通过；仅保留 `tool_identity.luau:100` 的原有 `TableOperations` 告警和 `window.luau` 一条既有 `MultiLineStatement` 提示 |
| Python 语法 | `tests/*.py` 通过 |

证据：

- 原生 lazygit：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-w8g__4kx`、`.../tern-kiku-test-e32mge4n`，含 `lazygit-real-tui.png`、非 Git 拒绝、重载与清理截图。
- 原生非 Git 拒绝：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-wo50aoix`（`lazygit-non-git-refusal.png`、`last-state.json`）与 `/tmp/kiku-native-nongit-toast2-tinh23hq/target/shots/tern/live/non-git-toast2.png`；真实提示为“无法打开 lazygit / 当前目录不是 Git 仓库：<完整路径>”，未创建 pane。
- 原生描边：`/tmp/kiku-native-outline-tm9g02v8/target/shots/tern/live/outline-native.png`、`/tmp/kiku-native-outline2-uv4s62c3/target/shots/tern/live/outline-native-dark.png`。
- 无头 CSS 选择器探针：light／tiles、light／float 截图，以及 `tern ctl css` 规则加载结果；用于验证圆角、顶部线移除和主题变量解析。临时无头实例均已 `quit`。

限制：自动展开 PiP 需要 Tern 上游提供窗口 API；当前只保证打开即 `focus`。未提交、未推送，未修改用户日常 Tern 配置或会话。

## 自身仓库 Git 元数据触发插件热重载（2026-10-22）

用户报告 lazygit 打开后不自动聚焦，`Ctrl+B → q / Shift+Q` 显示“工具身份未确认／未识别当前窗格”。真实隔离复现确定原因不是快捷键或进程验证失败：开发链接指向包含 `.git` 的仓库根目录，lazygit 的 Git 元数据刷新触发 Tern 0.9.5（2863c37）重载插件 VM，清空运行期工具登记并中断启动后的聚焦。

按用户选择保留源码热加载，不改为独立安装副本：13 个运行源码／配置文件整体移入 `plugin/`，与迁移前逐字节一致；实际开发链接更新为仓库的 `plugin/` 子目录。测试与文档保持在仓库根目录，运行包内相对导入不变，用户配置不丢失。源码热加载仍会遵守原有安全模式，不自动认领或关闭重载前旧工具。

### 已执行验证

| 检查 | 实际结果 |
| --- | --- |
| 原生红：包根等于 Git 根 | lazygit 创建期间 VM 代次从 1 变为 2；5 秒采样始终为 glance，未自动聚焦；q 未停放，Shift+Q 无结束确认 |
| 原生重载因果对照 | 仅在已链接包内 `.git` 新增文件，VM 代次从 2 变为 3；改从独立仓库打开 lazygit，代次保持 2，能够自动聚焦 |
| 原生绿：源码包位于 Git 根下的 `plugin/` | VM 代次保持 1；约 1397 ms 采样到 PiP focus；q 停放、同 pane 恢复并聚焦、Shift+Q 确认及取消均通过 |
| 新增源码文件与包外 Git 变化 | 在 `plugin/lib/` 新增模块后 VM 从 1 变为 2，证明新增文件仍热加载；随后仅修改包外 `.git`，VM 保持 2 |
| 生产文件与配置迁移 | 13 个包文件与 HEAD 中旧路径逐字节一致；旧根入口、配置和 `lib/` 副本不存在 |
| 代码级工具场景 | `python3 tests/code_validation.py --luau /tmp/luau743/luau` 的 40 个场景全部通过 |
| 真实 lazygit 完整原生回归 | `python3 tests/integration.py --lazygit-only` 最终 10 组 PASS（独立 Restart 组 + 9 组主套件），包括新增的包含插件包的仓库 Git 元数据更新后自动聚焦、q 保活、同 pane／PID 恢复、Shift+Q 取消与确认退出；跨重载不认领、缺失依赖管理等原有场景保持通过 |
| 工作树完整回归 | `python3 tests/integration.py` 83 组 PASS，包含包外 `tests/helpers.luau` 装载、创建／管理／安全关闭及正常／危险移除；包目录迁移未破坏既有工作树流程 |
| 静默 shell 启动 | `tests/startup_code.py` 在 zsh、bash、sh、dash、ksh 上通过首代次 PID 与重启验证；fish 未安装，未验证 |
| 编译与语法 | `luau-compile --null plugin/window.luau plugin/host.luau plugin/lib/*.luau` 通过；改动 Python 脚本的语法编译通过 |

首次原生检查在前置 Restart 场景发现测试新增导入时误删了既有 `signal` 导入；恢复后完整重跑通过，没有跳过或弱化该场景。最终原生证据目录：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-61q6dhx2`（Restart）和 `.../tern-kiku-test-hb28d08c`（主套件）。
工作树完整回归证据目录：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-hfcuaj3n`，报告包含 `count = 83`。

红绿探针结构化结果：`local://tern-plugin-watch-boundary-evidence.json`。探针仅使用私有配置、daemon、GUI 和 socket；相关临时实例已关闭。日常环境只更新插件源码链接，没有执行关闭、重开或重新认领旧工具的动作。

本次不改变 lazygit 的启动命令／PATH 语义，不修改快捷键配置，不放宽身份核验。未提交、未推送。

## 用户选择回迁至独立插件仓库根布局（2026-10-22）

此前的 `plugin/` 子包方案已由用户明确取代：用户选择官方文档所列的“独立插件分发布局”，即仓库根目录本身就是插件包根。该选择不基于“SDK 只允许根目录”的错误前提；官方 `plugins/examples/jsonx`、`canvas`、`longrun` 实际位于 SDK 仓库子目录，两种组织方式都被官方支持。

### 变更

- 13 个运行源码与配置（`plugin.toml`、`window.luau`、`host.luau`、`config.json`、`lib/` 下 9 个模块）从 `plugin/` 移回仓库根，字节内容完全不变；`plugin/` 目录不再存在。用户配置（含 `manageKeybinding` 与 `executables.lazygit`）原样保留。
- 实际开发链接由 `tern plugin link` 重新指向仓库根，`tern plugin list` 显示 `kiku 0.1.0 … window ready`。
- `tests/integration.py` 复制来源恢复为仓库根（排除 `.git`、`.test-artifacts`、`tern.d.luau`、`__pycache__`），`helpers.luau` 从临时包副本的 `tests/` 读取；`tests/code_validation.py`、`tests/startup_code.py` 生产源码路径恢复为根 `lib/`。
- README 的链接、`tern plugin types .`、配置位置与目录树同步为根布局；设计文档把子包方案标注为已被取代的历史决定。

### 已执行验证

| 检查 | 实际结果 |
| --- | --- |
| 回迁内容一致性 | 回迁前后 13 个文件的 SHA-256 逐一相等；`plugin/` 残留目录不存在 |
| 代码级工具场景 | 40 个场景全部通过 |
| 静默 shell 启动 | zsh、bash、sh、dash、ksh 通过首代次 PID 与重启验证；fish 未安装，未验证 |
| 编译与语法 | `luau-compile --null window.luau host.luau lib/*.luau` 通过；改动 Python 脚本语法编译通过 |
| 真实 lazygit 原生回归 | `--lazygit-only` 10 组 PASS（Restart 组 + 9 组主套件），证据目录 `…/tern-kiku-test-jna8mo39`、`…/tern-kiku-test-67_putpv` |
| 完整工作树回归 | `python3 tests/integration.py` 83 组 PASS，证据目录 `…/tern-kiku-test-68c6riod` |

一次并行执行两个原生套件时，`window.luau` 的 `load` 钩子超过 50 ms 预算被 Tern 禁用，导致 action 缺失与 lazygit 打开超时；串行重跑全部通过，确认是并发负载而非布局回归。

### 剩余风险（未解决）

根布局使 `.git` 回到被监听目录内。此前隔离实验已证明：链接包内的 `.git` 元数据变化会重载插件。因此在**本仓库自身**打开 lazygit（lazygit 会刷新该仓库的 Git 状态）仍可能触发重载：重载瞬间可能丢失聚焦；现在插件会在重载后按记录认领 pane 仍存在的工具，使 `q / Shift+Q` 重新可用，但这不消除重载本身。`tests/lazygit.py` 的“包含插件包的仓库”回归覆盖外层仓库的 Git 元数据，不等于根布局下本仓库自身的该场景。

## `q` 触发 await 预算超限（2026-10-22，已被“工具身份改按 pane 生命周期”取代）

> 本节的 10 ms 切片轮询已删除；身份改为只看 pane ID，窗口侧不再等待。保留本节作为问题定位记录。

用户按 `Ctrl+B → q` 时窗口提示 “Plugin Kiku 助手: await failed / runtime error: tern: await exceeded 50 ms”。窗口日志确认 `plugin hook exceeded its budget; disabled until reload plugin="kiku" hook="await"`，即该 hook 被禁用直到重载，后续调用会被静默跳过。

### 原因

窗口侧每次调用预算 50 ms，且 await 沿用同一截止时间。工具窗格运行 lazygit 时没有 shell 的 OSC 133 提示符标记，`session:settle(pane, ms)` 只能等到超时才返回。原实现有三处此类长等待：

| 位置 | 原等待 | 影响 |
| --- | --- | --- |
| `lib/tool_identity.luau` 新鲜采样 | `settle(pane, 100)` | 每次身份校验：`q`、`Shift+Q`、复用、打开 |
| `lib/tools.luau` 启动握手 | `settle(pane, 100)` | 所有工具启动 |
| `lib/tools.luau` lazygit 呈现前 | `settle(pane, 500)` | 打开 lazygit |

因此只要进程采样未更新，`q` 必然超预算。

### 修复

改为每次 10 ms 的短结算切片轮询：`freshSample` 与启动握手各以 10 ms 切片推进，lazygit 呈现等待为 50 个 10 ms 切片。仍要求采样晚于校验开始，切片用尽或窗格消失时保守拒绝，不接管未知实例，不改变身份校验与安全模式。

### 已执行验证

| 检查 | 实际结果 |
| --- | --- |
| 代码级工具场景 | 41 个场景通过，新增 `stale_process_sample_never_awaits_shell`：采样冻结时拒绝执行收起、窗格保留、单次等待不超过 10 ms；采样恢复后同一工具正常收起 |
| 原生工具套件（GUI） | 11 组 PASS，`native-tern.log` 中 `exceeded 50 ms` 为 0 次 |
| 真实 lazygit 原生回归 | 10 组 PASS（含 Restart 子场景、自仓库元数据、q 收起、Shift+Q 确认），证据目录 `…/tern-kiku-test-r9u8z1fw`、`…/tern-kiku-test-faz1knzk` |
| 无头重启场景 | `--lazygit-restart-only` PASS，证据目录 `…/tern-kiku-test-hs_2zids` |

限制：`--tool-restart-only` 在本机仍然因既有的 `process` 钩子超过 50 ms 而失败；用同一场景跑未修改的 `HEAD` 快照得到相同结果，属本机既有环境限制，与本次改动无关。另经隔离实验确认，无头 `serve` 只在窗口活动时才服务插件定时器，因此该修复没有采用定时器链。


## 工具身份改按 pane 生命周期（2026-10-22）

用户明确要求工具（lazygit / 临时终端）归属只认 pane ID 的生命周期，并去掉窗口侧进程代次等待。本节取代此前所有以 PID、父进程、启动代次或工具内容判定归属的验证结论。

### 实现

- `lib/tool_identity.luau`：删除 `verifyProcess`、`verifyTogether`、`rememberProcess`、`freshSample` 及全部 `cx.procs` 采样。保留 `launch`／`spawn`／`newToken`／`marker`／`save`／`records`／`remove`；私有 `tool-start` 目录与 PID 只作排障，不参与放行。
- `lib/tools.luau`：`managedNow` 只核对 pane 存在（`terminal` 或 `agent`）、记录的主机／会话与注册表一致性；删除 `verifyManaged`、启动握手与 `settle` 轮询。lazygit 改为 `layout:split` 时直接以 `Launch.command` 启动（agent pane），临时终端仍用交互 shell；创建后立即呈现，不再等待提示符。
- `q` 按 pane ID `park`；`Shift+Q` 的确认框展示实时标题、目录与前台命令（或“无前台命令”），确认后按 pane ID 关闭。
- 插件加载后的第一条命令按 `tools/*.json` 认领 pane 仍存在的工具（pane 已消失的记录忽略且不删除）；认领的 lazygit 按 token 还原 Git bridge 路径，关闭时照常清理。
- `lib/lazygit_launch.luau`：新增 `directory(token)`，供创建与认领共用同一 bridge 路径。

### 已执行验证

| 检查 | 实际结果 |
| --- | --- |
| 代码级工具场景 `python3 tests/code_validation.py --luau /tmp/luau743/luau` | 42 个场景、258 条断言通过；含 `reuse_restores_layout_without_process_sampling`、`restarted_shell_pane_remains_manageable`、`end_confirmation_reports_live_pane`、`reload_adopts_record_with_live_pane`、`lazygit_launches_through_launch_command`、`frozen_process_sample_never_blocks_actions` 等；断言 `state.samples == 0`、`state.settleCalls == 0`，证明工具路径不再采样或等待 |
| 真实 lazygit 原生回归 `--lazygit-only` | 10 组 PASS，含 `Launch.command` 真实 TUI、同源复用、跨 tab 隔离、重载后按 pane 认领、失败卡片按 pane 结束并清理 bridge；证据目录 `…/tern-kiku-test-kqk1m4_9`（Restart）、`…/tern-kiku-test-i5x_3t0j`（主套件） |
| 无头 lazygit Restart `--lazygit-restart-only` | PASS：Tern 原生 Restart 重新执行同一 pane 的命令；该 pane 仍可复用、`q` 停放、恢复与确认结束，未重复启动 lazygit；证据目录 `…/tern-kiku-test-pbvrz7z5` |
| 原生 GUI 工具场景 `main(tools_only=True)` 的 GUI 部分 | 12 组 PASS：非 Git 来源、同源复用／跨 tab、来源关闭保活、确认结束、Cmd+W、重载后认领停放工具、普通 pane 前缀文本不能认领、post-reload pane 管理、跨会话不管理、孤儿恢复、非本机拒绝；证据目录 `…/tern-kiku-test-ifq7x4vv` |
| Luau 编译 | `luau-compile --null` 对 `window.luau`、`host.luau`、`lib/*.luau`、夹具与场景脚本通过 |
| Luau 静态分析 | 0 错误；仅保留 `tool_identity.luau` 既有的 `TableOperations` 告警 |
| Python 语法 | 修改后的 `tests/*.py` 通过 |

### 限制

- `--tools-only` 会在子进程里先执行 `--tool-restart-only`；后者在本机仍因既有的 `process` 钩子超过 50 ms 被 Tern 禁用插件（`tern-kiku-test-96eiuupt/logs/tern-serve.log:10-11`：`plugin hook exceeded its budget … hook="process"`），因此整条命令无法完成，`tests/tools.py::run_restart` 的新契约断言未在本机原生执行。该限制与本次改动无关，未放宽时限、未加重载或重试；GUI 部分按同一 `main(tools_only=True)` 代码路径单独执行并通过 12 组，终端工具 Restart 的等价行为由代码级场景与 lazygit Restart 原生场景覆盖。
- 自动化未覆盖 Linux 与真实远程主机；`Launch.command` 的 agent 窗格只在 macOS / Tern 0.9.5 实测。
- 契约接受的后果：原生 Restart 后的空 shell 仍可被收起／关闭；`Shift+Q` 关闭的可能已不是原本运行的程序。原生测试以确认框与实时 pane 状态、进程存活断言验收这一点。

## Herdr Agent 侧栏（2026-10-23）

### 实现

- `lib/agent_view.luau`：kv 键、状态映射与排序、图标、工作树标签、陈旧分档等纯函数。
- `lib/agent_block.luau`：host 半部 BlockDef，读取 `agents.model`、维护折叠与选中、写 `agents.intent`；`host.luau` 注册 `kiku.agents`，`plugin.toml` 声明 `[[blocks]] palette=false`。
- `lib/agents.luau`：窗口半部每秒采样 `cx.agents:list()`，写入模型与已见／完成／活动时间；本机标签页注入、宽度收缩、停用清理、跨 host/session 跳转、意图处理与两个命令。
- `lib/config.luau`／`config.json`：新增 `agentsSidebar` 配置与校验；`window.luau` 用 `tern.timer(0, …)` 延迟加载侧栏控制器，避免撑破窗口入口的 50 ms。

### 已执行验证

| 检查 | 实际结果 |
| --- | --- |
| 侧栏代码级场景 `python3 tests/agent_validation.py --luau /tmp/luau743/luau` | 51 条断言通过：五种状态映射、已见清除完成、三档陈旧、图标与工作树标签、分组／中文标签、卡片块、选中、j/k、Enter 意图、点击意图、分组折叠、模型 seq 更新 |
| 既有代码级工具套件 `python3 tests/code_validation.py --luau /tmp/luau743/luau` | 42 个场景全部通过，无回归 |
| Luau 编译 | `luau-compile` 对 `window.luau`、`host.luau`、新增 `lib/agent_*.luau`、`lib/agents.luau`、`lib/config.luau` 通过 |
| 隔离原生 GUI：启用与注入 | 私有 `TERN_CONFIG_DIR=/tmp/tks4/cfg`、`TERN_DAEMON_SOCKET=/tmp/tks4/d.sock`、控制 socket `/tmp/tks4/w.sock`、链接本仓库；启用后第一个标签页出现侧栏（37 列），新建第二个标签页自动继承（再建为 34 列）；焦点保持原窗格 |
| 隔离原生 GUI：桥接与交互 | `agents.model` 由窗口半部写入（session/tab/Agent 三行），Block 显示“Default / tmp / /bin/cat · 工作中”；`Enter` 写出 `agents.intent` 并在约 0.5 s 内聚焦 Agent 窗格；点击列表行同样跳转；`h`/`l` 折叠／展开且组头保持可见 |
| 隔离原生 GUI：停用清理 | 停用后侧栏 Block 关闭，普通终端与 Agent 窗格保留；`agents.enabled=false`、`agents.panes={}`、模型删除 |
| 隔离原生 GUI：五种状态与多 host 渲染 | 写入合成模型后截图：等待输入／工作中／完成／空闲／长闲置 + 两 host 分组 + 中文长标题截断；证据 `.scratch/agent-sidebar/evidence/agents-model.png` |
| 窗口 load 预算 | 直接在入口 `require("./lib/agents")` 时日志出现 `plugin window entry failed … load exceeded 50 ms`；改为 `tern.timer(0, …)` 内加载并注册后，新启动窗口未再出现该警告 |
| 原生窗口宽度 | 新建侧栏实测 34–37 列（目标 34）；`BlockCx.cols` 仍返回 80×24，不作为宽度依据 |

### 限制

- 真实 Agent 探针只产生了 `working` 状态（`cx.agents:start` 启动 `/bin/cat`）；`waiting_input`、`done` 与“完成后保留到已见”由代码级断言与合成模型截图覆盖，未跑真实模型回合。
- `cx.agents:list()` 是否包含远程 host 的 Agent 未实测（本机无已连接远程主机）；远程标签页不承载侧栏，跨 host 跳转逻辑只经代码审阅。
- 多窗口并发写模型与意图过滤未做真实双窗口测试。
- 宽度依赖经验收缩（先收到最小、再在布局稳定后放宽），不同窗口宽度下可能有数列偏差；用户可拖动修正。
- 未运行完整 `tests/integration.py`、`tests/dependencies.py` 与 Linux 原生回归；本次原生证据仅来自 macOS / Tern 0.9.5 的隔离窗口。

## Agent 侧栏优先左置（2026-10-23）

### 实现与边界

- `lib/agents.luau` 的 `anchorOf` 不再优先返回 `layout.focus`，而是从布局树最左上方的普通窗格创建新侧栏，避免在右下焦点窗格的局部区域插入。
- 仅影响新建路径；已有侧栏不自动移动、不重新应用宽度，不修改卡片样式、焦点跟随、远程边界或用户配置。复杂上下分屏仍可能只占部分高度；原生拖动、关闭和 zoom 不受锁定。

### 已执行验证

| 检查 | 实际结果 |
| --- | --- |
| 原生红绿对照 | 修改前聚焦右下窗格并启用真实插件，侧栏落在 `root/2/2/1`，左端断言失败；修改后同一场景通过 |
| 隔离原生 GUI 烟测 | 6 项通过：右下焦点时左置、上下分屏根节点时左置、浮窗焦点时左置、浮窗 owner 与角落保留、已有侧栏手动移动与调宽后保持、停用只关闭侧栏且保留全部原内容窗格。前三项同时确认焦点与原窗格身份保持 |
| 侧栏代码级套件 | `python3 tests/agent_validation.py --luau /tmp/luau743/luau`：54 条断言通过 |
| 既有工具代码级套件 | `python3 tests/code_validation.py --luau /tmp/luau743/luau`：42 个场景通过 |
| Luau 编译 | `/tmp/luau743/luau-compile --null lib/agents.luau` 通过 |

原生证据位于 `/tmp/kleft-qgo2b5fw/red/` 与 `/tmp/kleft-qgo2b5fw/green-final/`，包括布局 JSON、窗口日志及左置截图。仅操作私有配置、插件副本、daemon 与控制 socket；验证完成后已关闭隔离实例，未操作日常窗口。未运行完整集成套件、远程或 Linux 回归。

## 热度仅调整颜色与固定分组（2026-10-23）

### 最终范围

- 用户明确只调整热度颜色；中途扩大的视觉改动已撤回，样式模块的字符串定义错误已修复。最终仅为标题增加热度颜色标记及三条 `color` 规则，保留原卡片结构、底色、内描边、字体、间距、图标、状态、工作树和模型样式。原有热度阈值与选中规则不变。
- 参考 herdr-radar 的“近期淡绿、普通文字色、陈旧中性灰”，通过 Tern 的 `--ok`／`--t1`／`--t3` 适配主题，不照搬固定色值。
- 用户另行确认保留 session 分组并固定组位置：主机／会话组按稳定标识排序；组内仍按状态和最近活动排序，移除不再使用的 `groupBest`。

### 已执行验证

| 检查 | 实际结果 |
| --- | --- |
| 浅色／深色原生卡片 | 9 张合成状态卡片实际渲染；近期与普通、冷档与最冷档的标题颜色分别不同，卡片透明度均为 1，标题字重保持 400 |
| 同一窗格内的范围对照 | 启闭标题颜色规则后，9 张卡片、9 个状态节点、18 条工作树／模型行和 9 个图标的几何、背景、字体、字重、透明度及非标题颜色保持一致 |
| 原生分组稳定性 | 3 个实际 session；分别在后两组的终端运行命令，整组位置不变，工作中的条目仍升到本组前列；窗口插件重载后组顺序不变 |
| 侧栏代码级回归 | 51 条断言通过；删除了 3 条仅固定内部样式 token 映射的断言，未删除状态转换、选中、导航、点击或模型更新场景 |
| 既有工具代码级回归 | 42 个场景通过 |
| Luau 编译 | `lib/style.luau`、`lib/agent_block.luau`、`lib/agent_view.luau`、`lib/agents.luau` 通过 |

证据位于 `/tmp/kheat-98_t1zkr/visual-colors-proof/`、`scope-final/` 与 `groups-final/`。原生窗口及 daemon 均为私有实例，验证后已关闭；未操作日常窗口。跨窗口宽度受原生近似 resize 影响，不作为几何一致性证据，最终采用同一窗格对照。未运行完整集成、远程、多窗口并发或 Linux 回归。

## 侧栏独占标签页自动关闭（2026-10-23）

### 实现

- `lib/agents.luau`：新增 `closeOrphanTabs`，按 `PaneInfo.tab` 统计每个标签页的全部 block（浮窗计入）；只剩一个 `kiku.agents` 时删除侧栏登记并 `cx.layout:close` 该 pane，由 Tern 关闭标签页。`pane_closed` 事件到达时立即检查，1 秒采样轮次兜底；关闭后写回侧栏 pane 登记。未新增配置项，不影响启停、注入锚点、宽度、样式或跳转。

### 已执行验证

| 检查 | 实际结果 |
| --- | --- |
| 隔离原生 GUI：独占标签页关闭 | 私有 `TERN_CONFIG_DIR`／daemon／控制 socket＋插件副本；启用侧栏后新标签页为“终端＋侧栏”，关闭终端后该标签页在采样周期内消失，首个标签页保留 |
| 隔离原生 GUI：浮窗不误关 | 第三个标签页为“终端＋侧栏”后再浮出一个 pane；关闭普通终端后标签页保留，只剩侧栏与浮窗 |
| 隔离原生 GUI：停用回归 | 停用后侧栏全部关闭，剩余标签页保留 |
| 侧栏代码级套件 | `python3 tests/agent_validation.py --luau /tmp/luau743/luau`：51 条断言通过 |
| 既有工具代码级套件 | `python3 tests/code_validation.py --luau /tmp/luau743/luau`：42 个场景通过 |
| Luau 编译 | `/tmp/luau743/luau-compile --null lib/agents.luau` 通过 |

原生探针脚本与日志位于 `/tmp/kiku-orphan-probe/`（`probe.py`、`run3.log`），使用私有窗口／daemon 与控制 socket，验证后已关闭。未运行完整集成、远程或 Linux 回归；`pane_closed` 立即路径与采样兜底共用同一判定，探针未区分二者触发时刻。

## 侧栏紧凑行距与组头点击折叠（2026-10-23）

### 实现

- `lib/agent_block.luau`：组头动作用例 `toggle` 改为自定义名 `fold`。Tern 的 `toggle` 是自带展开动作，只翻转 `collapsible` 的 card/section，普通 row 收不到事件，所以此前点击组头无反应。事件 id 不再截取最后一个点之后的片段（会话分组键本身含点，如 `s0.4`），改为按完整键做后缀匹配；子行键的 `~h`/`~d`/`~m` 后缀仍先剥离。
- `lib/style.luau`：对 `.sf-main[data-surface="plugin.kiku.agents"]` 覆盖 `--sf-block-gap: 2px` 与 `padding: 4px 0`；卡片内边距 6→4px、块内行距 6→1px、上下外边距 4→0、圆角 10→9px；组头内边距 6/2→3/1px，仅保留 2px 上边距。卡片按 `width: calc(100% - 20px)` 收回缩进占用的宽度，避免右侧被裁。
- `tests/agent_code.luau`：新增组头动作名断言、点击折叠／展开、以及含点会话键（`s0.4` 配 `main.2.s0.4`）的折叠回归。

### 已执行验证

| 检查 | 实际结果 |
| --- | --- |
| 侧栏代码级套件 | `python3 tests/agent_validation.py --luau /tmp/luau743/luau`：55 条断言通过 |
| 隔离原生 GUI：行距 | 私有配置／daemon／控制 socket；组头高 24→20px，两行卡片 50→41px，块间距 24→2px，卡片 x=36、宽 272.3px、右缘与容器 308.3px 对齐（不再裁切） |
| 隔离原生 GUI：组头点击 | 点击组头后该组分组的 2 张卡片隐藏、字符由 ▾ 变 ▸，再次点击恢复 7 个节点；点击卡片行切换到目标 session（`two`） |
| 隔离原生 GUI：状态保持 | 折叠后切换会话再切回，同一侧栏仍为 ▸；新会话的自有侧栏按自身状态显示 |
| 既有工具代码级套件 | `python3 tests/code_validation.py --luau /tmp/luau743/luau`：42 个场景通过 |
| Luau 编译 | `lib/agent_block.luau`、`lib/style.luau` 通过 |

## Agent 侧栏导航、关闭与对象操作（2026-10-23）

环境：macOS arm64、Tern 0.9.5（2863c37）、Luau `/tmp/luau743/luau`。所有原生验证使用私有 `TERN_CONFIG_DIR`、私有 daemon socket、`--control /tmp/…/c.sock` 与临时目录；实例与目录均已在结束后关闭清理，未触碰用户日常 Tern。桌面处于锁屏状态，`NativeWindow.check_desktop()` 未通过，因此直接 `start()` 并用离屏 `ctl shot` 取图。

### 代码级

| 检查 | 实际结果 |
| --- | --- |
| `luau-analyze lib/*.luau tests/agents_code.luau` | 无错误；仅既有 `lib/tool_identity.luau:100` 的 table `#` 警告 |
| `python3 tests/agent_validation.py --luau /tmp/luau743/luau` | 93 条断言通过 |
| `python3 tests/agents_validation.py --luau /tmp/luau743/luau` | 41 条断言通过（独立 fake tern/cx harness，驱动真实 `lib/agents.luau`） |

新增断言覆盖：最新意图优先且旧 seq 无效、同 seq 不重复、内部聚焦不进历史与已见、A→B→C 往返、新访问重置返回方向、失效目标跳过、关闭身份不匹配或目标消失时不关闭、缺少 cwd／远程对象拒绝、关闭手势只写 `close` 意图不写 `jump`、操作入口写 `actions` 意图。

### 切换延迟

场景：三个跨标签页／跨会话的工作窗格 A/B/C，各带一份侧栏。计时从发出操作到 `state.focused.id` 等于目标；`ctl click` 控制通道往返约 12–14 ms，`ctl key` 更低。

| 入口 | 样本 | min | median | P95 | max | 说明 |
| --- | --- | --- | --- | --- | --- | --- |
| 鼠标点击卡片 | 30 | 27.1 ms | 108.3 ms | 123.0 ms | 124.6 ms | 达标 |
| Enter | 30 | 23.6 ms | 76.8 ms | 120.6 ms | 125.7 ms | 达标 |
| 返回命令（原始） | 30 | 489.0 ms | 510.3 ms | 527.2 ms | 528.0 ms | 含控制通道 |
| 返回命令（扣除基线） | 30 | — | 24.0 ms | 40.8 ms | 41.8 ms | 基线为 `plugins run` 空转 486.4 ms |
| 关注入口 | — | — | — | — | — | 未测：无法产生真实 `waiting_input`／未读完成 Agent |

- 合格线 P95 ≤ 150 ms、最大 ≤ 250 ms；点击、Enter、返回均满足。改动前同样场景的点击基线为 431–493 ms（12 次），瓶颈是 500 ms 的意图轮询。
- 快速连续 20 轮（每轮两次连续点击不同目标）：20/20 最终焦点等于最后一次操作，无回跳。
- 切换前后侧栏 pane id、窗格几何与折叠状态完全一致，未重建、未重置。

### 定向关闭

| 场景 | 实际结果 |
| --- | --- |
| 空闲终端 pane 点 `×` | 目标与所在标签页消失；state 轮询测得 94.7 ms；焦点留在原处，其他侧栏身份不变 |
| 未保存 file pane 点 `×` | 先出现插件确认框，默认选中「取消」 |
| 插件确认选「取消」 | 目标仍在、dirty 仍为 true、磁盘内容未变 |
| 插件确认后 | 出现原生 `Save changes to unsaved-e2e.txt?`（Save／Don't Save／Cancel） |
| 原生选 Cancel | 目标保留、dirty 保持、磁盘未变、焦点仍在侧栏 |
| 原生选 Don't Save | 目标关闭、磁盘仍是原文；未删除任何文件、工作树或分支 |

关闭成功后活动／已见／完成记录被清理；最后一个内容块关闭时沿用既有孤儿侧栏清理。

### 交互可用性修复

实测发现两处会导致功能静默失效的问题并已修复：

1. `BlockCx` 没有 `pick`／`prompt`，原先在 Block 内实现的关闭确认、对象选择与详情全部无效。已改为 Block 只写意图，窗口半部用 `WindowCx` 执行。
2. Tern 只对 `row`／`col` 派发 `actions`：`text` 节点的点击会冒泡到卡片并触发跳转。关闭控件与底部入口已改为可点击行；关闭行移出可跳转标题行，用绝对定位回到标题行右侧，卡片高度仍为 41 px。

### U5 限制（未完全达成）

- `section.tn-pane` 只暴露 class（`tn-pane on multi`／`tn-pane dim multi`），无 `data-*` 身份属性；主窗口没有 web view；Tern 的 CSS 解析器不接受 `:has`。
- 用 `.sf-main` 的 `z-index` 覆盖父级 `::after`：实测描边仍在且卡片层级被破坏（`u5-zindex.png`）。
- 结论：仅用插件 CSS 无法只对 Agent 侧栏隐藏强描边。当前只在侧栏聚焦时加 1 px `--fg` 16% 顶线（`u5-final-*.png`），强外框保留。这是与规范 U5 的已知差距，需要上游提供可选择的 pane 身份标记。

### 证据

`.scratch/agent-sidebar-actions/evidence/`：`e2e-tree.png`（完整树与 `×`）、`e2e-attention.png`（关注空态）、`e2e-actions.png`（对象选择）、`e2e-details2.png`（详情）、`u5-*.png`（描边对照与限制）、`baseline.json`（改动前点击基线）。

### 最终回归冒烟（收尾时重跑）

同一隔离流程在最终 HEAD 上复跑：启用侧栏后卡片可点，同标签页点击到实际聚焦 40.6 ms；`×` 关闭控件可见并直接关闭空闲终端；标签页随后只剩侧栏，孤儿清理关闭侧栏并由 Tern 关闭空标签页（`panes`/`tabs` 归零）。实例与临时目录已关闭清理。

### 未验证

- 关注入口的真实跳转延迟与跨 host 切换（无可用远程 host）。
- Linux、远程实机、多窗口并发。
- 关闭期间仍然存在的极短内部聚焦是否产生可见闪烁：本次只验证了最终焦点与状态；逐帧画面未录制。

## 跨标签页侧栏宽度统一与拖动基准（2026-10-24）

策略：启用即统一 + 每 2 秒纠偏 + 切标签页校正 + **拖动即新基准**（不拽回，最后一次为准）。隔离真实 Tern，三个标签页各带侧栏。

| 检查 | 实际结果 |
| --- | --- |
| 初始不一致 | 0.12125 / 0.25143 / 0.24750 |
| 亚列步长探测 | `resize(…, 0.5)` → Δratio 0.00318 / 0.00320（小数列有效） |
| 统一精度 | 0.57263 / 0.57223 / 0.57243（差 0.0004） |
| 拖动 +6 列 | 活动页 0.6106 保持不动；其余两页跟随到 0.6106，**三页差值为 0** |
| 稳定性 | 连续三个采样周期数值完全不变，无来回震荡 |
| 第二次拖动 | 活动页保持新值，其余跟随；以最后一次拖动为准 |
| 非活动标签页 | 直接 `resize` 生效（0.1225 → 0.16843），无需切换焦点 |
| 断言 | `agent_validation` 101 条、`agents_validation` 68 条 |

实现：`lib/agents.luau` 的 `locateSidebar`、`alignTab`、`alignAllWidths`、`adoptUserWidth`；`lib/agent_view.luau` 的 `WIDTH_TOLERANCE = 0.0015`、`WIDTH_CELLS_PER_RATIO = 132`、`WIDTH_MAX_STEP = 8`。

限制：浮动窗格不参与；窗口整体缩放保持比例；多显示器不同缩放与远程 host 未验证。

**生效方式**：逻辑位于窗口半部 `lib/agents.luau`，只执行 `tern plugin reload` 不一定重载窗口半部；改动后需 `touch window.luau`（或 Reload plugins 后重开窗口）才能生效。

## 侧栏视觉重做（2026-10-24）

隔离真实 Tern 0.9.5（私有 `TERN_CONFIG_DIR`／daemon／control socket，`tern plugin link` 本仓库），桌面解锁，窗口 1274×1398。深浅两种外观分别用命令面板的 Appearance 切换，未改系统外观。

| 检查 | 实际结果 |
| --- | --- |
| 分组结构 | 主列子节点 = 组头行 + `kiku.body` 缩进列（x 从 16 到 26，宽 `calc(100% - 10px)` 不再溢出右边界） |
| 窗格行 | 两段：标题行 y 高度 ≈ 19.6，元信息行 18；元信息左侧缩进 22px 与标题文字对齐 |
| 状态色（计算样式） | `等待输入` `rgb(154,115,38)`≈`--warn`；`工作中` `rgb(175,95,0)`=主题 `--live`（本主题为橙）；`完成` `rgb(88,132,88)`≈`--ok`；空闲／已退出为 `--t3`／`--t4` |
| 关闭槽位 | 标题行 `padding-right:14px` 生效后，状态文字右缘 291.2，× 槽位 293.5–309.7，实测不重叠（修正前状态右缘 307.4 与 × 叠字） |
| 选中态 | `data-tone="accent"` 行 12% 主题色底 + `inset 2px 0 0` 内条；右侧 `▶` 标记已移除 |
| 折叠 | 点击组头：20 → 11 行，再点回 20 行（`tree '.sf-main .sf-row'` 计数） |
| 行点击跳转 | 侧栏聚焦时点击窗格行，焦点从 `Agents` 切到 `tern-kiku-plugin` |
| × 关闭 | 选中行点击 × 后 pane 数 3 → 2，空闲窗格直接关闭，无错误通知 |
| 宽度 | 155px（极窄）与 355px（接近用户侧栏）都无截断溢出，元信息行按 `truncate:end` 收尾 |
| 深浅外观 | Appearance 切 Dark（anthracite）／Light 各截图一次，token 全部走 `light-dark()`，无硬编码颜色 |
| 断言 | `agent_validation` 107 条（新增状态角色 2 条、工作树去重 4 条）、`agents_validation` 68 条 |

状态色覆盖用一次性插件副本注入合成行（含等待输入／工作中／完成／空闲／已退出与三种图标），副本在验证后删除，仓库未提交任何演示数据。

限制：Tern 的 CSS 子集不支持 `:has` 与祖先选择器；flex 列的外边距缩进需要配合 `width: calc(100% - Npx)`。调试提示：角色选择器必须与节点实际 `p.role` 一致，否则规则静默不生效（本轮曾因缺少 `kiku.head` 角色误判 `padding-right` 无效）。

## 关闭控件与底部入口（2026-10-24 复查）

用户反馈“关闭按钮太丑”“悬停时只有一个空槽、没有图形”“下面两个按钮难看”。隔离真实 Tern，深色外观。

| 检查 | 实际结果 |
| --- | --- |
| 空槽问题 | 关闭字形改为常驻节点；`dump` 显示关闭行 16×16，选中行 `opacity: 1`，其余行 `opacity: 0` |
| 图形来源 | 关闭行内的 `.sf-text` 计算字号为 `0px`、`opacity: 0`（只留给读屏），可见十字来自 `::before`/`::after` 两条 9×1.5px 对角线 |
| 位置 | 关闭行 `right: 3px`、`top: 2px`；标题行预留 20px，状态文字与十字间距约 8px，不再叠字 |
| 点击 | 点击十字中心后该标签页的窗格被关闭并随原生流程消失（`tabs 4 → 3`），无错误通知 |
| 底部入口 | 容器选择器改为 `.sf-dock > .sf-row` 后发丝线才出现（Tern 会摊平 dock 的包装列）；按钮 24px 高、10px 内边距、无填充，悬停 `--l1` |
| 交互 | 点“关注”切到紧凑视图并显示“暂无需要关注的项目”，再点切回；点“操作”在对有选中行时弹出对象选择框 |
| 断言 | `agent_validation` 106 条、`agents_validation` 68 条 |

未验证：鼠标悬停态的淡入与悬停底色。控制端点没有移动指针或悬停的命令，只能验证选中态与 `opacity`/`pointer-events` 规则本身。

## Agent 图标识别（2026-10-24）

用户反馈两个 omp agent 行显示 terminal 图标。隔离真实 Tern，把真实窗格伪装成 `command = tern.json.null` 的 agent 行，再由窗口半部把 `rows` 写到临时文件核对 `icon` 字段。

| 检查 | 实际结果 |
| --- | --- |
| `pane.program` 语义 | 前台命令运行中时 `program` 是前台程序（`run "sleep 300"` 时为 `sleep`），空闲时回到 `zsh` |
| command 为 null + 前台是 omp | `icon = app-omp`（经 `program` 提示命中，无需 command） |
| command 为 null + 前台是 zsh／标题无关键词 | `icon = app-omp`（按 omp 默认），不再退化成 `terminal` |
| 普通 shell | 同一次采样里未伪装成 agent 的窗格仍是 `icon = terminal` |
| 渲染 | 伪装成 agent 的行显示 omp 徽标，普通 shell 行显示 terminal 方块 |
| 断言 | `agent_validation` 111 条（新增 5 条图标兜底）、`agents_validation` 68 条 |

## 集中默认 worktree 目录（2026-10-26）

新建 worktree 的首个候选改为 `<worktreesPath>/<仓库名>/<分支名>`；`worktreesPath` 默认 `~/.tern-kiku/worktrees`，可在 `config.json` 覆盖，空字符串关闭该候选。隔离真实 Tern 0.9.5 运行 `python3 tests/integration.py`（非原生 `tern serve`、私有 `TERN_CONFIG_DIR`／daemon／control socket，测试进程与插件 HOME 均指向临时目录，避免写入真实 `~/.tern-kiku`）。

| 检查 | 实际结果 |
| --- | --- |
| 默认目录 | 首次创建的定位选择框首行为 `<测试HOME>/.tern-kiku/worktrees/项目 with spaces/feature/login-test`；创建后该目录存在、分支为 `feature/login-test`，选择框截图见 `shots/serve/location-picker.png` |
| 兄弟目录候选 | 从 linked worktree 发起时，`picker down 1` 仍选中其父目录 `<测试HOME>/.tern-kiku/worktrees/项目 with spaces/feature/child` 并成功创建 |
| 配置覆盖 | 写入 `{"worktreesPath": "~/trees"}` 并重载后，首行变为 `<测试HOME>/trees/项目 with spaces/configured-worktrees`，后续创建落在该目录 |
| 实际落盘 | 默认目录下生成 `项目 with spaces/{available,collision,feature/login-test,feature/child,scratch,…}`；覆盖目录下生成 `项目 with spaces/{configured-worktrees,session-closed}` |
| 裸仓库命名 | `tests/helpers.luau`：主工作树 `/srv/app.git` 且 `bare` 时生成 `/trees/app/topic` |
| 缺 HOME | `tests/helpers.luau`：`~/trees` 在无 HOME 时返回「无法确定 HOME，请输入绝对路径。」，创建流程报错而非静默改用其他目录 |
| 回归 | 完整 84 组 PASS，覆盖三种创建模式、基准分支、目录冲突重试、关闭与正常／危险移除 |

报告：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-37ea0tdi/report.json`。

限制：Tern 会在 `state`／`tree` 中把测试 HOME 缩写为 `~`，测试用 `host_path` 展开；会话关闭时的长路径提示仍会被 Tern 按渲染宽度裁掉尾部，断言改为“可见文本是完整报告 `原因 · 路径` 的按序前缀”，不声称完整路径在提示树中可见。


## 侧栏点击与选中态同步修正（2026-10-26）

用户反馈“侧栏条目经常点不动、Block 选中态与焦点不同步”。在隔离真实 Tern 0.9.5（私有 `TERN_CONFIG_DIR`／daemon／control socket、`tern plugin link` 本仓库）复现并修复。

| 检查 | 实际结果 |
| --- | --- |
| 元信息行空白处 | 修复前点击行右端只让侧栏获得焦点，不跳转；修复后点击同一坐标切到 `alpha` 窗格，选中行同步为 `alpha` |
| 标题行点击 | 修复前后均能跳转；修复后 `.sf-col[data-tone="accent"]` 在 28ms 内（单条 `tree` 轮询）切到目标行 |
| 标签页切换 | 修复前切回旧标签页只能等下一轮采样（默认约 1s；`sampleMs` 调成 60s 时基本不刷新）；修复后约 0.3s 内收敛到该页恢复的焦点（60s 采样下仍生效，证明不是采样兜底） |
| 关闭控件 | 选中行点击 `×` 关闭目标；未选中且未悬停时保持不可见不可点（合成点击不命中，符合设计） |
| 折叠／展开 | 组头折叠后行隐藏，展开后行恢复；恢复后点击行仍能跳转 |
| 代码级 | `agent_validation` 114 条、`agents_validation` 72 条通过；新增元信息行冒泡、跳转后立即重采样、焦点变化检测断言 |
| 静态检查 | `luau-analyze lib/agents.luau lib/agent_block.luau` 无错误 |

未验证：真实鼠标悬停淡入（控制端点无悬停命令，只验证规则与选中态）；多窗口并发焦点写入。

## 同 tab 分组与布局缩略图（2026-10-26）

用户指出同一 tab 的多个 block 平铺后难以区分；在 HTML 形态对比中选择方案 E。隔离真实 Tern 0.9.5（私有 `TERN_CONFIG_DIR`／daemon／control socket、`tern plugin link` 本仓库副本）创建三窗格 tab（命名 `custom-framer`、`hotfix/FYDZBX`、tab 颜色 teal），并另开一个单窗格 tab。

| 检查 | 实际结果 |
| --- | --- |
| 分组层级 | 会话树文本为 `Default4 custom-framer work · hotfix/FYDZBX 3 … work …`；多窗格 tab 有独立头，单窗格 tab 直接以普通行显示，不出现空头 |
| 共享元信息与紧凑行 | `custom-framer` 三块标题相同、detail 一致，三行收成 `终端 · zsh`，不再重复标题与工作树；单窗格 tab 仍保留自己的 `终端 · zsh` 与 `hotfix/FYDZBX` |
| tab 色点 | 通过 `cx.layout:color_tab(id, "teal")` 设置后，tab 头出现 5px teal 点；未设置颜色的 tab 不显示点 |
| 缩略图 | tab 头出现 15px 三格缩略图；真实布局为 `sidebar ｜ (pane1 ｜ (pane2 ｜ pane3))`，过滤侧栏后剩三格；深色主题下选中第一块时第一格使用主题 accent，其余格保持弱灰 |
| 选中跟随 | 侧栏自身有焦点时缩略图跟随 `st.sel`；选中块在其他 tab 或不在缩略图内时退回该 tab 的布局焦点；代码级断言覆盖两种分支 |
| 折叠 | 点击 tab 头 chevron 后只隐藏三个窗格行，tab 头、缩略图与计数保留；再次点击展开 |
| 单窗格 tab 的父级 | 原生评审发现单窗格 tab 曾被渲染进上一个 tab 的 body；修复为按条目 `depth` 回到 session 层，新增「single-pane tab is not nested in the previous tab」直接子级断言 |
| 层级修复复验（布局修复后的代码） | offscreen `tern shot`（真实插件 fixture；`split right`×2、`rename custom-framer`、`tab new`）浅/深主题均显示：custom-framer 三格组头在前，单窗格 tab 行在 session 层与组头对齐，不再缩进到 tab body |
| 主题 | 浅色下 accent 为当前主题色、tab 色点为 teal；深色下 accent 随主题变化，缩略图与色点仍可辨 |
| 代码级 | `python3 tests/agent_validation.py --luau /opt/homebrew/bin/luau`：153 条通过；`python3 tests/agents_validation.py --luau /opt/homebrew/bin/luau`：98 条通过 |
| 静态检查 | `luau-analyze lib/agents.luau lib/agent_block.luau lib/agent_view.luau lib/style.luau` 无错误 |

证据：`.scratch/agent-sidebar/evidence/tab-groups-light.png`、`tab-groups-dark.png`、`tab-groups-folded.png`、`tab-groups-flat-light.png`、`tab-groups-flat-dark.png`、`tab-groups-notes.json`。原生 GUI 截图用于 tab 色点、选中态与折叠；单窗格 tab 的嵌套修复发生在这些截图之后，最终层级另用包含布局修复的插件副本跑 offscreen `tern shot` 复验。桌面锁屏只阻止了原生 GUI 补拍，不影响 offscreen 复验。

限制：缩略图按等分格子绘制，不还原真实 ratio；格子不单独可点；三块同名、同程序的空闲终端在紧凑行里仍只靠缩略图与选中态区分。

## 侧栏定时器预算与点击不跳转（2026-10-26）

用户反馈“放一段时间后点击条目不跳转，过一阵又好了”。在用户正在使用的真实 Tern 0.9.5 实例（pid 58692，11 个标签页）里定位到根因：Tern 会停用超预算插件的整个 `timer` 钩子直到重载。

| 检查 | 实际结果 |
| --- | --- |
| 根因证据 | `~/Library/Logs/Tern/tern.log` 在 `16:42:27` 与 `19:13:18` 各有一对 `plugin hook exceeded its budget; disabled until reload plugin="kiku" hook="timer"` / `runtime error: tern: timer exceeded 50 ms`；此后点击只写意图、无人处理 |
| 现场状态 | 用户 kv 中 `agents.handled.seq == agents.intent.seq`（436/438 等），说明窗口半部恢复后意图仍被处理；点击坐标实测能跳转，符合“时好时坏” |
| 点击路径 | 隔离实例里按标题、状态、图标、元信息、行内空白等 8 个区域点击，全部写入意图并跳转（`intent.pane` 与目标 pane 一致，`handled == intent`） |
| 隔离复验（最终代码） | 私有 `TERN_CONFIG_DIR`／daemon／control socket + `tern plugin link` 本仓库：14 窗格、6 标签页、2 会话；模型 seq 持续前进；跨标签页点击跳到目标 pane 且 `handled == intent`、`model.focused` 跟随 |
| 重载 | `plugins run reload_plugins` 后模型继续更新（`updated` 前进）、点击仍能跳转 |
| 停用再启用 | 模型重建，侧栏宽度重新收敛 |
| 宽度对齐 | 一次启用后 5 个标签页收敛到同一宽度（192.8px；逐标签页实测 192.8–193.4px） |
| 定时器预算 | 整个隔离场景（含点击、重载、停用启用）日志中 `exceeded its budget` 出现 0 次 |
| 代码级 | `python3 tests/agent_validation.py --luau /opt/homebrew/bin/luau`：156 条通过；`python3 tests/agents_validation.py --luau /opt/homebrew/bin/luau`：111 条通过。新增覆盖：预算耗尽放弃整拍且不写模型、跳转只安排防抖重建、宽度对齐每次只走一格、拖动识别忽略插件自己的 resize、停摆后重新注册定时器链、心跳渲染节流到 5 Hz |
| 静态检查 | `luau-analyze lib/agents.luau lib/agent_block.luau lib/agent_view.luau lib/style.luau` 无错误 |
| 用户实时实例复验 | 修复写入后 Tern 热载插件（`model.seq` 归零、`updated` 随当前时间前进）；点击跨会话 `●oh-my-pi-config`：焦点 `1267015352326 → 4294967302`、`intent 517`、`handled 517`、0.3 s 内 `model.focused` 跟上；再点回 `●douyu-web` 同样成立，焦点已还原 |

限制与遗留：

- 隔离实例里 `disable` → `enable` 之后，曾出现一个标签页的侧栏停在最小宽度；`cx.layout:resize` 对该窗格返回 true 却不移动分隔线（0.9.5 实测），手动拖动分隔线可恢复。对齐链每拍每页只走一格、且识别不出进展时不叠加，避免把其它窗格也收窄。
- 冷启动时偶发 `plugin window entry failed to load ... load exceeded 50 ms`（`window.luau` 的 `require` 图在冷缓存下超过 `load` 钩子的 50 ms 预算），本次未改动加载结构。
- Tern 会热载 `plugin link` 的插件：修复写入后用户实例已自行加载并完成上述点击复验；若其它机器上仍见到旧行为，`tern plugin reload` 或重启 Tern 即可。

## 侧栏性能探针（2026-10-26）

实施 P1–P5 之前的基线测量，全部在隔离真实 Tern 0.9.5（私有 config/daemon/control socket、`tern plugin link` 副本；不是 mock）。

### kv 与跨边界调用成本（KvCostProbe）

| 项目 | 中位数 | 样本 |
| --- | --- | --- |
| `tern.kv.set` 1 KiB / 4 KiB / 16 KiB / 33 KiB | 0.356 / 0.349 / 0.326 / 0.377 ms | 各 31 |
| 连续 `get`（文件未变） | 0.0089 ms | 11 × 1000 |
| 另一侧改写后首次 `get` | 0.060 ms | 31 |
| `cx.session:panes()` | 0.150 ms | 100 |
| `cx.session:tabs()` | 0.019 ms | 100 |
| `cx.sessions:list()` | 0.0045 ms | 100 |
| `cx.hosts:list()` | 0.0081 ms | 100 |
| `cx.session:layout(tab).root` | 0.0127 ms | 100 |

场景为 15 窗格 / 6 标签页 / 2 会话 / 1 host。`plugin-data/kiku/` 只有 `kv.json`；写入 4 KiB 后文件 56,396 → 60,510 B（+4,114 B），inode 与 mtime 变化；重复写相同值仍写盘。说明 `tern.kv.set` 一律整份重写该文件，且无“值未变跳过”的优化——去重要由插件自己做。

结论：kv 写入与跨边界枚举都不是 50 ms 超时的来源（合计 < 0.6 ms/拍），P1 的收益在 Block 端少解析大表与更准的渲染判据，真瓶颈需另测。

### Block 样式动画能力（CssAnimationProbe）

真实 GUI 实例（`ctl window-focus on`，`ctl shot` 抓帧，非离屏渲染）注入样式表后：

| 能力 | 结论 | 证据 |
| --- | --- | --- |
| `@keyframes` + `animation` | 可用 | `ctl stats` 的 `animating.elements` 列出图标与文本；`ctl dump` 的 opacity 与 transform 随时间变化 |
| `::before` 上的 animation | 可用 | 伪元素区域 8,996 / 38,908 像素变化 |
| `transition` | 可用 | 目标区域 6,520 / 131,880 像素变化，静态对照 0 |
| 是否需要 `cx:render()` | 不需要 | 采样前后 `probe.renders` 均为 0，画面仍在动 |

注入返回 `errors: []`，私有日志无 CSS 相关告警。`ctl dump` 不暴露 animation 专属字段，伪元素选择器在 dump 中返回空结果，不能据此判断不支持。

结论：`working` 脉动改纯 CSS 动画可行，Lua 侧心跳渲染可归零（P4 取 CSS 分支）。

### 逐段耗时基线（插桩副本，隔离实例）

两轮独立测量：A 轮为 2 窗格小场景（41 次构建），B 轮为 17 窗格 / 6 标签页（227 次构建）。单位 ms，p95 或区间取自原始样本。

| 段 | A 轮 | B 轮 |
| --- | --- | --- |
| `tick` 总计 | p95 0.311 / max 0.471 | 0.53–2.47 |
| `build` 总计 | p95 0.311（含 tick 内） | 0.52–2.45 |
| `build.maps`（枚举 panes/tabs/layout/sessions/hosts） | p95 0.150 | 0.23–0.69 |
| `build.entryFor`（逐窗格） | p95 0.044 | 0.20–0.37 |
| `build.buildRows` | p95 0.033 | 0.06–0.12 |
| `build.signature` | p95 0.015 | 0.02–0.04 |
| `build.writeKv`（整份 model） | 0.31–0.41 | 0.48–1.47 |
| `build.cold`（启用后首个构建） | 0.92 / 1.21 | — |
| `intentTick`（40 ms 链） | p95 0.125 | 0.01–0.09 |
| `alignStep` | p95 0.093 | 0.14–0.26 |
| `ev.focus` | p95 0.120 | — |
| `cmd.toggle_agents_sidebar`（2 窗格） | 2.09 | — |
| Block `refresh` 总计 | p95 0.038 | 0.17–0.26 |
| Block `kv.get` | p95 0.076 | 0.03–0.19 |
| Block `renderModel` | p95 0.003 | 0.009–0.013 |
| Block `treeBlocks`（节点构造） | p95 0.283 | 0.72–1.62，p95 6.26 |
| Block `cx:render` | p95 0.001 | 0.001–0.002 |
| 每拍跨边界调用 | — | 19–20 次 |
| 每拍 kv set | 0–1 次 | 0–1 次（写 model 时 7,713 B） |
| working 脉动 | — | 22 次 render/s（多侧栏实例合计），0.02–0.03 ms/s |
| 启用→停用→启用（17 窗格） | — | 墙钟 50–63 ms（含约 33 ms CLI+ctl 往返） |
| 日志超预算 | 0 | 仅启动时 `hook="load"` 1 次，无 `timer` |

结论：

1. 稳态每拍（采样 + 意图 + 对齐 + Block 刷新）合计约 1–3 ms，占 50 ms 预算的 2–6%，**kv 与跨边界枚举都不是超时来源**，P1 的绝对收益约 1 ms/拍。
2. Block 的 `treeBlocks` 是最大单项（17 窗格时 0.7–1.6 ms，尖峰 6.3 ms），P4 把 22 次/秒的脉动渲染归零后，Block 侧稳态开销下降约一个数量级。
3. 启用/停用/关闭这类**一次性命令**在 17 窗格时已占 17–30 ms（扣除 CLI 往返），30 窗格 / 11 标签页时可越过 50 ms —— 这是历史 `timer` 超时最可能的来源，对应 P5 的"循环类命令可恢复队列"。
4. 冷构建 0.9–1.2 ms，远未逼近预算；P1–P3 的改动不需要靠它。

测量限制：Tern 0.9.5 在本机偶发 GUI↔daemon 握手死锁（GUI 日志 `session daemon unavailable ... os error 35`，CLI `cannot decode daemon layout`），与插件无关；两轮测量均为此重试到可用实例后完成，未触碰用户实例。B 轮未单独隔离"启用/停用"的插件内耗时，只给出墙钟上界。


## 侧栏性能优化 P1–P5（2026-10-26）

改动前实测（隔离 Tern 0.9.5，17 窗格 / 6 标签页）：`tick` 0.53–2.47 ms、`build.writeKv` 0.48–1.47 ms、Block `treeBlocks` 0.72–1.62 ms（p95 6.26）、脉动 22 次 render/s；启用/停用在 17 窗格时墙钟 50–63 ms（含 CLI 往返）。

改动后（同一台机器、隔离实例；42 窗格场景为最终验收场景）：

| 项目 | 结果 |
| --- | --- |
| kv 形状 | `agents.rows`（结构，14,060 B / 32 行）+ `agents.state`（状态，2,343 B）；`agents.model`、`agents.seen`、`agents.done`、`agents.activity` 与历史 `perf.samples` 在首次构建后删除；`agents.panes`、`agents.view` 按设计保留独立小键 |
| 稳态写入（45 s） | 结构片 **0 次**、状态片 5 次（2.35–2.38 KB/次）；结构未变时不重写大表 |
| 长跑写入（120 s） | 结构片 0 次、状态片 3 次（2.62 KB/次）；跨标签页点击 3/3 全部 `handled` 且焦点到达 |
| 每拍回调 | `tick` p50 0.55 / p95 1.74 / max 3.78 ms；`build` p50 0.54 / p95 1.72；`intentTick` p95 0.33；`alignTick` p95 0.44（42 窗格场景，插桩副本） |
| Block | `refresh` p50 0.27 / p95 0.99 / max 6.7 ms；45 s 内 3 个侧栏实例合计 render 10 次，无脉动重绘 |
| 点击 | 侧栏聚焦时 8/8 键盘跳转与 5/5 坐标点击均写入意图、`handled==intent`、焦点到达；未聚焦首次点击由 `focus` 事件即时处理（单测覆盖） |
| reload | `plugins run reload_plugins` 后状态片 rev 从 22 继续前进，2/2 跳转成功 |
| 停用/启用 | 停用后结构片被清除、注册表按队列分拍关闭；重新启用后状态片 rev 23、侧栏重建 |
| 宽度对齐 | 4 标签页、9 窗格：对齐 20 s 后稳定在 93.1 / 99.3 / 99.3 / 98.7 px，**差 6.2 px（不足一格，受 Tern 整列量化限制）**，此后不再漂移；当前页每拍优先一格，其余页由游标轮转（每拍最多 3 页） |
| 切 tab 一致性 | 3 标签页 / 3 个侧栏实例（插桩副本按 pane 计数）：可见页内一次状态变化后，三个侧栏各自 `render` +2——隐藏页也保持最新，切过去不会先显示旧内容。曾做"只渲染可见页"的门控（隐藏页轮询 22 次、渲染 0 次），因切页闪跳已回退 |
| 焦点同步 | 可见摘要包含 `focused`/`sidebar`/可见标签页；只换焦点也重绘并把 `sel` 移到新焦点行（单测）；可见侧栏轮询 150 ms（单测断言调度间隔）；点击行由 Block 本地先选中，随后模型确认 |
| 滚动同步 | **不可实现（Tern 0.9.5）**：`tern.d.luau` 无滚动读写接口；只有 `list` + `max={lines=N}` 提供"选中行保持可见"；给 col 设 `max` 实测只裁剪内容（16→11 行可见）且 `ctl scroll` 无位移 |
| 预算 | 整个验收与长跑日志中 `timer exceeded` **0 次**、`exceeded its budget` 仅在冷启动出现一次 `hook="load"`（既有问题，见下） |

已知限制与未完成项：

1. **嵌套分屏拒绝 resize（Tern 0.9.5）**：三标签页、四层嵌套的场景里两页收敛到同一宽度（149.2 px），第三页停在 260.3 px，周期链与显式"统一宽度"命令都无法移动它；拖动分隔线可恢复。9 标签页长跑中宽度仍处于不同收敛阶段（255–301 px），需要更长时间；4 标签页场景可稳定收敛到 6 px 内。
2. **冷启动 `load` 超预算**：`plugin window entry failed to load ... load exceeded 50 ms` 偶发（`window.luau` 的 require 图冷缓存），与本次优化无关，未处理。
3. **双缓冲分段构建未实现**：实测 `build` p95 1.72 ms，远低于 20 ms 预算，按测得的必要性推迟（见 `docs/design.md`）。

## 收起改由 Tern 原生 park（2026-10-27）

删除 `plugin.kiku.hide_tool`、`hideToolKeybinding` 与 `lib/tools.luau` 的 `hide`；恢复、结束与 `open_*` 复用继续以实时 `pane.parked` 驱动。

| 检查 | 结果 |
| --- | --- |
| `luau-compile --binary lib/tools.luau` | 通过 |
| `python3 -m py_compile tests/*.py` | 通过 |
| 代码级 40 场景（`tests/code_validation.py --luau /opt/homebrew/bin/luau`） | 全部通过；含 `hide_tool` 不注册断言、原生 park 后 `restore_tools` 恢复归属 tab、`open_terminal` 复用、重载认领与孤儿恢复 |
| 原生 Tern 套件（`tests/tools.py`、`tests/lazygit.py`） | 已改为 `cx.layout:park` 触发，**本轮未运行**（需要隔离 GUI，按用户要求不自动起窗口）；不得视为原生验收 |

## Kiku Bar 代码级与隔离原生验收（2026-10-28）

基线提交：`688461ba45bf9a1fc13ddedd7f1b47ba731381de`（`feat/kiku-bar` 已集成的 Kiku Bar 实现）。

### 代码级套件

在 macOS arm64、Tern 0.9.5、`/opt/homebrew/bin/luau` 下依次执行：

| 命令 | 实际结果 |
| --- | --- |
| `python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau` | 48 checks 通过 |
| `python3 tests/bar_nav.py --luau /opt/homebrew/bin/luau` | 61 checks 通过 |
| `python3 tests/code_validation.py --luau /opt/homebrew/bin/luau` | 46 场景、348 checks 通过 |
| `python3 tests/agents_validation.py --luau /opt/homebrew/bin/luau` | 133 checks 通过 |

共计 590 条代码级 checks、46 个工具场景，全部通过。Bar 导航替身覆盖空候选、单飞、取消无副作用、跨标签页聚焦与选中窗格变化核验；工具场景包含 Bar 定向恢复的受管、孤儿、冲突、身份变化及部分失败边界。

### 原生 GUI

执行 `python3 tests/bar_native.py`。驱动复用 `tests/native_window.py`，在独立私有 config、daemon、control socket 与临时目录中启动正常 Tern GUI，链接当前工作区插件并执行 `reload_plugins`；未连接或重载用户实例。驱动包含 21 项场景状态断言，ctl 与 Carly helper 各另有 1 项调用成功断言。

| 场景 | 结果与证据 |
| --- | --- |
| 命令打开选择器 | 通过；三行与 2 个 terminal + 1 个真实 Git block 候选一致；`01-picker-state.json`、`01-picker-tree.json`、`shots/tern/live/bar-picker.png` |
| 输入 pane ID 过滤后 Esc | 通过；只剩一个匹配项，取消前后焦点、标签页与 pane 列表一致；`02-filtered-state.json`、`02-cancel-before.json`、`02-cancel-after.json`、`shots/tern/live/bar-filtered.png` |
| 选择另一标签页的窗格 | 通过；焦点落到目标 pane，pane 未停放，tab 数未增加；`03-navigation-state.json`、`03-navigation-tree.json`、`shots/tern/live/bar-navigation.png` |
| 停放窗格后从 Bar 恢复 | 通过；恢复并聚焦同一 pane，park 前后 zsh shell PID 均为 `92062`，未重启；`04-parked-inventory.json`、`04-restored-pane.json`、`04-process-before.json`、`04-process-after.json`、`04-restore-tree.json`、`shots/tern/live/bar-restored.png` |
| 连续触发单飞 | 通过；picker 的 mode/query/rows/selected 保持一致，界面树只有一个 picker 且显示单飞提示；`05-single-flight-state.json`、`05-single-flight-tree.json` |
| 空候选提示 | **未验证**。真实窗口至少保留一个可选 shell；本地 Tern GUI 无法在不改变宿主生命周期的情况下构造“无可选 pane”的窗口。记录：`06-empty-unverified.json`。模型及导航代码级空候选路径已由上述 suites 验证。 |

原生产物根目录：`/private/tmp/kiku-bar-native-g02p5qop/`，包括私有 `instance/native-tern.log`、daemon/Tern 日志、Ctl state/tree JSON、截图及布局 JSON。该轮无原生场景失败；此前调试轮次出现按 pane ID 过滤 parked 项不命中，最终驱动改为从真实 picker 列表选择已标记“已停放”的项，未修改生产代码或弱化断言。

### 未验证范围与限制

- 远程、跨 host 与 Linux：**未验证**；本轮没有可用远程 host，也未在 Linux 运行。
- 原生空候选 toast：**未验证**，原因见上表。代码级空候选仍通过。
- 本次 PID 证据来自隔离 Tern GUI 内原生 zsh shell，证明相同 pane 内 shell 进程未重启；未验证 lazygit 或其他受管工具的 GUI 恢复。

### 审查修复补充（2026-10-28）

审查修复后的四套代码级套件全部通过：Bar model 48 checks、Bar navigation 69 checks、tool suite 51 场景／383 checks、agents 133 checks，共 633 checks。新增逻辑分支仅以代码级 fixture 覆盖。

另运行 `python3 tests/bar_native.py`，隔离原生 GUI smoke 通过，产物 `/private/tmp/kiku-bar-native-rzk3onkr/`；该既有驱动覆盖选择器、过滤与取消、跨 tab 导航、停放恢复及单飞，不覆盖本次新增的跨 session、exited、无落点和归属失败分支。既有原生结论与证据未改写。

### 默认键位调整（2026-10-28）

真实 Tern 日志显示 `ctrl+cmd+k` 被默认层占用，插件绑定被丢弃：`plugin bind left out: the preset binds these keys keys="ctrl+cmd+k" action="plugin.kiku.kiku_bar"`（本机 `~/Library/Logs/Tern/tern.log`，多次插件重载均出现）；Tern 0.9.5 的 Preferences 文案把该键列为 `Switch session…`。Settings › Keyboard 只列出至少有一个生效键位的插件动作，因此该动作当时不可见。

用户要求默认键不与原生默认冲突。默认改为 `ctrl+alt+k` 后，在隔离 Tern 0.9.5 GUI（`tests/native_window.py` 私有 config／daemon／控制 socket，真实 `plugin link` 与 `reload_plugins`）实测：

| 检查 | 结果 |
| --- | --- |
| 候选键 `ctrl+b>alt+k`、`ctrl+alt+k`、`ctrl+b>shift+j`、`ctrl+alt+shift+k` | 均可绑定，日志无 `plugin bind left out` |
| 最终默认 `ctrl+alt+k` 加载 | 无 `plugin bind left out`、无插件加载失败 |
| Settings › Keyboard（`ctl prefs keyboard` + `ctl tree`） | 树中含 `plugin.kiku.kiku_bar`，并出现一次该键位；证据 `/tmp/kiku-visible-fz54hgfx/prefs-tree.json` |

未验证：真实用户窗口重载后的键盘页显示（需用户重载插件）；`ctrl+alt+k` 与操作系统或其他 App 全局热键的冲突不在 Tern 可见范围内。

按键端到端（隔离 GUI，`ctl key ctrl+alt+k`）：按下后 `ctl state` 的 `picker` 从 `null` 变为 `{"mode":"pick","rows":1,...}`，界面树出现选择器；证据 `/tmp/kiku-chord-1pgn1_n1/`。这证明默认键在 Tern 0.9.5 实际触发 `plugin.kiku.kiku_bar`，而不只是未报 `bind left out`。


## Kiku Bar 视觉与国际化（2026-10-28）

| 检查 | 结果 |
| --- | --- |
| `python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau` | 53 checks 通过（单行标签、glyph、序号消歧、主机/会话/分支） |
| `python3 tests/bar_nav.py --luau /opt/homebrew/bin/luau` | 69 checks 通过（英文标题、占位符、动作名与提示） |
| `python3 tests/code_validation.py --luau /opt/homebrew/bin/luau` | 51 场景、383 checks 通过 |
| `python3 tests/agents_validation.py --luau /opt/homebrew/bin/luau` | 133 checks 通过 |
| `python3 tests/bar_native.py` | 隔离 GUI 通过：窗口居中（`.cmdk` 中心与视口中心一致）、候选行数、过滤后 Esc、跨 tab 聚焦、停放恢复（同 pane、同 PID）、单飞 |

产物：`/private/tmp/kiku-bar-native-s889tyd2/`（含 `01-centering.json`、`bar-picker.png` 与各阶段 state/tree）。

限制：深色主题未单独截图；`.tn-pk` 是 Tern 内部类名且为所有插件共用；`◫`/`▤` 等字符在部分字体缺字，已改用 `▸`/`○`。

## Kiku Bar 原型确认后的原生兼容版（2026-10-28）

用户在 SDK 与原生探针结果说明后，明确选择“保留原生，接受兼容版”。本轮实现为 panel 标题第一行、tab／分支／目录末段／session 合并辅助行、右侧状态固定且 unknown 留空；两行统一字号和主题色，不宣称实现 HTML 的独立文字层级或逐项标题状态色。

| 检查 | 结果 |
| --- | --- |
| `python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau` | 46 checks 通过：候选与排序、状态优先级、unknown／idle 留空、重复名区分、目录尾斜线／根目录、停放残留 tab 不参与归属 |
| `python3 tests/bar_nav.py --luau /opt/homebrew/bin/luau` | 62 checks 通过：取消与单飞、身份复核、host／session／focus 顺序、parked 恢复分派、失败不回滚及重新唤出 |
| `python3 tests/bar_native.py` | 最终隔离 GUI 通过：居中、两行实际高度、搜索与取消、跨 tab 聚焦、按目录筛选停放窗格并恢复同 pane／同 zsh PID、重复唤出与信息提示 |
| 原生展示样本 smoke | 当前 `bar_view` 与 `style.kikuBar` 直接加载到私有 GUI；浅色和深色主题已观察，状态右边缘对齐，unknown 行保留且右侧留空；`move X Y` 与方向键验证 hover 暖色内条和原生选中中性底色可同时区分 |
| 最终插件样式诊断 | 隔离 GUI 日志未出现插件样式 ParseError；原生渐变选中 `::before` 已隐藏，不再与 hover 内条叠加 |

最终原生回归产物：`/private/tmp/kiku-bar-native-zswu3zpq/`。深色展示样本与长文本截图：`/private/tmp/kiku-picker-capability-h0rbok4q/`，其中 `native-compatible.png` 为原生截图局部；这些展示行用于验证渲染，不是实际 Agent 状态源的验收。

过程中的失败与修复：

- SDK 导出 `/tmp/kiku-bar-layout-sdk.bHr9OX/tern.d.luau` 与原生探针 `/private/tmp/kiku-picker-capability-2j37evoh/` 确认 `label`／`detail` 为纯文本，额外字段只回传、不生成 DOM 属性，不能按过滤后的行号映射状态。`/private/tmp/kiku-picker-capability-c6zmg19c/logs/tern.log` 记录 `::first-line` 不支持和 `:has` 解析失败，正式样式未使用它们。
- 原生回归首次因测试把 `toast info` 当作完整 class 而失败；真实节点含动画类 `toast swap info`。已改为可访问角色与 class token 检查，未改产品提示逻辑或放宽单飞／导航断言，随后完整回归通过。
- 将停放 fixture 保留旧 tab 后，模型测试先失败（错误推导出 session 21）；修复了 `condition and nil or value` 无法返回 nil 的归属构造，改为显式清除停放项 tab，回归通过。
- 不重新钉死整句标签和命令提示文案；保留消费者可见的身份、顺序、状态优先级、唯一性、取消和恢复行为断言。

未验证边界：

- 窄窗口未取得有效原生截图：headless `shot` 未加载探针插件；直接窗口接口尝试在 headless `serve` 交互阶段超时。未把有错误提示的 PNG 或 CLI 成功退出当作布局通过。真实 GUI 已检查宽窗口下的长文本省略与状态列避让。
- 远程／跨 host、Linux、真实 Agent 状态源、其他插件 `cx:pick` 的视觉兼容性，以及原生空候选提示仍未实测；工具恢复与 Agent 全套历史回归未在本轮重跑。
- 本轮没有重载用户的实际窗口，也没有修改用户全局配置。所有原生进程均由隔离驱动持有并关闭；既有 HTML 原型与用户未提交改动保留。

## Kiku Bar 单行字段与官方样式（2026-10-28，最终）

先按确认过的单行原型实现过自定义布局与深色面板，随后用户要求恢复官方样式。最终版本只保留字段组装，删除全部 `cx:pick` CSS 覆盖。

- `lib/bar_view.luau`：label 保留标题、tab、`⎇ branch`、目录末段及按需的 parked／host 标识；session 移到 detail，与状态按 `状态 · session` 拼接，不虚构 unknown／idle。
- `lib/style.luau` 与 `window.luau`：`M.kikuBar` 及 `tern.css("kiku-bar", …)` 注册已删除，`lib/bar.luau` 入口 `icon` 回到原生 `list`。选择器恢复原生尺寸、位置、玻璃质感与主题跟随。
- 原生测试中只为自定义样式服务的断言（视口居中、current 标记铺满行、hover 不移动底色、400px 约束）已删除；字段归属、单行不折行、detail 同行、session 不可搜索等行为断言保留。
- README、设计记录与 spec 已同步：session 不再参与搜索；detail 是 label 内行内文本，超长随行尾省略，不承诺独立状态列或仅隐藏 session 段。

| 检查 | 实际结果 |
| --- | --- |
| `python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau` | 删除样式后 59 checks 通过；字段归属、状态优先级、未知值、候选区分、排序与主机安全 |
| `python3 tests/bar_nav.py --luau /opt/homebrew/bin/luau` | 62 checks 通过 |
| `python3 tests/bar_native.py` | 通过：官方外观、session 不参与搜索、过滤取消、跨 tab 聚焦、停放后同 pane／同 shell PID 恢复及单飞 |
| 原生截图观察 | `bar-picker.png` 为官方浅色玻璃面板：`top:13vh` 锚定、640px 宽、42px 行、行尾对钩、detail 行内小字 |
| 原生日志 | 私有 GUI／插件日志未出现 WARN、ERROR、样式 ParseError、handler failed 或 50ms 超限记录 |

最终证据目录：`/private/tmp/kiku-bar-native-nwg1351g/`。实际 viewport 为 1498 × 1650，`.ck-label` 全部为 14px、单行（每行 rect 高 21px），确认原生单行省略与 detail 同行；全窗口原图位于 `instance/target/shots/tern/live/bar-picker.png`。

### 过程中的测试失败与修正

引入真实运行中终端后，首次原生运行 `/private/tmp/kiku-bar-native-_jbmy4om/` 在“取消前后完整 pane 快照相等”断言处失败：SDK 的 `running.ms` 会持续增长，不能把计时变化当作取消改变了窗格。

测试改为先保存取消前后完整快照，仅从比较副本中排除 `running.ms`，其余 pane 字段、焦点与所属 tab 仍全量比较；未停止忙碌进程或放宽导航／恢复断言。对照 `/private/tmp/kiku-bar-native-d9n_36u8/02-cancel-before.json` 与 `02-cancel-after.json`，running.ms 从 6736 增至 7843，其余字段一致。该修正与显示层无关，恢复官方样式后继续有效。

未验证：远程／跨 host、Linux、真实 Agent 状态源、原生空候选，以及受管工具跨 session／exited／无落点的 GUI 分支。未重跑与本次显示层无关的工具和 Agent 全套回归。所有 GUI／daemon 均为私有实例并已关闭，未修改用户配置或重载日常窗口；无提交、推送或主分支切换。

## 非激活与 zoom block 恢复官方样式（2026-10-29）

用户要求仅保留普通激活 block 的自定义描边：非激活 block 和 zoom 放大的激活 block 使用 Tern 官方样式，不进一步调整普通激活态的粗细、配色或发光。

- `lib/style.luau`：所有激活描边及顶部渐变线覆盖限定为 `.on:not(.zoomed)`；不再匹配 `.was`。删除作用于全部非 PiP pane 的透明描边层和 180ms 淡出，失焦即交还宿主样式；普通激活态和 PiP 的原有描边参数不变。
- 真实 Tern `0.9.7 (c2f7563)` 的 zoom pane 带 `.zoomed`；退出 zoom 后该 class 移除。插件不新增焦点记录或 zoom 事件处理。

| 检查 | 实际结果 |
| --- | --- |
| `luau-compile --null lib/style.luau` | 通过 |
| Impeccable detector（`lib/style.luau`） | 输出 `[]` |
| 隔离原生 GUI：tiles／float／studio／rail × light／dark，共 8 组 | 均通过；覆盖有／无 pane header。相对在同一私有实例移除 `active-block` sheet 后的官方基线，非激活与 zoom pane 的 16px 边缘区域像素差均为 0 |
| zoom 往返 | 8 组均确认进入 zoom 后无插件叠加、退出后恢复原激活描边；往返前后 pane ID 及终端行列保持一致，zoom 中焦点仍为原 pane |
| 原生左右焦点切换 | 描边跟随新的激活 pane，原 pane 边缘与官方基线像素差为 0 |
| 原生 PiP 聚焦 | 保留原自定义描边；不是将全部 pane 的描边关闭 |
| 样式注册 | `plugin:local:kiku:active-block` 正常加载，共 4 条规则 |

对照方式与过程修正：

- 官方 zoom 边缘自身带动态渐变：仅官方样式的两次采样也产生 12,169 个边缘差异像素。通过宿主 `freeze-anims` 固定动画后，同一官方基线重复采样差异为 0，加载本次插件后的 zoom 边缘差异也为 0；未为通过比较而修改官方动画或产品样式。
- `ctl state.panes` 仅列当前可见 pane，zoom 时会隐藏其他 pane，不能跨 zoom 直接比较这个列表。身份与行列比较改在 zoom 往返后的同状态执行，未将可见性变化误判为关闭 pane。
- `theme dark anthracite` 只配置暗色主题，不自动切换 appearance；暗色验证另执行官方 `appearance:dark` 动作，并核对实际 dump 的 `theme`，未把浅色截图记为暗色通过。

证据：`/private/tmp/kiku-border-ok9yh_az/border-report.json`、`verified-contact.png`；截图位于同目录 `final/target/shots/tern/live/` 与 `matrix/target/shots/tern/live/`，动画诊断位于 `animation-check/target/shots/tern/live/`。

边界：本轮为桌面原生 CSS 状态验证，未运行浏览器自动化、Linux／远程实机或与描边无关的 worktree／Agent 全套回归。所有私有 GUI／daemon 均已关闭；未修改用户全局配置或主动重载日常窗口，未提交、推送或切换主分支。

## Kiku Bar label 字段图标（2026-10-29）

仅调整 `lib/bar_view.luau` 的 label 文本：`标题 · ▣ 标签页 ·  分支 ·  目录`。`▣` 为 Unicode U+25A3；分支与目录使用 Nerd Font U+E0A0／U+F07B。空字段不添加图标；标题原文、detail、排序、候选身份与导航规则不变，不新增 picker CSS、字体配置或依赖安装。

| 检查 | 实际结果 |
| --- | --- |
| `python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau` | 59 checks 通过，包括字段搜索内容、缺失信息、同名消歧与目录归一化 |
| `luau-compile --null lib/bar_view.luau` | 通过 |
| `python3 tests/bar_native.py` | 通过：原生单行展示、session 不参与过滤、筛选取消、跨 tab 跳转、同 pane／shell PID 停放恢复及单飞 |
| 本机 Tern 0.9.7 原生字体探针 | 默认 label 字体栈下，`▣`、Nerd Font 分支与目录图标可显示；Unicode U+1F5C0 文件夹符号缺字，未采用它 |
| 深色原生实际字段与搜索 | 两个独立临时 Git 仓库分别使用 `feature/labels` 与 `main`；图标正常显示，按分支、`oh-my-pi-config` 及中文 tab 名“配置调整”过滤均命中正确的单个候选 |
| Impeccable detector（`lib/bar_view.luau`） | 输出 `[]` |

证据：`/private/tmp/kiku-bar-native-0a_nkgom/`（原生回归与浅色截图）；`/private/tmp/kiku-label-b7jvakro/`（`decorated-picker-dark.png`、`decorated-dark-tree.json`、`label-search.json` 与字形探针）。

边界：Nerd Font 字形依赖宿主字体回退，本机显示成功不代表其他机器均已安装对应字体；未验证 Linux／远程实机，也未改变选择器宽度、截断或字体。原生空候选分支本次仍记为未验证。所有私有 GUI／daemon 已关闭，未主动重载用户日常窗口；未提交、推送或切换主分支。此前“仅激活且未 zoom 时自定义描边”的改动保持不变。

## Kiku Bar detail 右列完整展示与 label 省略（2026-10-29）

用户要求 detail 靠右且必须完整、label 超长省略。当前只调整 Kiku Bar 的文字列，保留原生面板外壳、尺寸、位置、颜色、主题和交互。

- 本机 Tern 0.9.7（c2f7563）导出的 `PickOptions` 没有 class／style 参数，但 placeholder 同时是 picker 可访问名称；真实 `ctl dump` 已确认 `.tn-pk[aria-label="Search panes and agents"]` 能精确匹配 picker，而不只是匹配输入框。官网 [Supported CSS](https://docs.stencil.so/tern/styles/css.html#selectors) 明确支持属性选择器。
- 正式 placeholder 为 `Kiku Bar: Search panes and agents`，`M.kikuBar` 所有规则限定到 `.tn-pk[aria-label^="Kiku Bar: "]`；不临时覆盖并恢复通用 `.tn-pk`，也不使用不支持的 `:has()`、`float` 或 HTML 注入。
- label 自身文本通过块流和 `line-clamp: 1` 省略；detail 作为正常流子块移到预留右列并撑高行，独立取消 clamp、允许任意长单词换行。右列边缘在有／无 current 对钩时一致；空 detail 不虚构内容。数据字段、Nerd Font 图标、搜索、排序和导航安全逻辑不变。
- `tests/bar_native.py` 删除不再成立的“父 label 盒子必须单行高、detail 必须在同一行”假设，改为右列不覆盖标题、不超出 row、底部未裁剪，并按实际 detail 字号确认长 session 多行。保留 session 不可搜索、取消完整状态比较、跨 tab 跳转、停放后 pane／shell PID 保持和单飞断言。

| 检查 | 实际结果 |
| --- | --- |
| `luau-compile --null lib/style.luau lib/bar.luau window.luau` | 通过 |
| `python3 -m py_compile tests/bar_native.py` | 通过 |
| `python3 tests/bar_nav.py --luau /opt/homebrew/bin/luau` | 62 checks 通过 |
| `tests/bar_native.py.run()`，运行包为当前实际源码的固定副本 | 完整通过；未改测试逻辑或增加 timeout |
| light／dark × 实际 viewport 宽 1200／750，共 4 组原生布局 | 通过；实际 viewport 高度均为 1650。右列对齐、长中英文／无空格 detail 全文可见，结尾 `END-完整结尾` 可读；180 个连续 W 的 label 单行省略，空 detail 不造成标题消失 |
| 搜索与确认 | 可见中文命中仍有原生 mark 高亮；搜索已被视觉省略的 `hiddenBranchToken` 命中正确候选，Enter 返回原候选；Esc 正常取消 |
| 其他名称 picker 隔离 | 注册／移除 Kiku sheet 前后，其他 picker 几何完全一致，截图不同像素为 0 |
| 超高 detail | detail 实际高度 1360px、列表视口 320px；经 4 次原生 `a11y scroll-down` 滚动，完整结尾进入视口并取得截图，未截断数据或扩大面板 |
| Impeccable detector（3 个改动 Luau 文件） | 输出 `[]` |
| 独立 reviewer | 未发现有证据的阻断项；未代替运行验证 |

### 控制通道超时与验证方式

首次直接链接仓库的 `python3 tests/bar_native.py` 在取消后重新打开时，控制命令超过原有 20 秒等待而超时；已完成的初始布局几何检查通过，日志未出现插件样式或预算错误。该失败保留在 `/private/tmp/kiku-bar-native-toeai71f/`，未当作通过，也未提高 timeout 或删除断言。

随后对同一实现做了两项区分验证：单窗格连续 3 次“打开 → 无结果筛选 → Esc → 重开”均正常；将当前实际 `plugin.toml`、config、window／host 与 lib 原样复制到固定私有运行包、排除仓库元数据和实时源码变化后，完整原生套件通过（`/private/tmp/kiku-bar-native-ekwhit9_/`）。未据此断言 Git 元数据就是超时原因，也未宣称修复宿主控制通道。

### 证据与边界

主要证据目录 `/private/tmp/kiku-detail-probe-mc62q99l/`：`final-smoke-report.json`、`detail-{light,dark}-{1200,750}.png`、相应 search 截图、`unrelated-with-{kiku-sheet,without-kiku-sheet}.png`、`overflow-scroll-report.json`、`detail-overflow-complete-ending.png`。最小复开诊断位于 `/private/tmp/kiku-detail-diag-294jizms/events.json`。

未验证 Linux／远程实机和其他 Tern 版本；内部类名或保留名称前缀改变后需回归。所有私有 GUI／daemon 已关闭；临时 CSS 原型、测试探针插件、SDK 导出及固定运行包均已清理，保留截图／JSON 证据。未主动重载用户日常窗口、修改全局字体或配置，未提交、推送或切换主分支；此前 active-block 激活／zoom 边界保持不变。

## Kiku Bar 内容紧凑与状态优先（2026-10-29，后续调整）

用户将上一节的“detail 全部完整展示”调整为只保证工作状态、辅助信息可省略，并进一步明确：紧凑指 Git、目录等字段之间的内容空白，不是修改整个 item 的样式。

- 已撤销中间稿的字号、行高、图标尺寸和 item 间距缩小。最终 `M.kikuBar` 不覆盖 label／detail 字号或图标尺寸，行高和图标间距恢复本轮前的尺寸；仅保留左右列所需布局、label 单行省略和 detail 状态优先的单行省略。
- `lib/bar_view.luau` 将插件添加的字段分隔改为 `·`，去掉 `▣`／``／`` 后的额外空格；detail 使用 `status·session name`。不修改源字段内部空白，不删除原始字段或改变候选身份、状态判断、排序、导航。
- 右列仍靠右，宽度 88–112px；工作状态在前并完整显示，会话等辅助内容不够空间时省略尾部。`tests/bar_native.py` 的长 detail 断言按最新需求检查单行，而不再要求多行全文展示；其他导航安全断言保留。

| 检查 | 实际结果 |
| --- | --- |
| `luau-compile --null lib/style.luau lib/bar_view.luau` | 通过 |
| `python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau` | 59 checks 通过；未修改模型测试 |
| 最终生产入口原生 smoke，实际 viewport 宽 750 | `sleep 300·▣Demo tab·master·demo`；detail 数据为 `working·Main session`，工作状态可见，辅助信息在右列省略 |
| 与同一 picker 移除 Kiku sheet 后的原生尺寸对照 | 字号、行高、图标尺寸均相同；label 14px、detail 12px、行高 42px、图标 26×26px |
| 原始字段及交互 | `Demo tab`、`Main session`、`sleep 300` 内部空格保留；`Demo tab` 查询仍有原生 mark，Enter 聚焦原 pane，Esc 正常关闭 |
| 最终运行日志 | 未发现 ParseError、预算超限、handler failed 或 WARN／ERROR |

证据：`/private/tmp/kiku-content-spacing-dog63_kh/content-spacing.png`、`content-report.json`，以及同目录 `ready-check/demo/` 的原始截图和日志。验收先等待真实 shell prompt，再输入 `sleep 300`，以实际 `running` 字段确认运行后打开 Bar；早期脚本的参数／就绪假设已修正，未为通过而修改产品状态判断。

中间缩小 item 的 30px 行高截图、四组主题矩阵及 `/private/tmp/kiku-bar-native-623a5d26/` 完整回归对应已撤销稿，不作为最终样式的证据；本节最终验证为上述模型检查和真实生产入口 smoke。私有 GUI／daemon 已关闭，临时运行包已清理，保留截图和 JSON。未主动重载用户日常窗口、修改全局配置、提交、推送或切换主分支。

## Kiku Bar label 两行省略与状态配色能力（2026-10-29）

> 此节记录首次误读需求后的自然换行实现，已被后文“首个元信息字段前固定换行”修正替代；这里的截图不作为最终需求的验收证据。

按用户截图调整 label：左列用满后自然换行，最多两行，超出在第二行末省略；短 label 仍是一行。只修改 `lib/style.luau` 的标题 clamp 和嵌套 detail 定位，不改数据构造、状态判断、搜索、排序、候选身份或导航。detail 改为相对条目绝对定位在预留右列，与标题首行对齐，不随标题换行下移。

本机仍为 Tern 0.9.7（c2f7563）。本轮重新用 `tern plugin types` 导出的 SDK 确认：`PickItem` 的渲染字段只有 label／detail／group／icon／current，额外字段仅随答案回传；`PickOptions` 只有 items／placeholder／icon／action。没有逐项 color、class、style 或状态样式 hook。真实行节点仅有通用 class、role 与导航用 `aria-selected`，不能把导航选中当工作状态。因此当前原生 picker 方案不实现逐条 label 状态配色，也不注入 HTML、隐藏字符或改造搜索文本。

| 检查 | 实际结果 |
| --- | --- |
| `luau-compile --null lib/style.luau` | 通过 |
| Impeccable detector：`detect --json lib/style.luau` | 输出 `[]` |
| 原生标题布局与视觉 | 已查看 1200px 的 light／dark，以及全新私有窗口 750px 的 dark 截图。长中英文、180 个连续 W 与空 detail 均最多两行，第二行末省略；短标题保持一行。label 文字盒高 21／42px，条目高 42／60px；label 14px、detail 12px、图标 26×26px 未缩小 |
| 右列与隔离 | detail 位于 label 右侧并对齐首行，宽 88–112px、单行省略，不与标题或行尾对钩重叠。其他名称 picker 移除 Kiku sheet 前后几何完全相同，仍是单行 |
| 生产入口 smoke | 真实 `sleep 300` 运行中打开 `plugin.kiku.kiku_bar`，长 tab 内容两行省略，右侧 `working` 可见；查询被省略的 `ProductionHiddenToken` 命中原候选，Enter 返回原 pane |
| 原生过滤与取消 | 全新窄窗口的可见 `kiku` 查询产生 3 个原生 mark，Esc 正常关闭；此前直接原生 picker 的隐藏尾部查询也返回完整原始 label，未截短数据 |

### 完整回归与控制通道限制

本轮完整 `tests/bar_native.py.run()` 使用当前源码的固定私有副本。初始几何、session 不参与搜索、Esc 完整状态比较、跨 tab 导航、停放恢复及 shell PID 保持均已通过；在第 5 阶段首次打开单飞 picker 时，`plugins run plugin.kiku.kiku_bar` 超过既有 20 秒控制等待，整套未通过。证据目录：`/private/tmp/kiku-bar-native-oapn5an6/`。

随后仅在私有副本恢复本轮修改前的完整 style（单行 clamp 和原 detail margin），不改主工作区或测试，再跑相同入口作为对照；旧样式也在停放恢复后的 `carly lua` 查询处发生 20 秒控制超时。对照证据：`/private/tmp/kiku-bar-native-o34k0qgo/`。这证明超时并非只出现在新样式，不能据此宣称已定位或修复宿主原因；未提高 timeout、删除断言或把两轮算作通过。

生产 smoke 的后续复开也有一次 `type "sleep"` 控制回执超时；之后独立 `state` 能响应，且 query 已是 `sleep`，故保留为控制验证限制，不改产品状态逻辑。早期同一 GUI 反复 resize 的窄屏截图存在文本残影，不作为最终视觉证据；最终窄屏效果采用全新私有窗口验证。

本轮证据根目录：`/private/tmp/kiku-label-two-line-q1sjbo9t/`。最终截图为 `production-bar-two-line.png`、`fresh-narrow-two-lines.png`、`label-{light,dark}-1200.png`；几何、生产 smoke、过滤、隔离及失败信息保存在同目录 JSON。私有 GUI／daemon 已关闭；临时 SDK、运行源码副本与配置已清理，保留截图、JSON 和日志。未主动重载用户日常窗口、修改全局配置、提交、推送或切换主分支。

## Kiku Bar 首个元信息字段前固定换行（2026-10-29，用户纠正）

上一轮把截图理解成“用满宽度后自然换行”，未实现用户指定的分界。用户明确指出应从标题后的第一个元信息字段开始换行；本轮按字段边界修正，前一节自然换行截图不再作为最终验收证据。

- `lib/bar_view.luau` 先组合元信息，再返回 `完整标题 .. "\n" .. 元信息`；没有元信息时不插入空换行。不是查找标题原文中的第一个 `·`，因此标题自带分隔符或 `▣` 不会被误拆。
- `lib/style.luau` 用 `white-space: pre` 保留固定换行并禁止每行软换行；两行各自单行省略，总行数仍限制为 2。为避免 `overflow: hidden` 把嵌套状态裁掉，label 的盒子包含右列，通过 `padding-right` 仅收窄自身文字内容；detail 保持右侧首行定位。未缩小字号或图标，不添加状态色。
- `tests/bar_code.luau` 新增字段边界回归：标题含分隔符／字段图标时仍完整留在首行、只插入一个分界、缺少 tab 时其余元信息仍另起行、没有元信息时不制造空行。原生几何检查改为确认 detail 位于 label 的裁剪盒内，防止状态被裁掉；不再要求其位于 label 盒外。

| 检查 | 实际结果 |
| --- | --- |
| `python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau` | 64 checks 通过 |
| `python3 tests/bar_nav.py --luau /opt/homebrew/bin/luau` | 62 checks 通过 |
| Luau 编译、修改后 Python 语法 | 通过 |
| Impeccable detector：style／bar_view | 输出 `[]` |
| 原生布局探针 | 短标题也从 `▣` 前固定换行；长中文标题与 180 个连续 W 的首行独立省略，不挤掉第二行；长元信息在第二行独立省略，状态列保持可见。`pre` 与裁剪／右列 padding 的组合经真实 Tern 渲染查看，不以浏览器模拟代替 |
| 真实生产入口（750px，dark） | shell 通过 OSC 设置真实 `pane.title = T TERN: 了解 Tern 的面板标题生成方式`，tab 为 `omp 配置调整`；生产 Kiku Bar 首行只有标题、第二行从 `▣omp 配置调整` 开始，右列 `working` 仍在首行 |
| 搜索与确认／取消 | 生产入口查询 tab 时 mark 位于第二行，查询 `TERN` 时 mark 位于第一行；Enter 与 Esc 均保留原 pane 身份。原生探针查询视觉省略的元信息尾部仍命中，选中返回值保留原始换行及完整 label |

完整 `tests/bar_native.py.run()` 使用修正后的固定源码副本，初始裁剪盒几何、session 不参与搜索、取消完整状态比较、跨 tab 导航均通过；随后在记录 shell PID 的 `type` 命令处超过既有 20 秒控制等待，整套未通过。证据目录：`/private/tmp/kiku-bar-native-euikltoh/`。生产定向 smoke 也有一次辅助 `carly close` 回执超时，发生在 Esc 已成功之后；随后的 `state` 可响应并确认 picker 已关闭，后续生产 Enter 路径完成。保留超时限制，不提高 timeout、不删除失败阶段，也不把之前旧样式对照的结果当成本轮通过。

本轮证据：`/private/tmp/kiku-label-semantic-break-sggjuncz/production-fixed-break.png`、`production-fixed-break-report.json`、`production-{metadata,title}-mark-tree.json`、`native-line-break-probe-result.json`、`fixed-break-pre-padded.png`。`fixed-break-pre.png` 与 `fixed-break-pre-hidden.png` 是定位溢出及状态裁剪问题的中间探针，不是最终效果。当前源码与验证用副本字节一致；私有 GUI／daemon 已关闭，临时探针样式、配置和源码副本已清理，仅保留取证材料。未主动重载日常窗口、修改全局配置、提交、推送或切换主分支。

## Kiku Bar 元信息字段间距与专属宽度（2026-10-29）

按用户新要求，只拉开第二行标签页／分支／目录等类型字段的间距，并单独加宽 Kiku Bar，不修改通用 `cx:pick`。

- `lib/bar_view.luau` 的元信息字段分隔符改为 `"  ·  "`；源字段内部空白、图标后的紧凑格式、标题与元信息固定分行、两行分别省略和右列状态优先均保留。未改字号、文字行高、图标尺寸或条目间距。
- `lib/style.luau` 仅为 `#pick .tn-pk[aria-label^="Kiku Bar: "]` 设置 `width: min(800px, calc(100vw - 48px))`；所有规则仍包含 Kiku 保留名称条件，没有通用 `.tn-pk` 宽度覆盖。
- 初次只用 class＋名称属性选择器时，原生宽度仍为 540px。核对本机 Tern 0.9.7 二进制内的真实 `picker.css` 后确认原生规则为 `#pick.anchored .tn-pk`，其 id 级优先级更高；最终使用包含 `#pick` 的同级、后加载规则覆盖，未用 `!important` 或改用户配置。最终生产入口已测得预期宽度。

| 检查 | 实际结果 |
| --- | --- |
| 模型与导航 | `bar_validation.py` 64 checks、`bar_nav.py` 62 checks 通过 |
| 最终 Luau 编译 | `lib/bar_view.luau`、`lib/style.luau` 通过 |
| Impeccable detector | 两个改动 Luau 文件输出 `[]` |
| 宽窗口真实生产入口 | viewport 宽 1200px 时 Kiku Bar 宽 800px；真实标题、tab、Git 分支和目录分列正确，字段间留白清晰 |
| 窄窗口 | 全新 750px 窗口中宽度收至 702px，不超出视口；深色和全新浅色生产截图均已查看，标题／元信息仍各一行、状态列完整留在首行 |
| 尺度与交互 | label 14px、detail 12px、图标 26×26px 保持不变；含空格的 `omp 配置调整` 可搜索并有原生 mark，返回数据保留字段内部空格及新分隔符；Enter 聚焦原 pane，Esc 保留焦点 |
| 其他名称 picker 隔离 | 相同原生 picker 加载／移除 Kiku sheet 前后均为 540px；完整 picker tree 和根计算样式相同，picker 区域不同像素数为 0 |

证据根目录：`/private/tmp/kiku-spacing-width-p1wzwldm/`。最终截图为 `wider-production-bar.png`、`narrow-dark.png`、`fresh-light-production-bar.png`；`production-search-report.json`、`isolation-report.json`、`narrow-report.json`、`fresh-light-report.json` 与 `host-width-rule.json` 保留文本、尺寸、隔离及优先级证据。`narrow-light.png` 是冻结深浅主题切换过程得到的中间帧，不作为最终浅色视觉证据；最终浅色取全新实例。全部生产验证使用与当前源码一致的固定副本，没有在用户日常窗口注入样式或主动重载。

本轮未重跑完整原生套件，既有控制回执超时问题未在本任务中修改。私有 GUI／daemon 均已关闭，临时源码和配置已清理，仅保留取证材料；未提交、推送或切换主分支。

## Kiku Bar 的 session／tab 分组与纯状态列（2026-10-29）

按用户追加要求，组标题使用 `session.name · tab显示名`，只认可手动 `tab.name`；未命名的已知 tab 使用稳定 `Tab #<id>`，不使用自动 `tab.title`。本机 Tern 0.9.7 导出的 `TabInfo` 明确将 `name` 定义为用户命名、`title` 定义为聚焦窗格标题。session 名称缺失时使用可辨认的 `Session #<id>`。候选 label 不再额外拼 tab，detail 只保留真实工作状态，未知状态留空，右列缩至 64px。

分组用 host／session／tab 身份分桶，不以名称合并；停放项与未知归属独立。同组成员先按原 comparator 排序，再以组首成员排序各组，保证同组连续一次。组标题消歧避让真实标题；组内重复 label 的编号也避让原始及已分配 label。审查发现移除 tab 元信息后，`Same / Same / Same·#1` 会新产生候选重名；对应回归先失败，修复后通过，未修改 pane 身份或导航安全复核。

| 检查 | 实际结果 |
| --- | --- |
| 模型与导航 | `bar_validation.py` 97 checks、`bar_nav.py` 62 checks 通过；覆盖跨关注级别的组连续性、同名组、主机／session 边界、停放／未知归属、稳定未命名 tab、手动名称和编号碰撞 |
| 编译与语法 | `lib/bar_view.luau`、`lib/style.luau`、`tests/bar_code.luau` 编译通过；更新后的 `tests/bar_native.py` Python 语法通过 |
| 真实生产分组 | 未命名 tab 的自动标题从 `production-instance` 变为 `sleep 300`，组标题保持 `Main session · Tab #6`；两个手动同名 `Work tab` 分别成组；停放项只显示 `Parked`，不借用 `Stale tab` |
| 状态与尺寸 | GUI 实见 `working`／`idle`，detail 不带 session，宽 64px、字号 12px；viewport 宽 1200px 时 Kiku Bar 宽 800px，宽 750px 时收至 702px，标题与目录仍固定分行 |
| 原生过滤与导航 | 单独搜索组名 `Work tab` 为 0 项；搜索 `beta project` 只保留对应组并有原生 mark，Enter 聚焦原 pane 11；`alpha project` 在两个身份组中匹配，各保留一组 |
| 取消与副作用 | Esc 前后完整 tab／pane／焦点快照相等，仅排除持续增长的 `running.ms`；打开、搜索、确认及取消均未新增 pane |
| 其他 picker 隔离 | `Native comparison` 在加载／移除 Kiku sheet 前后均宽 540px，label 完整计算样式相同，picker 截图像素差为 0 |
| 只读审查 | 发现的 label 后缀碰撞已修复并复核闭环；其余分组身份、状态列及导航契约未发现新缺陷 |

定向原生烟测准备期间，对正在执行 `sleep 300` 的焦点窗格调用通用 `ready` 出现 20 秒超时；随后 `state` 正常返回该窗格仍为 busy。未重试该命令或修改宿主；后续以待验证的显式状态条件推进并完成上述行为验证，不将这次准备步骤描述为通过。首轮完整原生套件在无 detail 的原生 Git 行上因测试直接读取不存在的 `children` 触发 `KeyError`（现场 `/private/tmp/kiku-bar-native-yj14ucjj/`）；已改用既有 tree 遍历约定的可选 children，不为未知状态添加占位内容。

定向证据：`/private/tmp/kiku-tab-groups-uxe8ohgn/production-grouping-report.json`、`production-groups-wide.png`、`production-groups-narrow-filtered.png`、`production-{grouped,beta-filter,cross-group-filter}-tree.json`、`production-cancel-{before,after}.json`、`other-picker-isolation-report.json`。生产验证使用固定源码副本；未主动重载日常窗口或修改用户全局配置。

修正无 detail 行的测试适配后，与当前生产源码字节一致的固定副本执行 `tests/bar_native.py` 正常结束（35.18s），证据为 `/private/tmp/kiku-bar-native-p1_kcfq7/`。组标题／状态列、session 组名不可搜索、目录过滤与取消、跨 tab 导航、停放恢复后 pane／shell PID 保持，以及重复触发仅保留一个 picker 均通过。空候选场景仍由现有套件明确记录为未验证（`06-empty-unverified.json`：隔离窗口仍有多个可选工作窗格），不计入通过范围。

本轮私有 GUI／daemon 已关闭，私有控制目录已移除，临时源码包、SDK、配置与测试 Git 元数据已清理，截图／JSON／日志取证材料保留；未提交、推送或切换主分支。

### 组标题改为 tab 在前（2026-10-29，用户调整）

当前格式改为 `tab显示名 · session.name`；上一节 session 在前的截图与记录仅证明当时实现，不代表最新顺序。只交换显示字段，不改变身份分组、稳定 tab 编号、状态列、排序或导航；标题消歧回归同步改用 session 名中的 `·#1` 构造真实的生成后缀碰撞，保持覆盖有效。

- 模型 97 checks、导航 62 checks 通过，修改的 Luau 模型与回归编译通过。
- 私有真实 Tern 窗口分别确认 `Tab #6 · Main session` 与 `Work tab · Main session`；两次打开／Esc 取消均完成。本次未重跑完整原生套件。
- 证据：`/private/tmp/kiku-tab-order-aeuwzbcf/tab-first-report.json`、`unnamed-tab-first-tree.json`、`manual-tab-first-tree.json`。私有 GUI／daemon／控制目录及配置已清理，未主动重载日常窗口；未提交、推送或切换主分支。

## Worktree 在当前 tab 打开（2026-11-03）

在 Tern `0.9.10 (2ad447b)` 上验证。创建与打开已有 worktree 共用打开位置选择：默认新 tab；当前 tab 在操作开始时的来源 pane 右侧新增普通终端，不发送 `cd`、不重命名 tab、不结束原 pane 程序。已有绑定环境仍优先复用。创建流程在 `git worktree add` 前选择位置，取消不创建 Git 对象；创建成功后的打开失败保留 worktree。

关闭工作环境增加整个目标 tab 的 Git root／common-dir 归属检查，file／notebook 同时检查实际文件路径。混合工作树、非 Git、未知归属或确认期间变化均拒绝关闭，既有 busy／dirty／error／alert／session 锁定检查保留。

| 检查 | 实际结果 |
| --- | --- |
| `python3 tests/integration.py` | 84 项通过；包含创建模式、已绑定环境复用、跨 session、关闭保护、普通／危险移除及确认期间变化 |
| `python3 tests/integration.py --worktree-native` | 12 项通过；真实私有 GUI 中验证当前 tab 右分屏、后台进程 PID 存活、来源 pane／tab 名保留、已有环境优先、默认新 tab、创建与打开取消、焦点变化后仍使用原来源、混合／非 Git tab 拒绝、确认期间身份变化拒绝、纯工作树 tab 确认关闭、来源实际移走／关闭后拒绝且不回退 |
| `python3 tests/integration.py --dependencies-only` | 6 项通过；隔离 launch PATH 与 login-shell PATH，验证真实缺失依赖及恢复路径 |
| Luau 编译 | `window.luau`、`lib/manager.luau`、`tests/helpers.luau` 通过；最后的焦点修正后再次编译 `window.luau` 通过 |
| 原生路径探针 | file 与 notebook 打开 A 工作树内指向 B 的文件 symlink，`pane.path`、cwd、read path 均为 B 的实际路径；关闭 A 不提供确认，不误关 B |
| 只读审查 | 契约与安全审查发现的问题已修正；最终移除 session switch 的增量安全审查无新问题，跨 session 显式 pane ID 校验保持有效 |

真实截图已查看：来源终端留在左侧，新 worktree 普通终端位于右侧并聚焦，手动名称 `native-create-source` 保持不变。

验证期间发现并修复：只读关闭检查曾无条件 `sessions:switch`，同一 session 下也会使拒绝关闭后的焦点跳到首个 tab。移除两次不必要切换，并保留“拒绝后仍聚焦原 pane”的回归。完整回归还覆盖跨 session 关闭，未因移除切换弱化身份检查。

测试适配未修改产品行为或降低安全断言：

- 等待异步 Git 归属检查完成、关闭确认实际出现后，再注入 busy 竞争条件；否则测试注入发生在初检阶段，不能证明二次确认检查。
- 来源移动场景先建立真实分屏，并断言 tab ID 已变化；单 pane tab 的 `move_to_new_tab` 不构成实际移动。
- `TabInfo.id` 从 SDK 查询，不假定控制通道 `state.tabs` 含 id；Lua 插入 Unicode 字符串保留 UTF-8，双返回值显式只取首值。
- 删除依赖 toast 裁剪文案的断言，改查 worktree／分支保留且未创建替代环境。缺失依赖夹具同时隔离 login-shell PATH，避免把宿主已安装程序误当缺失。

中间原生轮次出现过 `plugins run`／`carly close` 的既有 20 秒控制回执超时，不计通过，也未提高 timeout 或宣称修复宿主。最终稳定回归通过真实后台进程 PID 验证来源程序存活；前台 `sleep` 场景曾验证分屏后仍运行，但该中间轮次随后控制超时，不能作为完整套件通过。

证据根目录均位于 `/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/`：

- `tern-kiku-test-j0szqjkn/`：84 项完整回归。
- `tern-kiku-test-ml04uzmy/worktree-native-report.json`：12 项原生回归；截图在 `target/shots/tern/live/worktree-current-tab.png`、`worktree-created-current-tab.png`。
- `tern-kiku-test-erwlznvm/`：6 项依赖回归。
- `tern-kiku-test-6v1t4grj/native-path-report.json`：file／notebook symlink 路径探针。

各轮私有 GUI／daemon／serve 已由夹具关闭，原生控制目录已移除；一次性路径探针脚本与临时导出 SDK 已清理，测试证据保留。未主动重载日常窗口、修改用户全局配置、提交、推送或切换主分支。

## Kiku Bar 项目名（2026-11-03）

在 Tern `0.9.10 (2ad447b)` 上验证。Kiku Bar 第二行在当前目录后追加项目名；linked worktree 通过其 `.git` 文件解析主工作树目录名，主工作树不重复，非 Git 与解析失败时省略。

| 检查 | 实际结果 |
| --- | --- |
| `python3 tests/bar_validation.py --luau /opt/homebrew/bin/luau` | 104 checks 通过；项目名位于目录之后、同名去重、位于 `parked` 之前、远程窗格不继承本机项目名、目录与分支图标不变 |
| `python3 tests/bar_nav.py --luau /opt/homebrew/bin/luau` | 69 checks 通过；linked worktree、相对 `gitdir` 归一化、主工作树去重、非 Git 省略、子模块取自身 root |
| `python3 tests/code_validation.py --luau /opt/homebrew/bin/luau` | 51 场景、383 checks 通过 |
| `python3 tests/agents_validation.py --luau /opt/homebrew/bin/luau` | 133 checks 通过 |
| 原生私有 GUI | linked worktree 子目录显示 `src  probe-branch · src · instance`；主工作树显示 `instance  master · instance`（仅一份）；主工作树子目录显示 `sub  master · sub · instance` |

原生探针在真实 Git 仓库中创建 linked worktree，经私有 Tern GUI 打开 Kiku Bar 并读取原生 picker 树；`cx.git:repo` 对 linked worktree 返回其自身 root，项目名由 `<main>/.git/worktrees/<name>` 解析为主工作树目录名。证据：`/private/tmp/kiku-project-native-nru8axho/project-name-report.json`。

未验证：远程窗格与 bare 仓库按范围省略项目名，仅由代码级测试覆盖；未新增 Git 子进程，解析复用既有 `cx.git:repo` 回调与同步 `tern.fs`，300 ms 打开上限未改变。一次性探针脚本已清理，私有 GUI／daemon 与控制目录已由夹具关闭。

## 移除激活 pane 自定义描边（2026-11-04）

用户要求去掉插件给激活 panel 绘制的自定义边框，改用 Tern 原生样式。已删除 `lib/style.luau` 的 `M.activeBlock` 与 `window.luau` 中的 `tern.css("active-block", …)` 注册；tiled／PiP 的 2px `--accent` 圆角描边、内发光、float／studio 的 4px 内边距对齐以及隐藏原生顶部渐变线的规则一并移除。

在 Tern `0.9.10 (2ad447b)` 的私有 GUI 上验证：

| 检查 | 实际结果 |
| --- | --- |
| `tern ctl css`（插件加载后） | 仅新增 `plugin:local:kiku:kiku-bar`；无 `plugin:local:kiku:active-block`，`active_block_present` 为 false |
| 同实例丢弃唯一插件 sheet 前后截图 | 2996×3300 截图整图像素差为 0，pane 四边 16px 区域像素差为 0 |
| 同状态连拍基线 | 2996×3286 与 2996×3300 各连拍两张，整图差异均为 0；窗口在首次截图后高度从 1643 变为 1650 CSS px，只取同尺寸截图比较 |
| `python3 tests/code_validation.py --luau …` | exit 0，51 场景通过 |
| `python3 tests/bar_validation.py --luau …` | 104 checks 通过 |
| `python3 tests/agents_validation.py --luau …` | 133 checks 通过 |
| `luau-analyze lib/style.luau window.luau` | 通过；仅保留 `tool_identity.luau`、`bar.luau` 与 `window.luau:768` 的既有告警 |

证据：`/private/tmp/kiku-outline-removal-26pdp0x5/probe-report.json`（插件 sheet 列表与激活 pane dump）、`/private/tmp/kiku-outline-noise-dtr_zpsr/noise-report.json` 及两目录 `instance/target/shots/tern/live/` 下的截图与布局 JSON。

边界：插件已不含任何 pane 级 CSS 规则，因此未在 PiP、zoom、float／studio 状态逐一截图；未验证 Linux 或其他 Tern 版本。私有 GUI／daemon 已由夹具关闭并恢复原前台应用；未主动重载日常窗口、修改全局配置、提交、推送或切换主分支。

## worktree 默认目录扁平命名（2026-11-04）

在 Tern `0.9.12 (e498b49)` 上验证。默认目录改为 `<worktreesPath>/<项目名>-<扁平名称>`；其他自动候选只拼 `<扁平名称>`；分支名中的 `/` 在目录名里转为 `-`；自动候选撞名追加 `-2` 起序号；超过 240 字节按 UTF-8 边界截断并追加 8 位稳定哈希。

| 检查 | 实际结果 |
| --- | --- |
| `python3 tests/integration.py` | exit 0，85 项 PASS；含 `Luau Git and worktree manager helpers in native runtime`、`shortcut, invalid-name retry, nested name, centralized default…`、`linked worktree source HEAD and parent candidates`、`occupied automatic candidate advances to -2 in the picker`、`worktreesPath config replaces the centralized default directory` |
| 实际创建目录（headless Tern） | `home/.tern-kiku/worktrees/项目 with spaces-feature-login-test`（分支 `feature/login test` 扁平为 `feature-login-test`）；同级 `home/.tern-kiku/worktrees/child` 为兄弟候选，不带项目前缀；`home/trees/项目 with spaces-configured-worktrees` 使用配置的 `worktreesPath`；预先占用 `项目 with spaces-suffix-probe` 后，创建实际落在 `项目 with spaces-suffix-probe-2`，原目录 `keep.txt` 保留 |
| `python3 tests/integration.py --worktree-native` | 12 项原生 PASS；私有 GUI 实际创建 `项目 with spaces-native-default-new-tab` 与 `项目 with spaces-native-create-current`，均为单层 `<项目名>-<名称>` |
| `python3 tests/code_validation.py --luau …` | exit 0，51 场景通过 |
| `luau-analyze lib/worktree.luau window.luau` | 通过，无新增告警 |
| 目标断言 | 扁平化、兄弟候选无前缀、项目名取主工作树、bare 去 `.git`、`-2` 递增、240 字节截断稳定性和 UTF-8 边界均由 `tests/helpers.luau` 覆盖 |

证据：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-6z3xqrpu/`（85 项与创建目录）、`…/tern-kiku-test-j0veil9w/worktree-native-report.json`（12 项原生）及同目录 `worktrees/`。

边界：手动“其他目录”撞名仍按既有逻辑报错，不静默改名；未迁移任何旧工作树；未验证 Linux、Windows 或超长项目名与分支名的真实文件系统边界。私有 GUI／daemon 已由夹具关闭；未主动重载日常窗口、修改全局配置、提交、推送或切换主分支。

## 失效登记清理与移除动作改名（2026-11-11）

用户报告“删除 worktree 时，如果 worktree 关联的目录不存在了，会删除失败”。此前移除入口以“登记已失效”一律拒绝。现在：

- 管理动作对 `prunable` 且目标路径不存在的登记显示 **清理失效登记**；审查只校验注册行、来源仓库、嵌套关系与 refs 快照，确认后执行一次 `git worktree remove -- <path>`（不带 `--force`），只删除 Git 登记、保留分支，不删除任何文件或目录。
- 用户可见动作改名为 **移除** 与 **强制移除**；确认文案同步。**强制移除** 的文字使用主题危险色 `--bad`；独立 `plugin:local:kiku:picker-danger` sheet 以 picker placeholder 前缀和第 4 项定位。
- 主工作树、锁定、bare、目录仍存在、来源／嵌套／refs 无法确认时继续拒绝；不自动清理其他失效登记。

在 Tern `0.9.16 (41a10a5)` 上验证：

| 检查 | 实际结果 |
| --- | --- |
| `python3 tests/integration.py` | 85 项 PASS；含 `confirmed cleanup removes only the missing checkout registration and keeps its branch`（目录被删除）与 `cleanup removes only a moved checkout registration, preserving files and branches`（目录被移走）；改名后的 `移除`／`强制移除` 也出现在未完成 Git 操作拒绝场景 |
| `python3 tests/integration.py --worktree-native` | 12 项原生 PASS |
| `python3 tests/code_validation.py --luau /opt/homebrew/bin/luau` | exit 0，51 场景通过 |
| `python3 tests/bar_validation.py --luau …` | 104 checks 通过 |
| `python3 tests/agents_validation.py --luau …` | 133 checks 通过 |
| `luau-analyze window.luau lib/removal.luau tests/helpers.luau` | 通过；仅保留既有 lint 告警 |
| 私有原生实例（`tern serve --control`） | `plugin:local:kiku:picker-danger` 已注册；动作列表第 4 项 `强制移除` 的计算颜色为 `rgb(170, 85, 85)`（light 主题 `--bad`），选中该项时保持不变；worktree 列表与创建模式 picker 的 label 颜色未变化 |

证据：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-jcpgrqrf/report.json`（85 项）、`…/tern-kiku-test-8v36fgte/`（12 项原生）、`…/T/kiku-color-x3xvzlzs/`（原生 picker 颜色探针）。

边界：着色依赖动作顺序（强制移除固定为第 4 项），动作增删需同步 `picker-danger`；Tern 0.9.16 已支持该选择器，旧版若不接受只丢失这条着色。未验证 Linux 或其他 Tern 版本；未提交、推送或切换分支。

## 插件清单图标（2026-11-11）

`plugin.toml` 增加顶层 `icon = "sparkle"`。Tern 0.9.16 的清单已支持该字段（缺省或未知名字回退 `puzzle`，不报错）；`sparkle` 是 Tern 自带的助手／灵动图标，贴合 Kiku 助手的克制优雅气质。验证：隔离 `TERN_CONFIG_DIR` 下通过 `kiku.path` 链接本仓库，`tern plugin list --json` 返回 `"icon": "sparkle"`、`"status": "ready"`、`"problems": []`。

边界：未截图验证 Preferences／插件列表中的实际渲染；未验证 Linux 或更早 Tern 版本（更早版本把未知顶层字段视为清单错误，需确认宿主版本支持后再升级插件）。未提交、推送或切换分支。

### picker 图标（同日补充）

`plugin.toml` 的 `icon` 只进入宿主 catalog，不改变插件 `cx:pick` 的默认图标（隔离实例首次截图仍显示旧的 worktree 图标）。因此 window 的 `pick`/`prompt` helper 以 `sparkle`／`pen` 作为头部与未指定项的兜底，每个操作行再按语义单独设置：

- 创建：新分支 `plus`、已有分支 `branch`、Detached `commit`；目录候选 `folder`、其他目录 `folder-plus`；本地/远程分支 `branch`／`globe`；HEAD `commit`。
- 管理：打开／切换 `open`、关闭工作环境 `x`、移除 `trash`、强制移除 `shield-alert`、清理失效登记 `trash`；worktree 列表按 `branch`／`commit`／`box`／`folder` 区分。
- 确认与预览：取消 `x`、查看 `eye`、确认关闭 `x-circle`、确认移除 `trash`、强制确认 `shield-alert`、路径输入 `folder`、风险项 `warn`、未发现风险 `check`。
- 位置：新标签页 `tabs-h`、当前标签页 `columns`。

原生截图证据：创建模式 picker 显示 `plus`／`branch`／`commit`（`…/T/kiku-icons-ejckpvdj/shots/serve/kiku-create-icons.png`）；管理动作 picker 显示 `open`／`x`／`trash`／`shield-alert`，强制移除文字为危险色（`…/T/kiku-icons-ejckpvdj/shots/serve/kiku-action-icons.png`）。

回归：`python3 tests/integration.py` 85 项 PASS（`…/T/tern-kiku-test-uo_svyeq/report.json`）；`python3 tests/integration.py --worktree-native` 12 项 PASS（`…/T/tern-kiku-test-_o4wc52n/worktree-native-report.json`）。

## lazygit 继承交互登录 PATH（2026-11-11）

用户报告打开 lazygit 后环境变量缺失，lazygit 的外部合并工具找不到 nvim。根因：lazygit 由 `Launch.command` 启动；旧实现只在 git／lazygit 无法从进程 `PATH` 解析时才读取登录 `PATH`，且使用非交互 `$SHELL -l -c`，`.zshrc` 追加的目录不会进入 lazygit 的 `PATH`。

修复：`executables` 每次依赖检查都读取**交互登录 shell** 的 `PATH`（`$SHELL -ilc`，fish 使用 `string join : $PATH`），即使工具已解析也并入 `pathEnv`（交互 `PATH` 在前 + 进程 `PATH`）；lazygit 启动命令保持 `env PATH=<bridge>:<pathEnv> lazygit`，bridge 仍前置。

| 检查 | 实际结果 |
| --- | --- |
| `zsh -lc` / `zsh -ilc` 对比 | 交互登录路径额外包含 `/Users/joson/.cmux/bin`、`~/.bun/bin`、Android SDK 等 `.zshrc` 路径 |
| 真实 lazygit 进程（`ps eww`） | `PATH=/tmp/tern-kiku-git-…:/Users/joson/.local/bin:/Users/joson/.cmux/bin:…`、`EDITOR=nvim`、`SHELL=/bin/zsh`；bridge 前置且交互路径存在 |
| `python3 tests/code_validation.py --luau …` | exit 0；新增 `lazygit_gets_login_path_when_resolved`（7 checks），52 场景通过 |
| `python3 tests/integration.py` | 85 项 PASS（`…/tern-kiku-test-l9uguft0/report.json`） |
| `python3 tests/integration.py --worktree-native` | 12 项 PASS（`…/tern-kiku-test-uqrn89f0/worktree-native-report.json`） |

证据：`…/T/kiku-lazyenv-v1lyrpq6/`。

边界：不改 `.zshrc`、不自动安装程序；交互 shell 超时（3s）或不可用时退回进程 `PATH`；未验证 fish／Linux 实际环境。

## nvim block（2026-11-11）

用户要求基于当前目录打开 nvim，形式为标签页内的 tiled 编辑窗格，而不是工具浮窗。Tern 0.9.16 无 nvim block kind，实现为 `Launch.command` 启动 nvim 的 terminal-surface pane。

| 检查 | 实际结果 |
| --- | --- |
| `python3 tests/code_validation.py --luau /opt/homebrew/bin/luau` | exit 0，58 场景通过；新增 6 个 nvim 场景（tiled 打开与 tab+cwd 复用、重载后复用与失效记录清理、pane_closed 清理与 window_start 剪枝、依赖缺失、对象变化拒绝、cwd 未知不猜测） |
| `python3 tests/integration.py` | 85 项 PASS（`…/tern-kiku-test-wbtkoj90/report.json`） |
| `python3 tests/agents_validation.py --luau /opt/homebrew/bin/luau` | 134 checks；侧栏动作列表包含“打开 nvim” |
| 真实 Tern 0.9.16（私有 serve + fixtures） | 右侧分屏创建 pane 6（kind=agent），焦点移到该 pane；再次执行命令复用 pane 6，不新建（`…/T/kiku-nvim2-zm4pqal1/report.json`） |
| 原生命令退出 | 独立探针 `exec /bin/sleep 0.4`：约 0.5s 后 Tern 自动关闭该 pane，无需插件介入（证据 `…/T/kiku-exit-eo_ikz7c/`） |
| 启动目录 | 用户 nvim 配置在无参数启动时执行 `nvim_set_current_dir(~/Workspace)`；插件传入目录参数后，真实 nvim 进程 cwd 与 `argv(0)` 均为来源 pane 的 repo 目录（`…/T/kiku-nvimcwd3-sg0dhumu` 探针输出） |
| nvim `:q` 后 | Tern 在 173 ms 内原生关闭 pane 6；插件通过 `pane_closed` 清理记录，`kv.json` 的 `nvim.panes` 清空。全程无插件 timer |
| 截图 | `…/T/kiku-nvim-f92z1tmx/shots/serve/kiku-nvim-opened.png` 显示左侧 shell 分屏、右侧 LazyVim 首页 |

证据目录 `…/T/kiku-nvim-f92z1tmx/`（report.json、serve.log、截图）。

实现事实：`Launch.command` 启动的 pane 在 `PaneInfo.program` 中报告 `exec`，不是 `nvim`，因此记录校验使用 pane ID + terminal/agent kind + 启动目录。Tern 原生在命令退出后关闭该 pane，插件不注册 timer、不轮询、不主动关闭；`pane_closed` 立即清理记录。

## 强制移除冲突与未完成 Git 操作（2026-11-13）

用户明确要求强制入口可以删除卡在 cherry-pick 冲突中的工作树。共享审查现在识别 `M` 索引项及其非零 stage，并收集目标 private Git 目录与根引用中的操作标记；普通移除继续拒绝，强制入口先披露冲突及将丢弃的操作恢复数据，再沿用完整路径输入、外部使用确认和最终快照复查。操作标记也纳入确认基线，不自动 abort／continue。

在 macOS arm64、Tern `0.9.18 (6f1fa0f)`、Git `2.54.0 (Apple Git-157)` 上验证：

| 检查 | 实际结果 |
| --- | --- |
| `PYTHONDONTWRITEBYTECODE=1 python3 tests/integration.py` | exit 0，87 项 PASS；包含既有创建、管理、普通／强制移除保护及新增操作恢复数据场景 |
| 真实 detached cherry-pick `DU` 冲突 | 普通移除拒绝；强制风险页展示 `CHERRY_PICK_HEAD`、冲突文件及无保护 Detached 提交；取消保留文件、索引、refs 和恢复状态；完整授权后仅删除目标目录及 private Git 登记，保留分支和其他工作树 |
| 文件状态干净但仍有 merge／autostash | 普通移除拒绝；强制预览披露 `MERGE_AUTOSTASH`；取消保留恢复指针，完整授权后允许丢弃该 private Git 状态，其他工作树的进行中操作保持不变 |
| 最终确认期间新增 pending autostash | 普通及强制入口均停止；保留新状态及其恢复指针，不自动重试 |
| 原生风险页截图 | 已查看 `dangerous-removal-cherry-pick-conflict.png` 与 `dangerous-removal-pending-autostash.png`；恢复数据风险位于文件风险之前，默认选择取消，冲突单独标注 |
| `luau-analyze lib/removal.luau window.luau` | exit 0；另有未修改位置的 lint 告警：`lib/tool_identity.luau:100`、`lib/bar.luau:95`、`window.luau:922` |

证据：`/private/var/folders/wh/t3q86s6918nfqd3r15m8_f6w0000gq/T/tern-kiku-test-lmacgt9g/report.json`；截图位于同目录 `shots/serve/`。

边界：新增真实场景覆盖 cherry-pick 冲突与 merge／autostash；rebase、revert、sequencer 和 bisect 复用相同标记审查，但未逐一实机执行。未验证 Linux。隔离实例已由夹具关闭；未重载日常窗口、删除用户实际工作树、提交、推送或切换分支。
