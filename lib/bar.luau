local tern = require("tern")
local view = require("./bar_view")
local tools = require("./tools")

local M = {}
local opening = false

local function toast(cx, kind, title, detail)
    pcall(function() cx:toast(kind, title, detail) end)
end

local function finish(token)
    if opening == token then opening = false end
end

local function fail(cx, title, err)
    toast(cx, "error", title, tostring(err or "operation failed"))
end

local function collect(cx)
    return {
        hosts = cx.hosts:list(),
        sessions = cx.sessions:list(),
        tabs = cx.session:tabs(),
        panes = cx.session:panes(),
        agents = cx.agents:list(),
        focusedPane = cx.session:focused(),
    }
end

local function paneId(pane)
    if type(pane) ~= "table" then return nil end
    return pane.pane or pane.id
end

local function hostContains(host, id)
    for _, member in ipairs(host.panes or {}) do
        local memberId = type(member) == "table" and (member.pane or member.id) or member
        if memberId == id then return true end
    end
    return false
end

local function findPane(panes, id)
    for _, pane in ipairs(panes or {}) do
        if paneId(pane) == id then return pane end
    end
    return nil
end

local function findHost(hosts, id)
    local found, count = nil, 0
    for _, host in ipairs(hosts or {}) do
        if hostContains(host, id) then
            found, count = host, count + 1
        end
    end
    if count == 1 then return found, count end
    return nil, count
end

local function tabFor(tabs, id)
    for _, tab in ipairs(tabs or {}) do
        if tab.id == id then return tab end
    end
    return nil
end

local function sessionForTab(tabs, tabId)
    local tab = tabFor(tabs, tabId)
    return tab and tab.session or nil
end

local function checkedTarget(cx, item)
    local panes = cx.session:panes()
    local hosts = cx.hosts:list()
    local tabs = cx.session:tabs()
    local sessions = cx.sessions:list()
    local currentHost = cx.hosts:current()
    local focused = cx.session:focused()
    local pane = findPane(panes, item.pane)
    if not pane then
        return nil, "pane is gone", "nothing was switched"
    end
    local host, hostMatches = findHost(hosts, item.pane)
    if hostMatches ~= 1 or not host or host.id ~= item.hostId or host.kind ~= item.hostKind then
        return nil, "host changed", "could not confirm one host for that pane; nothing was switched"
    end
    if host.kind ~= "local" and host.state ~= "connected" then
        return nil, "host is not connected", "reconnect in Tern, then reopen Kiku Bar"
    end
    if item.parked ~= true and pane.parked == true then
        return nil, "pane is parked now", "reopen Kiku Bar and confirm again"
    end
    local tab = pane.parked == true and nil or pane.tab
    local sessionId = tab and sessionForTab(tabs, tab) or nil
    if tab and not sessionId then
        return nil, "location changed", "could not confirm the session of that tab; nothing was switched"
    end
    if sessionId then
        local exists = false
        for _, session in ipairs(sessions or {}) do
            if session.id == sessionId then exists = true; break end
        end
        if not exists then
            return nil, "location changed", "that session is closed; nothing was switched"
        end
    end
    return {
        pane = pane, host = host, tab = tab, session = sessionId,
        currentHost = currentHost, focused = focused,
    }
end

local function switch(cx, method, current, id, title)
    local ok, result, err = pcall(method, id)
    if not ok then
        fail(cx, title, result)
        return false
    end
    if result == false then
        fail(cx, title, err)
        return false
    end
    local checked, value = pcall(current)
    if not checked or not value or value.id ~= id then
        fail(cx, title, checked and "the target did not become current" or value)
        return false
    end
    return true
end

