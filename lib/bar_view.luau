local M = {}

local function nonempty(value)
    return type(value) == "string" and value ~= ""
end

local function basename(value)
    if not nonempty(value) then return "" end
    return value:match("([^/]+)$") or value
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

local function kindLabel(pane, agent)
    if agent then
        local command = basename(agent.command)
        if command ~= "" then return "Agent · " .. command end
        return "Agent"
    end
    if pane.kind == "terminal" or pane.kind == "agent" then
        local program = basename(pane.program)
        return program ~= "" and program or "终端"
    end
    if nonempty(pane.kind) then return pane.kind end
    return "面板"
end

local function statusOf(pane, agent)
    if agent then
        local statuses = {
            waiting_input = "等待输入", working = "工作中", idle = "空闲", exited = "已退出",
        }
        return statuses[agent.state] or "状态未知"
    end
    if pane.kind == "terminal" or pane.kind == "agent" then
        if pane.exited ~= nil then return "已退出" end
        if pane.busy == true or pane.running ~= nil then return "运行中" end
        if pane.busy == false or pane.at_prompt == true then return "空闲" end
        return "状态未知"
    end
    return "面板"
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

    local tabId = pane.parked == true and nil or pane.tab
    local tab = tabId ~= nil and tabs[tabId] or nil
    local sessionId = tab and tab.session or nil
    local session = sessionId ~= nil and sessions[sessionId] or nil
    local agent = agents[paneId]
    local kind = kindLabel(pane, agent)
    local title = nonempty(pane.title) and pane.title or (kind .. " #" .. tostring(paneId or "?"))
    local hostName = host and (host.name or host.id) or "未知主机"
    local third
    if pane.parked == true then
        third = tostring(hostName) .. "／已停放"
    else
        local sessionName = session and nonempty(session.name) and session.name or "未知会话"
        local tabName
        if tab then
            if nonempty(tab.name) then tabName = tab.name
            elseif nonempty(tab.title) then tabName = tab.title
            elseif tab.position ~= nil then tabName = "#" .. tostring(tab.position)
            else tabName = "未知标签页" end
        else
            tabName = "未知标签页"
        end
        third = tostring(hostName) .. "／" .. sessionName .. "／" .. tabName
    end

    local status = statusOf(pane, agent)
    local detail = status
    if nonempty(pane.cwd) then detail ..= " · " .. pane.cwd end
    if pane.parked == true then detail ..= " · 已停放" end
    local priority = 4
    if agent then
        priority = 3
        if (agent.state == "waiting_input") then priority = 1
        elseif nonempty(pane.error) or nonempty(agent.delivery_error) then priority = 2 end
    end
    return {
        label = title .. " · " .. kind .. " · " .. third,
        detail = detail,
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
        _hostCurrent = host ~= nil and host.current == true,
        _sessionCurrent = session ~= nil and session.current == true,
        _tabPosition = tab and tonumber(tab.position) or math.huge,
    }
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
            if item then out[#out + 1] = item end
        end
    end

    local counts = {}
    for _, item in ipairs(out) do counts[item.label] = (counts[item.label] or 0) + 1 end
    for _, item in ipairs(out) do
        if counts[item.label] > 1 then item.label ..= " · #" .. tostring(item.pane or "?") end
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
    for _, item in ipairs(out) do
        item._hostCurrent, item._sessionCurrent, item._tabPosition = nil, nil, nil
    end
    return out
end

return M
