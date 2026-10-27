return function(view, block, tern, state, cx)
    local checks = 0
    local function eq(actual, expected, label)
        assert(actual == expected, (label or "") .. ": " .. tostring(actual) .. " != " .. tostring(expected))
        checks += 1
    end
    local function ok(condition, label)
        assert(condition, label or "assertion failed")
        checks += 1
    end
    local function textOf(node)
        local value = node and node.p and node.p.text
        if type(value) == "string" then
            return value
        end
        local text = ""
        for _, piece in ipairs(value or {}) do
            if type(piece) == "string" then
                text = text .. piece
            else
                text = text .. piece.t
            end
        end
        return text
    end
    -- 分组现在把窗格放进取名为 kiku.body 的缩进列；测试按角色摊平行级节点，
    -- 这样断言针对行为而不是树形的偶然坐标。
    local function blocks(tree)
        local list = {}
        local function walk(node)
            for _, child in ipairs((node and node.c) or {}) do
                local role = child.p and child.p.role
                if role == "kiku.group" or role == "kiku.pane"
                    or role == "kiku.tab" or role == "kiku.compact" then
                    table.insert(list, child)
                end
                walk(child)
            end
        end
        if tree.main and tree.main.k == "col" then
            walk(tree.main)
        end
        return list
    end
    local function byKey(list, key)
        for _, node in ipairs(list) do
            if node.p and node.p.key == key then
                return node
            end
        end
        return nil
    end
    local function fakeCx()
        local rendered = 0
        return { pane = 1, render = function() rendered += 1; state.renders = rendered end }
    end
    --- 把完整的展示模型拆成结构片与状态片，模拟窗口半部的写入顺序。
    local function setModel(kv, model, rev)
        rev = rev or 1
        local rows, states = {}, {}
        for _, row in ipairs(model.rows or {}) do
            local copy = {}
            for key, value in pairs(row) do
                if key ~= "status" and key ~= "tone" and key ~= "tier" and key ~= "risk"
                    and key ~= "value" and key ~= "rank" and key ~= "at" then
                    copy[key] = value
                end
            end
            rows[#rows + 1] = copy
            if row.kind == "agent" then
                states[row.id] = { s = row.status, r = row.risk, v = row.value, a = 0 }
            end
        end
        kv["agents.rows"] = { rev = rev, rows = rows,
            readMs = model.readMs or 40, visibleRows = model.visibleRows }
        kv["agents.state"] = { rev = rev, vis = rev, counts = model.counts or {},
            focused = model.focused, sidebar = model.sidebar, states = states,
            readMs = model.readMs or 40 }
    end
    local function baseState()
        state.kv = {}
        state.panes = { { pane = 1 } }
        state.timers = {}
        state.now = 100000
        state.renders = 0
        cx = fakeCx()
    end
    local function sampleModel()
        return {
            seq = 7,
            focused = 11,
            readMs = 500,
            visibleRows = 30,
            counts = { waiting_input = 1, working = 1, done = 1, idle = 1 },
            rows = {
                { kind = "group", id = "h1", level = 1, label = "host-a", count = 4, path = { "h1" }, rank = 1 },
                { kind = "group", id = "s1", level = 2, label = "会话甲", count = 4, path = { "h1", "s1" }, rank = 1 },
                { kind = "agent", id = "a11", pane = 11, host = 1, session = 1, tab = 1, path = { "h1", "s1" },
                  label = "等审批的中文标题", detail = "仓库 · main", model = "deepseek", value = "等待输入",
                  status = "waiting_input", rank = 1, tone = "warning", icon = "app-omp", tier = "normal" },
                { kind = "agent", id = "a12", pane = 12, host = 1, session = 1, tab = 1, path = { "h1", "s1" },
                  label = "重构侧栏", detail = "仓库 · dev", value = "工作中", status = "working",
                  rank = 2, tone = "accent", icon = "app-claude", tier = "normal" },
                { kind = "agent", id = "a13", pane = 13, host = 1, session = 1, tab = 1, path = { "h1", "s1" },
                  label = "完成未读", detail = "仓库 · main", value = "完成", status = "done",
                  rank = 3, tone = "success", icon = "app-codex", tier = "recent" },
                { kind = "agent", id = "a14", pane = 14, host = 1, session = 1, tab = 1, path = { "h1", "s1" },
                  label = "闲置很久", detail = "旧目录", value = "空闲", status = "idle",
                  rank = 4, tone = "muted", icon = "brain", tier = "faint" },
            },
        }
    end

    baseState()

    -- Status mapping and acknowledgement.
    eq(view.status("working", nil, nil), "working", "working")
    eq(view.status("waiting_input", nil, nil), "waiting_input", "waiting")
    eq(view.status("idle", 200, 100), "done", "unseen completion")
    eq(view.status("idle", 100, 200), "idle", "seen completion")
    eq(view.status("idle", nil, nil), "idle", "plain idle")
    eq(view.status("exited", nil, nil), "exited", "exited")
    eq(view.rank("waiting_input"), 1, "rank waiting")

    -- 最新意图优先，历史仅记录真实访问且支持往返与失效跳过。
    local intentState = { lastSeq = 0 }
    local staleIntent = { seq = 2, pane = 20 }
    local latestIntent = { seq = 3, pane = 30 }
    eq(view.latestIntent(intentState, staleIntent, latestIntent), latestIntent, "latest intent wins")
    eq(intentState.lastSeq, 3, "latest intent advances sequence")
    eq(view.latestIntent(intentState, staleIntent, nil), nil, "older intent is ignored")
    local history = view.newHistory()
    view.recordVisit(history, "A", true, false)
    view.recordVisit(history, "B", true, false)
    view.recordVisit(history, "C", true, false)
    view.recordVisit(history, "temporary", true, true)
    eq(view.previousVisit(history, function() return true end), "B", "history returns to B")
    eq(view.previousVisit(history, function() return true end), "C", "history returns to C")
    local invalidHistory = view.newHistory()
    view.recordVisit(invalidHistory, "A", true, false)
    view.recordVisit(invalidHistory, "B", true, false)
    view.recordVisit(invalidHistory, "C", true, false)
    eq(view.previousVisit(invalidHistory, function(pane) return pane ~= "B" end),
        "A", "history skips invalid target")
    -- 新访问后“返回”回到紧邻的上一个位置，而不是延续上一次往返。
    local revisited = view.newHistory()
    view.recordVisit(revisited, "A", true, false)
    view.recordVisit(revisited, "B", true, false)
    eq(view.previousVisit(revisited, function() return true end), "A", "first back goes to A")
    view.recordVisit(revisited, "C", true, false)
    eq(view.previousVisit(revisited, function() return true end), "B", "new visit re-points back to B")
    eq(view.rank("unknown"), 4, "rank fallback")

    -- 侧栏宽度对齐：以 ratio 为参照，误差超过容忍度才移动分隔线。
    eq(view.widthNeedsAlign(0.2, 0.2, nil), false, "same ratio needs no align")
    eq(view.widthNeedsAlign(0.15, 0.2, nil), true, "large drift needs align")
    eq(view.widthNeedsAlign(0.199, 0.2, nil), false, "small drift stays")
    eq(view.widthNeedsAlign(nil, 0.2, nil), false, "unknown ratio is left alone")
    eq(math.floor(view.widthCells(0.15, 0.2, nil) + 0.5), 7, "cells estimate follows the drift")
    eq(view.widthCells(0.2, 0.2, nil), 0, "zero error needs no movement")
    eq(view.widthCells(0.0, 1.0, 132), 40, "cells are clamped")
    eq(math.floor(view.widthCells(0.3, 0.2, 132) - 0.5), -14, "negative drift moves the other way")

    -- Staleness tiers.
    local stale = { recentMs = 120000, idleMs = 3600000, oldMs = 86400000 }
    eq(view.tier(100000, 100000 + 1000, stale), "recent", "recent")
    eq(view.tier(0, 300000, stale), "normal", "normal")
    eq(view.tier(0, 7200000, stale), "dim", "dim")
    eq(view.tier(0, 90000000, stale), "faint", "faint")

    -- Labels and icons.
    eq(view.basename("/work/tree/"), "tree", "basename")
    eq(view.icon("/usr/local/bin/omp"), "app-omp", "omp icon")
    eq(view.icon("claude-code"), "app-claude", "claude icon")
    eq(view.icon("work"), nil, "no match yields no icon")
    -- agent 上报的 command 可能为空：按前台程序与标题继续识别，识别不出时按 omp 显示。
    eq(view.agentIcon(nil), "app-omp", "agent fallback is omp")
    eq(view.agentIcon(tern.json.null, "/opt/homebrew/bin/omp"), "app-omp", "program hint")
    eq(view.agentIcon(nil, "node", "omp — tern-kiku-plugin"), "app-omp", "title hint")
    eq(view.agentIcon(nil, nil, "work"), "app-omp", "unmatched hints still read as omp")
    eq(view.agentIcon(nil, "claude"), "app-claude", "known agent wins over the default")
    eq(view.worktreeLabel("/work/tree", { root = "/work/tree", branch = "feature/x" }, "deepseek", true),
        "tree · feature/x · deepseek", "worktree label")
    eq(view.worktreeLabel("/work/plain", nil, nil, false), "plain", "plain label")

    -- Block view: each pane is one block with a head and category lines.
    baseState()
    setModel(state.kv, sampleModel())
    local def = state.block
    local st = def.init(cx, {}, nil)
    local tree = def.view(st, cx)
    local list = blocks(tree)
    eq(#list, 6, "groups plus pane blocks")
    eq(list[1].p.role, "kiku.group", "host group")
    eq(textOf(list[1].c[2]), "host-a", "host label")
    eq(list[2].p.role, "kiku.group", "session group")
    eq(textOf(list[2].c[2]), "会话甲", "session label")
    local pane = byKey(list, "a11")
    ok(pane ~= nil, "pane block exists")
    eq(pane.p.role, "kiku.pane", "pane role")
    eq(pane.p.tone, "accent", "first pane selected")
    eq(textOf(pane.c[1].c[2]), "等审批的中文标题", "pane label")
    eq(textOf(pane.c[1].c[3]), "等待输入", "pane value")
    -- 窗格子节点：标题行、关闭行、元信息行（工作树左、模型右）。
    eq(textOf(pane.c[3].c[1]), "仓库 · main", "worktree line")
    eq(textOf(pane.c[3].c[2]), "deepseek", "model line")
    eq(pane.c[3].p.actions, nil, "meta row bubbles to the card")
    eq(pane.c[3].c[1].p.actions, nil, "worktree text bubbles to the card")
    eq(pane.p.actions.click, "jump", "card remains the click target")
    eq(#byKey(list, "a12").c, 3, "head, close and detail without a model")

    -- j/k move across pane blocks only while the sidebar itself is focused.
    st.model.sidebar = 1
    local closeSelected = pane.c[2]
    local closeUnselected = byKey(list, "a12").c[2]
    eq(closeSelected.p.role, "kiku.close", "close action is a separate node")
    eq(closeSelected.p.shrink, 0, "close action has fixed width")
    eq(closeUnselected.p.shrink, closeSelected.p.shrink, "placeholder reserves same width")
    -- 关闭控件是可点击行（Tern 不对 text 派发 actions），文本在子节点；
    -- 字形常驻，显隐与是否可点由样式表的悬停／选中规则决定。
    eq(textOf(closeSelected.c[1]), "×", "close glyph is always rendered")
    eq(textOf(closeUnselected.c[1]), "×", "close glyph does not depend on selection")
    st.sel = "a11"
    ok(def.key(st, { name = "j" }, cx), "j handled")
    eq(byKey(blocks(def.view(st, cx)), "a12").p.tone, "accent", "j selects next pane")
    ok(def.key(st, { name = "k" }, cx), "k handled")
    eq(byKey(blocks(def.view(st, cx)), "a11").p.tone, "accent", "k selects previous")

    -- Outside the sidebar, the selected block follows Tern's focused pane.
    st.model.sidebar = nil
    st.model.focused = 12
    local focusedView = def.view(st, cx)
    eq(byKey(blocks(focusedView), "a12").p.tone, "accent", "focused pane is selected")
    eq(byKey(blocks(focusedView), "a11").p.tone, nil, "old selection cleared")

    state.kv["agents.intent"] = nil
    def.key(st, { name = "j" }, cx)
    def.key(st, { name = "j" }, cx)
    ok(def.key(st, { name = "enter" }, cx), "enter handled")
    local intent = state.kv["agents.intent"]
    eq(intent.pane, 13, "intent target")
    eq(intent.act, "jump", "intent act")
    eq(intent.seq, 1, "intent seq")

    -- Clicks on any line and on a group header.
    eq(byKey(blocks(def.view(st, cx)), "s1").p.actions.click, "fold", "group uses a custom action")
    def.event(st, { act = "jump", id = "main.2.a12" }, cx)
    eq(state.kv["agents.intent"].pane, 12, "pane click")
    def.event(st, { act = "jump", id = "main.2.a12~d" }, cx)
    eq(state.kv["agents.intent"].pane, 12, "detail click maps to pane")
    def.event(st, { act = "fold", id = "main.1.s1" }, cx)
    eq(#blocks(def.view(st, cx)), 2, "group click collapses")
    def.event(st, { act = "fold", id = "main.1.s1" }, cx)
    eq(#blocks(def.view(st, cx)), 6, "group click expands again")

    -- Session keys carry a dot ("s0.4") just like Tern's own id prefix, so a
    -- click must still map to the group.
    baseState()
    local dotted = sampleModel()
    dotted.rows[1].id = "h0"
    dotted.rows[2].id = "s0.4"
    dotted.rows[2].path = { "h0", "s0.4" }
    for index = 3, #dotted.rows do
        dotted.rows[index].path = { "h0", "s0.4" }
    end
    setModel(state.kv, dotted)
    local dottedState = def.init(cx, {}, nil)
    def.event(dottedState, { act = "fold", id = "main.2.s0.4" }, cx)
    eq(#blocks(def.view(dottedState, cx)), 2, "dotted group id collapses")
    def.event(dottedState, { act = "fold", id = "main.2.s0.4" }, cx)
    eq(#blocks(def.view(dottedState, cx)), 6, "dotted group id expands")

    -- h collapses, l expands.
    baseState()
    setModel(state.kv, sampleModel())
    st = def.init(cx, {}, nil)
    ok(def.key(st, { name = "h" }, cx), "h handled")
    eq(#blocks(def.view(st, cx)), 2, "h collapses session")
    ok(def.key(st, { name = "l" }, cx), "l handled")
    eq(#blocks(def.view(st, cx)), 6, "l expands session")

    -- A fresh block starts on the window's focused pane.
    baseState()
    local focusedModel = sampleModel()
    focusedModel.focused = 12
    setModel(state.kv, focusedModel)
    local freshBlock = def.init(cx, {}, nil)
    eq(freshBlock.sel, "a12", "block selects the focused pane on load")

    -- A newer model is picked up by the block loop.
    local newer = sampleModel()
    newer.counts = {}
    for index = #newer.rows, 1, -1 do
        local row = newer.rows[index]
        if row.kind == "agent" and row.id ~= "a14" then
            table.remove(newer.rows, index)
        end
    end
    setModel(state.kv, newer, 8)
    ok(#state.timers > 0, "loop scheduled")
    state.timers[1]()
    local fresh = def.view(freshBlock, cx)
    eq(#blocks(fresh), 3, "updated rows")

    -- working 行由样式表脉动：心跳没有可见变化时不得重绘整棵树。
    baseState()
    setModel(state.kv, sampleModel())
    local steadyBlock = def.init(cx, {}, nil)
    local steadyRenders = state.renders
    state.now = 100000 + 5000
    state.timers[#state.timers]()
    eq(state.renders, steadyRenders, "heartbeat does not repaint without visible changes")
    state.now = 100000
    local workingNode = byKey(blocks(def.view(steadyBlock, cx)), "a12")
    local workingStatus
    local function findStatus(node)
        for _, child in ipairs((node and node.c) or {}) do
            local role = child.p and child.p.role or ""
            if role:find("kiku.status", 1, true) == 1 then
                workingStatus = child
                return
            end
            findStatus(child)
        end
    end
    findStatus(workingNode)
    eq(workingStatus.p.role, "kiku.status-working", "working row keeps its status role")
    eq(textOf(workingStatus), "工作中", "working row renders a static glyph instead of an animation frame")


    -- 新增侧栏交互纯函数契约。
    local attention = view.attentionRows(sampleModel().rows, { h1 = true, s1 = true })
    eq(#attention, 2, "attention includes waiting and done only")
    eq(attention[1].status, "waiting_input", "attention waiting first")
    eq(attention[2].status, "done", "attention done")
    local orderedAttention = view.attentionRows({
        { kind = "agent", status = "done", at = 5, label = "done-old" },
        { kind = "agent", status = "waiting_input", at = 1, label = "waiting" },
        { kind = "agent", status = "done", at = 9, label = "done-new" },
    })
    eq(orderedAttention[1].status, "waiting_input", "global attention sorts waiting first")
    eq(orderedAttention[2].label, "done-new", "done entries sort by activity")
    eq(orderedAttention[3].label, "done-old", "older done entry follows")
    local viewMap = view.setViewMode({ ["1"] = "tree", ["2"] = "attention" }, 1, "attention")
    eq(view.viewMode(viewMap, 1), "attention", "view scoped to sidebar")
    eq(view.viewMode(viewMap, 2), "attention", "other sidebar unchanged")
    -- 关闭控件是标题行之外的独立行（Tern 把点击交给最外层可点节点），
    -- 字形常驻、显隐由样式表控制，所以任何状态下都不会只剩空槽。
    local closeRow = byKey(blocks(def.view(st, cx)), "a12").c[2]
    eq(closeRow.p.role, "kiku.close", "close is its own row")
    eq(textOf(closeRow.c[1]), "×", "close glyph always present")
    eq(closeRow.p.actions.click, "close", "close row keeps its own action")
    -- 状态角色与工作树去重：侧栏据此上色并把重复目录名从元信息行去掉。
    eq(view.statusRole("waiting_input"), "kiku.status-waiting_input", "status role")
    eq(view.statusRole(nil), "kiku.status-idle", "status role fallback")
    eq(view.worktreeMeta("Git", "douyu-web"), "douyu-web", "meta keeps a useful label")
    eq(view.worktreeMeta("douyu-web", "douyu-web · release/1.9"), "release/1.9", "meta drops the title")
    eq(view.worktreeMeta("douyu-web", "douyu-web"), "", "meta empty when it only repeats the title")
    eq(view.worktreeMeta("x", nil), "", "meta empty without a detail")
    local riskyRow = { kind = "agent", id = "r", pane = 42, host = 1, session = 2, tab = 3,
        label = "危险任务", cwd = "/full/path", risk = "running", status = "working" }
    local cancelled = view.confirmClose(riskyRow.risk, function() return false end)
    eq(cancelled, false, "risk confirmation defaults to cancellation")
    local closeIntent = view.closeIntent(nil, 1, riskyRow)
    eq(closeIntent.act, "close", "close writes close act only")
    eq(closeIntent.pane, 42, "close target pane")
    eq(closeIntent.jump, nil, "close does not write jump")
    local toolIntent = view.toolIntent(nil, 1, riskyRow, "terminal", "/full/path")
    eq(toolIntent.act, "tool", "tool action act")
    eq(toolIntent.cwd, "/full/path", "tool action cwd")
    eq(view.confirmationText(riskyRow):find("将结束程序", 1, true) ~= nil, true, "risk text included")
    eq(view.actionDisabledReason({ cwd = "/x" }, false), "仅支持本机对象", "remote action reason")
    eq(view.actionDisabledReason({ cwd = nil }, true), "工作目录未知或不是绝对路径", "unknown cwd reason")
    local collapsedAttention = view.attentionRows(sampleModel().rows)
    eq(#collapsedAttention, 2, "attention independent of folds")
    -- 事件层面确保关闭只写 close；风险确认的取消保持无意图。
    local closeModel = sampleModel()
    closeModel.rows[4].risk = "running"
    setModel(state.kv, closeModel)
    state.kv["agents.intent"] = nil
    local eventCx = fakeCx()
    eventCx.pick = function(self)
        return { next = function(_, callback) callback(nil, nil, self) end }
    end
    local closeState = def.init(eventCx, {}, nil)
    def.event(closeState, { act = "close", id = "a14" }, eventCx)
    closeModel.rows[3].risk = "idle"
    setModel(state.kv, closeModel, 2)
    closeState = def.init(eventCx, {}, nil)
    def.event(closeState, { act = "close", id = "a13" }, eventCx)
    eq(state.kv["agents.intent"].act, "close", "close event writes close only")
    eq(state.kv["agents.intent"].jump, nil, "close event does not write jump")
    state.kv["agents.intent"] = nil
    ok(def.key(closeState, { name = "o" }, eventCx), "operation picker key")
    -- Block 没有 pick：操作入口只写 actions 意图，选择框由窗口半部执行。
    eq(state.kv["agents.intent"].act, "actions", "operation entry writes actions intent")
    local selectedRow
    for _, row in ipairs(closeModel.rows) do
        if row.id == closeState.sel then selectedRow = row end
    end
    eq(state.kv["agents.intent"].pane, selectedRow.pane, "operation entry targets the selected pane")
    eq(state.kv["agents.intent"].jump, nil, "operation entry does not jump")
    -- E 方案：tab 头带布局缩略图；重复标题收成单行；共享 meta 只留在 tab 头。
    baseState()
    local tabbed = {
        seq = 31, focused = 11, readMs = 500, visibleRows = 30, counts = {},
        rows = {
            { kind = "group", id = "h1", level = 1, label = "host-a", count = 4, path = { "h1" } },
            { kind = "group", id = "s1", level = 2, label = "会话甲", count = 4, path = { "h1", "s1" } },
            { kind = "tab", id = "t1", level = 3, label = "custom-framer", count = 3,
              path = { "h1", "s1", "t1" }, note = "hotfix/FYDZBX", color = "teal",
              focus = 11,
              map = { split = "right", ratio = 0.5,
                children = { { pane = 11 },
                  { split = "down", ratio = 0.5, children = { { pane = 12 }, { pane = 13 } } } } } },
            { kind = "agent", id = "a11", pane = 11, host = 1, session = 1, tab = 1,
              path = { "h1", "s1", "t1" }, label = "custom-framer",
              detail = "custom-framer · hotfix/FYDZBX", value = "终端 · zsh", status = "idle",
              rank = 4, tone = "muted", icon = "terminal", tier = "recent",
              compact = true, hideMeta = true },
            { kind = "agent", id = "a12", pane = 12, host = 1, session = 1, tab = 1,
              path = { "h1", "s1", "t1" }, label = "custom-framer",
              detail = "custom-framer · hotfix/FYDZBX", value = "终端 · pnpm dev",
              status = "working", rank = 2, tone = "accent", icon = "terminal",
              tier = "normal", compact = true, hideMeta = true },
            { kind = "agent", id = "a13", pane = 13, host = 1, session = 1, tab = 1,
              path = { "h1", "s1", "t1" }, label = "omp",
              detail = "custom-framer · hotfix/FYDZBX", value = "完成", status = "done",
              rank = 3, tone = "success", icon = "app-omp", tier = "recent",
              compact = false, hideMeta = true, model = "gpt-6" },
            { kind = "agent", id = "a90", pane = 90, host = 1, session = 1, tab = 2,
              depth = 2, path = { "h1", "s1" }, label = "work",
              detail = "work · hotfix/FYDZBX", value = "终端 · zsh", status = "idle",
              rank = 4, tone = "muted", icon = "terminal", tier = "recent",
              compact = false, hideMeta = false },
        },
    }
    setModel(state.kv, tabbed)
    local tabState = def.init(cx, {}, nil)
    local tabTree = def.view(tabState, cx)
    local tabList = blocks(tabTree)
    eq(#tabList, 7, "tab header, tab panes and a flat tab row")
    local function bodyWithKey(tree, key)
        local found
        local function holds(node)
            for _, child in ipairs(node.c or {}) do
                if child.p and child.p.key == key then
                    return true
                end
            end
            return false
        end
        local function walk(node)
            if node.p and node.p.role == "kiku.body" and holds(node) then
                found = node
            end
            for _, child in ipairs(node.c or {}) do
                walk(child)
            end
        end
        walk(tree.main)
        return found
    end
    local function directKeys(node)
        local keys = {}
        for _, child in ipairs((node and node.c) or {}) do
            if child.p and child.p.key then
                keys[child.p.key] = true
            end
        end
        return keys
    end
    local tabHeader = byKey(tabList, "t1")
    ok(tabHeader ~= nil, "tab header exists")
    eq(tabHeader.p.role, "kiku.tab", "tab header role")
    eq(textOf(tabHeader.c[3]), "custom-framer", "tab header label")
    eq(textOf(tabHeader.c[4]), "hotfix/FYDZBX", "tab header note")
    eq(textOf(tabHeader.c[6]), "3", "tab header count")
    eq(tabHeader.c[2].p.role, "kiku.tabdot-teal", "tab color dot")
    eq(tabHeader.c[2].p.tone, nil, "tab color dot uses its own role, not tone")
    local map = tabHeader.c[5]
    eq(map.p.role, "kiku.map", "layout map rendered")
    eq(map.c[1].p.role, "kiku.mapsplit", "map root split")
    eq(map.c[1].k, "row", "right split becomes a row")
    eq(map.c[1].c[2].k, "col", "down split becomes a column")
    eq(map.c[1].c[1].p.role, "kiku.mapcell", "map leaf")
    eq(map.c[1].c[1].p.tone, "accent", "focused pane is accented")
    eq(map.c[1].c[2].c[1].p.tone, nil, "other panes stay plain")
    local sessionBody = bodyWithKey(tabTree, "t1")
    local sessionKeys = directKeys(sessionBody)
    eq(sessionKeys.a90, true, "single-pane tab row stays at session level")
    eq(sessionKeys.a11, nil, "tab panes stay under the tab header")
    eq(directKeys(bodyWithKey(tabTree, "a11")).a90, nil,
        "single-pane tab is not nested in the previous tab")
    -- 侧栏自身有焦点时，缩略图跟着用户选中的行，而不是键盘焦点。
    tabState.model.sidebar = 1
    tabState.sel = "a12"
    local selectedTab = byKey(blocks(def.view(tabState, cx)), "t1")
    local selectedMap = selectedTab.c[5]
    eq(selectedMap.c[1].c[1].p.tone, nil, "selection leaves the first cell plain")
    eq(selectedMap.c[1].c[2].c[1].p.tone, "accent", "selection accents its own cell")
    tabState.model.sidebar = nil
    -- 选中的工作窗格不在这个 tab 时，缩略图退回该 tab 自己的焦点。
    tabState.model.focused = 99
    local fallbackTab = byKey(blocks(def.view(tabState, cx)), "t1")
    eq(fallbackTab.c[5].c[1].c[1].p.tone, "accent", "map falls back to the tab focus")
    local compact = byKey(tabList, "a11")
    eq(compact.p.role, "kiku.compact", "compact row role")
    eq(compact.p.tone, "accent", "compact row keeps selection")
    eq(textOf(compact.c[1].c[1]), "终端 · zsh", "compact row keeps the type caption")
    eq(compact.c[1].c[1].p.role, "kiku.status-idle", "compact row reuses the status dot")
    eq(compact.c[2].p.role, "kiku.close", "compact row keeps its close control")
    eq(#compact.c, 2, "compact row drops the meta line")
    eq(textOf(byKey(tabList, "a12").c[1].c[1]), "终端 · pnpm dev",
        "working compact row shows its command")
    local full = byKey(tabList, "a13")
    eq(full.p.role, "kiku.pane", "agent keeps the full card")
    eq(#full.c, 3, "agent keeps a model-only meta line")
    eq(textOf(full.c[3].c[1]), "gpt-6", "hoisted worktree leaves the model")
    def.event(tabState, { act = "fold", id = "main.3.t1" }, cx)
    eq(#blocks(def.view(tabState, cx)), 4, "tab fold keeps its header and flat tab")
    def.event(tabState, { act = "fold", id = "main.3.t1" }, cx)
    eq(#blocks(def.view(tabState, cx)), 7, "tab fold expands again")
    state.kv["agents.intent"] = nil
    def.event(tabState, { act = "jump", id = "main.4.a12~h" }, cx)
    eq(state.kv["agents.intent"].pane, 12, "compact head click jumps to its pane")
    state.kv["agents.intent"] = nil
    def.event(tabState, { act = "close", id = "main.4.a12~x" }, cx)
    eq(state.kv["agents.intent"].act, "close", "compact close writes its intent")
    def.event(tabState, { act = "fold", id = "main.2.s1" }, cx)
    eq(#blocks(def.view(tabState, cx)), 2, "session fold hides the tab header")
    -- P1：两片各自带 rev；状态片 rev 变化但可见摘要不变时不重绘。
    baseState()
    setModel(state.kv, sampleModel(), 1)
    local sliceBlock = def.init(cx, {}, nil)
    local beforeSliceRenders = state.renders
    state.kv["agents.state"].rev = 2
    state.timers[#state.timers]()
    eq(state.renders, beforeSliceRenders, "invisible state change skips the render")
    state.kv["agents.state"].rev, state.kv["agents.state"].vis = 3, 3
    state.timers[#state.timers]()
    eq(state.renders, beforeSliceRenders + 1, "visible state change renders once")
    state.kv["agents.rows"].rev = 4
    state.timers[#state.timers]()
    eq(state.renders, beforeSliceRenders + 2, "structure revision forces a render")
    state.kv["agents.state"].states = {}
    state.kv["agents.state"].rev, state.kv["agents.state"].vis = 5, 5
    state.timers[#state.timers]()
    local idleRows = true
    for _, row in ipairs(sliceBlock.model.rows) do
        if row.kind == "agent" and row.status ~= "idle" then
            idleRows = false
        end
    end
    eq(idleRows, true, "rows without state render as idle")


    -- 只换焦点（可见摘要前进）也要重绘并移动选中态。
    baseState()
    local fastModel = sampleModel()
    fastModel.readMs = 40
    setModel(state.kv, fastModel, 1)
    local focusBlock = def.init(cx, {}, nil)
    local focusRenders = state.renders
    state.kv["agents.state"].rev = 2
    state.kv["agents.state"].vis = 2
    state.kv["agents.state"].focused = 12
    state.timers[#state.timers]()
    eq(state.renders, focusRenders + 1, "focus-only change repaints the sidebar")
    eq(focusBlock.sel, "a12", "selection follows the new focus")

    -- 跟随焦点的轮询节奏不沿用意图链的 40 ms。
    eq(state.timers[#state.timers].ms, 150, "visible sidebar polls at 150 ms")
    return checks
end
