# T06 跨标签页侧栏宽度对齐

Status: resolved
Blocked by: none
Type: task

用户要求不同标签页的侧栏宽度保持一致。已确认策略：**切换时校正偏差**——切到某个标签页时，若该侧栏比例偏离参照值超过阈值，就校正一次；新建时仍按既有 `columns` 经验宽度，用户拖动仍可生效，但下次切回会被拉回。

## 已核验事实

- Tern 0.9.5 没有设置窗格宽度的 API，也没有窗格 resize 事件。
- `cx.session:layout(tab).root` 给出 `split`、`ratio` 与左右子树；侧栏在 `[1]` 分支、`split == "right"` 时，`ratio` 就是侧栏占比。
- 同一窗口内 `ratio` 与像素宽严格线性：实测 width ≈ ratio × 1268（0.121→153.75px、0.197→249.83px、0.267→339.06px、0.134→169.53px）。
- `resize(pane, "right", +10)` 使比例增加约 0.0757，即约 132 列对应比例 1。

## 实现

- `lib/agent_view.luau`：`WIDTH_TOLERANCE = 0.004`、`WIDTH_CELLS_PER_RATIO = 132`、`widthNeedsAlign`、`widthCells`、`widthSlope` 纯函数。
- `lib/agents.luau`：`sidebarRatio` 只接受“侧栏位于左分支且 `split == "right"`”的布局，其余结构（被移动、浮动、缩放、非左右分屏）不做猜测；`alignWidth` 在 `focus` 事件里同步执行，最多 3 次迭代，用实测斜率修正步长。
- 参照比例：首次由“创建侧栏后 220 ms 的稳定值”记录，避免取到 `applyWidth` 收缩过程中的过渡宽度；此后固定，不随切换漂移。

## 验收

- 断言：`tests/agent_validation.py` 103 条（含纯函数 10 条）、`tests/agents_validation.py` 61 条（含 6 条 alignWidth 行为）。
- 隔离真实 Tern：两个标签页初始比例 0.1040 / 0.1108，切换后收敛到 0.1040 / 0.1029（差 0.0011）；把 A 拖到 0.2760 后切走再切回，0.35 s 内回到 0.1055，与 B 的 0.1029 相差 0.0026。
- 未改动用户布局的其他部分，侧栏被移动或非左右分屏时不做任何调整。

## Result

提交：`见随附的 feat(agents) 提交`

- 校正只改变侧栏所在分隔线，并在切换的同一回调内完成，不引入额外等待。
- 已知边界：Tern 在窗口整体缩放时保持比例而非绝对列数，因此“一致”指比例一致；像素级完全一致取决于窗口宽度与分隔线取整，实测残差通常在 0–4 px。
- 未验证：多显示器不同缩放比例、远程 host 的布局。
