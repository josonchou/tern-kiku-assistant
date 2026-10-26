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

-- Block 只有 BlockCx（无 pick/prompt）：这里只写意图，风险确认与选择框
-- 由窗口半部用 WindowCx 执行，避免在有未保存内容时静默失败。
local function closeRow(row)
    if row and row.kind == "agent" then intent("close", row) end
end

local function openActions(st)
    local row = rowById(agentRows(st), st.sel)
    if row then intent("actions", row) end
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
    -- Tern 自带折叠图标：展开时朝下，折叠时由样式表转回朝右。
    local chevron = tern.ui.node("icon", { name = "chev-r" })
    chevron.p.role = folded and "kiku.chev-closed" or "kiku.chev"
    local label = textNode(row.label or "", nil, true)
    label.p.role = "kiku.glabel"
    local tally = textNode(count > 0 and tostring(count) or "", nil, nil, true)
    tally.p.role = "kiku.count"
    local node = tern.ui.row({ chevron, label, tally })
    node.p.key = row.id
    node.p.role = "kiku.group"
    -- 主机组只在多个 host 并存时出现，用更弱的语气与 session 组分出层级。
    if row.level == 1 then
        node.p.tone = "muted"
    end
    -- "toggle" is Tern's own disclosure action: it never reaches `event`, and
    -- a plain row is not collapsible. A custom name keeps the click ours.
    node.p.actions = { click = "fold" }
    return node
end

-- 每个窗格两行：标题行（图标、标题、状态）与元信息行（工作树、模型）。
-- 颜色、缩进与悬停都由侧栏样式表按角色给出，节点本身只负责结构。
local function paneBlock(st, row, selectedPane)
    local status = row.status or "idle"
    local value = row.value or view.LABEL[status] or ""
    if row.status == "working" then
        value = PULSE[(st.pulse or 0) % #PULSE + 1] .. " " .. value
    end
    local title = textNode(row.label or "", nil, true)
    title.p.role = "kiku.heat." .. (row.tier or "normal")
    local statusText = textNode(value, nil, nil, true)
    statusText.p.role = view.statusRole(status)
    -- Tern 只对 row/col 派发 actions；text 上的点击会冒泡成卡片跳转。
    -- 字形始终存在，显隐交给样式表：悬停或选中时整块淡入，避免出现空槽。
    local closeLabel = textNode("×", nil, nil, true)
    local close = tern.ui.row({ closeLabel })
    close.p.key = row.id .. "~x"
    close.p.role = "kiku.close"
    close.p.shrink = 0
    close.p.actions = { click = "close" }
    local head = tern.ui.row({
        tern.ui.node("icon", { name = row.icon or "terminal" }),
        title, statusText,
    })
    head.p.key = row.id .. "~h"
    head.p.role = "kiku.head"
    head.p.actions = { click = "jump" }
    -- Tern 把点击交给最外层可点节点，关闭行不能嵌在可跳转的标题行里。
    local children = { head, close }
    local meta = view.worktreeMeta(row.label, row.detail)
    local model = row.model or ""
    if meta ~= "" or model ~= "" then
        local cells = {}
        if meta ~= "" then
            local line = textNode(meta, nil, true)
            line.p.key = row.id .. "~d"
            line.p.role = "kiku.branch"
            table.insert(cells, line)
        end
        if model ~= "" then
            local line = textNode(model, nil, nil, true)
            line.p.key = row.id .. "~m"
            line.p.role = "kiku.model"
            table.insert(cells, line)
        end
        -- 元信息行不单独派发动作：Tern 的事件 id 里没有无 key 父行的裸 id，
        -- 点在行内空白处会收不到任何映射；让它冒泡到整张卡片统一跳转。
        local node = tern.ui.row(cells)
        node.p.role = "kiku.meta"
        table.insert(children, node)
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

--- 组头是一节标题，组内窗格缩进并挂一条竖轨（样式表按角色绘制）；
--- 折叠时整列一起消失。子节点先收集再建列：Tern 只认创建时传入的子节点。
local function materialize(items)
    local out = {}
    for _, item in ipairs(items) do
        if item.row then
            table.insert(out, item.row)
            if #item.children > 0 then
                local body = tern.ui.col(materialize(item.children))
                body.p.role = "kiku.body"
                table.insert(out, body)
            end
        else
            table.insert(out, item)
        end
    end
    return out
end

local function treeBlocks(st, rows, selectedPane)
    local roots, stack, depth = {}, {}, 0
    local function parentChildren()
        local parent = depth > 0 and stack[depth] or nil
        return parent and parent.children or roots
    end
    for _, row in ipairs(rows) do
        if row.kind == "agent" then
            table.insert(parentChildren(), paneBlock(st, row, selectedPane))
        else
            local level = tonumber(row.level) or 1
            for index = depth, level, -1 do
                stack[index] = nil
            end
            if depth >= level then
                depth = level - 1
            end
            -- 单 host 时只有 level 2 的组，父级直接是根。
            local group = { row = groupRow(st, row), children = {} }
            table.insert(parentChildren(), group)
            stack[level] = group
            depth = level
        end
    end
    return materialize(roots)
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

local function toggleAttention(st, cx)
    local saved = tern.kv.get(view.KEYS.view)
    local mode = view.viewMode(saved, cx.pane) == "tree" and "attention" or "tree"
    tern.kv.set(view.KEYS.view, view.setViewMode(saved, cx.pane, mode))
    st.mode = mode
    cx:render()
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
        local attention = tern.ui.row({ textNode(st.mode == "attention" and "完整树" or "关注", nil, nil, true) })
        attention.p.key, attention.p.actions = "agents-attention", { click = "toggle_attention" }
        attention.p.role = "kiku.control"
        local actions = tern.ui.row({ textNode("操作", nil, nil, true) })
        actions.p.key, actions.p.actions = "agents-actions", { click = "show_actions" }
        actions.p.role = "kiku.control"
        controls = { attention, actions }
        local blocks = {}
        if st.mode == "attention" then
            for _, row in ipairs(rows) do
                if row.kind == "agent" then table.insert(blocks, paneBlock(st, row, selectedPane)) end
            end
        else
            blocks = treeBlocks(st, rows, selectedPane)
        end
        if #blocks == 0 then blocks[1] = textNode(st.mode == "attention" and "暂无需要关注的项目" or "尚无窗格", "muted") end
        return { main = tern.ui.col(blocks), dock = tern.ui.col({ tern.ui.row(controls) }) }
    end,

    title = function(_st)
        return "Agents"
    end,

    key = function(st, key, cx)
        local name = key.name
        if name == "o" then openActions(st); return true end
        if name == "a" then
            toggleAttention(st, cx)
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
        if act == "show_actions" then openActions(st); return end
        if act == "toggle_attention" then
            toggleAttention(st, cx)
            return
        end
        local row = rowForEvent(st, ev.id)
        if not row then return end
        if act == "fold" then toggle(st, row.id); cx:render(); return end
        if act == "close" and row.kind == "agent" then closeRow(row); return end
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
