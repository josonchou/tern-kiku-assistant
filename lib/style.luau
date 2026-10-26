-- 父级 .tn-pane::after 强描边无法仅用插件 CSS 按 pane 身份排除：pane
-- 没有身份属性、不支持 :has，且 CSS 没有祖先选择器；故保留强外框，
-- 仅在侧栏内部提供弱焦点标记。
-- Installed as a global sheet so every window draws the same active-block
-- outline; the accent token follows the user's current light or dark theme.
local M = {}

M.activeBlock = [[
.tn-stage .tn-pane.multi:is(.on, .was):not(.headed) .tn-body::before,
.tn-stage .tn-pane.headed.multi:is(.on, .was) .tn-head::before {
    display: none;
}
.tn-stage .tn-pane:not(.pip)::after {
    content: "";
    position: absolute;
    inset: 0;
    z-index: 80;
    border-radius: 12px;
    pointer-events: none;
    opacity: 0;
    transition: opacity 0.18s var(--ease);
    box-shadow:
        inset 0 0 0 2px rgb(from var(--accent) r g b/78%),
        inset 0 0 18px -7px rgb(from var(--accent) r g b/55%);
}
.tn-stage .tn-pane.on:not(.pip)::after {
    opacity: 1;
}
html.lay-float .tn-stage .tn-pane:not(.pip)::after,
html.lay-studio .tn-stage .tn-pane:not(.pip)::after {
    inset: 4px;
}
.tn-stage .tn-pane.pip.on::after {
    content: "";
    position: absolute;
    inset: 0;
    z-index: 80;
    border-radius: inherit;
    pointer-events: none;
    box-shadow:
        inset 0 0 0 2px rgb(from var(--accent) r g b/78%),
        inset 0 1px 0 var(--glass-hi);
}
]]

