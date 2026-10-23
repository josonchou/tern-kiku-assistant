# T03 弱化 Agent 侧栏自身激活描边

Status: resolved
Blocked by: none
Type: task

规范：[../spec.md](../spec.md) 的 U5。

## 目标

只改 `lib/style.luau`，并允许为验证写独立的隔离探针脚本（不得留在仓库）。

## 必须实现

1. 默认**不显示** Agent 侧栏自身的强主题色整圈激活描边；其他内容 block 保持现有 2px accent 描边。
2. 侧栏获得键盘焦点时，用局部、低对比度的弱标记提示（例如侧栏内部边缘/标题区域），不能与内容 block 的强激活态相同。
3. 区分"侧栏拥有键盘焦点"与"条目被选中"；不改变既有悬浮、选中、状态提示语义。
4. 不得假定 `:has`、父级 `data-*` 或任何浏览器通用 DOM 能力可用。先在本机隔离 Tern 实例证明选择器的作用范围，再落地。

## 硬约束与回退

`lib/style.luau` 的激活框目前是全局 `.tn-stage .tn-pane.on:not(.pip)::after`。若实测无法用 CSS 仅按 pane 身份排除侧栏，**不得**伪造或全局关闭描边；改为在 Result 记录实测证据，并实现最小可行替代（例如仅在侧栏内容区提供弱焦点标记，同时明确说明强外框未能按要求隐藏），交由主线程决定是否需要上游方案。

## 验收

- 隔离 Tern 0.9.5 实例（私有 `TERN_CONFIG_DIR`／daemon／control socket／临时目录）实测：侧栏聚焦、内容 block 聚焦、两者失焦三种情况下的实际描边与弱标记；浅色与深色主题各一次。
- 证明未影响非侧栏 block 的描边。
- `luau-analyze` 无错误；若改 CSS 字符串，用 `tern ctl css` 热替换复验同一窗口。
- Result 附证据路径与截图路径，说明未验证项。

## Result

提交：`099746c`

- 已实现可交付部分：侧栏聚焦时在 Block 表面加 1px `--fg` 16% 内嵌顶线，不占布局；注释记录限制。
- **未达成**：规范要求默认隐藏父级 2px accent 强描边。实测 `section.tn-pane` 无身份属性、CSS 不支持 `:has`、无祖先选择器；`z-index` 覆盖无效且破坏层级。强外框保留，需要上游提供可选择的 pane 标识。
- 证据：`.scratch/agent-sidebar-actions/evidence/u5-*.png`、`u5-pane-dom.json`。
