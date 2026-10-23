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
    local function blocks(tree)
        local node = tree.main
        if node.k == "col" then
            return node.c
        end
        return {}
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
    eq(view.widthNeedsAlign(0.197, 0.2, nil), false, "small drift stays")
    eq(view.widthNeedsAlign(nil, 0.2, nil), false, "unknown ratio is left alone")
    eq(view.widthCells(0.15, 0.2, nil), 7, "cells estimate follows the drift")
    eq(view.widthCells(0.2, 0.2, nil), 0, "zero error needs no movement")
    eq(view.widthCells(0.0, 1.0, 132), 40, "cells are clamped")
    eq(view.widthCells(0.3, 0.2, 132), -13, "negative drift moves the other way")
    ok(view.widthSlope(0.1, 0.15, 10) ~= nil, "slope measured")
    eq(view.widthSlope(0.1, 0.1, 10), nil, "no slope without movement")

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
    eq(view.icon(nil), "terminal", "typed shell icon")
    eq(view.worktreeLabel("/work/tree", { root = "/work/tree", branch = "feature/x" }, "deepseek", true),
        "tree · feature/x · deepseek", "worktree label")
    eq(view.worktreeLabel("/work/plain", nil, nil, false), "plain", "plain label")

    -- Block view: each pane is one block with a head and category lines.
    baseState()
    state.kv["agents.model"] = sampleModel()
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
    -- 卡片子节点：标题行、关闭行、详情行、模型行。
    eq(textOf(pane.c[3]), "仓库 · main", "worktree line")
    eq(textOf(pane.c[4]), "deepseek", "model line")
    eq(#byKey(list, "a12").c, 3, "head, close and detail without a model")

    -- j/k move across pane blocks only while the sidebar itself is focused.
    st.model.sidebar = 1
    local closeSelected = pane.c[2]
    local closeUnselected = byKey(list, "a12").c[2]
    eq(closeSelected.p.role, "kiku.close", "close action is a separate node")
    eq(closeSelected.p.shrink, 0, "close action has fixed width")
    eq(closeUnselected.p.shrink, closeSelected.p.shrink, "placeholder reserves same width")
    -- 关闭控件是可点击行（Tern 不对 text 派发 actions），文本在子节点。
    eq(textOf(closeSelected.c[1]), "×", "selected close action appears")
    eq(textOf(closeUnselected.c[1]), " ", "unselected close placeholder")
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
    state.kv["agents.model"] = dotted
    local dottedState = def.init(cx, {}, nil)
    def.event(dottedState, { act = "fold", id = "main.2.s0.4" }, cx)
    eq(#blocks(def.view(dottedState, cx)), 2, "dotted group id collapses")
    def.event(dottedState, { act = "fold", id = "main.2.s0.4" }, cx)
    eq(#blocks(def.view(dottedState, cx)), 6, "dotted group id expands")

    -- h collapses, l expands.
    baseState()
    state.kv["agents.model"] = sampleModel()
    st = def.init(cx, {}, nil)
    ok(def.key(st, { name = "h" }, cx), "h handled")
    eq(#blocks(def.view(st, cx)), 2, "h collapses session")
    ok(def.key(st, { name = "l" }, cx), "l handled")
    eq(#blocks(def.view(st, cx)), 6, "l expands session")

    -- A fresh block starts on the window's focused pane.
    baseState()
    local focusedModel = sampleModel()
    focusedModel.focused = 12
    state.kv["agents.model"] = focusedModel
    local freshBlock = def.init(cx, {}, nil)
    eq(freshBlock.sel, "a12", "block selects the focused pane on load")

    -- A newer model is picked up by the block loop.
    local newer = sampleModel()
    newer.seq = 8
    newer.counts = {}
    for index = #newer.rows, 1, -1 do
        local row = newer.rows[index]
        if row.kind == "agent" and row.id ~= "a14" then
            table.remove(newer.rows, index)
        end
    end
    state.kv["agents.model"] = newer
    ok(#state.timers > 0, "loop scheduled")
    state.timers[1]()
    local fresh = def.view(freshBlock, cx)
    eq(#blocks(fresh), 3, "updated rows")


    -- 新增侧栏交互纯函数契约。
    local attention = view.attentionRows(sampleModel().rows, { h1 = true, s1 = true })
    eq(#attention, 2, "attention includes waiting and done only")
    eq(attention[1].status, "waiting_input", "attention waiting first")
    eq(attention[2].status, "done", "attention done")
    local viewMap = view.setViewMode({ ["1"] = "tree", ["2"] = "attention" }, 1, "attention")
    eq(view.viewMode(viewMap, 1), "attention", "view scoped to sidebar")
    eq(view.viewMode(viewMap, 2), "attention", "other sidebar unchanged")
    local closeNode = view.closeButtonDimensions()
    local closeText = view.closeButtonText(false)
    eq(closeNode.width, 1, "close placeholder width")
    eq(view.closeButtonText(true) ~= "", true, "close shown for selection")
    eq(closeText, " ", "close hidden placeholder")
    eq(view.closeButtonDimensions().width, closeNode.width, "close slot stable")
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
    state.kv["agents.model"] = closeModel
    state.kv["agents.intent"] = nil
    local eventCx = fakeCx()
    eventCx.pick = function(self)
        return { next = function(_, callback) callback(nil, nil, self) end }
    end
    local closeState = def.init(eventCx, {}, nil)
    def.event(closeState, { act = "close", id = "a14" }, eventCx)
    closeModel.rows[3].risk = "idle"
    state.kv["agents.model"] = closeModel
    closeModel.seq += 1
    closeState.model = closeModel
    closeState.seq = closeModel.seq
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
    return checks
end
