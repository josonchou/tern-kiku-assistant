-- Host half: the sidebar Block itself. It never reads window state; the window
-- half mirrors agents into kv under agents.model and this view renders it.
local tern = require("tern")
local view = require("./agent_view")

local M = {}

local BLOCK_ID = "agents"
local DEFAULT_READ_MS = 500

local function alive(pane)
    for _, item in ipairs(tern.pane.list()) do
        if item.pane == pane then
            return true
        end
    end
    return false
end

local function rowById(rows, id)
    for _, row in ipairs(rows or {}) do
        if row.id == id then
            return row
        end
    end
    return nil
end

local function hidden(st, row)
    local path = row.path or {}
    -- A group's own id is its last path element; collapsing it hides its
    -- children, not its header.
    local limit = row.kind == "group" and #path - 1 or #path
    for index = 1, limit do
        if st.collapsed[path[index]] then
            return true
        end
    end
    return false
end

local function visibleRows(st)
    local rows = st.model and st.model.rows or {}
    local shown = {}
    for _, row in ipairs(rows) do
        if not hidden(st, row) then
            table.insert(shown, row)
        end
    end
    return shown
end

local function agentRows(st)
    local agents = {}
    local rows = st.mode == "attention" and view.attentionRows(st.model and st.model.rows or {}) or visibleRows(st)
    for _, row in ipairs(rows) do
        if row.kind == "agent" then table.insert(agents, row) end
    end
    return agents
end

local function currentIndex(st)
    local found = agentRows(st)
    for index, row in ipairs(found) do
        if row.id == st.sel then
            return index, found
        end
    end
    return nil, found
end

local function select(st, row)
    if not row then
        return false
    end
    st.sel = row.id
    return true
end

local function selectFirst(st)
    local found = agentRows(st)
    if found[1] then
        st.sel = found[1].id
    else
        st.sel = nil
    end
end

local function intent(act, row, extra)
    local previous = tern.kv.get(view.KEYS.intent)
    tern.kv.set(view.KEYS.intent, view.nextIntent(previous, tern.now(), act, row, extra))
end

local function jump(row)
    if row and row.kind == "agent" then intent("jump", row) end
end

local function closeRow(row, cx)
    local function request()
        intent("close", row)
    end
    if not view.isRisky(row) then request(); return end
    local message = view.confirmationText(row)
    cx:pick({ placeholder = message, items = {
        { label = "取消", id = "cancel", current = true },
        { label = "关闭窗格", id = "confirm" },
    } }):next(function(item)
        if item and item.id == "confirm" then request() end
    end)
end

local function openActions(st, cx)
    local rows = {}
    for _, row in ipairs(agentRows(st)) do table.insert(rows, {
        label = view.objectSummary(row), id = row.id, row = row,
    }) end
    cx:pick({ placeholder = "选择操作对象（不会跳转）", items = rows }):next(function(item, err, nextCx)
        if err or not item or not item.row then return end
        st.actionTarget = item.row.id
        nextCx:render()
        local row = item.row
        local isLocal = row.hostName == "本机"
        local choices = view.actionChoices(row, isLocal)
        local cwd = view.absoluteCwd(row)
        for _, choice in ipairs(choices) do
            if choice.id ~= "details" and choice.detail then choice.disabled = true end
        end
        nextCx:pick({ placeholder = view.objectSummary(row), items = choices }):next(function(action, actionErr, actionCx)
            if actionErr or not action then return end
            if action.id == "details" then
                actionCx:pick({ placeholder = view.details(row), items = {
                    { label = "返回", id = "back", current = true },
                } })
            elseif cwd and isLocal then
                intent("tool", row, { tool = action.id, cwd = cwd })
            end
        end)
    end)
end

local function ensureSelection(st)
    if not rowById(agentRows(st), st.sel) then
        selectFirst(st)
    end
end

local function toggle(st, id)
    if not id then
        return false
    end
    if st.collapsed[id] then
        st.collapsed[id] = nil
    else
        st.collapsed[id] = true
        st.lastToggle = id
    end
    ensureSelection(st)
    return true
end

local function spans(text, style)
    -- A single styled span renders empty as a list item prop in Tern 0.9.5;
    -- the list form is the shape item labels accept.
    if not style then
        return text
    end
    return { tern.ui.span(text, style) }
end

local PULSE = { "◐", "◓", "◑", "◒" }

local function textStyleFor(row)
    local style = view.textStyle(row.tier)
    if style then
        return style
    end
    return "muted"
end

--- Sidebar rows never wrap: long text cuts with an ellipsis, while status
--- and counts keep their natural width.
local function textNode(value, style, grow, fixed)
    local node = tern.ui.text(spans(value or "", style))
    node.p.wrap = "none"
    node.p.truncate = "end"
    if grow then
        node.p.grow = 1
    end
    if fixed then
        node.p.shrink = 0
    end
    return node
end

