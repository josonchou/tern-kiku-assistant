return function(view, eq)
    local function fixture()
        return {
            panes = {
                { pane = 1, kind = "terminal", title = "shell", program = "/bin/zsh", cwd = "/work", busy = true, tab = 11 },
                { pane = 2, kind = "agent", block = "agent", title = "Claude", cwd = "/agent", tab = 11 },
                { pane = 3, kind = "agent", block = "agent", title = "Needs input", tab = 12, error = "failed" },
                { pane = 4, kind = "git", title = "Git", tab = 13 },
                { pane = 5, kind = "terminal", title = "parked", parked = true, tab = 11 },
                { pane = 6, kind = "terminal", tab = 11 },
                { pane = 7, kind = "carly", tab = 11 },
                { pane = 8, kind = "plugin", block = "kiku.agents", tab = 11 },
                { pane = 9, kind = "terminal", title = "Duplicate", tab = 11 },
                { pane = 10, kind = "terminal", title = "Duplicate", tab = 11 },
                { pane = 14, kind = "agent", title = "", tab = 11, error = "failure" },
                { pane = 15, kind = "terminal", title = "", program = "/bin/fish", exited = true, tab = 11 },
                { pane = 16, kind = "agent", tab = 11 },
            },
            agents = {
                { pane = 2, state = "working", command = "/usr/bin/claude" },
                { pane = 3, state = "waiting_input", delivery_error = "oops" },
                { pane = 14, state = "unknown" },
                { pane = 16, state = "unknown" },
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
                { id = "local", kind = "local", name = "本机", current = true,
                  panes = { 1, 2, 3, 4, 5, 7, 8, 9, 10, 14, 15, 16 } },
            },
            branches = { ["/work"] = "feature/x" },
            focusedPane = 1,
        }
    end

    local function contains(value, part)
        return type(value) == "string" and value:find(part, 1, true) ~= nil
    end
    local function index(items)
        local out = {}
        for _, item in ipairs(items) do out[item.pane] = item end
        return out
    end

    local opts = fixture()
    local items = view.build(opts)
    local byPane = index(items)
    eq(#items, 11, "Carly and the Kiku sidebar are omitted")
    eq(byPane[3].priority, 1, "waiting Agent outranks everything")
    eq(byPane[14].priority, 2, "recorded error is its own bucket")
    eq(byPane[2].priority, 3, "other Agents follow")
    eq(items[1].pane, 3, "waiting Agent sorts first")
    eq(items[2].pane, 14, "error Agent follows waiting")
    eq(items[3].pane, 2, "working Agent follows errors")

    eq(byPane[3].detail:find("waiting", 1, true), 1, "waiting status precedes session metadata")
    eq(contains(byPane[3].detail, "error"), false, "waiting still takes precedence over recorded errors")
    eq(contains(byPane[3].detail, "Other"), true, "session name belongs to detail")
    eq(byPane[1].detail:find("working", 1, true), 1, "status comes first so session truncation cannot hide it")
    eq(contains(byPane[1].detail, "Main"), true, "known status keeps its session name")
    eq(byPane[4].detail, "Main", "session appears in detail when runtime status is absent")
    eq(byPane[5].sessionId, nil, "parked pane has no invented session")
    eq(byPane[5].tab, nil, "parked pane has no invented tab")
    eq(byPane[5].detail, "", "parked pane has neither invented session nor unknown status")
    eq(byPane[6].detail, "Main", "unknown terminal state preserves its session name")
    eq(contains(byPane[15].detail, "exited"), true, "exited status remains visible")
    eq(contains(byPane[15].detail, "Main"), true, "exited status retains session name")
    eq(contains(byPane[14].detail, "error"), true, "recorded error remains visible over unknown")
    eq(contains(byPane[14].detail, "Main"), true, "error status retains session name")
    eq(byPane[16].detail, "Main", "unknown Agent remains available without status text")
    eq(contains(byPane[1].label, "Main"), false, "session name is excluded from searchable label")
    eq(contains(byPane[1].label, "feature/x"), true, "branch remains searchable")
    eq(byPane[9].label ~= byPane[10].label, true, "identical display names remain distinguishable")

    eq(byPane[2].icon, "app-claude", "agent program selects the icon")
    eq(byPane[4].icon, "branch", "native git icon")
    eq(byPane[14].icon, "app-omp", "missing agent command falls back to omp")
    eq(byPane[6].icon, "terminal", "terminal icon")
    eq(byPane[1].current, true, "focused pane is marked current")

    -- Break at the field boundary, never at punctuation inside the source title.
    local splitPane = {
        pane = 80, kind = "terminal", title = "标题·内部片段 ▣source",
        tab = 81, cwd = "/work/project",
    }
    local splitOpts = {
        panes = { splitPane },
        tabs = { { id = 81, name = "Demo tab" } },
        branches = { ["/work/project"] = "feature/branch" },
    }
    local splitLabel = view.build(splitOpts)[1].label
    eq(splitLabel:find("\n", 1, true), #splitPane.title + 1,
        "metadata starts after the complete source title")
    eq(select(2, splitLabel:gsub("\n", "")), 1, "one field boundary creates exactly two lines")
    splitOpts.tabs = {}
    splitLabel = view.build(splitOpts)[1].label
    eq(splitLabel:find("\n", 1, true), #splitPane.title + 1,
        "missing tab still starts remaining metadata on the second line")
    splitPane.cwd = nil
    splitLabel = view.build(splitOpts)[1].label
    eq(splitLabel:find("\n", 1, true), nil, "no metadata creates no empty second line")
    eq(splitLabel, splitPane.title, "source title punctuation remains unchanged")

    -- A second host names hosts on every known row and keeps ambiguity explicit.
    opts.hosts[#opts.hosts + 1] = { id = "remote", kind = "remote", state = "connected",
        name = "备用", panes = { 9 } }
    items = view.build(opts)
    byPane = index(items)
    eq(byPane[9].hostId, nil, "ambiguous host is not guessed")
    eq(byPane[9].label ~= byPane[10].label, true, "ambiguous host does not collapse separate candidates")

    -- Disconnected remote panes disappear; connected ones stay.
    opts.panes[#opts.panes + 1] = { pane = 11, kind = "terminal", tab = 11 }
    opts.hosts[#opts.hosts + 1] = { id = "offline", kind = "remote", state = "disconnected",
        name = "离线", panes = { 11 } }
    opts.panes[#opts.panes + 1] = { pane = 12, kind = "terminal", tab = 11 }
    opts.hosts[#opts.hosts + 1] = { id = "remote2", kind = "remote", state = "connected",
        name = "远程", panes = { 12 } }
    items = view.build(opts)
    byPane = index(items)
    eq(byPane[11], nil, "disconnected pane omitted")
    eq(byPane[12].hostKind, "remote", "connected remote retained")

    -- A sparse snapshot never throws or invents a state.
    local sparse = view.build({ panes = { { pane = 99 }, {} } })
    eq(#sparse, 2, "sparse panes are tolerated")
    eq(sparse[1].detail, "", "native pane with no facts has no status")
    eq(sparse[1].icon, "puzzle", "unknown native pane icon")
    eq(sparse[1].pane, nil, "missing pane id tolerated")
    eq(#view.build({}), 0, "absent collections are tolerated")
    eq(#view.build(nil), 0, "missing options are tolerated")

    -- Current host and session first, then tab order, parked last.
    local ordered = view.build({
        panes = {
            { pane = 30, kind = "terminal", tab = 1 },
            { pane = 31, kind = "terminal", tab = 2 },
            { pane = 32, kind = "terminal", tab = 3 },
            { pane = 33, kind = "terminal", parked = true },
            { pane = 34, kind = "terminal", tab = 3 },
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
            { id = "current", kind = "local", current = true, panes = { 31, 32, 33, 34 } },
        },
    })
    eq(ordered[1].pane, 32, "current host and session first, then tab order")
    eq(ordered[2].pane, 34, "same tab sorts by pane id")
    eq(ordered[3].pane, 31, "current host precedes a remote session")
    eq(ordered[4].pane, 33, "parked sorts after visible peers")
    eq(ordered[5].pane, 30, "remaining pane last")

    local iconFor = function(command)
        return view.build({
            panes = { { pane = 1, kind = "agent" } },
            agents = { { pane = 1, command = command } },
        })[1].icon
    end
    eq(iconFor("/bin/codex"), "app-codex", "codex icon mapping")
    eq(iconFor("/bin/hermes"), "app-hermes", "hermes icon mapping")
    eq(iconFor(nil), "app-omp", "unknown Agent command icon fallback")
    eq(view.build({ panes = {
        { pane = 71, kind = "terminal", running = { line = "working", ms = 12 } },
    } })[1].detail, "working", "running record means terminal is running")
    eq(view.build({ panes = {
        { pane = 72, kind = "agent" },
    } })[1].detail, "", "agent pane without AgentBlock hides unknown status")
    local function directoryLabel(cwd)
        return view.build({ panes = {
            { pane = 73, kind = "terminal", cwd = cwd },
        } })[1].label
    end
    eq(directoryLabel("/private/parent/work/"), directoryLabel("/different/work"),
        "directory context excludes parents and normalizes trailing slash")
    eq(directoryLabel("/private/parent/other") ~= directoryLabel("/different/work"), true,
        "different directory basenames remain distinguishable")
    eq(directoryLabel("/"):find("/", 1, true) ~= nil, true, "root cwd remains recognizable")
    eq(view.build({
        panes = { { pane = 74, kind = "agent" } },
        agents = { { pane = 74, state = "idle" } },
    })[1].detail, "idle", "known idle Agent remains visible")
    eq(view.build({ panes = {
        { pane = 75, kind = "terminal", busy = false },
    } })[1].detail, "idle", "explicit quiet terminal remains visible")
    eq(view.build({ panes = {
        { pane = 76, kind = "terminal", at_prompt = true },
    } })[1].detail, "idle", "terminal prompt is known idle")
    eq(view.build({ panes = {
        { pane = 77, kind = "terminal", busy = false, at_prompt = true,
          running = { line = "build", ms = 12 } },
    } })[1].detail, "working", "running command outranks idle hints")
    eq(view.build({ panes = {
        { pane = 78, kind = "terminal", busy = false, exited = 0 },
    } })[1].detail, "exited", "exit zero outranks idle hints")
    eq(view.build({ panes = {
        { pane = 79, kind = "terminal", busy = false, error = "failed" },
    } })[1].detail, "error", "recorded terminal error outranks idle hints")
end