local function navigate(cx, item)
    local ok, target, title, detail = pcall(checkedTarget, cx, item)
    if not ok then
        fail(cx, "cannot confirm the target pane", target)
        return
    end
    if not target then
        toast(cx, "error", title, detail)
        return
    end

    if target.currentHost == nil or target.currentHost.id ~= target.host.id then
        if not switch(cx, function(id) return cx.hosts:switch(id) end,
            function() return cx.hosts:current() end, target.host.id, "cannot switch host") then return end
    end

    if target.pane.parked == true then
        if item.hostKind == "local" and target.pane.exited == nil then
            local restoreOk, status, restoreError = pcall(tools.restoreSelected, cx, item.pane)
            if not restoreOk then
                fail(cx, "cannot restore tool", status)
                return
            end
            if status == "restored" or status == "failed" then return end
            if status ~= "unmanaged" and status ~= "fallback" then
                fail(cx, "cannot restore tool", restoreError or "unknown restore state")
                return
            end
        end
        local unparkOk, result, unparkError = pcall(function() return cx.layout:unpark(item.pane) end)
        if not unparkOk or result == false then
            fail(cx, "cannot restore pane", unparkOk and unparkError or result)
            return
        end
        local focusedOk, nowFocused = pcall(function() return cx.session:focused() end)
        if not focusedOk then
            fail(cx, "pane restored but focus is unknown", nowFocused)
            return
        end
        if nowFocused ~= item.pane then
            local focusOk, focusResult, focusError = pcall(function() return cx.layout:focus(item.pane) end)
            if not focusOk or focusResult == false then
                fail(cx, "pane restored but not focused", focusOk and focusError or focusResult)
            end
        end
        return
    end

    if target.session then
        local sessionOk, currentSession = pcall(function() return cx.sessions:current() end)
        if not sessionOk then
            fail(cx, "cannot confirm the current session", currentSession)
            return
        end
        if not currentSession or currentSession.id ~= target.session then
            if not switch(cx, function(id) return cx.sessions:switch(id) end,
                function() return cx.sessions:current() end, target.session, "cannot switch session") then
                return
            end
        end
    end

    local focusOk, result, focusError = pcall(function() return cx.layout:focus(item.pane) end)
    if not focusOk or result == false then fail(cx, "cannot focus the target pane", focusOk and focusError or result) end
end

local function basename(path)
    if type(path) ~= "string" or path == "" then return "" end
    local trimmed = path:gsub("/+$", "")
    if trimmed == "" then return "/" end
    return trimmed:match("([^/]+)$") or trimmed
end

