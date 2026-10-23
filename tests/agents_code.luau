return function(agents, view, cx, stored, paneMap, getFocused, setFocused, addPane, eq,
    setDeferredFocus, getRequestedFocus)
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
end
