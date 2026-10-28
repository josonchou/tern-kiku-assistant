return function(view, eq)
    local opts = {
        panes = {
            { pane = 1, kind = "terminal", title = "shell", program = "/bin/zsh", cwd = "/work", busy = true, tab = 11 },
            { pane = 2, kind = "agent", block = "agent", title = "Claude", cwd = "/agent", tab = 11 },
            { pane = 3, kind = "agent", block = "agent", title = "Needs input", tab = 12, error = "failed" },
            { pane = 4, kind = "git", title = "Git", tab = 13 },
            { pane = 5, kind = "terminal", title = "parked", parked = true },
            { pane = 6, kind = "terminal", tab = 11 },
            { pane = 7, kind = "carly", tab = 11 },
            { pane = 8, kind = "plugin", block = "kiku.agents", tab = 11 },
            { pane = 9, kind = "terminal", tab = 11 },
            { pane = 10, kind = "terminal", tab = 11 },
            { pane = 14, kind = "agent", title = "", tab = 11, error = "failure" },
            { pane = 15, kind = "terminal", title = "", program = "/bin/fish", exited = true, tab = 11 },
        },
        agents = {
            { pane = 2, state = "working", command = "/usr/bin/claude" },
            { pane = 3, state = "waiting_input", delivery_error = "oops" },
            { pane = 14, state = "unknown" },
        },
        tabs = {
            { id = 11, session = 21, name = "Build", position = 2 },
            { id = 12, session = 22, title = "Review", position = 1 },
            { id = 13, session = 21, position = 3 },
        },
        sessions = {
            { id = 21, name = "Main", current = true },
            { id = 22, name = "Other" },
        },
        hosts = {
            { id = "local", kind = "local", name = "本机", current = true, panes = { 1,2,3,4,5,7,8,9,10,14,15 } },
        },
        focusedPane = 1,
    }
    local items = view.build(opts)
    local byPane = {}
    for _, item in ipairs(items) do byPane[item.pane] = item end
    eq(#items, 10, "Carly and sidebar omitted")
    eq(byPane[2].priority, 3, "working Agent priority")
    eq(byPane[3].priority, 1, "waiting Agent priority")
    eq(byPane[3].detail, "等待输入", "waiting detail")
    eq(byPane[2].icon, "app-claude", "claude icon mapping")
    eq(byPane[2].agent, true, "agent flag")
    eq(byPane[1].label, "shell · zsh · 本机／Main／Build", "terminal label includes context")
    eq(byPane[1].detail, "运行中 · /work", "terminal running and cwd")
    eq(byPane[1].current, true, "focused current field")
    eq(byPane[4].icon, "branch", "native git icon")
    eq(byPane[5].label, "parked · 终端 · 本机／已停放", "parked item does not invent tab")
    eq(byPane[5].detail, "状态未知 · 已停放", "parked detail preserves unknown state")
    eq(byPane[6].label, "终端 #6 · 终端 · 未知主机／Main／Build", "missing host remains explicit")
    eq(byPane[6].detail, "状态未知", "missing terminal status remains unknown")
    eq(byPane[4].label, "Git · git · 本机／Main／#3", "tab position fallback")
    eq(byPane[14].priority, 2, "explicit Agent error priority")
    eq(byPane[14].detail, "状态未知", "unknown Agent status not guessed")
    eq(byPane[14].icon, "app-omp", "missing Agent command uses omp icon")
    eq(byPane[14].label, "Agent #14 · Agent · 本机／Main／Build", "empty title falls back to type and pane")
    eq(byPane[15].label, "fish #15 · fish · 本机／Main／Build", "empty terminal title falls back")
    eq(byPane[15].detail, "已退出", "exited terminal remains visible")

    -- Multiple host matches make host identity unknown rather than selecting the first.
    opts.hosts[#opts.hosts + 1] = { id = "remote", kind = "remote", state = "connected", name = "备用", panes = { 9 } }
    items = view.build(opts)
    byPane = {}; for _, item in ipairs(items) do byPane[item.pane] = item end
    eq(byPane[9].hostId, nil, "ambiguous host is not guessed")
    eq(byPane[9].label, "终端 #9 · 终端 · 未知主机／Main／Build", "ambiguous host shown unknown")

    -- Disconnected remote panes are omitted, connected remote panes are retained.
    opts.panes[#opts.panes + 1] = { pane = 11, kind = "terminal", tab = 11 }
    opts.hosts[#opts.hosts + 1] = { id = "offline", kind = "remote", state = "disconnected", name = "离线", panes = { 11 } }
    opts.panes[#opts.panes + 1] = { pane = 12, kind = "terminal", tab = 11 }
    opts.hosts[#opts.hosts + 1] = { id = "remote2", kind = "remote", state = "connected", name = "远程", panes = { 12 } }
    items = view.build(opts)
    byPane = {}; for _, item in ipairs(items) do byPane[item.pane] = item end
    eq(byPane[11], nil, "disconnected pane omitted")
    eq(byPane[12].hostKind, "remote", "connected remote retained")

    -- Duplicate labels get pane suffixes consistently; same-level ordering is deterministic.
    opts.panes[#opts.panes + 1] = { pane = 13, kind = "terminal", title = "shell", program = "/usr/bin/zsh", cwd = "/work", busy = true, tab = 11 }
    opts.hosts[1].panes[#opts.hosts[1].panes + 1] = 13
    items = view.build(opts)
    byPane = {}; for _, item in ipairs(items) do byPane[item.pane] = item end
    eq(byPane[1].label, "shell · zsh · 本机／Main／Build · #1", "first duplicate disambiguated")
    eq(byPane[13].label, "shell · zsh · 本机／Main／Build · #13", "second duplicate disambiguated")
    eq(items[2].pane, 14, "explicit error Agent follows waiting Agent")
    eq(items[3].pane, 2, "other Agent follows errors")

    -- Errors elevate non-waiting Agent only; exited is not a failure state.
    opts.agents[1].state = "exited"
    opts.panes[2].error = nil
    opts.agents[1].delivery_error = nil
    items = view.build(opts)
    byPane = {}; for _, item in ipairs(items) do byPane[item.pane] = item end
    eq(byPane[2].detail, "已退出 · /agent", "exited Agent is explicit")
    eq(byPane[2].priority, 3, "exited Agent not classified failed")

    -- Missing fields and unknown states never throw or become an invented idle state.
    local sparse = view.build({ panes = { { pane = 99 }, {} } })
    eq(#sparse, 2, "sparse panes are tolerated")
    eq(sparse[1].detail, "面板", "missing kind remains native pane status")
    eq(sparse[1].icon, "puzzle", "unknown native pane icon")
    eq(sparse[1].pane, nil, "missing pane id tolerated")
    eq(#view.build({}), 0, "absent collections are tolerated")
    eq(#view.build(nil), 0, "missing options are tolerated")

    local ordered = view.build({
        panes = {
            { pane = 30, kind = "terminal", tab = 1 },
            { pane = 31, kind = "terminal", tab = 2 },
            { pane = 32, kind = "terminal", tab = 3 },
            { pane = 33, kind = "terminal", parked = true },
            { pane = 34, kind = "terminal", tab = 3 },
            { pane = 35, kind = "terminal", tab = 3 },
        },
        tabs = {
            { id = 1, session = 11, position = 1 },
            { id = 2, session = 12, position = 5 },
            { id = 3, session = 13, position = 2 },
        },
        sessions = {
            { id = 11, current = true },
            { id = 12 },
            { id = 13, current = true },
        },
        hosts = {
            { id = "old", kind = "local", panes = { 30 } },
            { id = "current", kind = "local", current = true, panes = { 31,32,33,34,35,34 } },
        },
    })
    eq(ordered[1].pane, 32, "current host and session then pane id")
    eq(ordered[2].pane, 34, "same position sorts by pane id")
    eq(ordered[3].pane, 35, "same-level pane position and id order")
    eq(ordered[4].pane, 31, "current host precedes current session")
    eq(ordered[5].pane, 33, "parked sorts after visible peers")
    eq(ordered[6].pane, 30, "current session follows current host")

    local iconFor = function(command)
        return view.build({
            panes = { { pane = 1, kind = "agent" } },
            agents = { { pane = 1, command = command } },
        })[1].icon
    end
    eq(iconFor("/bin/codex"), "app-codex", "codex icon mapping")
    eq(view.build({ panes = {
        { pane = 71, kind = "terminal", running = { line = "working", ms = 12 } },
    } })[1].detail, "运行中", "running record means terminal is running")
    eq(view.build({ panes = {
        { pane = 72, kind = "agent" },
    } })[1].detail, "状态未知", "agent pane without AgentBlock has unknown status")
    eq(iconFor("/bin/hermes"), "app-hermes", "hermes icon mapping")
    eq(iconFor(nil), "app-omp", "unknown Agent command icon fallback")
end
