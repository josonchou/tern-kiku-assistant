-- Host half: the sidebar Block itself. It never reads window state; the window
-- half mirrors agents into kv under agents.model and this view renders it.
local tern = require("tern")
local view = require("./agent_view")

local M = {}

local BLOCK_ID = "agents"
local DEFAULT_READ_MS = 500
--- 模型每拍写得太快（readMs 是意图链的节奏），侧栏按更稳的 150 ms 跟随焦点。
local LOCAL_READ_MS = 150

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
    local limit = (row.kind == "group" or row.kind == "tab") and #path - 1 or #path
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
    local ok, previous = pcall(tern.kv.get, view.KEYS.intent)
    if not ok then
        previous = nil
    end
    pcall(tern.kv.set, view.KEYS.intent, view.nextIntent(previous, tern.now(), act, row, extra))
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

--- 缩略图用嵌套 row/col 复现布局树：右分屏是横排，下分屏是竖排；
--- 15px 内按等分格子绘制，焦点/选中格子用 accent 标出。
local function mapNode(node, focus)
    if type(node) ~= "table" then
        return nil
    end
    local pane = tonumber(node.pane)
    if pane then
        local leaf = tern.ui.node("col", { role = "kiku.mapcell" }, { tern.ui.text(" ") })
        if pane == focus then
            leaf.p.tone = "accent"
        end
        return leaf
    end
    local children = node.children or { node[1], node[2] }
    local first = mapNode(children[1], focus)
    local second = mapNode(children[2], focus)
    if not first or not second then
        return first or second
    end
    local box = tern.ui.node(node.split == "right" and "row" or "col",
        { role = "kiku.mapsplit" }, { first, second })
    -- 15px 缩略图里按真实比例分格会出现不足 1px 的格子；等分更能看清分屏结构。
    first.p.grow = 1
    second.p.grow = 1
    return box
end

local function mapHas(node, pane)
    if type(node) ~= "table" then
        return false
    end
    local leaf = tonumber(node.pane)
    if leaf then
        return leaf == pane
    end
    local children = node.children or { node[1], node[2] }
    return mapHas(children[1], pane) or mapHas(children[2], pane)
end

local function tabMap(row, selectedPane)
    if type(row.map) ~= "table" or view.isNull(row.map) then
        return nil
    end
    local focus = tonumber(selectedPane)
    if not focus or not mapHas(row.map, focus) then
        focus = tonumber(row.focus)
    end
    local root = mapNode(row.map, focus)
    if not root then
        return nil
    end
    local map = tern.ui.row({ root })
    map.p.role = "kiku.map"
    map.p.shrink = 0
    return map
end

local function tabDot(row)
    if row.color == nil or view.isNull(row.color) or tostring(row.color) == "" then
        return nil
    end
    local dot = tern.ui.row({ tern.ui.text(" ") })
    dot.p.role = "kiku.tabdot-" .. tostring(row.color)
    dot.p.shrink = 0
    return dot
end

--- tab 头只在同 tab 有多块时出现：名字、共享工作树、布局缩略图与块数。
local function tabRow(st, row, selectedPane)
    local folded = st.collapsed[row.id] == true
    local chevron = tern.ui.node("icon", { name = "chev-r" })
    chevron.p.role = folded and "kiku.chev-closed" or "kiku.chev"
    local children = { chevron }
    local dot = tabDot(row)
    if dot then
        table.insert(children, dot)
    end
    local label = textNode(row.label or "", nil, true)
    label.p.role = "kiku.glabel"
    table.insert(children, label)
    if row.note and row.note ~= "" then
        local note = textNode(row.note, nil, nil, true)
        note.p.role = "kiku.tabnote"
        table.insert(children, note)
    end
    local map = tabMap(row, selectedPane)
    if map then
        table.insert(children, map)
    end
    local count = tonumber(row.count) or 0
    local tally = textNode(count > 0 and tostring(count) or "", nil, nil, true)
    tally.p.role = "kiku.count"
    table.insert(children, tally)
    local node = tern.ui.row(children)
    node.p.key = row.id
    node.p.role = "kiku.tab"
    node.p.actions = { click = "fold" }
    return node
end

local function closeNode(row)
    local label = textNode("×", nil, nil, true)
    local close = tern.ui.row({ label })
    close.p.key = row.id .. "~x"
    close.p.role = "kiku.close"
    close.p.shrink = 0
    close.p.actions = { click = "close" }
    return close
end

-- 同一 tab 内标题重复时，标题不再提供信息；紧凑行只留状态点与类型/命令。
local function compactRow(row, selectedPane)
    local label = textNode(row.value or "", nil, true)
    label.p.role = view.statusRole(row.status or "idle")
    local head = tern.ui.row({ label })
    head.p.key = row.id .. "~h"
    head.p.role = "kiku.compact-head"
    head.p.actions = { click = "jump" }
    local block = tern.ui.col({ head, closeNode(row) })
    block.p.key = row.id
    block.p.role = "kiku.compact"
    block.p.actions = { click = "jump" }
    if selectedPane == row.pane then
        block.p.tone = "accent"
    end
    return block
end

