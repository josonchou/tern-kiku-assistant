return function(agents, view, cx, stored, paneMap, getFocused, setFocused, addPane, eq,
    setDeferredFocus, getRequestedFocus)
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

    local state = agents._test.state()
    addPane(4)
    agents._test.build(cx)
    state.activity["4"], state.seen["4"], state.done["4"] = { at = 1 }, 2, 3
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
end