local function groupRow(st, row)
    local folded = st.collapsed[row.id] == true
    local count = tonumber(row.count) or 0
    local node = tern.ui.row({
        tern.ui.node("icon", { name = row.level == 1 and "server" or "layers", tone = "muted" }),
        textNode(row.label or "", row.level == 1 and "strong" or "muted", true),
        textNode(count > 0 and ("· " .. tostring(count)) or "", "muted", nil, true),
        textNode(folded and "▸" or "▾", "muted", nil, true),
    })
    node.p.key = row.id
    node.p.role = "kiku.group"
    -- "toggle" is Tern's own disclosure action: it never reaches `event`, and
    -- a plain row is not collapsible. A custom name keeps the click ours.
    node.p.actions = { click = "fold" }
    return node
end

local function paneBlock(st, row, selectedPane)
    local style = view.textStyle(row.tier)
    local value = row.value or view.LABEL[row.status] or ""
    if row.status == "working" then
        value = PULSE[(st.pulse or 0) % #PULSE + 1] .. " " .. value
    end
    local title = textNode(row.label or "", nil, true)
    title.p.role = "kiku.heat." .. (row.tier or "normal")
    local close = textNode(view.closeButtonText(st.sel == row.id), "muted", nil, true)
    close.p.key = row.id .. "~x"
    close.p.role = "kiku.close"
    close.p.shrink = 0
    close.p.actions = { click = "close" }
    local head = tern.ui.row({
        tern.ui.node("icon", { name = row.icon, tone = row.tone or view.TONE[row.status] or "muted" }),
        title, textNode(value, style, nil, true),
        textNode(view.selectionMark(st.sel == row.id, row.status == "waiting_input" or row.status == "done"), "muted", nil, true),
        close,
    })
    head.p.key = row.id .. "~h"
    head.p.actions = { click = "jump" }
    local children = { head }
    if row.detail and row.detail ~= "" then
        local line = textNode(row.detail, textStyleFor(row))
        line.p.key = row.id .. "~d"
        line.p.role = "kiku.detail"
        line.p.actions = { click = "jump" }
        table.insert(children, line)
    end
    if row.model and row.model ~= "" then
        local line = textNode(row.model, "dim")
        line.p.key = row.id .. "~m"
        line.p.role = "kiku.detail"
        line.p.actions = { click = "jump" }
        table.insert(children, line)
    end
    local block = tern.ui.col(children)
    block.p.key = row.id
    block.p.role = "kiku.pane"
    block.p.actions = { click = "jump" }
    if selectedPane == row.pane then
        block.p.tone = "accent"
    end
    return block
end

local function renderModel(model, st)
    if type(model) ~= "table" or view.isNull(model) then
        return nil
    end
    st.model = model
    st.seq = model.seq
    if not rowById(agentRows(st), st.sel) then
        selectFirst(st)
    end
    return model
end

local function refresh(st, cx)
    local model = tern.kv.get(view.KEYS.model)
    local seq = type(model) == "table" and not view.isNull(model) and model.seq or nil
    if seq == st.seq then
        return false
    end
    st.seq = seq
    if type(model) ~= "table" or view.isNull(model) then
        st.model = nil
        st.sel = nil
    else
        renderModel(model, st)
        local focused = model.focused
        local sidebarFocused = model.sidebar and cx and model.sidebar == cx.pane
        if focused and not sidebarFocused then
            for _, row in ipairs(agentRows(st)) do
                if row.pane == focused then
                    st.sel = row.id
                    break
                end
            end
        end
    end
    cx:render()
    return true
end

local function loop(st, cx)
    if not alive(cx.pane) then
        return
    end
    local readMs = DEFAULT_READ_MS
    if st.model and type(st.model.readMs) == "number" and st.model.readMs >= 100 then
        readMs = st.model.readMs
    end
    refresh(st, cx)
    -- List items cannot host a spinner node, so working rows pulse a glyph.
    local busy = false
    for _, row in ipairs(visibleRows(st)) do
        if row.kind == "agent" and row.status == "working" then
            busy = true
            break
        end
    end
    if busy then
        st.pulse = ((st.pulse or 0) + 1) % #PULSE
        cx:render()
    end
    tern.timer(readMs, function()
        loop(st, cx)
    end)
end

local function rowForEvent(st, evId)
    if type(evId) ~= "string" then
        return nil
    end
    -- Tern ids are "main.<index>.<key>"; child keys add "~h", "~d", "~m".
    local key = evId:gsub("~[hdmxc]$", "")
    local rows = st.model and st.model.rows or {}
    local exact = rowById(rows, key)
    if exact then
        return exact
    end
    -- Keys may contain dots (session groups are "s<host>.<session>"), so the
    -- prefix cannot be cut at the last dot; match the key as a suffix instead.
    local found, foundLength = nil, 0
    for _, row in ipairs(rows) do
        local id = tostring(row.id or "")
        local start = #key - #id
        if #id > foundLength and start > 0 and key:sub(start, start) == "." and key:sub(start + 1) == id then
            found, foundLength = row, #id
        end
    end
    return found
end

local definition = {
    init = function(cx, _args, saved)
        local st = { model = nil, seq = nil, sel = nil, collapsed = {}, tick = 0, pulse = 0 }
        if type(saved) == "table" and not view.isNull(saved) then
            st.sel = saved.sel
            if type(saved.collapsed) == "table" and not view.isNull(saved.collapsed) then
                st.collapsed = saved.collapsed
            end
        end
        refresh(st, cx)
        loop(st, cx)
        return st
    end,

    view = function(st, cx)
        local savedModes = tern.kv.get(view.KEYS.view)
        st.mode = view.viewMode(savedModes, cx.pane)
        local allRows = st.model and st.model.rows or {}
        local rows = st.mode == "attention" and view.attentionRows(allRows) or visibleRows(st)
        local selectedPane = st.model and st.model.focused
        if st.model and st.model.sidebar and st.model.sidebar == cx.pane then
            selectedPane = nil
            for _, row in ipairs(rows) do
                if row.kind == "agent" and row.id == st.sel then selectedPane = row.pane; break end
            end
        end
        local controls = {}
        local attention = textNode(st.mode == "attention" and "完整树" or "关注", nil, nil, true)
        attention.p.key, attention.p.actions = "agents-attention", { click = "toggle_attention" }
        local actions = textNode("操作", nil, nil, true)
        actions.p.key, actions.p.actions = "agents-actions", { click = "show_actions" }
        controls = { attention, actions }
        local blocks = {}
        for _, row in ipairs(rows) do
            if row.kind == "agent" then table.insert(blocks, paneBlock(st, row, selectedPane))
            elseif st.mode == "tree" then table.insert(blocks, groupRow(st, row)) end
        end
        if #blocks == 0 then blocks[1] = textNode(st.mode == "attention" and "暂无需要关注的项目" or "尚无窗格", "muted") end
        return { main = tern.ui.col(blocks), dock = tern.ui.row(controls) }
    end,

    title = function(_st)
        return "Agents"
    end,

    key = function(st, key, cx)
        local name = key.name
        if name == "o" then openActions(st, cx); return true end
        if name == "a" then
            local saved = tern.kv.get(view.KEYS.view)
            local mode = view.viewMode(saved, cx.pane) == "tree" and "attention" or "tree"
            tern.kv.set(view.KEYS.view, view.setViewMode(saved, cx.pane, mode))
            st.mode = mode
            cx:render()
            return true
        end
        local index, found = currentIndex(st)
        local function move(target)
            if not target then
                return false
            end
            select(st, target)
            cx:render()
            return true
        end
        if name == "j" or name == "down" then
            return move(found[(index or 0) + 1])
        end
        if name == "k" or name == "up" then
            return move(index and found[index - 1] or nil)
        end
        if name == "g" then
            return move(found[1])
        end
        if name == "G" then
            return move(found[#found])
        end
        if name == "enter" or name == "return" then
            local row = rowById(agentRows(st), st.sel)
            if row then
                jump(row)
                return true
            end
            return false
        end
        local row = rowById(visibleRows(st), st.sel)
        if name == "h" or name == "left" then
            if row then
                for position = #(row.path or {}), 1, -1 do
                    local id = row.path[position]
                    if not st.collapsed[id] then
                        st.collapsed[id] = true
                        st.lastToggle = id
                        ensureSelection(st)
                        cx:render()
                        return true
                    end
                end
            end
            return false
        end
        if name == "l" or name == "right" or name == "space" then
            local target
            if st.lastToggle and st.collapsed[st.lastToggle] then
                target = st.lastToggle
            else
                for _, item in ipairs(st.model and st.model.rows or {}) do
                    if item.kind == "group" and st.collapsed[item.id] then
                        target = item.id
                        break
                    end
                end
            end
            if target then
                st.collapsed[target] = nil
                st.lastToggle = nil
                ensureSelection(st)
                cx:render()
                return true
            end
            return false
        end
        return false
    end,

    event = function(st, ev, cx)
        local act = ev and ev.act
        if act == "show_actions" then openActions(st, cx); return end
        if act == "toggle_attention" then
            local saved = tern.kv.get(view.KEYS.view)
            local mode = view.viewMode(saved, cx.pane) == "tree" and "attention" or "tree"
            tern.kv.set(view.KEYS.view, view.setViewMode(saved, cx.pane, mode))
            cx:render()
            return
        end
        local row = rowForEvent(st, ev.id)
        if not row then return end
        if act == "fold" then toggle(st, row.id); cx:render(); return end
        if act == "close" and row.kind == "agent" then closeRow(row, cx); return end
        if act == "jump" and row.kind == "agent" then st.sel = row.id; jump(row); cx:render() end
    end,

    save = function(st)
        return { sel = st.sel, collapsed = st.collapsed }
    end,
}

function M.define()
    tern.block.define(BLOCK_ID, definition)
end

return M
