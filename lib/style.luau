-- 父级 .tn-pane::after 强描边无法仅用插件 CSS 按 pane 身份排除：pane
-- 没有身份属性、不支持 :has，且 CSS 没有祖先选择器；故保留强外框，
-- 仅在侧栏内部提供弱焦点标记。
-- Only active, unzoomed panes get a custom outline; every other state keeps
-- the host's styling. The accent token follows the current light or dark theme.
local M = {}

M.activeBlock = [[
.tn-stage .tn-pane.on.multi:not(.headed):not(.zoomed) .tn-body::before,
.tn-stage .tn-pane.on.headed.multi:not(.zoomed) .tn-head::before {
    display: none;
}
.tn-stage .tn-pane.on:not(.pip):not(.zoomed)::after {
    content: "";
    position: absolute;
    inset: 0;
    z-index: 80;
    border-radius: 12px;
    pointer-events: none;
    box-shadow:
        inset 0 0 0 2px rgb(from var(--accent) r g b/78%),
        inset 0 0 18px -7px rgb(from var(--accent) r g b/55%);
}
html.lay-float .tn-stage .tn-pane.on:not(.pip):not(.zoomed)::after,
html.lay-studio .tn-stage .tn-pane.on:not(.pip):not(.zoomed)::after {
    inset: 4px;
}
.tn-stage .tn-pane.pip.on:not(.zoomed)::after {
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

M.kikuBar = [[
#pick .tn-pk[aria-label^="Kiku Bar: "] {
    width: min(800px, calc(100vw - 48px));
}
.tn-pk[aria-label^="Kiku Bar: "] .ck-item {
    --kiku-title-line-height: 21px;
    position: relative;
    height: auto;
    min-height: 42px;
    /* Reserve the native check slot on every row so detail edges align. */
    padding: 8px 36px 8px 10px;
    align-items: flex-start;
}
.tn-pk[aria-label^="Kiku Bar: "] .tn-pk-check {
    position: absolute;
    right: 10px;
    top: var(--kiku-title-line-height);
    transform: translateY(-50%);
}
.tn-pk[aria-label^="Kiku Bar: "] .ck-label {
    --kiku-detail-width: clamp(88px, 9vw, 112px);
    /* Preserve the title/metadata break and ellipsize each line independently. */
    display: block;
    /* Keep detail inside the clip box, but outside the label's text content. */
    max-width: none;
    padding-right: calc(var(--kiku-detail-width) + 12px);
    margin-top: 2px;
    overflow: hidden;
    white-space: pre;
    overflow-wrap: normal;
    line-height: var(--kiku-title-line-height);
    line-clamp: 2;
    text-overflow: ellipsis;
}
.tn-pk[aria-label^="Kiku Bar: "] .ck-sub {
    /* Status leads the text; truncate optional metadata instead of growing rows. */
    position: absolute;
    display: block;
    top: 10px;
    right: 36px;
    width: var(--kiku-detail-width);
    margin: 0;
    white-space: nowrap;
    overflow: hidden;
    line-clamp: 1;
    text-overflow: ellipsis;
    text-align: right;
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
.sf-row[data-role="kiku.group"],
.sf-row[data-role="kiku.tab"] {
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
.sf-row[data-role="kiku.group"]:hover,
.sf-row[data-role="kiku.tab"]:hover {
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
/* Tab head is denser than a session head and only exists for multi-pane tabs. */
.sf-row[data-role="kiku.tab"] {
    min-height: 22px;
    margin-top: 0;
}
.sf-row[data-role="kiku.group"] .sf-icon,
.sf-row[data-role="kiku.tab"] .sf-icon {
    flex: none;
    width: 12px;
    height: 12px;
    color: var(--t4);
    transition: transform 0.2s var(--out);
}
.sf-row[data-role="kiku.group"] .sf-icon .ico,
.sf-row[data-role="kiku.tab"] .sf-icon .ico {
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
/* Shared worktree/branch of a tab, only when every pane agrees. */
.sf-text[data-role="kiku.tabnote"] {
    flex: none;
    max-width: 46%;
    color: var(--t4);
    font-family: var(--mono);
    font-size: 9.5px;
    font-weight: 400;
    letter-spacing: 0;
}
/* Tab color: a 5px dot echoing Tern's native tab label. */
.sf-row[data-role^="kiku.tabdot"] {
    width: 5px;
    height: 5px;
    flex: none;
    gap: 0;
    padding: 0;
    border-radius: 50%;
    background-color: var(--t3);
    overflow: hidden;
}
.sf-row[data-role^="kiku.tabdot"] > .sf-text {
    font-size: 0;
    line-height: 0;
}
.sf-row[data-role="kiku.tabdot-red"] { background-color: #df6b70; }
.sf-row[data-role="kiku.tabdot-orange"] { background-color: #e5a05a; }
.sf-row[data-role="kiku.tabdot-yellow"] { background-color: #d7b45a; }
.sf-row[data-role="kiku.tabdot-green"] { background-color: #6fbf73; }
.sf-row[data-role="kiku.tabdot-teal"] { background-color: #52b6a6; }
.sf-row[data-role="kiku.tabdot-blue"] { background-color: #6aa8e8; }
.sf-row[data-role="kiku.tabdot-purple"] { background-color: #b78cf0; }
.sf-row[data-role="kiku.tabdot-pink"] { background-color: #e08bb8; }
/* Layout map: nested row/col boxes, flex-grow mirrors the split ratio. */
.sf-row[data-role="kiku.map"] {
    width: 15px;
    height: 15px;
    flex: none;
    gap: 1px;
    padding: 0;
    margin-left: 2px;
    align-items: stretch;
    overflow: hidden;
}
.sf-row[data-role="kiku.mapsplit"],
.sf-col[data-role="kiku.mapsplit"] {
    flex: 1 1 0;
    min-width: 0;
    min-height: 0;
    gap: 1px;
    padding: 0;
    align-items: stretch;
    align-self: stretch;
}
.sf-col[data-role="kiku.mapcell"] {
    flex: 1 1 0;
    min-width: 0;
    min-height: 0;
    gap: 0;
    padding: 0;
    border-radius: 1.5px;
    background-color: var(--t4);
    opacity: 0.32;
    align-self: stretch;
    overflow: hidden;
}
.sf-col[data-role="kiku.mapcell"] > .sf-text {
    font-size: 0;
    line-height: 0;
}
.sf-col[data-role="kiku.mapcell"][data-tone="accent"] {
    background-color: var(--accent);
    opacity: 0.9;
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
@keyframes kiku-working-pulse {
    0% { opacity: 1; }
    50% { opacity: 0.45; }
    100% { opacity: 1; }
}
.sf-text[data-role="kiku.status-working"] {
    color: var(--live);
    animation: kiku-working-pulse 1.6s ease-in-out infinite;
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
/* 同 tab 内标题重复的块：只留状态点与类型/命令，不再重复标题与 meta。 */
.sf-col[data-role="kiku.compact"] {
    position: relative;
    gap: 0;
    padding: 2px 6px;
    border-radius: 6px;
    transition: background-color 0.12s var(--ease), box-shadow 0.12s var(--ease);
}
.sf-col[data-role="kiku.compact"]:hover {
    background-color: var(--l1);
}
.sf-col[data-role="kiku.compact"][data-tone="accent"] {
    background-color: rgb(from var(--accent) r g b/12%);
    box-shadow: inset 2px 0 0 var(--accent);
}
.sf-row[data-role="kiku.compact-head"] {
    gap: 0;
    min-height: 17px;
    padding: 0 20px 0 0;
}
.sf-col[data-role="kiku.compact"] .sf-text[data-role^="kiku.status"] {
    font-size: 11.5px;
    color: var(--t2);
}
.sf-col[data-role="kiku.compact"] .sf-text[data-role="kiku.status-working"] {
    color: var(--live);
    animation: kiku-working-pulse 1.6s ease-in-out infinite;
}
.sf-col[data-role="kiku.compact"] .sf-text[data-role="kiku.status-working"]::before {
    display: inline-block;
}
.sf-col[data-role="kiku.compact"] .sf-text[data-role="kiku.status-waiting_input"] {
    color: var(--warn);
}
.sf-col[data-role="kiku.compact"] .sf-text[data-role="kiku.status-done"] {
    color: var(--ok);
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
.sf-col[data-role="kiku.pane"][data-tone="accent"] .sf-row[data-role="kiku.close"],
.sf-col[data-role="kiku.compact"]:hover .sf-row[data-role="kiku.close"],
.sf-col[data-role="kiku.compact"][data-tone="accent"] .sf-row[data-role="kiku.close"] {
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