-- 每个窗格两行：标题行（图标、标题、状态）与元信息行（工作树、模型）。
-- 颜色、缩进与悬停都由侧栏样式表按角色给出，节点本身只负责结构。
local function paneBlock(row, selectedPane)
    if row.compact then
        return compactRow(row, selectedPane)
    end
    local status = row.status or "idle"
    local value = row.value or view.LABEL[status] or ""
    local title = textNode(row.label or "", nil, true)
    title.p.role = "kiku.heat." .. (row.tier or "normal")
    local statusText = textNode(value, nil, nil, true)
    statusText.p.role = view.statusRole(status)
    -- Tern 只对 row/col 派发 actions；text 上的点击会冒泡成卡片跳转。
    -- 字形始终存在，显隐交给样式表：悬停或选中时整块淡入，避免出现空槽。
    local close = closeNode(row)
    local head = tern.ui.row({
        tern.ui.node("icon", { name = row.icon or "terminal" }),
        title, statusText,
    })
    head.p.key = row.id .. "~h"
    head.p.role = "kiku.head"
    head.p.actions = { click = "jump" }
    -- Tern 把点击交给最外层可点节点，关闭行不能嵌在可跳转的标题行里。
    local children = { head, close }
    local meta = row.hideMeta and "" or view.worktreeMeta(row.label, row.detail)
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
            -- 单窗格 tab 没有 tab 头，必须回到 session 层，不能留在上一个 tab 的 body 里。
            local target = tonumber(row.depth)
            if target and depth > target then
                depth = target
            end
            table.insert(parentChildren(), paneBlock(row, selectedPane))
        else
            local level = tonumber(row.level) or 1
            for index = depth, level, -1 do
                stack[index] = nil
            end
            if depth >= level then
                depth = level - 1
            end
            -- 单 host 时只有 level 2 的组，父级直接是根。
            local header = row.kind == "tab" and tabRow(st, row, selectedPane) or groupRow(st, row)
            local group = { row = header, children = {} }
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

--- 合并两份切片：结构片给层级与顺序，状态片按行 id 补 status/tone/tier/risk/value。
--- 行顺序直接取结构片顺序（写入侧已按布局与状态排好）。
local function mergeSlices(rowsSlice, stateSlice)
    if type(rowsSlice) ~= "table" or view.isNull(rowsSlice) then
        return nil
    end
    local seed = {};
    if type(stateSlice) == "table" and not view.isNull(stateSlice) then
        seed = stateSlice
    end
    local states = seed.states or {}
    local stale = seed.stale
    -- 两半的 now() 不同源：分层按写入侧的 updated 作基准，才与写入侧判定一致。
    local nowRef = tonumber(seed.updated) or 0
    local rows = {}
    for _, row in ipairs(rowsSlice.rows or {}) do
        local copy = {}
        for key, value in pairs(row) do
            copy[key] = value
        end
        if row.kind == "agent" then
            local entry = states[row.id] or {}
            copy.status = entry.s or "idle"
            copy.risk = entry.r or "unknown"
            copy.value = entry.v
            copy.rank = view.rank(copy.status)
            local at = tonumber(entry.a)
            local tier
            if copy.status == "working" or copy.status == "waiting_input" then
                tier = "normal"
            elseif at then
                tier = view.tier(at, nowRef, stale)
            else
                tier = "recent"
            end
            copy.tier = tier
            copy.tone = view.rowTone(copy.status, tier)
        end
        table.insert(rows, copy)
    end
    return {
        seq = seed.rev or rowsSlice.rev,
        updated = seed.updated,
        readMs = seed.readMs or rowsSlice.readMs,
        visibleRows = seed.visibleRows or rowsSlice.visibleRows,
        rows = rows,
        counts = seed.counts or {},
        focused = seed.focused,
        sidebar = seed.sidebar,
    }
end

local function refresh(st, cx)
    local stateSlice = tern.kv.get(view.KEYS.state)
    local stateOk = type(stateSlice) == "table" and not view.isNull(stateSlice)
    local rowsSlice = tern.kv.get(view.KEYS.rows)
    local rowsOk = type(rowsSlice) == "table" and not view.isNull(rowsSlice)
    local rowsRev = rowsOk and tonumber(rowsSlice.rev) or nil
    local stateRev = stateOk and tonumber(stateSlice.rev) or nil
    local structural = rowsRev ~= st.rowsRev
    local visChanged = false
    if stateRev ~= st.stateRev then
        visChanged = stateOk and stateSlice.vis ~= st.vis
        st.stateRev = stateRev
        if stateOk then
            st.vis = stateSlice.vis
        end
    end
    st.rowsRev = rowsRev
    if not structural and not visChanged then
        return false
    end
    if not rowsOk then
        st.model = nil
        st.sel = nil
        cx:render()
        return true
    end
    local model = mergeSlices(rowsSlice, stateSlice)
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
    cx:render()
    return true
end

--- 心跳每拍只读一次 kv 并比对版本号；working 行由样式表脉动，Lua 侧不重绘。
local function loop(st, cx)
    if not alive(cx.pane) then
        return
    end
    local readMs = DEFAULT_READ_MS
    if st.model then
        if type(st.model.readMs) == "number" and st.model.readMs >= 100 then
            readMs = st.model.readMs
        else
            readMs = LOCAL_READ_MS
        end
    end
    tern.timer(readMs, function()
        loop(st, cx)
    end)
    local ok, err = pcall(refresh, st, cx)
    if not ok then
        tern.log.error("Kiku sidebar refresh failed:", tostring(err))
    end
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
        local st = {
            model = nil, seq = nil, sel = nil, collapsed = {}, tick = 0,
            rowsRev = nil, stateRev = nil, vis = nil,
        }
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
                if row.kind == "agent" then table.insert(blocks, paneBlock(row, selectedPane)) end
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
                    if (item.kind == "group" or item.kind == "tab") and st.collapsed[item.id] then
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
