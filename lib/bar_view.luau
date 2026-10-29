local M = {}

local function nonempty(value)
    return type(value) == "string" and value ~= ""
end

local function basename(value)
    if not nonempty(value) then return "" end
    local trimmed = value:gsub("/+$", "")
    if trimmed == "" then return "/" end
    return trimmed:match("([^/]+)$") or trimmed
end

local function indexById(rows)
    local indexed = {}
    if type(rows) ~= "table" then return indexed end
    for _, row in ipairs(rows) do
        if type(row) == "table" and row.id ~= nil then indexed[row.id] = row end
    end
    return indexed
end

local function paneHost(hosts, paneId)
    local found, matches = nil, 0
    if paneId == nil or type(hosts) ~= "table" then return nil end
    for _, host in ipairs(hosts) do
        if type(host) == "table" and type(host.panes) == "table" then
            local contains = false
            for _, member in ipairs(host.panes) do
                local id = type(member) == "table" and (member.pane or member.id) or member
                if id == paneId then contains = true; break end
            end
            if contains then found, matches = host, matches + 1 end
        end
    end
    if matches == 1 then return found end
    return nil
end

--- Types come from identifiers Tern already uses (program names, pane kinds), so
--- rows stay language-neutral and the icon carries the visual cue.
local function kindLabel(pane, agent)
    if agent then
        local command = basename(agent.command)
        return command ~= "" and command or "agent"
    end
    if pane.kind == "terminal" or pane.kind == "agent" then
        local program = basename(pane.program)
        return program ~= "" and program or "terminal"
    end
    if nonempty(pane.kind) then return pane.kind end
    return "panel"
end

--- Known runtime states remain visible; missing facts do not imply idle.
--- Waiting outranks a recorded error.
local STATUS_TEXT = {
    waiting_input = "waiting", working = "working", idle = "idle", exited = "exited",
}

local function statusOf(pane, agent)
    if agent then
        if agent.state == "waiting_input" then return STATUS_TEXT.waiting_input end
        if nonempty(pane.error) or nonempty(agent.delivery_error) then return "error" end
        return STATUS_TEXT[agent.state] or ""
    end
    if pane.kind == "terminal" or pane.kind == "agent" then
        if pane.exited ~= nil then return STATUS_TEXT.exited end
        if nonempty(pane.error) then return "error" end
        if pane.busy == true or pane.running ~= nil then return STATUS_TEXT.working end
        if pane.busy == false or pane.at_prompt == true then return STATUS_TEXT.idle end
        return ""
    end
    return ""
end

local function paneIcon(pane, agent)
    if agent then
        local command = nonempty(agent.command) and agent.command:lower() or ""
        if command:find("claude", 1, true) then return "app-claude" end
        if command:find("codex", 1, true) then return "app-codex" end
        if command:find("hermes", 1, true) then return "app-hermes" end
        return "app-omp"
    end
    if pane.kind == "terminal" then return "terminal" end
    local icons = {
        git = "branch", file = "file-code", browser = "globe", notebook = "notebook",
        database = "database", board = "cards", plugin = "puzzle",
    }
    return icons[pane.kind] or "puzzle"
end

local function itemFor(pane, opts, tabs, sessions, agents)
    if type(pane) ~= "table" or pane.kind == "carly" or pane.block == "kiku.agents" then return nil end
    local paneId = pane.pane or pane.id
    local host = paneHost(opts.hosts, paneId)
    if host and host.kind ~= "local" and host.state ~= "connected" then return nil end

    local tabId = pane.tab
    if pane.parked == true then tabId = nil end
    local tab = tabId ~= nil and tabs[tabId] or nil
    local sessionId = tab and tab.session or nil
    local session = sessionId ~= nil and sessions[sessionId] or nil
    local agent = agents[paneId]
    local tabTitle = tab and (nonempty(tab.name) and tab.name or (nonempty(tab.title) and tab.title)) or nil
    local panelTitle = nonempty(pane.title) and pane.title or nil
    local title = panelTitle or (kindLabel(pane, agent) .. " #" .. tostring(paneId or "?"))
    local priority = 4
    if agent then
        priority = 3
        if agent.state == "waiting_input" then priority = 1
        elseif nonempty(pane.error) or nonempty(agent.delivery_error) then priority = 2 end
    end
    return {
        icon = paneIcon(pane, agent),
        current = opts.focusedPane ~= nil and opts.focusedPane == paneId,
        pane = paneId,
        hostId = host and host.id or nil,
        hostKind = host and host.kind or nil,
        sessionId = sessionId,
        tab = tabId,
        parked = pane.parked == true,
        priority = priority,
        agent = agent ~= nil,
        _title = title,
        _tabTitle = tabTitle,
        _host = host and tostring(host.name or host.id) or nil,
        _session = session and nonempty(session.name) and session.name or nil,
        _branch = nonempty(pane.cwd) and opts.branches and opts.branches[pane.cwd] or nil,
        _cwd = basename(pane.cwd),
        _hostCurrent = host ~= nil and host.current == true,
        _sessionCurrent = session ~= nil and session.current == true,
        _tabPosition = tab and tonumber(tab.position) or math.huge,
    }
