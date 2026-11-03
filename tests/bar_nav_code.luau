return function(bar, view, tools, tern, eq, truth)
    local state
    local function setup(opts)
        opts = opts or {}
        state = {
            hosts = opts.hosts or {
                { id = "local", kind = "local", current = true, panes = { 1, 2 } },
                { id = "remote", kind = "remote", state = "connected", panes = { 3 } },
            },
            sessions = opts.sessions or {
                { id = 10, current = true }, { id = 20 },
            },
            tabs = opts.tabs or {
                { id = 100, session = 10, position = 1 },
                { id = 200, session = 20, position = 1 },
                { id = 300, session = 20, position = 2 },
            },
            panes = opts.panes or {
                { pane = 1, kind = "terminal", title = "one", tab = 100 },
                { pane = 2, kind = "terminal", title = "two", tab = 200 },
                { pane = 3, kind = "terminal", title = "remote", tab = 300 },
            },
            agents = {}, focused = 1, currentHost = "local", currentSession = 10,
            calls = {}, toasts = {}, picker = nil, restoreResult = "unmanaged",
            files = opts.files or {}, repos = opts.repos or {},
        }
        local function call(name, ...)
            table.insert(state.calls, { name, ... })
            if state.fail == name then error(name .. " failed") end
            return true
        end
        local cx = {
            hosts = {
                list = function()
                    if state.failCollect then error("host list failed") end
                    return state.hosts
                end,
                current = function()
                    for _, host in ipairs(state.hosts) do
                        if host.id == state.currentHost then return host end
                    end
                    return nil
                end,
                switch = function(_, id) call("host", id); state.currentHost = id; return true end,
            },
            sessions = {
                list = function() return state.sessions end,
                current = function()
                    for _, session in ipairs(state.sessions) do
                        if session.id == state.currentSession then return session end
                    end
                    return nil
                end,
                switch = function(_, id) call("session", id); state.currentSession = id; return true end,
            },
            session = {
                tabs = function() return state.tabs end,
                panes = function() return state.panes end,
                focused = function() return state.focused end,
            },
            agents = { list = function() return state.agents end },
            git = {
                repo = function(_, cwd)
                    local repo = state.repos[cwd]
                    local err
                    if not repo then err = "not a repository" end
                    return { next = function(_, callback)
                        callback(repo, err, nil)
                    end }
                end,
            },
            layout = {
                focus = function(_, pane) call("focus", pane); state.focused = pane; return true end,
                unpark = function(_, pane) call("unpark", pane); for _, row in ipairs(state.panes) do
                    if row.pane == pane then row.parked = false; row.tab = 100 end
                end; return true end,
            },
            toast = function(_, kind, title, detail)
                table.insert(state.toasts, { kind, title, detail })
            end,
            pick = function(_, options)
                if state.failPick then error("pick failed") end
                table.insert(state.calls, { "pick", options })
                state.picker = options
                return { next = function(_, callback)
                    if state.failNext then error("next failed") end
                    state.callback = callback
                end }
            end,
        }
        return cx
    end
    local function select(cx, paneId)
        local chosen
        for _, item in ipairs(state.picker.items) do if item.pane == paneId then chosen = item end end
        assert(chosen, "missing picker item " .. tostring(paneId))
        state.callback(chosen, nil, cx)
    end
    local function count(name)
        local n = 0
        for _, entry in ipairs(state.calls) do if entry[1] == name then n += 1 end end
        return n
    end
    local function clearCalls() state.calls = {}; state.toasts = {} end

    tern.fs = {
        exists = function(path) return state.files[path] ~= nil end,
        read = function(path)
            local content = state.files[path]
            if type(content) ~= "string" then error("not a regular file: " .. path) end
            return content
        end,
    }
    tern.timer = function(_, callback) return { cancel = function() end } end
    local commands = {}
    tern.command = function(command) commands[command.id] = command end
    bar.register({ barKeybinding = "ctrl+alt+k" }, nil)
    local command = commands.kiku_bar
    local cx = setup()
    command.run(cx)
    truth(#state.picker.items == 3, "all connected panes offered")

    local picksBefore = count("pick")
    bar.open(cx)
    eq(count("pick"), picksBefore, "single flight avoids second picker")
    eq(state.toasts[1][1], "info", "duplicate opening reports without navigating")
    state.callback(nil, nil, cx)
    clearCalls()
    bar.open(cx)
    eq(count("pick"), 1, "cancel releases single flight")
    state.callback(nil, nil, cx)
    state.callback = nil

    -- Focus within another session switches session before focus, without host switch.
    command.run(cx)
    clearCalls()
    select(cx, 2)
    eq(state.calls[1][1], "session", "session switches before focusing")
    eq(state.calls[2][1], "focus", "target focused after session switch")
    eq(state.calls[2][2], 2, "focus uses current pane identity")

    -- Cancel and missing config have no navigation side effects.
    cx = setup()
    command.run(cx)
    clearCalls()
    state.callback(nil, nil, cx)
    eq(count("host") + count("session") + count("focus") + count("unpark"), 0, "cancel has no side effects")
    local badCommands = {}
    tern.command = function(item) badCommands[item.id] = item end
    bar.register({ barKeybinding = "" }, "bad config")
    eq(#badCommands.kiku_bar.keys, 0, "empty key disables binding")
    state.picker = nil
    badCommands.kiku_bar.run(cx)
    eq(state.toasts[#state.toasts][1], "error", "config error is reported")
    eq(state.picker, nil, "config error does not open picker")

    -- Empty candidate result tells user and never passes empty items to native picker.
    cx = setup({ panes = {}, hosts = {} })
    bar.open(cx)
    eq(count("pick"), 0, "empty candidates do not call picker")
    eq(state.toasts[1][1], "info", "empty candidates are reported")

    -- Pane disappearance and host reassignment invalidate the selected snapshot.
    cx = setup()
    bar.open(cx)
    state.panes[2] = nil
    select(cx, 2)
    eq(state.toasts[#state.toasts][1], "error", "closed target is reported")
    eq(count("focus"), 0, "closed pane not focused")
    cx = setup()
    bar.open(cx)
    table.insert(state.hosts[2].panes, 2)
    select(cx, 2)
    eq(state.toasts[#state.toasts][1], "error", "ambiguous host is reported")
    eq(count("focus"), 0, "ambiguous host not focused")
    cx = setup()
    bar.open(cx)
    table.remove(state.hosts[1].panes, 2)
    table.insert(state.hosts[2].panes, 2)
    state.hosts[2].state = "connected"
    select(cx, 2)
    eq(state.toasts[#state.toasts][1], "error", "host reassignment is reported")
    eq(count("host"), 0, "stale host choice is not followed")

    -- A disconnected remote host is rejected and a cross-host switch precedes focus.
    cx = setup()
    bar.open(cx)
    state.hosts[2].state = "disconnected"
    select(cx, 3)
    eq(state.toasts[#state.toasts][1], "error", "disconnected host is reported")
    eq(count("host"), 0, "disconnected host not switched")
    cx = setup()
    bar.open(cx)
    clearCalls()
    select(cx, 3)
    eq(state.calls[1][1], "host", "host switches before session/focus")
    eq(state.calls[2][1], "session", "session switches after host")
    eq(state.calls[3][1], "focus", "focus follows host and session")
    cx = setup()
    bar.open(cx)
    state.panes[2].tab = 100
    clearCalls()
    select(cx, 2)
    eq(count("session"), 0, "same-pane session migration follows current position")
    eq(state.calls[1][1], "focus", "migrated pane is focused in new position")

    -- Snapshot state changes are detected in both directions for parked panes.
    cx = setup()
    bar.open(cx)
    state.panes[2].parked = true
    select(cx, 2)
    eq(state.toasts[#state.toasts][1], "error", "newly parked pane is reported")
    eq(count("unpark"), 0, "does not silently restore newly parked pane")
    cx = setup({ panes = {
        { pane = 1, kind = "terminal", tab = 100 },
        { pane = 2, kind = "terminal", parked = true },
    } })
    cx.hosts.list = function() return state.hosts end
    state.hosts = { { id = "local", kind = "local", current = true, panes = { 1, 2 } } }
    bar.open(cx)
    state.panes[2].parked = false
    state.panes[2].tab = 100
    clearCalls()
    select(cx, 2)
    eq(count("unpark"), 0, "previously parked now visible is not unparked again")
    eq(count("focus"), 1, "previously parked now visible is focused")

    -- Native unpark fallback for unmanaged and managed-without-landing panes.
    cx = setup({ panes = {
        { pane = 1, kind = "terminal", tab = 100 },
        { pane = 2, kind = "terminal", parked = true },
    }, hosts = { { id = "local", kind = "local", current = true, panes = { 1, 2 } } } })
    bar.open(cx)
    clearCalls()
    select(cx, 2)
    eq(state.calls[1][1], "unpark", "unmanaged parked pane uses native unpark")
    eq(state.calls[2][1], "focus", "unpark focuses only when needed")

    local restoreCalls = 0
    tools.restoreSelected = function(_, pane)
        restoreCalls += 1
        eq(pane, 2, "restoreSelected receives selected pane")
        return state.restoreResult, "restore detail"
    end
    for _, result in ipairs({ "restored", "failed", "fallback", "unmanaged" }) do
        cx = setup({ panes = {
            { pane = 1, kind = "terminal", tab = 100 },
            { pane = 2, kind = "terminal", parked = true },
        }, hosts = { { id = "local", kind = "local", current = true, panes = { 1, 2 } } } })
        state.restoreResult = result
        bar.open(cx)
        clearCalls()
        select(cx, 2)
        if result == "restored" or result == "failed" then
            eq(count("unpark"), 0, result .. " restore does not native unpark")
        else
            eq(count("unpark"), 1, result .. " uses native fallback")
        end
    end
    eq(restoreCalls, 4, "managed restore status dispatch")

    cx = setup({ panes = {
        { pane = 1, kind = "terminal", tab = 100 },
        { pane = 2, kind = "terminal", parked = true, exited = 7 },
    }, hosts = { { id = "local", kind = "local", current = true, panes = { 1, 2 } } } })
    bar.open(cx)
    clearCalls()
    local callsBeforeExited = restoreCalls
    select(cx, 2)
    eq(restoreCalls, callsBeforeExited, "exited parked pane bypasses managed restore")
    eq(count("unpark"), 1, "exited pane uses native unpark directly")

    cx = setup({ panes = {
        { pane = 1, kind = "terminal", tab = 100 },
        { pane = 2, kind = "terminal", parked = true },
    }, hosts = { { id = "local", kind = "local", current = true, panes = { 1, 2 } } } })
    state.restoreResult = "failed"
    bar.open(cx)
    clearCalls()
    select(cx, 2)
    eq(count("unpark"), 0, "failed managed restore does not unpark")
    state.restoreResult = "unmanaged"
    cx = setup({ panes = {
        { pane = 1, kind = "terminal", tab = 100 },
        { pane = 3, kind = "terminal", parked = true },
    }, hosts = {
        { id = "local", kind = "local", current = true, panes = { 1 } },
        { id = "remote", kind = "remote", state = "connected", panes = { 3 } },
    } })
    local restoreCountBeforeRemote = restoreCalls
    bar.open(cx)
    clearCalls()
    select(cx, 3)
    eq(restoreCalls, restoreCountBeforeRemote, "remote parked pane bypasses local tool registry")
    eq(state.calls[1][1], "host", "remote parked pane switches host before unpark")
    eq(state.calls[2][1], "unpark", "remote parked pane uses native unpark")

    cx = setup({ panes = {
        { pane = 1, kind = "terminal", tab = 100 },
        { pane = 2, kind = "terminal", parked = true },
    }, hosts = { { id = "local", kind = "local", current = true, panes = { 1, 2 } } } })
    state.fail = "focus"
    bar.open(cx)
    clearCalls()
    select(cx, 2)
    eq(state.panes[2].parked, false, "focus failure preserves completed unpark")
    eq(count("unpark"), 1, "focus failure is not retried or rolled back")

    -- Switch/tool partial failure reports and never rolls back completed actions.
    cx = setup()
    bar.open(cx)
    state.fail = "session"
    clearCalls()
    select(cx, 2)
    eq(state.calls[1][1], "session", "failed session is attempted")
    eq(count("focus"), 0, "failure stops before focus")
    eq(state.toasts[#state.toasts][1], "error", "partial failure is reported")

    -- Callback error and exception release the picker flight for another invocation.
    cx = setup()
    bar.open(cx)
    state.callback(nil, "picker failed", cx)
    clearCalls()
    bar.open(cx)
    eq(count("pick"), 1, "picker error releases single flight")
    state.callback(nil, nil, cx)
    cx = setup()
    bar.open(cx)
    state.fail = "focus"
    select(cx, 1)
    clearCalls()
    bar.open(cx)
    eq(count("pick"), 1, "navigation exception releases single flight")
    state.callback(nil, nil, cx)

    cx = setup()
    state.failCollect = true
    bar.open(cx)
    eq(count("pick"), 0, "snapshot failure does not open picker")
    state.failCollect = false
    clearCalls()
    bar.open(cx)
    eq(count("pick"), 1, "snapshot failure releases single flight")
    state.callback(nil, nil, cx)

    cx = setup()
    state.failPick = true
    bar.open(cx)
    eq(count("pick"), 0, "pick exception is reported without a picker")
    state.failPick = false
    clearCalls()
    bar.open(cx)
    eq(count("pick"), 1, "pick exception releases single flight")
    state.callback(nil, nil, cx)

    cx = setup()
    state.failNext = true
    bar.open(cx)
    eq(count("pick"), 1, "next exception follows picker creation")
    state.failNext = false
    clearCalls()
    bar.open(cx)
    eq(count("pick"), 1, "next exception releases single flight")
    state.callback(nil, nil, cx)

    -- Linked worktrees resolve the project from the main worktree directory.
    cx = setup({
        panes = {
            { pane = 1, kind = "terminal", title = "feature", tab = 100,
              cwd = "/repo/feature/src" },
        },
        files = { ["/repo/feature/.git"] = "gitdir: /repo/main/.git/worktrees/feature\n" },
        repos = { ["/repo/feature/src"] = { root = "/repo/feature", branch = "feature/x" } },
    })
    bar.open(cx)
    eq(#state.picker.items, 1, "one linked worktree pane offered")
    local linked = state.picker.items[1].label
    truth(linked:find("src", 1, true) and linked:find("main", 1, true),
        "linked worktree shows its directory and shared project name")
    eq(linked:find("src", 1, true) < linked:find("main", 1, true), true,
        "project name follows the worktree directory")
    state.callback(nil, nil, cx)

    -- The main worktree already names the project, so it is not repeated.
    cx = setup({
        panes = { { pane = 1, kind = "terminal", title = "shell", tab = 100, cwd = "/repo/main" } },
        files = { ["/repo/main/.git"] = true },
        repos = { ["/repo/main"] = { root = "/repo/main", branch = "trunk" } },
    })
    bar.open(cx)
    local mainLabel, mainCount = state.picker.items[1].label, 0
    for _ in mainLabel:gmatch("main") do mainCount += 1 end
    eq(mainCount, 1, "main worktree shows the project name once")
    state.callback(nil, nil, cx)

    -- A directory outside Git keeps its directory-only metadata.
    cx = setup({
        panes = { { pane = 1, kind = "terminal", title = "shell", tab = 100, cwd = "/tmp/plain" } },
        hosts = { { id = "local", kind = "local", current = true, panes = { 1 } } },
    })
    bar.open(cx)
    local plainLabel = state.picker.items[1].label
    eq(plainLabel:find("\n", 1, true) ~= nil and plainLabel:find("·", 1, true) == nil, true,
        "non-Git directory gains no project name")
    state.callback(nil, nil, cx)

    -- A gitdir outside a worktrees directory (a submodule) is its own project.
    cx = setup({
        panes = { { pane = 1, kind = "terminal", title = "shell", tab = 100, cwd = "/repo/lib/src" } },
        files = { ["/repo/lib/.git"] = "gitdir: /repo/.git/modules/lib\n" },
        repos = { ["/repo/lib/src"] = { root = "/repo/lib", branch = "trunk" } },
    })
    bar.open(cx)
    truth(state.picker.items[1].label:find("src  ·  lib", 1, true),
        "submodule resolves its own repository directory")
    state.callback(nil, nil, cx)

    -- A relative gitdir pointer is normalized before naming the main worktree.
    cx = setup({
        panes = { { pane = 1, kind = "terminal", title = "shell", tab = 100,
            cwd = "/repo/main/wt/feature" } },
        hosts = { { id = "local", kind = "local", current = true, panes = { 1 } } },
        files = { ["/repo/main/wt/feature/.git"] = "gitdir: ../../.git/worktrees/feature\n" },
        repos = { ["/repo/main/wt/feature"] = { root = "/repo/main/wt/feature", branch = "trunk" } },
    })
    bar.open(cx)
    local relative = state.picker.items[1].label
    truth(relative:find("main", 1, true) and not relative:find("..", 1, true),
        "relative gitdir resolves to the main worktree directory")
    state.callback(nil, nil, cx)
end