local function normalize(path)
    local absolute = path:sub(1, 1) == "/"
    local segments = {}
    for segment in path:gmatch("[^/]+") do
        if segment == ".." then
            if #segments > 0 and segments[#segments] ~= ".." then
                segments[#segments] = nil
            elseif not absolute then
                segments[#segments + 1] = ".."
            end
        elseif segment ~= "." then
            segments[#segments + 1] = segment
        end
    end
    local joined = table.concat(segments, "/")
    if absolute then return "/" .. joined end
    return joined
end

--- Every worktree of one repository shares its main worktree's directory name.
--- A linked worktree's `.git` file points into <main>/.git/worktrees/<name>;
--- other layouts (a main worktree, a submodule, a separate Git directory) name
--- the repository by their own root. Unreadable or bare layouts stay unnamed.
local function projectName(root)
    if type(root) ~= "string" or root == "" then return nil end
    local gitPath = root .. "/.git"
    local existsOk, exists = pcall(tern.fs.exists, gitPath)
    if not existsOk or not exists then return nil end
    local readOk, content = pcall(tern.fs.read, gitPath, 4096)
    if not readOk then return basename(root) end
    local gitdir = type(content) == "string" and content:match("^gitdir:%s*(.-)%s*$") or nil
    if not gitdir or gitdir == "" then return basename(root) end
    if gitdir:sub(1, 1) ~= "/" then gitdir = root .. "/" .. gitdir end
    gitdir = normalize(gitdir)
    local common = gitdir:match("^(.*)/worktrees/[^/]+$")
    if not common then return basename(root) end
    if basename(common) ~= ".git" then return nil end
    local mainRoot = common:match("^(.*)/[^/]+$")
    if not mainRoot or mainRoot == "" or mainRoot == "/" then return nil end
    return basename(mainRoot)
end

--- Branches come from Git, not the pane snapshot: ask once per local cwd and
--- open the picker when they settle. A short timer keeps a slow repository from
--- holding the bar back; unknown branches simply drop their segment.
local function localCwds(snapshot)
    local cwds, seen = {}, {}
    for _, pane in ipairs(snapshot.panes or {}) do
        for _, host in ipairs(snapshot.hosts or {}) do
            local member = false
            for _, id in ipairs(host.panes or {}) do
                if id == pane.pane then member = true; break end
            end
            if member then
                local cwd = pane.cwd
                if host.kind == "local" and type(cwd) == "string" and cwd:sub(1, 1) == "/"
                    and not seen[cwd] then
                    seen[cwd] = true
                    cwds[#cwds + 1] = cwd
                end
                break
            end
        end
    end
    return cwds
end

local function openPicker(cx, token, snapshot)
    local built, items = pcall(view.build, snapshot)
    if not built then
        finish(token)
        fail(cx, "cannot open Kiku Bar", items)
        return
    end
    if #items == 0 then
        finish(token)
        toast(cx, "info", "no panes to switch to")
        return
    end
    local ok, picker = pcall(function()
        return cx:pick({
            placeholder = "Kiku Bar: Search panes and agents",
            icon = "list",
            action = "jump",
            items = items,
        })
    end)
    if not ok then
        finish(token)
        fail(cx, "cannot open Kiku Bar", picker)
        return
    end
    local callbackOk, callbackError = pcall(function()
        picker:next(function(item, err, nextCx)
            if opening ~= token then return end
            if not nextCx then
                finish(token)
                return
            end
            if err then
                finish(token)
                fail(nextCx, "Kiku Bar selection failed", err)
                return
            end
            if item == nil then
                finish(token)
                return
            end
            local selectedOk, selectedError = pcall(navigate, nextCx, item)
            finish(token)
            if not selectedOk then fail(nextCx, "Kiku Bar jump failed", selectedError) end
        end)
    end)
    if not callbackOk then
        finish(token)
        fail(cx, "cannot open Kiku Bar", callbackError)
    end
end

function M.open(cx)
    if opening then
        toast(cx, "info", "Kiku Bar is open", "finish it or press Esc first")
        return
    end
    local token = {}
    opening = token
    local collected, snapshot = pcall(collect, cx)
    if not collected then
        finish(token)
        fail(cx, "cannot open Kiku Bar", snapshot)
        return
    end

    local cwds = localCwds(snapshot)
    if #cwds == 0 then
        openPicker(cx, token, snapshot)
        return
    end
    local branches, projects, pending, settled = {}, {}, #cwds, false
    local lastCx = cx
    local guard
    local function done(nextCx)
        if settled then return end
        settled = true
        if guard then pcall(function() guard:cancel() end) end
        if opening ~= token then return end
        if nextCx then lastCx = nextCx end
        snapshot.branches, snapshot.projects = branches, projects
        openPicker(lastCx, token, snapshot)
    end
    guard = tern.timer(300, function(nextCx) done(nextCx) end)
    for _, cwd in ipairs(cwds) do
        cx.git:repo(cwd):next(function(repo, err, nextCx)
            if opening ~= token then return end
            if nextCx then lastCx = nextCx end
            if repo and not err then
                if type(repo.branch) == "string" and repo.branch ~= "" then
                    branches[cwd] = repo.branch
                end
                local project = projectName(repo.root)
                if project and project ~= "" then projects[cwd] = project end
            end
            pending -= 1
            if pending <= 0 then done(nextCx) end
        end)
    end
end

function M.register(config, configError)
    tern.command({
        id = "kiku_bar", title = "Kiku: Jump to Pane", group = "Kiku 助手",
        keys = config.barKeybinding ~= "" and { config.barKeybinding } or {},
        run = function(cx)
            if configError then
                toast(cx, "error", "Kiku config error", configError)
                return
            end
            M.open(cx)
        end,
    })
end

return M