end

--- Native filtering searches only label; session and status belong in detail.
-- Unicode tab U+25A3; Nerd Font branch U+E0A0 and folder U+F07B.
local function labelFor(item, hostCount)
    local parts = {}
    if nonempty(item._tabTitle) then parts[#parts + 1] = "▣" .. item._tabTitle end
    if nonempty(item._branch) then parts[#parts + 1] = "" .. item._branch end
    if nonempty(item._cwd) then parts[#parts + 1] = "" .. item._cwd end
    if item.parked then parts[#parts + 1] = "parked" end
    if hostCount > 1 or (hostCount > 0 and item.hostId == nil) then
        parts[#parts + 1] = item._host or "unknown host"
    end
    if #parts == 0 then return item._title end
    return item._title .. "\n" .. table.concat(parts, "  ·  ")
end

function M.build(opts)
    opts = type(opts) == "table" and opts or {}
    local tabs, sessions, agents = indexById(opts.tabs), indexById(opts.sessions), {}
    if type(opts.agents) == "table" then
        for _, agent in ipairs(opts.agents) do
            if type(agent) == "table" and agent.pane ~= nil then agents[agent.pane] = agent end
        end
    end
    local out = {}
    if type(opts.panes) == "table" then
        for _, pane in ipairs(opts.panes) do
            local item = itemFor(pane, opts, tabs, sessions, agents)
            if item then
                item._status = statusOf(pane, agents[item.pane])
                out[#out + 1] = item
            end
        end
    end

    -- Count reachable hosts, not only hosts that produced a row: an ambiguous
    -- pane may be the only member of a second host.
    local hostCount = 0
    for _, host in ipairs(opts.hosts or {}) do
        if host.kind == "local" or host.state == "connected" then hostCount += 1 end
    end

    for _, item in ipairs(out) do
        item.detail = item._status
        if nonempty(item._session) then
            if item.detail ~= "" then
                item.detail ..= "·" .. item._session
            else
                item.detail = item._session
            end
        end
        item._label = labelFor(item, hostCount)
    end

    table.sort(out, function(a, b)
        if a.priority ~= b.priority then return a.priority < b.priority end
        if a._hostCurrent ~= b._hostCurrent then return a._hostCurrent end
        if a._sessionCurrent ~= b._sessionCurrent then return a._sessionCurrent end
        if a.parked ~= b.parked then return not a.parked end
        if a._tabPosition ~= b._tabPosition then return a._tabPosition < b._tabPosition end
        if type(a.pane) == "number" and type(b.pane) == "number" then return a.pane < b.pane end
        return tostring(a.pane or "") < tostring(b.pane or "")
    end)

    local totals, seen = {}, {}
    for _, item in ipairs(out) do totals[item._label] = (totals[item._label] or 0) + 1 end
    for _, item in ipairs(out) do
        local label = item._label
        if totals[label] > 1 then
            seen[label] = (seen[label] or 0) + 1
            label = label .. "·#" .. tostring(seen[label])
        end
        item.label = label
        item._title, item._tabTitle, item._host = nil, nil, nil
        item._session, item._branch, item._cwd = nil, nil, nil
        item._label, item._status = nil, nil
        item._hostCurrent, item._sessionCurrent, item._tabPosition = nil, nil, nil
    end
    return out
end

return M
