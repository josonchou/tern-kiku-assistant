local M = {}

local function nonempty(value)
    return type(value) == "string" and value ~= ""
end

local function formatPaneId(id)
    if type(id) == "number" then
        return string.format("%.0f", id)
    end
    if id ~= nil then
        return tostring(id)
    end
    return ""
end

local function shortModelName(model)
    if not nonempty(model) then return nil end
    -- 剥离 provider/ 前缀并压缩常见冗长后缀，保证胶囊紧凑
    local name = model:match("([^/]+)$") or model
    name = name:gsub("%-preview$", ""):gsub("%-latest$", "")
    local lower = string.lower(name)
    if lower:find("neon", 1, true) then return "Neon" end
    if lower:find("carbon", 1, true) then return "Carbon" end
    if lower:find("hydrogen", 1, true) then return "Hydrogen" end
    if lower:find("opus", 1, true) then return "Opus" end
    if lower:find("sonnet", 1, true) then return "Sonnet" end
    if lower:find("haiku", 1, true) then return "Haiku" end
    if lower:find("codex", 1, true) then return "Codex" end
    if #name > 18 then
        return name:sub(1, 16) .. "…"
    end
    return name
end

local function trimSnippet(text, maxLen)
    if not nonempty(text) then return nil end
    local single = text:gsub("[\r\n]+", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if single == "" then return nil end
    if #single > maxLen then
        return single:sub(1, maxLen - 3) .. "..."
    end
    return single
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

local function extractExecutable(text)
    if not nonempty(text) then return "" end
    local skipExec = true
    for token in text:gmatch("%S+") do
        local clean = token:gsub("^['\"]", ""):gsub("['\"]$", "")
        local base = basename(clean)
        if skipExec and (base == "exec" or base == "env" or base == "command" or base == "sudo") then
            -- 继续向后找真正的可执行文件名
        elseif clean:match("^[A-Za-z_][A-Za-z0-9_]*=") then
            -- 跳过 KEY=VALUE 环境变量（避免 PATH 里的 codex.system 误判）
        elseif clean:sub(1, 1) == "-" then
            -- 跳过 env/sudo 选项
        else
            return base
        end
    end
    return ""
end

local function matchesToken(text, word)
    local base = extractExecutable(text)
    if base == "" then return false end
    return base == word or base:find("^" .. word .. "[%-%._]") ~= nil
end

local KIND_BADGES = {
    git = "Git",
    file = "文件",
    browser = "浏览器",
    notebook = "笔记",
    note = "笔记",
    database = "数据库",
    board = "看板",
    canvas = "画布",
    workplane = "工作台",
    procs = "进程",
    profile = "性能",
    screen = "屏幕",
    plugin = "插件",
    chooser = "新建",
}

local function paneIcon(pane, agent)
    if agent then
        local cmd = nonempty(agent.command) and agent.command:lower() or ""
        local prog = nonempty(pane.program) and pane.program:lower() or ""
        local probe = cmd ~= "" and cmd or prog
        if matchesToken(probe, "claude") then return "app-claude" end
        if matchesToken(probe, "codex") then return "app-codex" end
        if matchesToken(probe, "hermes") then return "app-hermes" end
        if matchesToken(probe, "agy") or matchesToken(probe, "antigravity") then
            return "provider-google-antigravity"
        end
        if matchesToken(probe, "copilot") or matchesToken(probe, "github-copilot") then
            return "provider-github-copilot"
        end
        if matchesToken(probe, "gemini") then return "provider-gemini" end
        if matchesToken(probe, "opencode") then return "provider-opencode" end
        if matchesToken(probe, "cursor") then return "provider-cursor" end
        if matchesToken(probe, "omp") or matchesToken(probe, "pi") then
            return "app-omp"
        end
        if probe == "" and nonempty(agent.model) then
            local m = agent.model:lower()
            if m:find("antigravity", 1, true) or m:find("agy", 1, true)
                or m:find("neon", 1, true) or m:find("carbon", 1, true) or m:find("hydrogen", 1, true) then
                return "provider-google-antigravity"
            end
        end
        return "sparkle"
    end
    if pane.kind == "terminal" then return "terminal" end
    if pane.kind == "agent" then return "sparkle" end
    local icons = {
        git = "branch", file = "file-code", browser = "globe", notebook = "file-code",
        note = "note", database = "database", board = "cards", plugin = "puzzle",
        canvas = "canvas", workplane = "grid", procs = "activity", profile = "gauge",
        screen = "monitor", chooser = "plus",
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
    local tabTitle = tab and nonempty(tab.name) and tab.name or nil
    local panelTitle = nonempty(pane.title) and pane.title or nil
    local groupTitle = tabTitle
    if pane.parked == true then
        groupTitle = "Parked"
    elseif tabId == nil then
        groupTitle = "No tab"
    elseif not groupTitle then
        groupTitle = (tab and "Tab #" or "Unknown tab #") .. tostring(tabId)
    end
    if sessionId ~= nil then
        local sessionTitle = session and nonempty(session.name) and session.name or ("Session #" .. tostring(sessionId))
        groupTitle = groupTitle .. " · " .. sessionTitle
    end
    local title = panelTitle or (kindLabel(pane, agent) .. " #" .. tostring(paneId or "?"))
    local priority = 4
    if agent then
        priority = 3
        if agent.state == "waiting_input" then priority = 1
        elseif nonempty(pane.error) or nonempty(agent.delivery_error) then priority = 2 end
    end
    local runningLine = nil
    local runningSec = nil
    if type(pane.running) == "table" then
        if nonempty(pane.running.line) then
            runningLine = trimSnippet(pane.running.line, 120)
        end
        if type(pane.running.ms) == "number" and pane.running.ms >= 0 then
            runningSec = math.floor(pane.running.ms / 1000)
        end
    end
    local lastMessage = agent and trimSnippet(agent.last_message, 160) or nil
    local model = agent and shortModelName(agent.model) or nil
    local paneKind = "panel"
    if nonempty(pane.kind) then
        paneKind = pane.kind
    elseif agent then
        paneKind = "agent"
    end
    local kindBadge = (not agent and paneKind ~= "terminal" and paneKind ~= "agent") and KIND_BADGES[paneKind] or nil
    local pathVal = nonempty(pane.path) and pane.path or nil
    local cwdFullVal = nonempty(pane.cwd) and pane.cwd or pathVal
    local tabColor = tab and nonempty(tab.color) and tab.color or nil
    local mruRank = math.huge
    if type(opts.mruRank) == "table" and paneId ~= nil and type(opts.mruRank[paneId]) == "number" then
        mruRank = opts.mruRank[paneId]
    end
    return {
        icon = paneIcon(pane, agent),
        current = opts.focusedPane ~= nil and opts.focusedPane == paneId,
        pane = paneId,
        paneText = formatPaneId(paneId),
        kind = paneKind,
        kindBadge = kindBadge,
        block = nonempty(pane.block) and pane.block or nil,
        path = pathVal,
        model = model,
        alert = pane.alert == true,
        tabColor = tabColor,
        runningLine = runningLine,
        runningSec = runningSec,
        lastMessage = lastMessage,
        url = nonempty(pane.url) and pane.url or nil,
        cwdFull = cwdFullVal,
        hostId = host and host.id or nil,
        hostKind = host and host.kind or nil,
        sessionId = sessionId,
        tab = tabId,
        parked = pane.parked == true,
        priority = priority,
        agent = agent ~= nil,
        mruRank = mruRank,
        _title = title,
        _groupTitle = groupTitle,
        _host = host and tostring(host.name or host.id) or nil,
        _branch = nonempty(pane.cwd) and opts.branches and opts.branches[pane.cwd] or nil,
        _cwd = basename(pane.cwd),
        _project = nonempty(pane.cwd) and host ~= nil and host.kind == "local"
            and opts.projects and opts.projects[pane.cwd] or nil,
        _hostCurrent = host ~= nil and host.current == true,
        _sessionCurrent = session ~= nil and session.current == true,
        _tabPosition = tab and tonumber(tab.position) or math.huge,
    }
end

--- Build a plain searchable summary without Nerd Font or picker-newline hacks.
local function metaParts(item, hostCount)
    local parts = {}
    if nonempty(item._branch) then parts[#parts + 1] = item._branch end
    if nonempty(item._cwd) then parts[#parts + 1] = item._cwd end
    -- The main worktree's directory already carries the project name.
    if nonempty(item._project) and item._project ~= item._cwd then
        parts[#parts + 1] = item._project
    end
    if item.parked then parts[#parts + 1] = "parked" end
    local hostName = nil
    if hostCount > 1 or (hostCount > 0 and item.hostId == nil) then
        hostName = item._host or "unknown host"
        parts[#parts + 1] = hostName
    end
    return parts, hostName
end

local function labelFor(item, hostCount)
    local parts = metaParts(item, hostCount)
    if #parts == 0 then return item._title end
    return item._title .. " · " .. table.concat(parts, " · ")
end

local function itemLess(a, b)
    if a.priority ~= b.priority then return a.priority < b.priority end
    if a._hostCurrent ~= b._hostCurrent then return a._hostCurrent end
    if a._sessionCurrent ~= b._sessionCurrent then return a._sessionCurrent end
    if a.parked ~= b.parked then return not a.parked end
    if a._tabPosition ~= b._tabPosition then return a._tabPosition < b._tabPosition end
    if type(a.pane) == "number" and type(b.pane) == "number" then return a.pane < b.pane end
    return tostring(a.pane or "") < tostring(b.pane or "")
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
        local parts, hostName = metaParts(item, hostCount)
        item.detail = item._status
        item.status = item._status
        item.title = item._title
        item.branch = item._branch
        item.cwd = nonempty(item._cwd) and item._cwd or nil
        if nonempty(item._project) and item._project ~= item._cwd then
            item.project = item._project
        else
            item.project = nil
        end
        item.hostName = hostName
        item._metaParts = parts
        item._label = labelFor(item, hostCount)
    end

    -- Identity is independent of the visible caption. Parked panes no longer
    -- have a tab/session, and must not share the unknown-location bucket.
    local missing, parked = {}, {}
    local byHost, groups, captions = {}, {}, {}
    for _, item in ipairs(out) do
        local hostKey = item.hostId
        if hostKey == nil then hostKey = missing end
        local hostGroups = byHost[hostKey]
        if not hostGroups then
            hostGroups = {}
            byHost[hostKey] = hostGroups
        end
        local sessionKey = item.sessionId
        if item.parked then sessionKey = parked end
        if sessionKey == nil then sessionKey = missing end
        local sessionGroups = hostGroups[sessionKey]
        if not sessionGroups then
            sessionGroups = {}
            hostGroups[sessionKey] = sessionGroups
        end
        local tabKey = item.tab
        if tabKey == nil then tabKey = missing end
        local group = sessionGroups[tabKey]
        if not group then
            group = { caption = item._groupTitle, members = {} }
            sessionGroups[tabKey] = group
            groups[#groups + 1] = group
            captions[group.caption] = (captions[group.caption] or 0) + 1
        end
        group.members[#group.members + 1] = item
    end
    for _, group in ipairs(groups) do table.sort(group.members, itemLess) end
    table.sort(groups, function(a, b) return itemLess(a.members[1], b.members[1]) end)

    local used, suffixes, position = {}, {}, 0
    for _, group in ipairs(groups) do
        local caption = group.caption
        if captions[caption] > 1 then
            local suffix = suffixes[caption] or 0
            repeat
                suffix += 1
                group.caption = caption .. "·#" .. tostring(suffix)
            until not captions[group.caption] and not used[group.caption]
            suffixes[caption] = suffix
        end
        used[group.caption] = true
        local totals, seen = {}, {}
        for _, item in ipairs(group.members) do
            totals[item._label] = (totals[item._label] or 0) + 1
        end
        for _, item in ipairs(group.members) do
            local label = item._label
            local disambiguator = nil
            if totals[label] > 1 then
                local base, suffix = label, seen[label] or 0
                repeat
                    suffix += 1
                    disambiguator = "·#" .. tostring(suffix)
                    label = base .. disambiguator
                until not totals[label]
                seen[base] = suffix
                -- Counts also reserve original and already assigned labels.
                totals[label] = 1
            end
            position += 1
            item.id = position
            item.label, item.group = label, group.caption
            item.disambiguator = disambiguator
            local searchParts = {
                item.title or "",
                group.caption or "",
                item.kind or "",
                item.kindBadge or "",
                item.block or "",
                item.status or "",
                item.paneText or "",
                item.paneText ~= "" and ("#" .. item.paneText) or "",
                item.model or "",
                item.runningLine or "",
                item.lastMessage or "",
                item.url or "",
                item.path or "",
                item.cwdFull or "",
            }
            for _, part in ipairs(item._metaParts or {}) do
                searchParts[#searchParts + 1] = part
            end
            item.searchText = string.lower(table.concat(searchParts, " "))
            item._title, item._groupTitle, item._host = nil, nil, nil
            item._branch, item._cwd, item._project = nil, nil, nil
            item._label, item._status, item._metaParts = nil, nil, nil
            item._hostCurrent, item._sessionCurrent, item._tabPosition = nil, nil, nil
            out[position] = item
        end
    end
    return out
end

--- 挑选打开 Kiku Bar（空搜索态）的默认聚焦项：
--- 始终优先定位到当前正激活的窗格；若不在候选中则回退列表首项。
function M.pickDefaultId(items, _mruOrder, focusedPane)
    if type(items) ~= "table" or #items == 0 then
        return nil
    end
    if focusedPane ~= nil then
        for _, item in ipairs(items) do
            if item.pane == focusedPane then
                return item.id
            end
        end
    end
    for _, item in ipairs(items) do
        if item.current == true then
            return item.id
        end
    end
    return items[1].id
end

local function trimRefText(text, maxChars)
    if not nonempty(text) then return nil end
    local single = text:gsub("[\r\n]+", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if single == "" then return nil end
    local charLen = utf8.len(single)
    if charLen then
        if charLen <= maxChars then return single end
        local cut = utf8.offset(single, maxChars)
        if cut and cut > 1 then
            return single:sub(1, cut - 1) .. "…"
        end
    elseif #single > maxChars then
        return single:sub(1, maxChars - 1) .. "…"
    end
    return single
end

--- 生成供多 Agent 协作使用的极简结构化窗格引用。
function M.formatCollabRef(item)
    if type(item) ~= "table" then return "" end
    local idText = nonempty(item.paneText) and item.paneText or formatPaneId(item.pane)
    if idText == "" then return "" end
    local cwd = nonempty(item.cwd) and item.cwd or basename(item.cwdFull)
    local branch = nonempty(item.branch) and item.branch or nil
    local context = nil
    if cwd ~= "" and branch then
        context = cwd .. "@" .. branch
    elseif cwd ~= "" then
        context = cwd
    elseif branch then
        context = "@" .. branch
    else
        context = trimRefText(item.title, 24)
    end
    local meta = {}
    if nonempty(context) then meta[#meta + 1] = context end
    if nonempty(item.hostName) then meta[#meta + 1] = item.hostName end
    if #meta == 0 then
        return "Tern pane " .. idText
    end
    return "Tern pane " .. idText .. " (" .. table.concat(meta, " · ") .. ")"
end

return M
