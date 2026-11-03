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
    eq(items[1].pane, 3, "highest-priority group sorts first")
    eq(items[2].pane, 14, "the next group begins with its most urgent member")
    eq(items[3].pane, 2, "other Agents precede ordinary members inside their group")

    eq(byPane[3].detail, "waiting", "waiting outranks recorded and delivery errors")
    eq(byPane[1].detail, "working", "a busy terminal exposes only its work state")
    eq(byPane[4].detail, "", "a native panel without runtime state has no detail")
    eq(byPane[5].sessionId, nil, "parked pane has no invented session")
    eq(byPane[5].tab, nil, "parked pane has no invented tab")
    eq(byPane[5].detail, "", "parked pane has neither invented session nor unknown status")
    eq(byPane[6].detail, "", "unknown terminal state does not fall back to session text")
    eq(byPane[15].detail, "exited", "exit zero remains a known non-error state")
    eq(byPane[14].detail, "error", "recorded error remains visible over unknown Agent state")
    eq(byPane[16].detail, "", "unknown Agent state remains empty")
    eq(contains(byPane[1].label, opts.tabs[1].name), false, "tab name is not repeated in the searchable label")
    eq(contains(byPane[1].label, opts.sessions[1].name), false, "session name is group-only context")
    eq(contains(byPane[1].label, "feature/x"), true, "branch remains searchable")
    eq(contains(byPane[1].label, "work"), true, "directory keeps the folder glyph")
    eq(contains(byPane[1].label, "feature/x"), true, "branch keeps its own glyph")
    eq(contains(byPane[1].group, opts.tabs[1].name), true, "manual tab name appears in the group heading")
    eq(contains(byPane[1].group, opts.sessions[1].name), true, "session context appears in the group heading")
    eq(contains(byPane[3].group, opts.tabs[2].title), false, "automatic tab title is not used as a group name")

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
    eq(byPane[9].group ~= byPane[10].group, true, "ambiguous host never merges with a known-host group")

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
    eq(ordered[3].pane, 31, "current host precedes an older host's session")
    eq(ordered[4].pane, 33, "current-host parked group retains its peer-order preference")
    eq(ordered[5].pane, 30, "remaining host group follows current-host groups")

    local grouped = view.build({
        panes = {
            { pane = 101, kind = "agent", tab = 1 },
            { pane = 102, kind = "agent", tab = 1, error = "failure" },
            { pane = 103, kind = "terminal", tab = 1 },
            { pane = 104, kind = "terminal", tab = 2, title = "Build" },
            { pane = 105, kind = "terminal", tab = 3, title = "Build" },
            { pane = 106, kind = "terminal", tab = 9, parked = true },
            { pane = 107, kind = "terminal" },
            { pane = 108, kind = "terminal", tab = 1, title = "Same" },
            { pane = 109, kind = "terminal", tab = 1, title = "Same" },
            { pane = 110, kind = "terminal", tab = 2, title = "Same" },
            { pane = 111, kind = "terminal", tab = 4, title = "Build·#1" },
            { pane = 112, kind = "terminal", tab = 3, title = "Build" },
        },
        agents = {
            { pane = 101, state = "waiting_input" },
            { pane = 102, state = "working" },
        },
        tabs = {
            { id = 1, session = 10, name = "Build" },
            { id = 2, session = 10, name = "Build" },
            { id = 3, session = 11, name = "Build" },
            { id = 4, session = 12, name = "Build" },
            { id = 9, session = 10, name = "Old tab" },
        },
        sessions = {
            { id = 10, name = "Main" }, { id = 11, name = "Main" },
            { id = 12, name = "Main·#1" },
        },
        hosts = {
            { id = "h1", kind = "local", panes = { 101, 102, 103, 104, 106, 107, 108, 109, 110, 111, 112 } },
            { id = "h2", kind = "remote", state = "connected", panes = { 105 } },
        },
    })
    local groupedByPane = index(grouped)
    eq(groupedByPane[101].group, groupedByPane[102].group, "waiting and ordinary members share one tab group")
    eq(groupedByPane[102].group, groupedByPane[103].group, "error and ordinary members share one tab group")
    eq(groupedByPane[104].group ~= groupedByPane[105].group, true, "same-named tabs across host/session stay distinct")
    eq(groupedByPane[104].group ~= groupedByPane[112].group, true, "same-host tabs in different sessions stay distinct")
    eq(groupedByPane[105].group ~= groupedByPane[112].group, true, "same session/tab across hosts stays distinct")
    eq(groupedByPane[106].tab, nil, "parked pane does not borrow prior tab")
    eq(groupedByPane[106].group, "Parked", "parked pane uses its own heading")
    eq(groupedByPane[107].group, "No tab", "unknown location has an explicit independent heading")
    eq(groupedByPane[108].label ~= groupedByPane[109].label, true, "same-group duplicate labels are disambiguated")
    eq(contains(groupedByPane[110].label, "·#"), false, "same label in another group is not needlessly disambiguated")
    eq(string.match(groupedByPane[104].label, "^[^\n]+"), "Build", "source title matching tab name is preserved")
    local identityHeadings = {
        groupedByPane[101].group, groupedByPane[104].group, groupedByPane[105].group,
        groupedByPane[112].group, groupedByPane[111].group,
        groupedByPane[106].group, groupedByPane[107].group,
    }
    local closedGroups, previousGroup = {}, nil
    for _, item in ipairs(grouped) do
        if item.group ~= previousGroup then
            if previousGroup then closedGroups[previousGroup] = true end
            eq(closedGroups[item.group], nil, "a tab group never reappears after another heading")
            previousGroup = item.group
        end
    end
    local headingSet = {}
    for _, heading in ipairs(identityHeadings) do
        eq(headingSet[heading], nil, "distinct identities keep unique headings even when generated names collide")
        headingSet[heading] = true
    end

    local namingOpts = {
        panes = { { pane = 201, kind = "terminal", title = "Initial pane", tab = 21 } },
        tabs = { { id = 21, session = 31, title = "Automatic tab title" } },
        sessions = { { id = 31, name = "Workspace session" } },
    }
    local unnamed = view.build(namingOpts)[1]
    eq(contains(unnamed.group, namingOpts.tabs[1].title), false, "unnamed tab does not use its automatic title")
    eq(contains(unnamed.group, tostring(namingOpts.tabs[1].id)), true, "unnamed tab exposes a distinguishing stable id")
    namingOpts.tabs[1].title = "Changed automatic title"
    namingOpts.panes[1].title = "Changed pane title"
    eq(view.build(namingOpts)[1].group, unnamed.group, "unnamed group caption survives automatic title changes")
    namingOpts.tabs[2] = { id = 22, session = 31, title = "Changed automatic title" }
    namingOpts.panes[2] = { pane = 202, kind = "terminal", tab = 22 }
    local namedByPane = index(view.build(namingOpts))
    eq(namedByPane[201].group ~= namedByPane[202].group, true, "two unnamed tabs stay distinguishable")
    namingOpts.tabs[1].name = "User chosen tab"
    local manual = index(view.build(namingOpts))[201]
    eq(contains(manual.group, namingOpts.tabs[1].name), true, "manual name replaces only the stable tab fallback")
    eq(contains(manual.group, namingOpts.sessions[1].name), true, "manual tab heading keeps its session context")

    local labelCollisions = view.build({
        panes = {
            { pane = 301, kind = "terminal", title = "Same", tab = 41 },
            { pane = 302, kind = "terminal", title = "Same", tab = 41 },
            { pane = 303, kind = "terminal", title = "Same·#1", tab = 41 },
        },
        tabs = { { id = 41, session = 51, name = "Build" } },
    })
    local visibleLabels = {}
    for _, item in ipairs(labelCollisions) do
        eq(visibleLabels[item.label], nil, "generated duplicate label never masks an existing user title")
        visibleLabels[item.label] = item.pane
    end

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

    -- The project name identifies the repository behind a linked worktree.
    local projectOpts = {
        panes = { { pane = 90, kind = "terminal", title = "feature", tab = 91,
            cwd = "/worktrees/feature/src" } },
        tabs = { { id = 91, name = "Feature" } },
        hosts = { { id = "local", kind = "local", current = true, panes = { 90 } } },
        branches = { ["/worktrees/feature/src"] = "feature/x" },
        projects = { ["/worktrees/feature/src"] = "douyu-erp" },
    }
    local projectLabel = view.build(projectOpts)[1].label
    local cwdAt = projectLabel:find("src", 1, true)
    local projectAt = projectLabel:find("douyu-erp", 1, true)
    eq(cwdAt ~= nil and projectAt ~= nil and cwdAt < projectAt, true,
        "project name follows the worktree directory")
    projectOpts.panes[1].cwd = "/worktrees/demo"
    projectOpts.projects = { ["/worktrees/demo"] = "demo" }
    projectOpts.branches = {}
    local deduped, occurrences = view.build(projectOpts)[1].label, 0
    for _ in deduped:gmatch("demo") do occurrences += 1 end
    eq(occurrences, 1, "a project matching the directory is shown once")
    projectOpts.panes[1].cwd = "/worktrees/feature"
    projectOpts.projects = { ["/worktrees/feature"] = "douyu-erp" }
    projectOpts.panes[1].parked = true
    projectOpts.panes[1].tab = nil
    local parkedLabel = view.build(projectOpts)[1].label
    eq(parkedLabel:find("douyu-erp", 1, true) < parkedLabel:find("parked", 1, true), true,
        "project name precedes the parked marker")

    -- A remote pane with the same path never inherits a local project name.
    local remoteOpts = {
        panes = {
            { pane = 91, kind = "terminal", title = "local", cwd = "/repo/main/src", tab = 1 },
            { pane = 92, kind = "terminal", title = "remote", cwd = "/repo/main/src", tab = 1 },
        },
        tabs = { { id = 1, name = "Tab" } },
        hosts = {
            { id = "local", kind = "local", current = true, panes = { 91 } },
            { id = "remote", kind = "remote", state = "connected", panes = { 92 } },
        },
        projects = { ["/repo/main/src"] = "douyu-erp" },
    }
    local remoteItems = index(view.build(remoteOpts))
    eq(contains(remoteItems[91].label, "douyu-erp"), true, "local pane shows its project")
    eq(contains(remoteItems[92].label, "douyu-erp"), false, "remote pane never inherits a local project")
end
