return function(agents, view, cx, stored, paneMap, getFocused, setFocused, addPane, eq,
    setDeferredFocus, getRequestedFocus, layoutState, resizes, pendingTimers, flushTimers)
    cx.toast = function() end

    local choices = view.actionChoices({ host = 1, cwd = "/work" }, true)
    local hasNvim = false
    for _, choice in ipairs(choices) do
        if choice.id == "nvim" then hasNvim = true end
    end
    eq(hasNvim, true, "sidebar offers opening nvim")

    --- 读取两份切片并按行 id 合并，形状与拆分前的 agents.model 一致。
    local function modelOf(store)
        local rowsSlice = store["agents.rows"]
        local slice = store["agents.state"]
        local states = (slice and slice.states) or {}
        local out = {}
        for _, row in ipairs((rowsSlice and rowsSlice.rows) or {}) do
            local copy = {}
            for key, value in pairs(row) do copy[key] = value end
            if row.kind == "agent" then
                local entry = states[row.id] or {}
                copy.status = entry.s or "idle"
                copy.risk = entry.r or "unknown"
                copy.value = entry.v
                copy.rank = view.rank(copy.status)
            end
            out[#out + 1] = copy
        end
        return {
            seq = slice and slice.rev or nil,
            rows = out,
            counts = slice and slice.counts or {},
            focused = slice and slice.focused,
            sidebar = slice and slice.sidebar,
            readMs = slice and slice.readMs or (rowsSlice and rowsSlice.readMs),
        }
    end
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

    local model = modelOf(stored)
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
    for _, item in ipairs(modelOf(stored).rows) do
        if item.id == "a2" then eq(item.cwd, "/work", "pane cwd takes precedence over agent cwd") end
    end
    cx.agents.list = originalAgentList
    state.internalFocus = nil
    paneMap[2].cwd = "/work/changed"
    agents._test.build(cx)
    local updatedRow
    for _, item in ipairs(modelOf(stored).rows) do
        if item.id == "a2" then updatedRow = item end
    end
    eq(updatedRow.cwd, "/work/changed", "cwd change refreshes row signature")
    paneMap[2].cwd = nil
    agents._test.build(cx)
    for _, item in ipairs(modelOf(stored).rows) do
        if item.id == "a2" then
            eq(view.isNull(item.cwd), true, "missing cwd is JSON null")
        end
    end
    cx.agents.list = function()
        return { { pane = 2, state = "idle", cwd = "/agent/fallback" } }
    end
    agents._test.build(cx)
    for _, item in ipairs(modelOf(stored).rows) do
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
    -- 一次调用只走一格受限步长：活动标签页在一个回调里重复 resize 会叠加过度。
    layoutState.ratio, layoutState.split = 0.45, "right"
    layoutState.left, layoutState.right = 50, 2
    eq(agents._test.alignTab(cx, 1, 0.2), true, "single call resizes")
    eq(math.abs(layoutState.ratio - 0.45) <= view.WIDTH_MAX_STEP * 0.00757 + 1e-9,
        true, "one call moves at most one clamped step")
    -- 侧栏移到右侧分支时方向相反，多次调用（模拟每拍一步）收敛到同一整窗比例。
    layoutState.ratio, layoutState.split = 0.7, "right"
    layoutState.left, layoutState.right = 2, 50
    eq(agents._test.alignTab(cx, 1, 0.2), true, "right-side sidebar aligns")
    for _ = 1, 4 do
        agents._test.alignTab(cx, 1, 0.2)
    end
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
    dragState.widthKnown[1], dragState.alignedAt = 0.2, {}
    setFocused(1)
    layoutState.ratio = 0.3
    eq(agents._test.adoptUserWidth(cx), true, "user drag becomes the new reference")
    eq(dragState.widthRef, 0.3, "reference follows the drag")
    eq(math.abs(layoutState.ratio - 0.3) <= view.WIDTH_TOLERANCE, true, "dragged tab is not pulled back")
    layoutState.ratio = 0.301
    eq(agents._test.adoptUserWidth(cx), false, "noise below threshold is ignored")
    -- 插件自己刚 resize 过这一页时，落定带来的变化不算用户拖动。
    dragState.alignedAt = { [1] = 1000 }
    layoutState.ratio = 0.4
    eq(agents._test.adoptUserWidth(cx), false, "self-induced width changes are not a drag")
    dragState.alignedAt = {}

    -- 跳转本身不在意图定时器里构建模型：重建交给 60 ms 防抖，避免把 40 ms 的
    -- 意图轮询顶出 Tern 的 50 ms 回调预算。
    addPane(70)
    agents._test.build(cx)
    while pendingTimers() > 0 do
        flushTimers(10)
    end
    setFocused(1)
    stored["agents.intent"] = { seq = 1000, pane = 70, host = 1, session = 1 }
    agents._test.processIntent(cx)
    eq(getFocused(), 70, "jump reaches the target")
    eq(pendingTimers() > 0, true, "jump defers the rebuild to the debounced build")
    while pendingTimers() > 0 do
        flushTimers(10)
    end
    eq(modelOf(stored).focused, 70, "scheduled build follows the new focus")

    -- 预算耗尽时整体放弃这一拍，不写入半份模型。
    while pendingTimers() > 0 do
        flushTimers(10)
    end
    local budgetState = agents._test.state()
    local stateSeq = modelOf(stored).seq
    local structBefore = budgetState.structHash
    local payloadBefore = budgetState.payloadHash
    eq(agents._test.build(cx, -1), nil, "exhausted budget abandons the build")
    eq(modelOf(stored).seq, stateSeq, "abandoned build writes no state slice")
    eq(budgetState.structHash, structBefore, "abandoned build keeps the structure digest")
    eq(budgetState.payloadHash, payloadBefore, "abandoned build keeps the state digest")
    agents._test.build(cx)

    -- 宽度对齐一拍只动一个标签页：resize 会让 Tern 重排窗口，成批执行会超预算。
    addPane(71, "plugin", "kiku.agents")
    addPane(72, "plugin", "kiku.agents")
    layoutState.tabs = { { id = 1, session = 1 }, { id = 2, session = 1 }, { id = 3, session = 1 } }
    layoutState.roots = {
        [1] = { split = "right", ratio = 0.3, [1] = { pane = 71 }, [2] = { pane = 1 } },
        [2] = { split = "right", ratio = 0.4, [1] = { pane = 72 }, [2] = { pane = 2 } },
        [3] = { split = "right", ratio = 0.5, [1] = { pane = 50 }, [2] = { pane = 3 } },
    }
    layoutState.focus = { [1] = 1, [2] = 2, [3] = 3 }
    setFocused(1)
    local alignState = agents._test.state()
    alignState.widthRef, alignState.widthKnown = 0.3, { [1] = 0.3, [2] = 0.4, [3] = 0.5 }
    for index = #resizes, 1, -1 do resizes[index] = nil end
    agents._test.alignStep(cx)
    eq(#resizes > 0, true, "misaligned tabs are corrected")
    eq(#resizes <= 8, true, "one alignment step stays within a few resizes")
    eq(math.abs(layoutState.roots[1].ratio - 0.3) <= view.WIDTH_TOLERANCE,
        true, "the dragged-looking tab keeps its ratio")
    layoutState.roots, layoutState.focus, layoutState.tabs = nil, nil, nil

    -- 采样链停摆后，事件钩子会重新注册定时器；活着时不重复注册。
    local staleState = agents._test.state()
    staleState.lastTickAt = nil
    local beforeRegistrations = pendingTimers()
    agents._test.ensureTimers()
    eq(pendingTimers() > beforeRegistrations, true, "stalled timers are re-registered")
    local alive = pendingTimers()
    staleState.lastTickAt = 1000
    agents._test.ensureTimers()
    eq(pendingTimers(), alive, "live timers are not duplicated")

    -- 标签页切换不会发 focus 事件：焦点轮询必须发现变化并安排采样。
    setFocused(70)
    agents._test.watchFocus(cx)
    eq(agents._test.state().lastSeenFocus, 70, "unchanged focus stays observed")
    setFocused(1)
    agents._test.watchFocus(cx)
    eq(agents._test.state().lastSeenFocus, 1, "changed focus is observed")
    -- 标签页成为第三层：多块 tab 带头部、布局与共享元信息；单块 tab 保持平铺。
    local function tabPane(id, tab, title, program, cwd)
        addPane(id)
        local pane = paneMap[id]
        pane.tab, pane.title, pane.program, pane.cwd = tab, title, program, cwd
    end
    tabPane(80, 2, "custom-framer", "zsh", "/work/repo-x")
    tabPane(81, 2, "custom-framer", "node", "/work/repo-x")
    tabPane(90, 3, "solo", "zsh", "/work/solo")
    tabPane(91, 4, "mixed", "zsh", "/work/a")
    tabPane(92, 4, "mixed", "node", "/work/b")
    tabPane(93, 5, "build", "node", "/work/build")
    tabPane(94, 5, "build", nil, "/work/build")
    paneMap[93].running = { line = "make build", ms = 5 }
    paneMap[3].tab = 1
    cx.session.tabs = function()
        return {
            { id = 1, session = 1, name = "main", position = 1 },
            { id = 2, session = 1, name = "custom-framer", position = 2, color = "teal" },
            { id = 3, session = 1, name = "solo", position = 3 },
            { id = 4, session = 1, name = "mixed", position = 4 },
            { id = 5, session = 1, name = "build", position = 5 },
        }
    end
    layoutState.roots = {
        [2] = { split = "right", ratio = 0.4, [1] = { pane = 81 }, [2] = { pane = 80 } },
        [4] = { split = "down", ratio = 0.5, [1] = { pane = 91 }, [2] = { pane = 92 } },
        [5] = { split = "right", ratio = 0.5, [1] = { pane = 93 }, [2] = { pane = 94 } },
    }
    layoutState.focus = { [2] = 80, [5] = 94 }
    agents._test.build(cx)
    local tabRows = modelOf(stored).rows
    local function findRow(id)
        for _, item in ipairs(tabRows) do
            if item.id == id then return item end
        end
    end
    local function rowIndex(id)
        for index, item in ipairs(tabRows) do
            if item.id == id then return index end
        end
    end
    local tab = findRow("t2")
    eq(tab.kind, "tab", "multi-pane tab creates a tab row")
    eq(tab.level, 3, "tab row sits below the session")
    eq(tab.label, "custom-framer", "tab row uses the user's tab name")
    eq(tab.count, 2, "tab row counts its panes")
    eq(tab.note, "repo-x", "tab row hoists the shared worktree")
    eq(tab.color, "teal", "tab row keeps the native tab color")
    eq(tab.focus, 80, "tab row exposes the focused pane")
    eq(tonumber(tab.map.children[1].pane), 81, "tab row keeps the layout map")
    eq(findRow("a80").compact, true, "duplicate title becomes a compact row")
    eq(findRow("a80").hideMeta, true, "shared meta is hidden on compact rows")
    eq(findRow("a80").value, "终端 · zsh", "terminal caption uses the program")
    eq(findRow("a81").value, "终端 · node", "sibling terminal keeps its own program")
    eq((rowIndex("a81") or 0) < (rowIndex("a80") or 0), true,
        "panes follow the layout's spatial order")
    eq(findRow("a80").path[#findRow("a80").path], "t2", "tab panes carry the tab path")
    eq(findRow("a80").depth, 3, "tab panes nest under the tab header")
    eq(findRow("a90").path[2], nil, "single-pane tab stays flat")
    eq(findRow("a90").depth, 2, "single-pane tab nests at the session level")
    eq(findRow("t3"), nil, "single-pane tab adds no header")
    eq(findRow("a91").compact, false, "mixed worktrees keep their full rows")
    eq(findRow("a91").hideMeta, false, "mixed worktrees keep per-row meta")
    eq(findRow("a93").value, "终端 · make build", "running command identifies the pane")
    eq(findRow("t5").note, nil, "tab note disappears when it only repeats the label")
    eq((rowIndex("t5") or 0) < (rowIndex("t2") or 0), true,
        "tab units sort by their best attention rank")
    eq((rowIndex("t2") or 0) < (rowIndex("a90") or 0), true,
        "equal-rank tabs keep native tab order")
    eq((rowIndex("a90") or 0) < (rowIndex("t4") or 0), true,
        "single-pane tabs keep their native position")
    eq((rowIndex("t2") or 0) < (rowIndex("a80") or 0), true,
        "tab header precedes its panes")
    -- P1：结构片与状态片各自带 rev；状态变化只推进状态片。
    layoutState.tabs = { { id = 1, session = 1 } }
    cx.session.tabs = function() return layoutState.tabs end
    addPane(200)
    addPane(201)
    agents._test.build(cx)
    local rowsSlice = stored["agents.rows"]
    local stateSlice = stored["agents.state"]
    local rowsRev, stateRev = rowsSlice.rev, stateSlice.rev
    eq(type(rowsRev), "number", "structure slice carries a revision")
    eq(type(stateSlice.states["a200"]), "table", "state slice holds per-row state")
    local stripped = true
    for _, row in ipairs(rowsSlice.rows) do
        if row.status ~= nil or row.value ~= nil or row.tier ~= nil
            or row.risk ~= nil or row.tone ~= nil then
            stripped = false
        end
    end
    eq(stripped, true, "structure rows carry no volatile fields")
    eq(stored["agents.model"], nil, "legacy model key removed")
    eq(stored["agents.seen"], nil, "legacy seen key removed")
    -- 布局内的窗格（pane 1）状态变化不改变屏位顺序，因此结构片应保持原 rev。
    paneMap[1].running = true
    agents._test.build(cx)
    eq(stored["agents.rows"].rev, rowsRev, "status change keeps the structure revision")
    eq(stored["agents.state"].rev > stateRev, true, "status change advances the state revision")
    eq(stored["agents.state"].states["a1"].s, "working", "state slice reflects the new status")
    paneMap[1].title = "renamed"
    agents._test.build(cx)
    eq(stored["agents.rows"].rev > rowsRev, true, "title change rewrites the structure slice")
    -- 只换焦点也要推进可见摘要，否则侧栏选中态不会跟随。
    local visBefore = stored["agents.state"].vis
    setFocused(2)
    agents._test.build(cx)
    eq(stored["agents.state"].vis > visBefore, true, "focus change advances the visible revision")
    setFocused(1)
    agents._test.build(cx)
    local splitRows, splitStates = agents._test.splitRows({
        { kind = "agent", id = "x", label = "same", status = "idle", tone = "muted" },
        { kind = "group", id = "g", label = "G" },
    })
    local rowsOther = agents._test.splitRows({
        { kind = "agent", id = "x", label = "same", status = "working", tone = "live" },
        { kind = "group", id = "g", label = "G" },
    })
    eq(splitStates["x"].s, "idle", "split keeps the pane status in the state slice")
    eq(agents._test.structHash(splitRows[1]) == agents._test.structHash(rowsOther[1]), true,
        "structure digest ignores status fields")
    eq(agents._test.structHash(splitRows[1]) ~= agents._test.structHash({
        kind = "agent", id = "x", label = "other",
    }), true, "structure digest follows labels")

    -- P2：意图链按侧栏是否持有焦点换挡，focus 事件立即处理待处理意图。
    local p2State = agents._test.state()
    p2State.registry[tostring(getFocused())] = { tab = 1 }
    eq(agents._test.intentInterval(cx), 40, "focused sidebar uses the fast poll")
    p2State.registry = {}
    eq(agents._test.intentInterval(cx), 250, "unfocused sidebar uses the fallback poll")
    setFocused(1)
    stored["agents.intent"] = {
        seq = (agents._test.state().lastIntent or 0) + 1,
        pane = 200, host = 1, session = 1,
    }
    agents._test.onFocus(cx)
    eq(getFocused(), 200, "focus event processes the pending intent immediately")

    -- P3：布局快照按标签页缓存；标脏或对账才重取。
    local layoutCalls = 0
    local realLayout = cx.session.layout
    cx.session.layout = function(self, tab) layoutCalls += 1; return realLayout(self, tab) end
    agents._test.build(cx)
    layoutCalls = 0
    agents._test.build(cx)
    eq(layoutCalls, 0, "layouts are reused while the tab set is unchanged")
    agents._test.state().metaDirty = true
    agents._test.build(cx)
    eq(layoutCalls > 0, true, "dirty metadata refreshes layouts")
    cx.session.layout = realLayout

    -- P2：逐窗格缓存：没有变化的窗格复用上一拍条目。
    agents._test.build(cx)
    local cached = agents._test.state().entryCache["200"]
    eq(type(cached), "table", "pane entries are cached")
    agents._test.build(cx)
    eq(agents._test.state().entryCache["200"].entry, cached.entry,
        "unchanged pane reuses the cached entry")

    -- P5：停用侧栏分拍关闭，剩余窗格留到下一拍。
    local closingState = agents._test.state()
    closingState.registry = {
        ["1"] = { tab = 1 }, ["2"] = { tab = 1 }, ["3"] = { tab = 1 },
        ["4"] = { tab = 1 }, ["5"] = { tab = 1 },
    }
    local function countKeys(map)
        local total = 0
        for _ in pairs(map) do total += 1 end
        return total
    end
    agents._test.closeSidebars(cx)
    eq(countKeys(closingState.registry), 2, "close queue drains the first batch")
    agents._test.drainCloseQueue(cx)
    eq(countKeys(closingState.registry), 0, "close queue finishes on the next pass")
    layoutState.roots, layoutState.focus = nil, nil
end