-- The Agent sidebar renders a session tree in a flat list; list items keep
-- their icon slot at the row edge, so child panes indent through CSS instead.
-- 视觉沿用 Tern 自己的列表词汇：分组是一条 1px 竖轨下的缩进列，窗格行用悬停
-- 底色与 2px accent 内条表示选中，状态只留一个色点，标题用界面字体、路径用等宽。
M.agentSidebar = [[
.sf-main[data-surface="plugin.kiku.agents"] {
    --sf-block-gap: 2px;
    padding: 2px 8px 4px;
}
/* Group heads: a quiet section title, count right-aligned. */
.sf-row[data-role="kiku.group"] {
    gap: 5px;
    min-height: 24px;
    margin-top: 10px;
    padding: 0 6px;
    border-radius: 6px;
    color: var(--t2);
    font-family: var(--sans);
    font-size: 11px;
    font-weight: 600;
    letter-spacing: 0.02em;
}
.sf-main > .sf-row[data-role="kiku.group"]:first-child,
.sf-main > .sf-col[data-role="kiku.body"]:first-child > .sf-row[data-role="kiku.group"]:first-child {
    margin-top: 0;
}
.sf-row[data-role="kiku.group"]:hover {
    background-color: var(--l1);
    color: var(--t1);
}
/* Only multiple hosts add a host head; it reads weaker than a session head. */
.sf-row[data-role="kiku.group"][data-tone] {
    min-height: 20px;
    color: var(--t3);
    font-size: 10.5px;
    letter-spacing: 0.04em;
}
.sf-row[data-role="kiku.group"] .sf-icon {
    flex: none;
    width: 12px;
    height: 12px;
    color: var(--t4);
    transition: transform 0.2s var(--out);
}
.sf-row[data-role="kiku.group"] .sf-icon .ico {
    width: 10px;
    height: 10px;
}
.sf-icon[data-role="kiku.chev"] {
    transform: rotate(90deg);
}
.sf-text[data-role="kiku.glabel"] {
    min-width: 0;
}
.sf-text[data-role="kiku.count"] {
    flex: none;
    color: var(--t4);
    font-variant-numeric: tabular-nums;
    font-weight: 500;
}
/* The group body: indent plus a hairline rail, as Tern's own sections. */
.sf-col[data-role="kiku.body"] {
    gap: 1px;
    margin: 1px 0 0 10px;
    padding: 1px 0 1px 8px;
    /* 拉伸忽略外边距，不减去缩进就会伸出右侧边界。 */
    width: calc(100% - 10px);
    box-shadow: inset 1px 0 0 var(--l2);
}
.sf-col[data-role="kiku.pane"] {
    position: relative;
    gap: 1px;
    padding: 2px 6px;
    border-radius: 6px;
    transition: background-color 0.12s var(--ease), box-shadow 0.12s var(--ease);
}
.sf-col[data-role="kiku.pane"]:hover {
    background-color: var(--l1);
}
.sf-col[data-role="kiku.pane"][data-tone="accent"] {
    background-color: rgb(from var(--accent) r g b/12%);
    box-shadow: inset 2px 0 0 var(--accent);
}
.sf-row[data-role="kiku.head"] {
    gap: 6px;
    min-height: 17px;
    /* Fixed slot for the close control, so the status never shifts. */
    padding: 0 20px 0 0;
}
.sf-col[data-role="kiku.pane"] .sf-icon {
    color: var(--t4);
}
.sf-col[data-role="kiku.pane"][data-tone="accent"] .sf-icon {
    color: var(--accent-ink);
}
/* Title: interface type; staleness only dims it, never recolors it. */
.sf-text[data-role^="kiku.heat"] {
    font-family: var(--sans);
    font-size: 12.5px;
    font-weight: 500;
    letter-spacing: -0.003em;
    color: var(--t1);
}
.sf-text[data-role="kiku.heat.recent"] {
    font-weight: 600;
}
.sf-text[data-role="kiku.heat.dim"] {
    color: var(--t3);
}
.sf-text[data-role="kiku.heat.faint"] {
    color: var(--t4);
}
/* Status: one dot plus a small label, colored by state. */
.sf-text[data-role^="kiku.status"] {
    font-family: var(--sans);
    font-size: 10.5px;
    font-weight: 500;
    letter-spacing: -0.003em;
    font-variant-numeric: tabular-nums;
    color: var(--t3);
}
.sf-text[data-role^="kiku.status"]::before {
    content: "";
    display: inline-block;
    width: 5px;
    height: 5px;
    margin-right: 5px;
    border-radius: 50%;
    vertical-align: middle;
    background: currentColor;
    opacity: 0.85;
}
.sf-text[data-role="kiku.status-waiting_input"] {
    color: var(--warn);
}
.sf-text[data-role="kiku.status-working"] {
    color: var(--live);
}
/* Working rows pulse their own glyph: no second dot needed. */
.sf-text[data-role="kiku.status-working"]::before {
    display: none;
}
.sf-text[data-role="kiku.status-done"] {
    color: var(--ok);
}
.sf-text[data-role="kiku.status-exited"] {
    color: var(--t4);
}
/* Meta line: worktree or branch left, model right, both in mono. */
.sf-row[data-role="kiku.meta"] {
    gap: 8px;
    min-height: 15px;
    padding: 0 20px 0 22px;
}
.sf-text[data-role="kiku.branch"],
.sf-text[data-role="kiku.model"] {
    font-family: var(--mono);
    font-size: 10.5px;
    color: var(--t3);
    font-variant-numeric: tabular-nums;
}
.sf-text[data-role="kiku.model"] {
    flex: none;
    color: var(--t4);
}
/* 关闭控件：独立行绝对定位回标题行右侧；十字用两条 9×1.5px 线绘制，
   悬停或选中时整块淡入，未激活时既不可见也不可点（不会只剩空槽）。 */
.sf-row[data-role="kiku.close"] {
    position: absolute;
    top: 2px;
    right: 3px;
    width: 16px;
    height: 16px;
    border-radius: 5px;
    color: var(--t2);
    opacity: 0;
    pointer-events: none;
    transition: opacity 0.12s var(--ease), background-color 0.12s var(--ease), color 0.12s var(--ease);
}
/* 字形只留给读屏；视觉上换成两条对角线，避免字体里的 × 随字号走形。 */
.sf-row[data-role="kiku.close"] > .sf-text {
    font-size: 0;
    opacity: 0;
}
.sf-row[data-role="kiku.close"]::before,
.sf-row[data-role="kiku.close"]::after {
    content: "";
    position: absolute;
    left: 3.5px;
    top: 7px;
    width: 9px;
    height: 1.5px;
    border-radius: 1px;
    background: currentColor;
}
.sf-row[data-role="kiku.close"]::before {
    transform: rotate(45deg);
}
.sf-row[data-role="kiku.close"]::after {
    transform: rotate(-45deg);
}
.sf-col[data-role="kiku.pane"]:hover .sf-row[data-role="kiku.close"],
.sf-col[data-role="kiku.pane"][data-tone="accent"] .sf-row[data-role="kiku.close"] {
    opacity: 1;
    pointer-events: auto;
}
.sf-row[data-role="kiku.close"]:hover {
    background-color: var(--l2);
    color: var(--t1);
}
/* 底部入口：与列表之间用一条发丝线分隔的两个裸按钮，不做成药丸。
   Tern 会把 dock 的包装列摊平，容器就是它唯一的子行。 */
.sf-dock > .sf-row {
    padding: 7px 8px 8px;
    box-shadow: inset 0 1px 0 var(--l2);
}
.sf-row[data-role="kiku.control"] {
    flex: none;
    height: 24px;
    padding: 0 10px;
    border-radius: 6px;
    color: var(--t2);
    font-family: var(--sans);
    font-size: 11.5px;
    font-weight: 500;
    letter-spacing: -0.003em;
    transition: background-color 0.12s var(--ease), color 0.12s var(--ease);
}
.sf-row[data-role="kiku.control"] > .sf-text {
    font-family: var(--sans);
    font-size: 11.5px;
}
.sf-row[data-role="kiku.control"]:hover {
    background-color: var(--l1);
    color: var(--t1);
}
]]

return M
