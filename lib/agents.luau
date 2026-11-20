-- Window half: sample Tern's agents, mirror a display model into kv and act on
-- the sidebar's intents. The sidebar Block itself is registered by host.luau.
local tern = require("tern")
local view = require("./agent_view")

local M = {}

local config
local loadError
local injecting = false
local pendingBuild = false
local alignAllWidths = false
local adoptUserWidth = false
local state
local schedule
local drainCloseQueue
local handleFocus
local startSampling
local startIntents
local ensureSidebars
local alignTab

--- Tern 中止任何超过 50 ms 的插件回调，并停用该插件的 timer 钩子直到重载
--- （日志：plugin hook exceeded its budget; disabled until reload）。一次慢采样
--- 就会让意图轮询、采样与宽度对齐全部停摆，表现为“点击不再跳转”，所以每个
--- 定时器回调都必须留在预算内，未完成的工作留到下一拍。
local CALLBACK_BUDGET_MS = 20
--- 插件自己新建（或重塑）的侧栏还在定型，这段窗口内的宽度变化不能当成用户拖动。
local SIDEBAR_SETTLE_MS = 3000
--- 枚举与布局快照按事件失效；这条对账用来兜住丢事件。
local RECONCILE_MS = 30000
local ALIGN_PAGES_PER_TICK = 3
--- 宽度对齐：每页每拍最多一格；当前页优先，其余轮转，整拍最多处理三页。
--- 关闭侧栏按队列分拍执行，停用命令不再一口气关掉所有标签页。
local CLOSE_PER_TICK = 3
local tickToken = 0
local intentToken = 0
local alignToken = 0

local function now()
    return tern.now()
end

local function isNull(value)
    return value == nil or value == tern.json.null
end

local function readKv(key, fallback)
    local ok, value = pcall(tern.kv.get, key)
    if not ok or type(value) ~= "table" or isNull(value) then
        return fallback
    end
    return value
end

local function writeKv(key, value)
    pcall(tern.kv.set, key, value)
end

local loaded = false

local function resetState()
    state = {
        enabled = false,
        rowsRev = 0,
        stateRev = 0,
        visRev = 0,
        structHash = nil,
        payloadHash = nil,
        lastVisible = nil,
        activity = {},
        seen = {},
        done = {},
        cache = {},
        entryCache = {},
        layoutCache = nil,
        layoutFingerprint = nil,
        mapsAt = 0,
        metaDirty = true,
        alignCursor = 0,
        closeQueue = nil,
        registry = {},
        registryDirty = false,
        topUp = false,
        aborted = 0,
        rows = {},
        lastIntent = 0,
        lastFocusTarget = nil,
        lastSeenFocus = nil,
        internalFocus = nil,
        history = view.newHistory(),
        widthRef = nil,
        widthKnown = {},
        settling = {},
        alignedAt = {},
        lastTickAt = nil,
    }
end

--- kv reads happen off the window load path: the entry has a 50 ms budget
--- and the plugin's other setup already uses part of it.
local function loadState()
    if loaded then
        return
    end
    loaded = true
    local rowsSlice = readKv(view.KEYS.rows, {})
    local slice = readKv(view.KEYS.state, {})
    state.rowsRev = tonumber(rowsSlice.rev) or 0
    state.stateRev = tonumber(slice.rev) or 0
    state.visRev = tonumber(slice.vis) or 0
    state.activity = {}
    for rowId, entry in pairs(slice.states or {}) do
        if type(entry) == "table" and entry.a then
            state.activity[rowId:gsub("^a", "")] = { at = tonumber(entry.a) or 0 }
        end
    end
    state.seen = slice.seen or {}
    state.done = slice.done or {}
    state.registry = readKv(view.KEYS.panes, {})
    local handled = readKv(view.KEYS.handled, {})
    state.lastIntent = tonumber(handled.seq) or 0
    local ok, stored = pcall(tern.kv.get, view.KEYS.enabled)
    state.enabled = ok and stored == true
end



--- A stale window VM or an older config shape must not break sampling.
local function normaliseSettings()
    if type(config.agentsSidebar) ~= "table" then
        config.agentsSidebar = {}
    end
    for key, value in pairs(view.AGENT_DEFAULTS) do
        if type(config.agentsSidebar[key]) ~= type(value) then
            config.agentsSidebar[key] = value
        end
    end
end

local function settings()
    return config.agentsSidebar
end

local function localHostId(cx)
    for _, host in ipairs(cx.hosts:list()) do
        if host.kind == "local" then
            return host.id
        end
    end
    return nil
end

