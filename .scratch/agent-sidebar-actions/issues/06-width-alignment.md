# T06 跨标签页侧栏宽度对齐

Status: resolved
Blocked by: none
Type: task

用户要求不同标签页的侧栏宽度保持一致。第一版只做“切换时校正”，用户实测仍不统一后改为：**启用即统一 + 每 2 秒纠偏 + 切标签页校正 + 命令重设基准**，并且不再限定“顶层左右分屏”，改为递归定位任意层级。随后用户再次明确：**拖动不要拽回，所有宽度以最后一次拖动为准**——活动标签页的比例变化被采纳为新基准，其余标签页跟随，被拖动的页保持不动。

## 已核验事实

- Tern 0.9.5 没有设置窗格宽度的 API，也没有窗格 resize 事件。
- `cx.session:layout(tab).root` 给出 `split`、`ratio` 与左右子树；侧栏在 `[1]` 分支、`split == "right"` 时，`ratio` 就是侧栏占比。
- 同一窗口内 `ratio` 与像素宽严格线性：实测 width ≈ ratio × 1268（0.121→153.75px、0.197→249.83px、0.267→339.06px、0.134→169.53px）。
- `resize(pane, "right", +10)` 使比例增加约 0.0757，即约 132 列对应比例 1。

## 实现

- `lib/agent_view.luau`：`WIDTH_TOLERANCE = 0.004`、`WIDTH_CELLS_PER_RATIO = 132`、`widthNeedsAlign`、`widthCells`、`widthSlope` 纯函数。
- `lib/agents.luau`：`locateSidebar` 递归遍历布局树，累计侧栏占整窗的绝对比例并记录父分隔线侧向（支持嵌套、上下分屏、侧栏在右分支），浮动窗格不处理；`alignTab` 按实测斜率迭代最多 3 次；`alignAllWidths` 遍历所有标签页（含其他 session）并可直接作用于非活动标签页；`alignFocusedWidth` 挂在 `focus` 事件；`tick` 每 2 秒对齐一次；命令 `align_sidebar_widths` 以当前页为基准立即重设。
- 参照比例：首次由“创建侧栏后 220 ms 的稳定值”记录，避免取到 `applyWidth` 收缩过程中的过渡宽度；此后固定，不随切换漂移。

## 验收

- 断言：`tests/agent_validation.py` 103 条（含纯函数 10 条）、`tests/agents_validation.py` 64 条（含宽度对齐行为）。
- 隔离真实 Tern 三标签页：统一后 0.57263 / 0.57223 / 0.57243；把活动页拖到 0.6106 后，其余两页跟随到 0.6106，**三页差值 0**，连续三个周期稳定；第二次拖动以最后一次为准；非活动页 `resize` 直接生效。
- 亚列步长实测有效（0.5 列 → Δratio 0.0032），故 `widthCells` 返回浮点、容忍度 0.0015。
- 断言：`agent_validation` 101 条、`agents_validation` 68 条。

## Result

提交：`见随附的 feat(agents) 提交`

- 校正只改变侧栏所在分隔线，并在切换的同一回调内完成，不引入额外等待。
- 精度边界：`resize` 支持小数列，实测可做到三页差值为 0；窗口整体缩放仍保持比例而非绝对列数。
- 生效条件：逻辑位于窗口半部 `lib/agents.luau`，仅 `tern plugin reload` 不保证重载窗口半部，需 `touch window.luau`。
- 未验证：多显示器不同缩放比例、远程 host 的布局。
