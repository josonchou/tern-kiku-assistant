return function(agents, view, cx, stored, paneMap, getFocused, setFocused, addPane, eq,
    setDeferredFocus, getRequestedFocus, layoutState, resizes)
    cx.toast = function() end
    agents._test.initialize({ agentsSidebar = { readMs = 100, sampleMs = 1000,
        visibleRows = 30, showModel = true, columns = 34, staleRecentMs = 120000,
        staleIdleMs = 3600000, staleOldMs = 86400000 } })

    -- KV 中最后写入的意图生效，旧序列与重复序列不再执行。
    addPane(1)
    addPane(2)
    addPane(3)
    stored["agents.intent"] = { seq = 2, pane = 2, host = 1, session = 1 }
    stored["agents.intent"] = { seq = 3, pane = 3, host = 1, session = 1 }
    agents._test.processIntent(cx)
    eq(getFocused(), 3, "latest sequence focused")
    eq(stored["agents.handled"].seq, 3, "latest sequence handled")
    stored["agents.intent"] = { seq = 2, pane = 2, host = 1, session = 1 }
    agents._test.processIntent(cx)
    eq(getFocused(), 3, "old sequence ignored")
    stored["agents.intent"] = { seq = 3, pane = 2, host = 1, session = 1 }
    agents._test.processIntent(cx)
    eq(getFocused(), 3, "duplicate sequence ignored")

    stored["agents.intent"] = { seq = 4, pane = 99, host = 1, session = 1 }
    agents._test.processIntent(cx)
    eq(getFocused(), 3, "missing target ignored")
    eq(stored["agents.handled"].seq, 3, "missing target not reported successful")


    stored["agents.intent"] = { seq = 5, pane = 1, host = 1, session = 1 }
    setDeferredFocus(true)
    agents._test.processIntent(cx)
    eq(stored["agents.handled"].seq, 3, "focus request is not success")
    eq(getRequestedFocus(), 1, "focus request issued without waiting")
    setDeferredFocus(false)
    setFocused(1)
    agents._test.confirmFocus(cx, 1)
    eq(stored["agents.handled"].seq, 5, "arrival confirms intent")
    local state = agents._test.state()
    setFocused(1)
    agents._test.confirmFocus(cx, 1)
    setFocused(2)
    agents._test.confirmFocus(cx, 2)
    setFocused(3)
    agents._test.confirmFocus(cx, 3)
    local before = state.history.index
    state.internalFocus = { pane = 2 }
    state.done["2"] = 5
    state.seen["2"] = 0
    setFocused(2)
    agents._test.confirmFocus(cx, 2)
    agents._test.build(cx)
    eq(state.history.index, before, "internal focus excluded from history")
    eq(state.lastFocusTarget, 3, "internal focus excluded from last target")
    eq(state.seen["2"], 0, "internal focus does not mark pane seen")
    eq(agents.previousVisit(cx), 2, "history returns to B")
    eq(agents.previousVisit(cx), 3, "history returns to C")

    local model = stored["agents.model"]
    local row
    for _, item in ipairs(model.rows) do
        if item.id == "a2" then row = item end
    end
    eq(row.cwd, "/work", "row includes cwd")
    eq(row.paneKind, "terminal", "row includes pane kind")
    eq(row.risk, "idle", "row has derived risk")
    local originalAgentList = cx.agents.list
    cx.agents.list = function()
        return { { pane = 2, state = "idle", cwd = "/agent/other" } }
    end
    agents._test.build(cx)
    for _, item in ipairs(stored["agents.model"].rows) do
        if item.id == "a2" then eq(item.cwd, "/work", "pane cwd takes precedence over agent cwd") end
    end
    cx.agents.list = originalAgentList
    state.internalFocus = nil
    paneMap[2].cwd = "/work/changed"
    agents._test.build(cx)
    local updatedRow
    for _, item in ipairs(stored["agents.model"].rows) do
        if item.id == "a2" then updatedRow = item end
    end
    eq(updatedRow.cwd, "/work/changed", "cwd change refreshes row signature")
    paneMap[2].cwd = nil
    agents._test.build(cx)
    for _, item in ipairs(stored["agents.model"].rows) do
        if item.id == "a2" then
            eq(view.isNull(item.cwd), true, "missing cwd is JSON null")
        end
    end
    cx.agents.list = function()
        return { { pane = 2, state = "idle", cwd = "/agent/fallback" } }
    end
    agents._test.build(cx)
    for _, item in ipairs(stored["agents.model"].rows) do
        if item.id == "a2" then eq(item.cwd, "/agent/fallback", "missing pane cwd falls back to agent cwd") end
    end
    cx.agents.list = originalAgentList
    -- 关闭意图的 host/session/tab 任一身份不符时必须拒绝关闭。
    agents._test.build(cx)
    local closed = 0
    cx.layout.focus = function(_, pane)
        setFocused(pane)
        agents._test.confirmFocus(cx, pane)
    end
    cx.command = function(self, command)
        eq(command, "close_pane", "guarded native close command")
        closed += 1
        local id = getFocused()
        paneMap[id] = nil
        for index, item in ipairs(cx.session.panes()) do
            if item.pane == id then table.remove(cx.session.panes(), index); break end
        end
    end
    local seq = 6
    for _, mismatch in ipairs({
        { host = 9, session = 1, tab = 1 },
        { host = 1, session = 9, tab = 1 },
        { host = 1, session = 1, tab = 9 },
    }) do
        mismatch.seq, mismatch.act, mismatch.pane = seq, "close", 2
        stored["agents.intent"] = mismatch
        agents._test.processIntent(cx)
        eq(closed, 0, "mismatched close identity rejected")
        seq += 1
    end

    local runtimeState = agents._test.state()
    addPane(4)
    agents._test.build(cx)
    runtimeState.activity["4"], runtimeState.seen["4"], runtimeState.done["4"] = { at = 1 }, 2, 3
    setFocused(3)
    agents._test.confirmFocus(cx, 3)
    local visitIndex, lastTarget = state.history.index, state.lastFocusTarget
    stored["agents.intent"] = { seq = seq, act = "close", pane = 4, host = 1, session = 1, tab = 1 }
    agents._test.processIntent(cx)
    eq(closed, 1, "valid close uses guarded command")
    eq(getFocused(), 3, "valid close restores original focus")
    eq(paneMap[4], nil, "valid close target disappears")
    eq(state.history.index, visitIndex, "internal close focus leaves visit history unchanged")
    eq(state.lastFocusTarget, lastTarget, "internal close focus leaves last target unchanged")
    eq(state.activity["4"], nil, "closed pane activity cleared")
    eq(state.seen["4"], nil, "closed pane seen state cleared")
    eq(state.done["4"], nil, "closed pane completion cleared")
    local closedBeforeMissingTarget = closed

    -- 已消失目标不会发出关闭命令，也不清理其他窗格状态。
    state.activity["3"], state.seen["3"], state.done["3"] = { at = 1 }, 2, 3
    local oldHistory, oldLast = state.history.index, state.lastFocusTarget
    paneMap[2] = nil
    for index, item in ipairs(cx.session.panes()) do
        if item.pane == 2 then table.remove(cx.session.panes(), index); break end
    end
    stored["agents.intent"] = { seq = seq, act = "close", pane = 2, host = 1, session = 1, tab = 1 }
    agents._test.processIntent(cx)
    eq(closed, closedBeforeMissingTarget, "disappeared close target ignored")
    eq(state.activity["3"] ~= nil, true, "missing target preserves other activity")
    eq(state.seen["3"], 2, "missing target preserves other seen state")
    eq(state.done["3"], 3, "missing target preserves other done state")
    eq(state.history.index, oldHistory, "missing target preserves history")
    eq(state.lastFocusTarget, oldLast, "missing target preserves last focus")
    -- close_pane 报错时提示失败；未报错且窗格仍在视为原生取消，不弹错。
    addPane(5)
    agents._test.build(cx)
    local closeCommand = cx.command
    local closeErrorTitle
    cx.command = function() error("native close failed") end
    cx.toast = function(_, kind, title)
        if kind == "error" then closeErrorTitle = title end
    end
    stored["agents.intent"] = { seq = seq + 1, act = "close", pane = 5, host = 1, session = 1, tab = 1 }
    agents._test.processIntent(cx)
    eq(closeErrorTitle, "无法关闭窗格", "close command failure is reported")
    eq(paneMap[5] ~= nil, true, "failed close preserves target pane")
    closeErrorTitle = nil
    cx.command = function(self, command) eq(command, "close_pane", "cancel uses guarded native close") end
    stored["agents.intent"] = { seq = seq + 2, act = "close", pane = 5, host = 1, session = 1, tab = 1 }
    agents._test.processIntent(cx)
    eq(closeErrorTitle, nil, "native cancellation is silent")
    eq(paneMap[5] ~= nil, true, "native cancellation preserves target pane")
    cx.command, cx.toast = closeCommand, function() end
    seq += 2

    -- 工具意图拒绝缺少 cwd 或非本机 host，且不创建标签页。
    local newTabs = 0
    local newTabCwd
    cx.layout.new_tab = function(_, options)
        newTabs += 1
        newTabCwd = options.cwd
        return 99
    end
    agents._test.build(cx)
    stored["agents.intent"] = {
        seq = seq + 1, act = "tool", tool = "omp", pane = 3,
        host = 1, session = 1, tab = 1,
    }
    agents._test.processIntent(cx)
    eq(newTabs, 0, "missing object cwd rejected")
    cx.hosts.current = function() return { id = 2, kind = "remote" } end
    stored["agents.intent"] = {
        seq = seq + 2, act = "tool", tool = "omp", pane = 3,
        host = 2, session = 1, tab = 1, cwd = "/work",
    }
    agents._test.processIntent(cx)
    eq(newTabs, 0, "remote object host rejected")
    cx.hosts.current = function() return { id = 1, kind = "local" } end

    -- 完整对象身份通过时新标签页携带对象的绝对 cwd。
    stored["agents.intent"] = {
        seq = seq + 3, act = "tool", tool = "omp", pane = 3,
        host = 1, session = 1, tab = 1, cwd = "/work",
    }
    agents._test.processIntent(cx)
    eq(newTabs, 1, "valid omp object creates tab")
    eq(newTabCwd, "/work", "omp tab uses object cwd")
    -- 跨会话对象操作必须先切换到目标会话，再在该会话创建新标签页。
    paneMap[3].tab = 2
    cx.session.tabs = function() return { { id = 1, session = 1 }, { id = 2, session = 2 } } end
    cx.sessions.list = function() return {
        { id = 1, host = 1, name = "工作" }, { id = 2, host = 1, name = "目标" },
    } end
    local currentSession, order = 1, {}
    cx.sessions.current = function() return { id = currentSession } end
    cx.sessions.switch = function(_, id)
        table.insert(order, "switch")
        currentSession = id
    end
    local createdInSession
    cx.layout.new_tab = function(_, options)
        table.insert(order, "new_tab")
        newTabs += 1
        newTabCwd, createdInSession = options.cwd, currentSession
        return 99
    end
    agents._test.build(cx)
    stored["agents.intent"] = {
        seq = seq + 4, act = "tool", tool = "omp", pane = 3,
        host = 1, session = 2, tab = 2, cwd = "/work",
    }
    agents._test.processIntent(cx)
    eq(order[1], "switch", "cross-session omp switches first")
    eq(order[2], "new_tab", "cross-session omp creates after switch")
    eq(createdInSession, 2, "cross-session omp tab belongs to target session")
    eq(newTabCwd, "/work", "cross-session omp tab uses object cwd")

    -- 切换没有生效时拒绝操作，不得创建标签页。
    currentSession, order = 1, {}
    cx.sessions.switch = function(_, id) table.insert(order, "switch") end
    local toastTitle
    cx.toast = function(_, _, title) toastTitle = title end
    local tabsBeforeFailedSwitch = newTabs
    stored["agents.intent"] = {
        seq = seq + 5, act = "tool", tool = "omp", pane = 3,
        host = 1, session = 2, tab = 2, cwd = "/work",
    }
    agents._test.processIntent(cx)
    eq(order[1], "switch", "failed switch attempted")
    eq(newTabs, tabsBeforeFailedSwitch, "failed switch creates no tab")
    eq(toastTitle ~= nil, true, "failed switch explains rejection")


    -- 侧栏宽度：按整窗绝对比例对齐，递归任意层级；浮动或无侧栏时不动。
    addPane(50, "plugin", "kiku.agents")
    layoutState.ratio, layoutState.split = 0.2, "right"
    layoutState.left, layoutState.right = 50, 2
    local widthState = agents._test.state()
        for index = #resizes, 1, -1 do resizes[index] = nil end
    eq(agents._test.alignTab(cx, 1, 0.2), false, "aligned tab needs no resize")
    eq(#resizes, 0, "no resize when already aligned")
    layoutState.ratio = 0.201
    eq(agents._test.alignTab(cx, 1, 0.2), false, "small drift left alone")
    layoutState.ratio = 0.15
    eq(agents._test.alignTab(cx, 1, 0.2), true, "large drift aligns")
    eq(math.abs(layoutState.ratio - 0.2) <= view.WIDTH_TOLERANCE, true, "ratio converges to reference")
    -- 侧栏移到右侧分支时方向相反，仍收敛到同一整窗比例。
    layoutState.ratio, layoutState.split = 0.7, "right"
    layoutState.left, layoutState.right = 2, 50
        eq(agents._test.alignTab(cx, 1, 0.2), true, "right-side sidebar aligns")
    eq(math.abs((1 - layoutState.ratio) - 0.2) <= view.WIDTH_TOLERANCE, true, "right-side shares converge")
    -- 没有侧栏的标签页不动。
    layoutState.left, layoutState.right = 1, 2
    for index = #resizes, 1, -1 do resizes[index] = nil end
    eq(agents._test.alignTab(cx, 1, 0.2), false, "tab without a sidebar is untouched")
    eq(#resizes, 0, "no resize without a sidebar")

    -- 用户拖动优先：活动标签页的宽度变化成为新基准，不被拉回，其余标签页跟随。
    addPane(60, "plugin", "kiku.agents")
    layoutState.ratio, layoutState.split = 0.2, "right"
    layoutState.left, layoutState.right = 50, 2
    local dragState = agents._test.state()
    dragState.widthRef, dragState.widthKnown = 0.2, {}
    dragState.widthKnown[1] = 0.2
    setFocused(1)
    layoutState.ratio = 0.3
    eq(agents._test.adoptUserWidth(cx), true, "user drag becomes the new reference")
    eq(dragState.widthRef, 0.3, "reference follows the drag")
    eq(math.abs(layoutState.ratio - 0.3) <= view.WIDTH_TOLERANCE, true, "dragged tab is not pulled back")
    layoutState.ratio = 0.301
    eq(agents._test.adoptUserWidth(cx), false, "noise below threshold is ignored")

    -- 跳转成功后立即重采样：侧栏选中态不必等到下一个 sampleMs。
    addPane(70)
    agents._test.build(cx)
    setFocused(1)
    stored["agents.intent"] = { seq = 1000, pane = 70, host = 1, session = 1 }
    agents._test.processIntent(cx)
    eq(getFocused(), 70, "jump reaches the target")
    eq(stored["agents.model"].focused, 70, "jump refreshes the model without waiting for sampling")

    -- 标签页切换不会发 focus 事件：焦点轮询必须发现变化并安排采样。
    setFocused(70)
    agents._test.watchFocus(cx)
    eq(agents._test.state().lastSeenFocus, 70, "unchanged focus stays observed")
    setFocused(1)
    agents._test.watchFocus(cx)
    eq(agents._test.state().lastSeenFocus, 1, "changed focus is observed")
end
