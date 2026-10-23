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
M.agentSidebar = [[
/* Tern stacks block regions with a 16px gap; the Agent tree is denser. */
.sf-main[data-surface="plugin.kiku.agents"] {
    --sf-block-gap: 2px;
    padding: 4px 0;
}
.sf-col[data-role="kiku.pane"] {
    padding: 4px 8px;
    margin: 0 0 0 20px !important;
    /* Stretch ignores the indent, so the card would hang past the right edge. */
    width: calc(100% - 20px);
    gap: 1px;
    border-radius: 9px;
    box-shadow: inset 0 0 0 1px rgb(from var(--fg) r g b/10%);
    transition: background-color 0.12s var(--ease), box-shadow 0.12s var(--ease);
}
.sf-col[data-role="kiku.pane"]:not([data-tone="accent"]):hover {
    background-color: var(--l1);
}
.sf-col[data-role="kiku.pane"][data-tone="accent"] {
    background-color: rgb(from var(--accent) r g b/7%);
    box-shadow: inset 0 0 0 1px rgb(from var(--accent) r g b/45%);
}
.tn-pane.on .sf-main[data-surface="plugin.kiku.agents"] {
    box-shadow: inset 0 1px 0 rgb(from var(--fg) r g b/16%);
}
.sf-text[data-role="kiku.heat.recent"] {
    color: color-mix(in srgb, var(--ok) 65%, var(--t1));
}
.sf-text[data-role="kiku.heat.dim"] {
    color: color-mix(in srgb, var(--t1) 45%, var(--t3));
}
.sf-text[data-role="kiku.heat.faint"] {
    color: var(--t3);
}
.sf-row[data-role="kiku.group"] {
    padding: 3px 6px 1px;
    margin-top: 2px;
    border-radius: 6px;
    background: rgb(from var(--fg) r g b/3%);
}
.sf-row[data-role="kiku.group"]:hover {
    background-color: var(--l1);
}
.sf-text[data-role="kiku.detail"] {
    padding-left: 22px;
}
/* 关闭行不能嵌在可跳转的标题行里（Tern 把点击交给最外层可点节点），
   用绝对定位放回标题行右侧，卡片高度与单行布局保持不变。 */
.sf-col[data-role="kiku.pane"] {
    position: relative;
}
.sf-row[data-role="kiku.close"] {
    position: absolute;
    top: 3px;
    right: 6px;
}
.sf-col[data-role="kiku.pane"] > .sf-row:first-child {
    padding-right: 22px;
}
.sf-row[data-role="kiku.control"] {
    padding: 1px 6px;
    border-radius: 6px;
}
.sf-row[data-role="kiku.control"]:hover {
    background-color: var(--l1);
}
]]

return M