--- 每拍固定几次跨边界调用（panes/tabs/sessions/hosts），只把贵的 layout 快照按
--- 标签页缓存：标签页集合或某个标签页的窗格数变化、事件标脏、或 30 秒对账时重取。
local function maps(cx)
    local panes = {}
    for _, pane in ipairs(cx.session:panes()) do
        panes[pane.pane] = pane
    end
    local tabList, tabs = {}, {}
    for _, tab in ipairs(cx.session:tabs()) do
        tabs[tab.id] = tab
        tabList[#tabList + 1] = tab
    end
    local sessions, hosts = {}, {}
    for _, session in ipairs(cx.sessions:list()) do
        sessions[session.id] = session
    end
    for _, host in ipairs(cx.hosts:list()) do
        hosts[host.id] = host
    end

    local fingerprint = {}
    for _, tab in ipairs(tabList) do
        fingerprint[#fingerprint + 1] = tostring(tab.id) .. ":" .. tostring(tab.panes)
    end
    local stamp = now()
    local changed = state.metaDirty or not state.layoutCache
        or state.layoutFingerprint ~= table.concat(fingerprint, ",")
        or stamp - (state.mapsAt or 0) >= RECONCILE_MS
    if changed then
        local layouts = {}
        for _, tab in ipairs(tabList) do
            local layout = cx.session:layout(tab.id)
            if layout then
                layouts[tab.id] = layout
            end
        end
        state.layoutCache = layouts
        state.layoutFingerprint = table.concat(fingerprint, ",")
        state.mapsAt = stamp
        state.metaDirty = false
    end
    return panes, tabs, sessions, hosts, state.layoutCache
end

local function repoEntry(cx, cwd, hostId, localHost)
    if not cwd or cwd == "" or hostId ~= localHost then
        return nil
    end
    local cached = state.cache[cwd]
    if cached and (cached.pending or (cached.at or 0) + 300000 > now()) then
        return cached
    end
    cached = cached or {}
    cached.pending = true
    state.cache[cwd] = cached
    cx.git:repo(cwd):next(function(repo, err, nextCx)
        cached.pending = nil
        cached.at = now()
        if repo and not err then
            cached.root, cached.branch = repo.root, repo.branch
        else
            cached.failed = true
        end
        if nextCx then
            schedule(nextCx)
        end
    end)
    return cached
end

local function paneTitle(pane, agent)
    if pane and pane.title and pane.title ~= "" then
        return pane.title
    end
    if agent and not isNull(agent.command) and tostring(agent.command) ~= "" then
        return view.basename(tostring(agent.command))
    end
    if pane then
        return pane.block or pane.kind or "Pane"
    end
    return "Pane"
end

local function paneIcon(pane, agent)
    if agent then
        -- agent.command 在部分 Tern 构建里是 null；前台程序和标题通常仍能说明是哪个 agent，
        -- 都识别不出时按 omp（Tern 的原生 agent）显示。
        return view.agentIcon(agent.command, pane and pane.program, pane and pane.title)
    end
    local kind = pane and pane.kind
    if kind == "terminal" or kind == "agent" then
        return "terminal"
    end
    if kind == "git" then
        return "branch"
    end
    if kind == "board" then
        return "cards"
    end
    if kind == "file" then
        return "file-code"
    end
    if kind == "browser" then
        return "globe"
    end
    return "puzzle"
end

local function shellStatus(pane)
    if pane.exited then
        return "exited"
    end
    if pane.busy or pane.running then
        return "working"
    end
    return "idle"
end

local KIND_LABEL = {
    terminal = "终端", file = "文件", git = "Git", browser = "浏览器",
    plugin = "插件", database = "数据库", notebook = "笔记本",
    board = "看板", canvas = "画布", procs = "进程", screen = "屏幕",
    profile = "配置", carly = "Carly",
}

--- 同 tab 内标题重复时，类型与前台程序是唯一还能区分两块窗格的信息。
--- 命令行可能很长，侧栏只留开头，完整内容仍在对象详情里。
local function shortLine(text, limit)
    local value = tostring(text or "")
    value = value:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if #value > limit then
        local cut = limit
        -- 回退到 UTF-8 字符边界，避免把中文参数截成半个字符。
        while cut > 0 do
            local byte = value:byte(cut + 1)
            if not byte or byte < 0x80 or byte >= 0xC0 then
                break
            end
            cut -= 1
        end
        return value:sub(1, cut) .. "…"
    end
    return value
end

local function programLabel(pane)
    if type(pane) ~= "table" then
        return nil
    end
    local running = pane.running
    if type(running) == "table" and running.line and running.line ~= "" then
        return shortLine(running.line, 28)
    end
    if pane.program and pane.program ~= "" then
        return view.basename(pane.program)
    end
    return nil
end

local function paneValue(status, agent, pane)
    if agent then
        return view.LABEL[status] or ""
    end
    local label = KIND_LABEL[pane and pane.kind] or "面板"
    if status == "exited" then
        return label .. " · 已退出"
    end
    if pane and (pane.kind == "terminal" or pane.kind == "agent") then
        local program = programLabel(pane)
        if program and program ~= "" then
            return label .. " · " .. program
        end
        if status == "working" then
            return label .. " · 运行中"
        end
    end
    return label
end

local function objectCwd(pane, agent)
    local cwd = pane.cwd
    if isNull(cwd) or cwd == "" then cwd = agent and agent.cwd or nil end
    if isNull(cwd) then return nil end
    return cwd
end

local function entryFor(cx, pane, agent, tabs, sessions, hosts, localHost)
    local tabId = pane.tab or cx.session:tab_of(pane.pane)
    if not tabId then
        return nil
    end
    local tab = tabs[tabId]
    if not tab then
        return nil
    end
    local session = sessions[tab.session]
    if not session then
        return nil
    end
    local host = hosts[session.host]
    local hostId = session.host
    local key = tostring(pane.pane)
    local status
    if agent then
        status = view.status(agent.state, state.done[key], state.seen[key])
    else
        status = shellStatus(pane)
    end
    local at = (state.activity[key] or {}).at or now()
    if at > now() then
        at = now()
    end
    local tier
    if status == "working" or status == "waiting_input" then
        tier = "normal"
    else
        tier = view.tier(at, now(), settings())
    end
    local cwd = objectCwd(pane, agent)
    local repo = repoEntry(cx, cwd, hostId, localHost)
    local model = nil
    if agent and settings().showModel and not isNull(agent.model) and tostring(agent.model) ~= "" then
        model = tostring(agent.model)
    end
    local risk = "unknown"
    if agent then
        if agent.state == "waiting_input" then
            risk = "waiting"
        elseif agent.state == "working" then
            risk = "running"
        elseif agent.state == "idle" or agent.state == "exited" then
            risk = "idle"
        end
    elseif pane.busy ~= nil or pane.running ~= nil then
        if pane.busy or pane.running then
            risk = "running"
        elseif pane.exited then
            risk = "idle"
        else
            risk = "idle"
        end
    end
    return {
        kind = "agent",
        id = "a" .. tostring(pane.pane),
        pane = pane.pane,
        host = hostId,
        hostName = host and host.name or "本机",
        session = session.id,
        sessionName = session.name,
        tab = tab.id,
        tabName = tab.name,
        tabColor = tab.color,
        tabPosition = tab.position,
        cwd = cwd or tern.json.null,
        paneKind = pane.kind,
        risk = risk,
        label = paneTitle(pane, agent),
        detail = view.worktreeLabel(cwd, repo, nil, false),
        model = model,
        value = paneValue(status, agent, pane),
        status = status,
        rank = view.rank(status),
        tone = view.rowTone(status, tier),
        icon = paneIcon(pane, agent),
        tier = tier,
        at = at,
        is_agent = agent ~= nil,
    }
end

--- 逐窗格缓存：身份、标题、程序、cwd、忙碌与 agent 状态都没变时复用上一拍条目，
--- 时间相关的 tier/tone 在复用后重算，避免同一窗格每拍重复算标签与工作树。
local function paneSignature(pane, agent, tab, session, host, key, tabId)
    return table.concat({
        pane.kind or "", pane.title or "", pane.program or "", pane.block or "",
        tostring(pane.busy), tostring(pane.running), tostring(pane.exited),
        tostring(pane.cwd),
        agent and tostring(agent.state) or "", agent and tostring(agent.cwd) or "",
        agent and tostring(agent.model) or "", agent and tostring(agent.command) or "",
        tostring(tabId or ""), tab and tostring(tab.name) or "",
        tab and tostring(tab.color) or "", tab and tostring(tab.position) or "",
        session and tostring(session.id) or "", session and tostring(session.name) or "",
        host and tostring(host.id) or "", host and tostring(host.name) or "",
        tostring(state.done[key] or 0), tostring(state.seen[key] or 0),
    }, "\1")
end

local function cachedEntry(cx, pane, agent, tabs, sessions, hosts, localHost)
    local key = tostring(pane.pane)
    local tabId = pane.tab or cx.session:tab_of(pane.pane)
    local tab = tabId and tabs[tabId]
    local session = tab and sessions[tab.session]
    local host = session and hosts[session.host]
    if not tab or not session then
        return entryFor(cx, pane, agent, tabs, sessions, hosts, localHost)
    end
    local sig = paneSignature(pane, agent, tab, session, host, key, tabId)
    local cached = state.entryCache[key]
    if cached and cached.sig == sig then
        return cached.entry
    end
    local entry = entryFor(cx, pane, agent, tabs, sessions, hosts, localHost)
    if entry then
        state.entryCache[key] = { sig = sig, entry = entry }
    else
        state.entryCache[key] = nil
    end
    return entry
end

local function better(a, b)
    if a.rank ~= b.rank then
        return a.rank < b.rank
    end
    if (a.at or 0) ~= (b.at or 0) then
        return (a.at or 0) > (b.at or 0)
    end
    return tostring(a.label or "") < tostring(b.label or "")
end

local function copyPath(path)
    local result = {}
    for _, part in ipairs(path) do
        table.insert(result, part)
    end
    return result
end

--- 布局树按左/上先、右/下后摊平；同 tab 的行因此与真实屏位一致。
local function layoutPanes(node, order)
    if type(node) ~= "table" then
        return
    end
    local pane = tonumber(node.pane)
    if pane then
        table.insert(order, pane)
        return
    end
    layoutPanes(node[1], order)
    layoutPanes(node[2], order)
end

local function mapSpec(node, allowed)
    if type(node) ~= "table" then
        return nil
    end
    local pane = tonumber(node.pane)
    if pane then
        if allowed and not allowed[pane] then
            return nil
        end
        return { pane = pane }
    end
    local first, second = mapSpec(node[1], allowed), mapSpec(node[2], allowed)
    if not first or not second then
        return first or second
    end
    return {
        split = node.split == "right" and "right" or "down",
        children = { first, second },
    }
end

local function tabLabel(tab)
    if tab.name ~= nil and not isNull(tab.name) and tab.name ~= "" then
        return tab.name
    end
    local first = tab.rows[1]
    if first and first.label and first.label ~= "" then
        return first.label
    end
    return "标签页 " .. tostring(tab.position or tab.id)
end

local function buildRows(entries, layouts)
    local byHost = {}
    for _, entry in ipairs(entries) do
        local host = byHost[entry.host] or { rows = {}, sessions = {} }
        byHost[entry.host] = host
        table.insert(host.rows, entry)
        local session = host.sessions[entry.session] or { rows = {}, name = entry.sessionName }
        host.sessions[entry.session] = session
        table.insert(session.rows, entry)
    end

    local hosts = {}
    for hostId, host in pairs(byHost) do
        host.id, host.hostName = hostId, host.rows[1].hostName
        table.insert(hosts, host)
    end
    -- Keep groups anchored; activity only reorders tab units within a session.
    table.sort(hosts, function(a, b) return a.id < b.id end)

    local multiHost = #hosts > 1
    local rows = {}
    for _, host in ipairs(hosts) do
        local hostPath = { "h" .. tostring(host.id) }
        if multiHost then
            table.insert(rows, {
                kind = "group", id = hostPath[1], level = 1,
                label = host.hostName, count = #host.rows, path = hostPath,
            })
        end
        local sessions = {}
        for sessionId, session in pairs(host.sessions) do
            session.id, session.sessionName = sessionId, session.rows[1].sessionName
            table.insert(sessions, session)
        end
        table.sort(sessions, function(a, b) return a.id < b.id end)
        for _, session in ipairs(sessions) do
            local sessionPath = { "s" .. tostring(host.id) .. "." .. tostring(session.id) }
            if multiHost then
                table.insert(sessionPath, 1, hostPath[1])
            end
            table.insert(rows, {
                kind = "group", id = sessionPath[#sessionPath], level = 2,
                label = session.sessionName, count = #session.rows, path = sessionPath,
            })

            local byTab = {}
            for _, entry in ipairs(session.rows) do
                local tab = byTab[entry.tab]
                if not tab then
                    local color = entry.tabColor
                    if isNull(color) then
                        color = nil
                    end
                    tab = {
                        id = entry.tab, rows = {}, name = entry.tabName,
                        color = color,
                        position = entry.tabPosition,
                    }
                    byTab[entry.tab] = tab
                end
                table.insert(tab.rows, entry)
            end

            local units = {}
            for _, tab in pairs(byTab) do
                table.insert(units, tab)
                local layout = layouts and layouts[tab.id]
                local order = {}
                if layout and layout.root then
                    layoutPanes(layout.root, order)
                end
                local placed = {}
                for index, pane in ipairs(order) do
                    placed[pane] = index
                end
                table.sort(tab.rows, function(a, b)
                    local left, right = placed[a.pane], placed[b.pane]
                    if left and right then return left < right end
                    if left then return true end
                    if right then return false end
                    return better(a, b)
                end)

                local rank
                for _, entry in ipairs(tab.rows) do
                    local entryRank = tonumber(entry.rank) or view.RANK.idle
                    if not rank or entryRank < rank then rank = entryRank end
                end
                tab.rank = rank or view.RANK.idle
                local allowed = {}
                for _, entry in ipairs(tab.rows) do
                    allowed[entry.pane] = true
                end
                tab.map = layout and mapSpec(layout.root, allowed) or nil
                tab.focus = layout and layout.focus or nil
                tab.label = tabLabel(tab)
                tab.hideMeta = false
                tab.note = nil
                if #tab.rows > 1 then
                    local detail = tab.rows[1].detail
                    local same = true
                    for _, entry in ipairs(tab.rows) do
                        if entry.detail ~= detail then
                            same = false
                            break
                        end
                    end
                    if same then
                        tab.hideMeta = true
                        local note = view.worktreeMeta(tab.label, detail)
                        if note ~= "" then tab.note = note end
                    end
                    local repeated = {}
                    for _, entry in ipairs(tab.rows) do
                        local label = entry.label or ""
                        repeated[label] = (repeated[label] or 0) + 1
                    end
                    tab.repeated = repeated
                end
            end

            table.sort(units, function(a, b)
                if a.rank ~= b.rank then return a.rank < b.rank end
                local left = tonumber(a.position) or 0
                local right = tonumber(b.position) or 0
                if left ~= right then return left < right end
                return tostring(a.label or "") < tostring(b.label or "")
            end)

            for _, tab in ipairs(units) do
                if #tab.rows > 1 then
                    local tabPath = copyPath(sessionPath)
                    local tabId = "t" .. tostring(tab.id)
                    table.insert(tabPath, tabId)
                    table.insert(rows, {
                        kind = "tab", id = tabId, level = 3, label = tab.label,
                        count = #tab.rows, path = tabPath, note = tab.note,
                        color = tab.color,
                        map = tab.map,
                        focus = tab.focus,
                    })
                    for _, entry in ipairs(tab.rows) do
                        entry.path = copyPath(tabPath)
                        entry.depth = 3
                        entry.hideMeta = tab.hideMeta
                        entry.compact = tab.hideMeta and not entry.is_agent
                            and (tab.repeated[entry.label or ""] or 0) > 1
                        table.insert(rows, entry)
                    end
                else
                    local entry = tab.rows[1]
                    entry.path = copyPath(sessionPath)
                    entry.depth = 2
                    entry.hideMeta = false
                    entry.compact = false
                    table.insert(rows, entry)
                end
            end
        end
    end
    return rows
end

--- 每片各自摘要：结构片按行顺序累计（顺序本身也是结构），状态片按行 id 汇总
--- 可见字段。只做数值滚动、不拼大字符串，比较成本 O(行数)。
local HASH_MOD = 2147483647

local STRUCT_FIELDS = {
    "id", "kind", "level", "depth", "label", "detail", "note", "count",
    "color", "hideMeta", "compact",
}

local STATE_FIELDS = { "s", "r", "v" }

local function hashText(h, value)
    local kind = type(value)
    if kind == "string" then
        h = (h * 131 + #value) % HASH_MOD
        for index = 1, #value do
            h = (h * 131 + value:byte(index)) % HASH_MOD
        end
    elseif kind == "number" then
        h = (h * 131 + math.floor(math.abs(value) % 1000003)) % HASH_MOD
    elseif kind == "boolean" then
        h = (h * 131 + (value and 3 or 5)) % HASH_MOD
    end
    return h
end

local function hashSpec(h, spec)
    if type(spec) ~= "table" then
        return hashText(h, spec)
    end
    h = hashText(h, spec.kind)
    h = hashText(h, spec.pane)
    h = hashText(h, spec.dir)
    h = hashText(h, spec.weight)
    local children = spec.children
    if type(children) == "table" then
        for index = 1, #children do
            h = hashSpec(h, children[index])
        end
    end
    return h
end

local function structHash(row)
    local h = 7
    for _, field in ipairs(STRUCT_FIELDS) do
        h = hashText(h, row[field])
    end
    local path = row.path
    if type(path) == "table" then
        for index = 1, #path do
            h = hashText(h, path[index])
        end
    end
    return hashSpec(h, row.map)
end

local function hashMap(h, map)
    local keys = {}
    for key in pairs(map) do
        table.insert(keys, key)
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
        h = hashText(h, key)
        local value = map[key]
        if type(value) == "table" then
            for _, field in ipairs({ "at", "state", "title", "cwd" }) do
                h = hashText(h, value[field])
            end
        else
            h = hashText(h, value)
        end
    end
    return h
end

--- 拆片：结构片去掉随 Agent 状态变化的可见字段；状态片按行 id 保留它们。
local function splitRows(rows, activityAt)
    local structRows, states, visible = {}, {}, 13
    for _, row in ipairs(rows) do
        local copy = {}
        for key, value in pairs(row) do
            if key ~= "status" and key ~= "tone" and key ~= "tier"
                and key ~= "risk" and key ~= "value" and key ~= "rank" and key ~= "at" then
                copy[key] = value
            end
        end
        table.insert(structRows, copy)
        if row.kind == "agent" then
            -- 只留可见且无法推导的字段，键名压到最短：tier/tone 在渲染侧按状态与时间算出。
            local entry = {
                s = row.status, r = row.risk, v = row.value,
                a = activityAt and (activityAt[tostring(row.pane)] or 0) or 0,
            }
            states[row.id] = entry
            for _, field in ipairs(STATE_FIELDS) do
                visible = hashText(visible, entry[field])
            end
            -- 陈旧分层由写入侧判定：跨界时推进可见摘要，渲染侧按同一基准重算。
            visible = hashText(visible, row.tier)
            visible = hashText(visible, row.tone)
        end
    end
    return structRows, states, visible
end

--- A tab whose only surviving block is the sidebar has nothing left to show;
--- close that pane so Tern drops the tab instead of leaving it behind.
local function closeOrphanTabs(cx)
    local counts, sidebars = {}, {}
    for _, pane in ipairs(cx.session:panes()) do
        local tab = pane.tab
        if tab then
            counts[tab] = (counts[tab] or 0) + 1
            if pane.block == "kiku.agents" then
                sidebars[tab] = pane.pane
            end
        end
    end
    local closed = false
    for tab, count in pairs(counts) do
        local pane = sidebars[tab]
        if count == 1 and pane then
            state.registry[tostring(pane)] = nil
            state.registryDirty = true
            pcall(function() cx.layout:close(pane) end)
            closed = true
        end
    end
    if closed then
        writeKv(view.KEYS.panes, state.registry)
    end
end

local function build(cx, budgetMs)
    local stopAt = now() + (budgetMs or CALLBACK_BUDGET_MS)
    local live = state.enabled
    local panes, tabs, sessions, hosts, layouts = maps(cx)
    local localHost = localHostId(cx)
    local focused = cx.session:focused()
    state.lastSeenFocus = focused
    local focusedPane = focused and panes[focused]
    local sidebarFocus = nil
    local internal = state.internalFocus
    if internal and internal.pane ~= focused then
        state.internalFocus = nil
    end
    internal = internal and internal.pane == focused
    if focusedPane and focusedPane.block == "kiku.agents" then
        sidebarFocus = focused
    elseif focused and not internal and focusedPane
        and focusedPane.block ~= "kiku.agents" and focusedPane.kind ~= "carly" then
        state.lastFocusTarget = focused
        view.recordVisit(state.history, focused, true, false)
    end
    local focusTarget = state.lastFocusTarget
    local visibleTab = focused and cx.session:tab_of(focused) or nil
    local stamp = now()
    local entries = {}
    local active = {}

    local agentByPane = {}
    for _, agent in ipairs(cx.agents:list() or {}) do
        agentByPane[agent.pane] = agent
    end
    for _, pane in ipairs(cx.session:panes()) do
        -- 超出预算就整体放弃这一拍：只写半份模型会让侧栏缺行，宁可下一拍重来。
        if now() > stopAt then
            state.aborted = (state.aborted or 0) + 1
            -- 连续放弃说明这一拍永远装不下，留一条可查的日志而不是静默空转。
            if state.aborted == 3 or state.aborted % 60 == 0 then
                tern.log.warn("Kiku agents build over budget; retrying next tick")
            end
            return nil
        end
        state.aborted = 0
        local agent = agentByPane[pane.pane]
        local sidebar = pane.block == "kiku.agents"
        if not sidebar and pane.kind ~= "carly" then
            local entry = cachedEntry(cx, pane, agent, tabs, sessions, hosts, localHost)
            if entry then
                active[tostring(pane.pane)] = true
                local key = tostring(pane.pane)
                local previous = state.activity[key]
                local title = pane.title or ""
                local cwd = objectCwd(pane, agent)
                if not previous
                    or previous.state ~= entry.status
                    or previous.title ~= title
                    or previous.cwd ~= cwd then
                    if agent and previous and previous.state == "working" and entry.status == "idle" then
                        state.done[key] = state.done[key] or stamp
                    end
                    state.activity[key] = { at = stamp, state = entry.status, title = title, cwd = cwd }
                end
                if agent and not internal and visibleTab and entry.tab == visibleTab
                    and (state.done[key] or 0) > (state.seen[key] or 0) then
                    state.seen[key] = stamp
                end
                -- 复用缓存时这段是唯一需要按当前时间重算的可见字段。
                local at = (state.activity[key] or {}).at or stamp
                if entry.status == "working" or entry.status == "waiting_input" then
                    entry.tier = "normal"
                else
                    entry.tier = view.tier(at, stamp, settings())
                end
                entry.at = at
                entry.tone = view.rowTone(entry.status, entry.tier)
                table.insert(entries, entry)
            end
        end
    end

    for key in pairs(state.activity) do
        if not active[key] then
            state.activity[key] = nil
            state.seen[key] = nil
            state.done[key] = nil
            state.entryCache[key] = nil
        end
    end

    if not live then
        state.rows = buildRows(entries, layouts)
        return state.rows
    end
    if now() > stopAt then
        return nil
    end
    local rows = buildRows(entries, layouts)
    state.rows = rows

    local displayCounts = {}
    for _, entry in ipairs(entries) do
        displayCounts[entry.status] = (displayCounts[entry.status] or 0) + 1
    end

    -- 活动条目里的 title/cwd 只用于变更检测，落盘只留时间戳，状态片才装得下。
    local activityAt = {}
    for key, entry in pairs(state.activity) do
        activityAt[key] = entry.at or 0
    end
    local structRows, states, visible = splitRows(rows, activityAt)
    -- 焦点与可见标签页也决定“画出来是什么样”（选中态、缩略图高亮），必须参与可见摘要，
    -- 否则只换焦点时 Block 不会重绘，侧栏选中态就停在旧行。
    visible = hashText(visible, focusTarget)
    visible = hashText(visible, sidebarFocus)
    visible = hashText(visible, visibleTab)
    local structSum = 13
    for _, row in ipairs(structRows) do
        structSum = (structSum * 131 + structHash(row)) % HASH_MOD
    end
    local payloadSum = visible
    payloadSum = (payloadSum * 131 + hashMap(0, state.seen)) % HASH_MOD
    payloadSum = (payloadSum * 131 + hashMap(0, state.done)) % HASH_MOD
    payloadSum = (payloadSum * 131 + hashMap(0, activityAt)) % HASH_MOD
    for _, name in ipairs({ "working", "waiting_input", "done", "idle", "exited" }) do
        payloadSum = (payloadSum * 131 + hashText(0, displayCounts[name])) % HASH_MOD
    end
    payloadSum = (payloadSum * 131 + hashText(0, focusTarget)) % HASH_MOD
    payloadSum = (payloadSum * 131 + hashText(0, sidebarFocus)) % HASH_MOD

    if visible ~= state.lastVisible then
        state.lastVisible = visible
        state.visRev = state.visRev + 1
    end
    -- 结构片先写、状态片后写：读者遇到“结构已有、状态未到”的新行按 idle 渲染。
    if structSum ~= state.structHash and now() <= stopAt then
        state.structHash = structSum
        state.rowsRev = state.rowsRev + 1
        writeKv(view.KEYS.rows, {
            rev = state.rowsRev,
            readMs = settings().readMs,
            visibleRows = settings().visibleRows,
            rows = structRows,
        })
    end
    if payloadSum ~= state.payloadHash and now() <= stopAt then
        state.payloadHash = payloadSum
        state.stateRev = state.stateRev + 1
        writeKv(view.KEYS.state, {
            rev = state.stateRev,
            vis = state.visRev,
            updated = stamp,
            readMs = settings().readMs,
            visibleRows = settings().visibleRows,
            counts = displayCounts,
            focused = focusTarget,
            sidebar = sidebarFocus,
            states = states,
            seen = state.seen,
            done = state.done,
            stale = {
                recentMs = settings().staleRecentMs,
                idleMs = settings().staleIdleMs,
                oldMs = settings().staleOldMs,
            },
        })
    end
    if not state.legacyCleared then
        state.legacyCleared = true
        writeKv(view.KEYS.model, nil)
        writeKv(view.KEYS.seen, nil)
        writeKv(view.KEYS.done, nil)
        writeKv(view.KEYS.activity, nil)
        writeKv("perf.samples", nil)
    end
    return rows
end

schedule = function(cx)
    if pendingBuild then
        return
    end
    pendingBuild = true
    tern.timer(60, function(nextCx)
        pendingBuild = false
        if nextCx and state.enabled then
            local ok, err = pcall(build, nextCx)
            if not ok then
                tern.log.error("Kiku agents build failed:", tostring(err))
            end
        end
    end)
end

--- 采样一拍只做一次完整构建；先排下一拍再干活，普通 Lua 错误不会截断链。
local function tick(cx, token)
    if token ~= tickToken then
        return
    end
    if not state.enabled and not state.closeQueue then
        return
    end
    if state.enabled then
        state.lastTickAt = now()
    end
    tern.timer(settings().sampleMs, function(nextCx) tick(nextCx, token) end)
    if not state.enabled then
        -- 停用后只把关闭队列走完，不再采样。
        drainCloseQueue(cx)
        return
    end
    if cx then
        local ok, err = pcall(build, cx)
        if not ok then
            tern.log.error("Kiku agents sample failed:", tostring(err))
        end
        -- 补侧栏分拍进行：一次回调最多补几个，只有被上限截断时才需要下一拍继续。
        if state.topUp then
            pcall(ensureSidebars, cx)
        end
        local handled = readKv(view.KEYS.handled, {})
        if (tonumber(handled.seq) or 0) > state.lastIntent then
            state.lastIntent = tonumber(handled.seq) or state.lastIntent
        end
    end
end

startSampling = function()
    tickToken = tickToken + 1
    state.lastTickAt = now()
    tern.timer(settings().sampleMs, function(cx) tick(cx, tickToken) end)
end

local function workPane(cx, pane)
    local record = cx.session:pane(pane)
    return record and record.block ~= "kiku.agents" and record.kind ~= "carly"
end

local function confirmFocus(cx, pane)
    if cx.session:focused() ~= pane then
        return false
    end
    local pending = state.pendingFocus
    if pending and pending.pane == pane then
        if pending.seq then
            writeKv(view.KEYS.handled, { seq = pending.seq })
        end
        state.pendingFocus = nil
    end
    local internal = state.internalFocus ~= nil
    local eligible = workPane(cx, pane)
    if not internal and eligible then
        view.recordVisit(state.history, pane, true, false)
        state.lastFocusTarget = pane
    end
    return true
end
local function jump(cx, pane, hostId, _sessionId, internal, seq)
    if not workPane(cx, pane) then
        schedule(cx)
        return false
    end
    local host = cx.hosts:current()
    if hostId and host and host.id ~= hostId then
        pcall(function() cx.hosts:switch(hostId) end)
    end
    if internal then
        state.internalFocus = { pane = pane }
    end
    state.pendingFocus = { pane = pane, internal = internal == true, seq = seq }
    local ok = pcall(function() cx.layout:focus(pane) end)
    if not ok then
        state.pendingFocus = nil
        if internal then state.internalFocus = nil end
        return false
    end
    -- layout:focus 不保证触发窗口的 focus 事件；安排一次采样（60 ms 防抖），
    -- 侧栏选中态不必等到下一轮 sampleMs。构建不在意图轮询里同步执行，
    -- 否则一次慢构建就会把 40 ms 的意图定时器顶出 50 ms 预算。
    if confirmFocus(cx, pane) then
        schedule(cx)
    end
    return true
end

local function rowForPane(pane)
    for _, row in ipairs(state.rows or {}) do
        if row.pane == pane then return row end
    end
    return nil
end

-- Block 只有 BlockCx（无 pick/prompt）：关闭风险确认与对象选择框都在这里，
-- 用 WindowCx 执行，避免在有未保存内容时静默丢掉一次关闭请求。
local function closeTarget(workCx, pane)
    local original = workCx.session:focused()
    state.internalFocus = { pane = pane }
    local focused, focusError = pcall(function() workCx.layout:focus(pane) end)
    if not focused then
        state.internalFocus = nil
        workCx:toast("error", "无法关闭窗格", "无法聚焦目标窗格，关闭操作未完成：" .. tostring(focusError))
        schedule(workCx)
        return
    end
    local ok, err = pcall(function() workCx:command("close_pane") end)
    if original and original ~= pane then
        pcall(function()
            if workCx.session:pane(original) then workCx.layout:focus(original) end
        end)
    end
    state.internalFocus = nil
    if not ok then
        workCx:toast("error", "无法关闭窗格", "关闭请求未完成，目标窗格可能仍然存在：" .. tostring(err))
        schedule(workCx)
        return
    end
    if workCx.session:pane(pane) then
        -- 原生对话框取消时窗格仍在，不应误报成功或弹出错误。
        schedule(workCx)
        return
    end
    local key = tostring(pane)
    state.activity[key], state.seen[key], state.done[key] = nil, nil, nil
    -- 状态片由下一次构建按摘要落盘，这里只改内存，避免额外一次整文件写。
    pcall(closeOrphanTabs, workCx)
    schedule(workCx)
end

local function processClose(cx, intent, pane)
    local target = cx.session:pane(pane)
    local row = rowForPane(pane)
    local tab = target and (target.tab or cx.session:tab_of(pane))
    local session
    if tab then
        for _, item in ipairs(cx.session:tabs()) do
            if item.id == tab then session = item.session; break end
        end
    end
    local valid = target and row and tonumber(intent.host) == row.host
        and tonumber(intent.session) == row.session and tonumber(intent.tab) == row.tab
        and tab == row.tab and session == row.session
    if not valid then schedule(cx); return end
    if not view.isRisky(row) then
        closeTarget(cx, pane)
        return
    end
    cx:pick({ placeholder = view.confirmationText(row), action = "确认", items = {
        { label = "取消", id = "cancel", current = true },
        { label = "关闭窗格并结束程序", id = "confirm", icon = "x" },
    } }):next(function(item, err, nextCx)
        if err or not item or not nextCx or item.id ~= "confirm" then return end
        -- 确认期间环境可能变化，重新核验再执行。
        local stillThere = nextCx.session:pane(pane)
        local stillRow = rowForPane(pane)
        if not stillThere or not stillRow or stillRow.host ~= row.host
            or stillRow.session ~= row.session or stillRow.tab ~= row.tab then
            schedule(nextCx)
            return
        end
        closeTarget(nextCx, pane)
    end)
end

local processToolIntent = false

local function showDetails(cx, row)
    local items = {
        { label = "标题：" .. tostring(row.label or "") },
        { label = "位置：" .. view.location(row) },
        { label = "目录：" .. tostring(row.cwd or "未知") },
        { label = "分支：" .. tostring(row.detail or "未知") },
        { label = "模型：" .. tostring(row.model or "未知") },
        { label = "返回", current = true },
    }
    cx:pick({ placeholder = "完整信息（返回关闭）", items = items })
end

local function processActions(cx, intent)
    local rows = {}
    for _, row in ipairs(state.rows or {}) do
        if row.kind == "agent" then table.insert(rows, row) end
    end
    if #rows == 0 then
        cx:toast("info", "没有可操作对象", "当前窗口还没有可识别的窗格。")
        return
    end
    local localHost = localHostId(cx)
    local items = {}
    for _, row in ipairs(rows) do
        table.insert(items, {
            label = view.objectSummary(row),
            detail = tostring(row.cwd or "目录未知"),
            icon = row.icon,
            current = row.pane == tonumber(intent.pane),
            row = row,
        })
    end
    cx:pick({ placeholder = "选择操作对象（不会跳转）", items = items }):next(function(item, err, nextCx)
        if err or not item or not item.row or not nextCx then return end
        local row = item.row
        local choices = {}
        for _, choice in ipairs(view.actionChoices(row, row.host == localHost)) do
            table.insert(choices, {
                label = choice.label,
                detail = choice.detail,
                id = choice.id,
            })
        end
        nextCx:pick({ placeholder = view.objectSummary(row), items = choices })
            :next(function(action, actionErr, actionCx)
                if actionErr or not action or not actionCx then return end
                if action.id == "details" then
                    showDetails(actionCx, row)
                    return
                end
                local cwd = view.absoluteCwd(row)
                if row.host ~= localHostId(actionCx) then
                    actionCx:toast("error", "无法启动", "该对象不属于本机，仅支持本机操作。")
                    return
                end
                if not cwd then
                    actionCx:toast("error", "无法启动", "对象目录未知或不是绝对路径。")
                    return
                end
                processToolIntent(actionCx, {
                    seq = tonumber(intent.seq) or 0,
                    act = "tool", tool = action.id, cwd = cwd,
                    pane = row.pane, host = row.host, session = row.session, tab = row.tab,
                })
            end)
    end)
end

local function processIntent(cx)
    local intent = readKv(view.KEYS.intent, nil)
    if not intent then return end
    local latest = view.latestIntent({ lastSeq = state.lastIntent }, intent)
    if not latest then return end
    local seq = tonumber(latest.seq) or 0
    local pane = tonumber(latest.pane)
    state.lastIntent = seq
    if latest.act == "close" then
        if pane then processClose(cx, latest, pane) else schedule(cx) end
        return
    end
    if latest.act == "tool" then
        processToolIntent(cx, latest)
        schedule(cx)
        return
    end
    if latest.act == "actions" then
        processActions(cx, latest)
        return
    end
    if not pane or not workPane(cx, pane) then
        schedule(cx)
        return
    end
    jump(cx, pane, tonumber(latest.host), tonumber(latest.session), false, seq)
end
local function ensureSession(cx, sessionId)
    if cx.sessions:current().id == sessionId then return true end
    local ok, err = pcall(function() cx.sessions:switch(sessionId) end)
    if not ok then return false, tostring(err) end
    local checked, current = pcall(function() return cx.sessions:current().id end)
    if not checked or current ~= sessionId then
        return false, checked and "切换后会话未改变" or tostring(current)
    end
    return true
end

processToolIntent = function(cx, intent)
    local pane = tonumber(intent.pane)
    local cwd = intent.cwd
    local tool = intent.tool
    if tool ~= "omp" and tool ~= "terminal" and tool ~= "lazygit" and tool ~= "nvim" then return end

    local host = cx.hosts:current()
    local target = pane and cx.session:pane(pane)
    local row = pane and rowForPane(pane)
    local tab = target and (target.tab or cx.session:tab_of(pane))
    local hostId, sessionId, tabId = tonumber(intent.host), tonumber(intent.session), tonumber(intent.tab)
    if host.kind ~= "local" or host.id ~= hostId
        or not target or not row or hostId ~= row.host or row.cwd ~= cwd
        or sessionId ~= row.session or tabId ~= row.tab or tab ~= tabId
        or target.cwd ~= cwd or type(cwd) ~= "string" or cwd:sub(1, 1) ~= "/" then
        cx:toast("error", tool == "omp" and "无法打开 omp" or "无法打开工具",
            "对象已变化或工作目录缺失。")
        return
    end

    local switched, switchError = ensureSession(cx, sessionId)
    if not switched then
        cx:toast("error", "无法切换到目标会话",
            "未创建对象；会话 " .. tostring(row.sessionName or sessionId)
                .. " 切换失败：" .. tostring(switchError))
        return
    end

    -- 切换同步完成后再次核对；绝不把用户切回先前的工作区。
    local currentHost = cx.hosts:current()
    local currentTarget = cx.session:pane(pane)
    local currentRow = rowForPane(pane)
    if currentHost.kind ~= "local" or currentHost.id ~= hostId
        or not currentTarget or currentTarget.cwd ~= cwd or not currentRow
        or currentRow.host ~= hostId or currentRow.session ~= sessionId
        or currentRow.tab ~= tabId or currentRow.cwd ~= cwd then
        cx:toast("error", tool == "omp" and "无法打开 omp" or "无法打开工具",
            "切换后对象已变化，未执行操作。")
        return
    end

    if tool == "omp" then
        -- new_tab 默认展示新标签页，因此操作结束后进入对象所属会话的新实例。
        local ok, newTab = pcall(function() return cx.layout:new_tab({ cwd = cwd }) end)
        if not ok or not newTab then
            cx:toast("error", "无法打开 omp", ok and "Tern 未返回新标签页。" or tostring(newTab))
        end
    else
        local ok, module = pcall(require, tool == "nvim" and "./nvim" or "./tools")
        if ok and module.openObject then
            module.openObject(cx, intent)
        else
            cx:toast("error", tool == "nvim" and "无法打开 nvim" or "无法打开工具", "启动模块不可用。")
        end
    end
end

--- Tern 不发送“切换标签页”事件，focus 事件也只覆盖窗格焦点；侧栏若只靠
--- sampleMs 采样，切回旧标签页后选中态会停留在上一页的窗格。这里用意图轮询
--- 顺带比对焦点，变化时安排一次采样（低频、只读 focused）。
local function watchFocus(cx)
    local focused = cx.session:focused()
    if focused and focused ~= state.lastSeenFocus then
        state.lastSeenFocus = focused
        schedule(cx)
    end
end

--- 意图轮询必须保持廉价：只读 kv、比对焦点，跳转后的重建交给 schedule。
--- 先排下一拍再处理，普通 Lua 错误不会让点击从此失去响应。
--- 意图链按侧栏是否持有焦点调速：有焦点时 40 ms（用户正要点），否则 250 ms 兜底。
--- 同一条链换挡，不新增轮询；切挡在一次回调内生效。
local function intentInterval(cx)
    local focused = cx and cx.session:focused()
    if focused and state.registry[tostring(focused)] then
        return tonumber(settings().fastReadMs) or 40
    end
    return tonumber(settings().idleReadMs) or 250
end

local function intentTick(cx, token)
    if not state.enabled then
        return
    end
    if token ~= intentToken then
        return
    end
    local readMs = intentInterval(cx)
    tern.timer(readMs, function(nextCx) intentTick(nextCx, token) end)
    if cx then
        pcall(processIntent, cx)
        pcall(watchFocus, cx)
    end
end

startIntents = function()
    intentToken = intentToken + 1
    tern.timer(tonumber(settings().fastReadMs) or 40,
        function(cx) intentTick(cx, intentToken) end)
end

local function sidebarInTab(panes, tabId)
    for _, pane in ipairs(panes) do
        if pane.tab == tabId and pane.block == "kiku.agents" then
            return pane
        end
    end
    return nil
end

local function anchorOf(cx, tabId)
    local layout = cx.session:layout(tabId)
    if not layout then
        return nil
    end
    -- Use the leading tiled leaf; focus may be nested on the right or floating.
    local function leaf(tree)
        if not tree then
            return nil
        end
        if tree.pane then
            return tree.pane
        end
        return leaf(tree[1]) or leaf(tree[2])
    end
    return leaf(layout.root)
end

--- Tern 没有设置窗格宽度的 API：按目标列数换算比例，再让对齐逻辑收敛这一页。
--- 旧实现先把分隔线收到 -1000 再放宽；被收成 1/512 的窗格之后 resize 会返回
--- true 却不再移动分隔线（0.9.5 实测），反复启用就会得到一条点不中的窄侧栏。
local function applyWidth(cx, pane)
    local columns = tonumber(settings().columns) or 0
    if columns <= 10 then
        return
    end
    local cells = math.max(1, math.floor((columns - 8) / 1.5))
    if not state.widthRef then
        state.widthRef = cells / view.WIDTH_CELLS_PER_RATIO
    end
    -- 不在这里 resize：刚 split 出来的窗格还在 Tern 自己的重排里，同一个回调里
    -- 再动分隔线可能被忽略并把窗格卡在最小值。低频对齐链会在下一拍收敛它。
end

--- 在布局树里定位侧栏：递归任意层级，返回它占整窗的绝对比例、所在父分隔线
--- 的两侧（1 左 / 2 右）与父容器占比。浮动窗格没有可移动的分隔线。
local function locateSidebar(cx, tabId)
    local layout = tabId and cx.session:layout(tabId)
    local root = layout and layout.root
    if not root then
        return nil
    end
    local found
    local function walk(node, share)
        if found or type(node) ~= "table" or node.pane then
            return
        end
        local ratio = tonumber(node.ratio)
        if not ratio then
            return
        end
        for side = 1, 2 do
            local child = node[side]
            if child then
                local childShare = share * (side == 1 and ratio or (1 - ratio))
                local paneId = child.pane
                local pane = paneId and cx.session:pane(paneId)
                if pane and pane.block == "kiku.agents" and pane.floating ~= true then
                    found = { pane = paneId, side = side, abs = childShare, container = share }
                    return
                end
                walk(child, childShare)
                if found then
                    return
                end
            end
        end
    end
    walk(root, 1)
    return found
end

--- 把某个标签页的侧栏朝参照比例挪一步。resize 作用在侧栏的父分隔线上，方向
--- 由它在父分隔线哪一侧决定；步长按“每列比例”估算并限制上限。
--- 每次只走一步：活动标签页的布局快照在同一个回调里可能不刷新，按旧比例连续
--- resize 会重复叠加，把侧栏一路收成最小值（0.9.5 实测）。
alignTab = function(cx, tabId, reference)
    local hit = locateSidebar(cx, tabId)
    if not hit or hit.container <= 0 then
        return false
    end
    state.widthKnown = state.widthKnown or {}
    state.alignedAt = state.alignedAt or {}
    if math.abs(hit.abs - reference) <= view.WIDTH_TOLERANCE then
        state.widthKnown[tabId] = hit.abs
        return false
    end
    state.widthKnown[tabId] = hit.abs
    local cells = view.widthCells(hit.abs, reference)
    if cells > view.WIDTH_MAX_STEP then cells = view.WIDTH_MAX_STEP end
    if cells < -view.WIDTH_MAX_STEP then cells = -view.WIDTH_MAX_STEP end
    if math.abs(cells) < 0.01 then
        return false
    end
    pcall(function() cx.layout:resize(hit.pane, hit.side == 1 and "right" or "left", cells) end)
    state.alignedAt[tabId] = now()
    return true
end

--- 所有标签页（含其他 session）统一到参照比例；不需要切换焦点。
--- 显式命令用；每页只走一步，仍按预算提前收手，剩下的由定时对齐接手。
alignAllWidths = function(cx, budgetMs)
    if not state.enabled or not state.widthRef then
        return 0
    end
    local stopAt = now() + (budgetMs or CALLBACK_BUDGET_MS)
    local aligned = 0
    for _, tab in ipairs(cx.session:tabs()) do
        if now() > stopAt then
            break
        end
        if alignTab(cx, tab.id, state.widthRef) then
            aligned = aligned + 1
        end
    end
    return aligned
end

--- 插件自己刚移动过的标签页不能算“用户拖动”：resize 之后布局落定的值会变，
--- 把它当成拖动会把基准越拖越窄。
local function selfMoved(tab)
    local at = state.alignedAt and state.alignedAt[tab.id]
    return at ~= nil and now() - at < SIDEBAR_SETTLE_MS
end

--- 刚创建的侧栏还在定型，这期间的测量不代表用户拖动。
local function settling(tab)
    local at = state.settling[tab.id]
    if not at then
        return false
    end
    if now() - at < SIDEBAR_SETTLE_MS then
        state.widthKnown[tab.id] = nil
        return true
    end
    state.settling[tab.id] = nil
    return false
end

--- 用户拖动优先：活动标签页的侧栏宽度如果与上次记录不同，就视为一次新的
--- 拖动，把它设为统一基准，其余标签页跟随；被拖动的标签页不回拉。
adoptUserWidth = function(cx)
    if not state.enabled then
        return false
    end
    local focused = cx.session:focused()
    local activeTab = focused and cx.session:tab_of(focused)
    state.widthKnown = state.widthKnown or {}
    local adopted
    for _, tab in ipairs(cx.session:tabs()) do
        local hit = locateSidebar(cx, tab.id)
        if hit and not settling(tab) then
            local known = state.widthKnown[tab.id]
            if known and tab.id == activeTab and not selfMoved(tab)
                and math.abs(hit.abs - known) > view.WIDTH_TOLERANCE then
                adopted = hit.abs
            end
            state.widthKnown[tab.id] = hit.abs
        end
    end
    if not adopted then
        return false
    end
    -- 只采纳新基准；其余标签页由低频对齐链逐拍跟上，避免一次回调里
    -- 连续 resize 所有标签页。
    state.widthRef = adopted
    return true
end

--- 每个对齐拍只处理一个标签页：先测量，用户刚拖过就以它为新基准，
--- 否则挑偏差最大的一页校正。一次 resize 会让 Tern 重排整个窗口，
--- 把所有标签页塞进一个回调很容易超过 50 ms 预算。
local function alignStep(cx)
    if not state.enabled or not state.widthRef then
        return
    end
    state.widthKnown = state.widthKnown or {}
    local focused = cx.session:focused()
    local activeTab = focused and cx.session:tab_of(focused)
    local tabs = cx.session:tabs()
    if #tabs == 0 then
        return
    end
    local stopAt = now() + CALLBACK_BUDGET_MS
    local pages = 0

    local function consider(tab)
        if pages >= ALIGN_PAGES_PER_TICK or now() > stopAt then
            return
        end
        local hit = locateSidebar(cx, tab.id)
        if not hit or settling(tab) then
            return
        end
        pages = pages + 1
        local known = state.widthKnown[tab.id]
        state.widthKnown[tab.id] = hit.abs
        if known and tab.id == activeTab and not selfMoved(tab)
            and math.abs(hit.abs - known) > view.WIDTH_TOLERANCE then
            state.widthRef = hit.abs
            return
        end
        if math.abs(hit.abs - state.widthRef) > view.WIDTH_TOLERANCE then
            alignTab(cx, tab.id, state.widthRef)
        end
    end

    -- 当前页每拍优先走一格：用户看到的侧栏最先定型；其余页由游标轮转补齐。
    local active
    for _, tab in ipairs(tabs) do
        if tab.id == activeTab then
            active = tab
            break
        end
    end
    if active then
        consider(active)
    end
    local base = state.alignCursor or 0
    for offset = 0, #tabs - 1 do
        if pages >= ALIGN_PAGES_PER_TICK or now() > stopAt then
            break
        end
        local index = (base + offset) % #tabs + 1
        local tab = tabs[index]
        if tab.id ~= activeTab then
            consider(tab)
        end
        if index ~= base % #tabs + 1 then
            state.alignCursor = index
        end
    end
end

local function alignTick(cx, token)
    if not state.enabled then
        return
    end
    if token ~= alignToken then
        return
    end
    tern.timer(settings().sampleMs, function(nextCx) alignTick(nextCx, token) end)
    if cx then
        local ok, err = pcall(alignStep, cx)
        if not ok then
            tern.log.error("Kiku agents align failed:", tostring(err))
        end
    end
end

local function startAligning()
    alignToken = alignToken + 1
    tern.timer(settings().sampleMs, function(cx) alignTick(cx, alignToken) end)
end

--- Tern 在回调超预算后会停用该插件的 timer 钩子直到重载，之后只有事件钩子
--- 还会跑。事件到来时核对采样是否仍活着：还活着就什么都不做；停摆过就重新
--- 注册（链标识保证旧链下一拍自行退出，不会出现双份采样）。Tern 若拒绝注册，
--- 代价只是几次空调用。
local function ensureTimers()
    if not state.enabled then
        return
    end
    local sample = tonumber(settings().sampleMs) or 1000
    local last = state.lastTickAt
    if last and now() - last <= sample * 3 then
        return
    end
    startSampling()
    startIntents()
    startAligning()
end

--- 切到某个标签页时校正当前这一页（焦点事件里调用）。
local function alignFocusedWidth(cx)
    local focused = cx.session:focused()
    local tabId = focused and cx.session:tab_of(focused)
    if not tabId or not state.widthRef then
        return
    end
    alignTab(cx, tabId, state.widthRef)
end

--- 注册表只在真的变了才落盘：补侧栏由事件频繁触发，每次都重写 33 KB 的 kv
--- 文件没有必要。
local function persistRegistry(force)
    if not force and not state.registryDirty then
        return
    end
    state.registryDirty = false
    writeKv(view.KEYS.panes, state.registry)
end

--- 给缺侧栏的标签页补分屏。每个 split 都要重排整个窗口，一次性给十几个
--- 标签页补侧栏会撞上 50 ms 回调预算，所以每次最多补几个，剩下的由采样拍补。
local SIDEBARS_PER_PASS = 3

ensureSidebars = function(cx, limit)
    if not state.enabled or injecting then
        return
    end
    injecting = true
    local ok, err = pcall(function()
        local localHost = localHostId(cx)
        if not localHost then
            return
        end
        local panes = cx.session:panes()
        local live = {}
        for _, pane in ipairs(panes) do
            live[pane.pane] = true
        end
        for key, record in pairs(state.registry) do
            local pane = tonumber(key) and cx.session:pane(tonumber(key))
            if not pane or pane.block ~= "kiku.agents" or not live[tonumber(key)] then
                state.registry[key] = nil
                state.registryDirty = true
            end
        end
        local sessions = {}
        for _, session in ipairs(cx.sessions:list()) do
            sessions[session.id] = session
        end
        local created, missing = 0, false
        local cap = limit or SIDEBARS_PER_PASS
        for _, tab in ipairs(cx.session:tabs()) do
            local session = sessions[tab.session]
            local existing = sidebarInTab(panes, tab.id)
            if session and session.host == localHost and existing then
                local key = tostring(existing.pane)
                local record = state.registry[key]
                if not record or record.tab ~= tab.id or record.session ~= tab.session then
                    state.registryDirty = true
                end
                state.registry[key] = {
                    host = localHost, session = tab.session, tab = tab.id,
                }
            elseif session and session.host == localHost then
                if created >= cap then
                    missing = true
                end
            end
            if session and session.host == localHost and not existing and created < cap then
                local anchor = anchorOf(cx, tab.id)
                if anchor and anchor ~= 0 then
                    local pane = cx.layout:split(anchor, "left", { block = "kiku.agents" }, { focus = false })
                    if pane then
                        created += 1
                        state.registryDirty = true
                        state.registry[tostring(pane)] = {
                            host = localHost, session = tab.session, tab = tab.id,
                        }
                        state.widthKnown[tab.id] = nil
                        state.settling[tab.id] = now()
                        state.alignedAt = state.alignedAt or {}
                        state.alignedAt[tab.id] = nil
                        applyWidth(cx, pane)
                    end
                end
            end
        end
        state.topUp = missing
        persistRegistry()
    end)
    injecting = false
    if not ok then
        tern.log.error("Kiku agents injection failed:", tostring(err))
    end
end

--- 停用侧栏要能跨拍：一次回调只关几块，剩余交给采样链继续（同一份注册表）。
drainCloseQueue = function(cx)
    local queue = state.closeQueue
    if not queue or not cx then
        return
    end
    local stopAt = now() + CALLBACK_BUDGET_MS
    local closed = 0
    while queue.index <= #queue.keys and closed < CLOSE_PER_TICK and now() <= stopAt do
        local key = queue.keys[queue.index]
        queue.index = queue.index + 1
        local id = tonumber(key)
        state.registry[key] = nil
        state.registryDirty = true
        if id then
            pcall(function() cx.layout:close(id) end)
            closed = closed + 1
        end
    end
    if queue.index > #queue.keys then
        state.closeQueue = nil
        writeKv(view.KEYS.panes, state.registry)
        state.registryDirty = false
    end
end

local function closeSidebars(cx)
    local keys = {}
    for key in pairs(state.registry) do
        keys[#keys + 1] = key
    end
    state.closeQueue = { keys = keys, index = 1 }
    state.registryDirty = true
    state.topUp = false
    drainCloseQueue(cx)
end

local function enable(cx)
    if loadError then
        cx:toast("error", "Kiku Agent 侧栏配置错误", loadError)
        return
    end
    state.enabled = true
    state.closeQueue = nil
    state.structHash = nil
    state.payloadHash = nil
    state.lastVisible = nil
    writeKv(view.KEYS.enabled, true)
    ensureSidebars(cx)
    build(cx)
    startSampling()
    startIntents()
    startAligning()
    cx:toast("info", "已启用 Agent 侧栏", "左侧栏列出所有会话与标签页的 Agent。")
end

local function disable(cx)
    state.enabled = false
    writeKv(view.KEYS.enabled, false)
    closeSidebars(cx)
    -- 停用只清结构片：状态片保留 seen/done/activity，重新启用时接着用。
    writeKv(view.KEYS.rows, nil)
    state.structHash = nil
    state.lastVisible = nil
    cx:toast("info", "已停用 Agent 侧栏")
end

local function nextAttention(cx)
    -- The jump command works with the sidebar closed: sample now instead of
    -- relying on a model that only the sampling loop writes. 预算不够时退回
    -- 上一份完整模型，宁可慢一拍也不写半份数据。
    local rows = build(cx) or state.rows or {}
    local candidates = view.attentionRows(rows)
    local agents = 0
    for _, row in ipairs(rows) do
        if row.kind == "agent" then
            agents = agents + 1
        end
    end
    if #candidates == 0 then
        if agents == 0 then
            cx:toast("info", "未发现 Agent", "当前窗口中还没有可识别的 Agent 窗格。")
        else
            cx:toast("info", "没有需要关注的 Agent", "现有 Agent 都在工作或空闲。")
        end
        return
    end
    local focused = cx.session:focused()
    local start = 1
    for index, row in ipairs(candidates) do
        if row.pane == focused then
            start = index % #candidates + 1
            break
        end
    end
    local target = candidates[start]
    jump(cx, target.pane, target.host, target.session)
end

local function activate(cx)
    loadState()
    if not state.enabled then
        return
    end
    ensureSidebars(cx)
    if not state.widthRef then
        local focused = cx.session:focused()
        local hit = focused and locateSidebar(cx, cx.session:tab_of(focused))
        if hit then
            state.widthRef = hit.abs
        end
    end
    for _, tab in ipairs(cx.session:tabs()) do
        local hit = locateSidebar(cx, tab.id)
        if hit then
            state.widthKnown[tab.id] = hit.abs
        end
    end
    pcall(alignAllWidths, cx)
    build(cx)
    startSampling()
    startIntents()
    startAligning()
end

--- 点击侧栏让侧栏获得焦点时，这条事件就是“立刻处理意图”的推手：
--- 不必等下一次轮询，首次点击也不会吃满 250 ms 空闲档。
handleFocus = function(_ev, cx)
    if not state.enabled then
        return
    end
    ensureTimers()
    pcall(processIntent, cx)
    pcall(watchFocus, cx)
    local focused = cx and cx.session:focused()
    if focused then
        confirmFocus(cx, focused)
    end
    schedule(cx)
    ensureSidebars(cx)
    pcall(alignFocusedWidth, cx)
end

function M.register(cfg, err)
    config = cfg
    loadError = err
    normaliseSettings()
    resetState()

    tern.command({
        id = "toggle_agents_sidebar", title = "Kiku：切换 Agent 侧栏", group = "Kiku 助手",
        keys = { config.agentsSidebar.toggleKeybinding },
        run = function(cx)
            loadState()
            if state.enabled then
                disable(cx)
            else
                enable(cx)
            end
        end,
    })
    tern.command({
        id = "next_agent_attention", title = "Kiku：跳到下一个需要关注的 Agent", group = "Kiku 助手",
        keys = { config.agentsSidebar.nextKeybinding },
        run = function(cx)
            loadState()
            nextAttention(cx)
        end,
    })
    tern.command({
        id = "align_sidebar_widths", title = "Kiku：统一所有标签页的侧栏宽度", group = "Kiku 助手",
        keys = {},
        run = function(cx)
            loadState()
            local focused = cx.session:focused()
            local hit = focused and locateSidebar(cx, cx.session:tab_of(focused))
            if not hit then
                cx:toast("info", "没有可统一的侧栏", "当前标签页没有可见的 Agent 侧栏。")
                return
            end
            state.widthRef = hit.abs
            local aligned = alignAllWidths(cx) or 0
            cx:toast("info", "已统一侧栏宽度", "以当前侧栏为基准，调整了 " .. tostring(aligned) .. " 个标签页。")
        end,
    })
    tern.command({
        id = "previous_agent_pane", title = "Kiku：返回上一个工作窗格", group = "Kiku 助手",
        keys = config.agentsSidebar.previousKeybinding ~= ""
            and { config.agentsSidebar.previousKeybinding } or {},
        run = function(cx)
            loadState()
            local pane = M.previousVisit(cx)
            if pane then jump(cx, pane, nil, nil, false) end
        end,
    })

    tern.on("window_start", function(cx)
        activate(cx)
    end)
    --- 点击侧栏让侧栏获得焦点时，这条事件就是“立刻处理意图”的推手：
    --- 不必等下一次轮询，首次点击也不会吃满 250 ms 空闲档。
    tern.on("focus", handleFocus)
    tern.on("agent_finished", function(ev, cx)
        if not state.enabled or not ev then
            return
        end
        local key = tostring(ev.pane)
        state.done[key] = now()
        local activity = state.activity[key] or {}
        activity.at = now()
        activity.state = ev.result
        state.activity[key] = activity
        schedule(cx)
    end)
    tern.on("title", function(_ev, cx)
        if state.enabled then
            ensureTimers()
            state.metaDirty = true
            schedule(cx)
        end
    end)
    tern.on("cwd", function(_ev, cx)
        if state.enabled then
            ensureTimers()
            state.metaDirty = true
            schedule(cx)
        end
    end)
    tern.on("tab_created", function(_ev, cx)
        if state.enabled then
            ensureTimers()
            state.metaDirty = true
            ensureSidebars(cx)
            schedule(cx)
        end
    end)
    tern.on("pane_created", function(_ev, cx)
        if state.enabled then
            ensureTimers()
            state.metaDirty = true
            ensureSidebars(cx)
            schedule(cx)
        end
    end)
    -- A reload does not replay window_start, so resume from a timer.
    tern.timer(120, function(cx)
        if cx then
            activate(cx)
        end
    end)

    tern.on("pane_closed", function(ev, cx)
        if not ev then
            return
        end
        state.metaDirty = true
        local key = tostring(ev.pane)
        local known = state.registry[key] ~= nil
        state.registry[key] = nil
        state.registryDirty = state.registryDirty or known
        state.activity[key] = nil
        state.seen[key] = nil
        state.done[key] = nil
        if known then
            persistRegistry()
        end
        if state.enabled then
            if cx then
                pcall(closeOrphanTabs, cx)
            end
            schedule(cx)
        end
    end)

    --- 命令开始/结束只改忙碌与前台程序：标脏后交给防抖构建，不各自 build。
    local function commandChanged(ev, cx)
        if not state.enabled or not ev then
            return
        end
        ensureTimers()
        state.metaDirty = true
        if ev.pane then
            state.entryCache[tostring(ev.pane)] = nil
        end
        schedule(cx)
    end
    tern.on("command_started", commandChanged)
    tern.on("command_finished", commandChanged)

    tern.on("tab_closed", function(_ev, cx)
        if not state.enabled then
            return
        end
        ensureTimers()
        state.metaDirty = true
        schedule(cx)
    end)
end
function M.recordVisit(cx, pane)
    return confirmFocus(cx, pane)
end

function M.previousVisit(cx)
    return view.previousVisit(state.history, function(pane)
        return workPane(cx, pane) ~= nil
    end)
end

M._test = {
    initialize = function(cfg)
        config = cfg
        resetState()
        state.enabled = true
    end,
    processIntent = processIntent,
    watchFocus = watchFocus,
    build = build,
    jump = jump,
    confirmFocus = confirmFocus,
    state = function() return state end,
    alignTab = alignTab,
    alignAllWidths = alignAllWidths,
    adoptUserWidth = adoptUserWidth,
    alignStep = alignStep,
    ensureTimers = ensureTimers,
    splitRows = splitRows,
    structHash = structHash,
    hashText = hashText,
    intentInterval = function(cx) return intentInterval(cx) end,
    onFocus = function(cx) return handleFocus(nil, cx) end,
    closeSidebars = closeSidebars,
    drainCloseQueue = drainCloseQueue,
}
return M
