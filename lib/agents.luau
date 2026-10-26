-- Window half: sample Tern's agents, mirror a display model into kv and act on
-- the sidebar's intents. The sidebar Block itself is registered by host.luau.
local tern = require("tern")
local view = require("./agent_view")

local M = {}

local config
local loadError
local timerRunning = false
local intentRunning = false
local injecting = false
local pendingBuild = false
local alignTick = 0
local alignAllWidths = false
local adoptUserWidth = false
local state
local schedule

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
        lastSignature = nil,
        seq = 0,
        activity = {},
        seen = {},
        done = {},
        cache = {},
        registry = {},
        rows = {},
        lastIntent = 0,
        lastFocusTarget = nil,
        lastSeenFocus = nil,
        internalFocus = nil,
        history = view.newHistory(),
        widthRef = nil,
        widthKnown = {},
    }
end

--- kv reads happen off the window load path: the entry has a 50 ms budget
--- and the plugin's other setup already uses part of it.
local function loadState()
    if loaded then
        return
    end
    loaded = true
    state.activity = readKv(view.KEYS.activity, {})
    state.seen = readKv(view.KEYS.seen, {})
    state.done = readKv(view.KEYS.done, {})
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

local function maps(cx)
    local panes, tabs, sessions, hosts = {}, {}, {}, {}
    for _, pane in ipairs(cx.session:panes()) do
        panes[pane.pane] = pane
    end
    for _, tab in ipairs(cx.session:tabs()) do
        tabs[tab.id] = tab
    end
    for _, session in ipairs(cx.sessions:list()) do
        sessions[session.id] = session
    end
    for _, host in ipairs(cx.hosts:list()) do
        hosts[host.id] = host
    end
    return panes, tabs, sessions, hosts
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

local function paneValue(status, agent, pane)
    if agent then
        return view.LABEL[status] or ""
    end
    if status == "working" then
        return "运行中"
    end
    if status == "exited" then
        return "已退出"
    end
    if pane and (pane.kind == "terminal" or pane.kind == "agent") then
        return "就绪"
    end
    return "面板"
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

local function better(a, b)
    if a.rank ~= b.rank then
        return a.rank < b.rank
    end
    if (a.at or 0) ~= (b.at or 0) then
        return (a.at or 0) > (b.at or 0)
    end
    return tostring(a.label or "") < tostring(b.label or "")
end

local function buildRows(entries)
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
    -- Keep groups anchored; activity only reorders entries within a session.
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
            table.sort(session.rows, better)
            for _, entry in ipairs(session.rows) do
                local path = {}
                for _, part in ipairs(sessionPath) do table.insert(path, part) end
                entry.path = path
                table.insert(rows, entry)
            end
        end
    end
    return rows
end

local function signature(rows, counts, modelFocused, modelSidebar)
    local parts = {}
    for _, row in ipairs(rows) do
        table.insert(parts, table.concat({
            row.id, row.kind, row.status or "", row.label or "", row.detail or "",
            row.value or "", row.icon or "", row.tone or "", row.tier or "",
            tostring(row.count or 0), tostring(row.cwd), tostring(row.paneKind or ""),
            tostring(row.risk or "unknown"),
        }, "\31"))
    end
    local head = table.concat({
        "w=" .. tostring(counts.working or 0),
        "i=" .. tostring(counts.waiting_input or 0),
        "d=" .. tostring(counts.done or 0),
        "m=" .. tostring(counts.idle or 0),
        "x=" .. tostring(counts.exited or 0),
    }, ",")
    return head .. "\30f" .. tostring(modelFocused) .. "\30s" .. tostring(modelSidebar)
        .. "\30" .. table.concat(parts, "\30")
end

local function writeSeenActivity()
    writeKv(view.KEYS.seen, state.seen)
    writeKv(view.KEYS.done, state.done)
    writeKv(view.KEYS.activity, state.activity)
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
            pcall(function() cx.layout:close(pane) end)
            closed = true
        end
    end
    if closed then
        writeKv(view.KEYS.panes, state.registry)
    end
end

local function build(cx)
    local live = state.enabled
    if live then
        pcall(closeOrphanTabs, cx)
    end
    local panes, tabs, sessions, hosts = maps(cx)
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
    local dirty = false

    local agentByPane = {}
    for _, agent in ipairs(cx.agents:list() or {}) do
        agentByPane[agent.pane] = agent
    end
    for _, pane in ipairs(cx.session:panes()) do
        local agent = agentByPane[pane.pane]
        local sidebar = pane.block == "kiku.agents"
        if not sidebar and pane.kind ~= "carly" then
            local entry = entryFor(cx, pane, agent, tabs, sessions, hosts, localHost)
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
                    dirty = true
                end
                if agent and not internal and visibleTab and entry.tab == visibleTab
                    and (state.done[key] or 0) > (state.seen[key] or 0) then
                    state.seen[key] = stamp
                    dirty = true
                end
                table.insert(entries, entry)
            end
        end
    end

    for key in pairs(state.activity) do
        if not active[key] then
            state.activity[key] = nil
            state.seen[key] = nil
            state.done[key] = nil
            dirty = true
        end
    end

    local rows = buildRows(entries)
    state.rows = rows

    local displayCounts = {}
    for _, entry in ipairs(entries) do
        displayCounts[entry.status] = (displayCounts[entry.status] or 0) + 1
    end
    local sig = signature(rows, displayCounts, focusTarget, sidebarFocus)
    if live and sig ~= state.lastSignature then
        state.lastSignature = sig
        state.seq = state.seq + 1
        writeKv(view.KEYS.model, {
            seq = state.seq,
            updated = stamp,
            readMs = settings().readMs,
            visibleRows = settings().visibleRows,
            rows = rows,
            counts = displayCounts,
            focused = focusTarget,
            sidebar = sidebarFocus,
        })
    end
    if live and dirty then
        writeSeenActivity()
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

local function tick(cx)
    if not state.enabled then
        timerRunning = false
        return
    end
    if cx then
        local ok, err = pcall(build, cx)
        if not ok then
            tern.log.error("Kiku agents sample failed:", tostring(err))
        end
        alignTick = alignTick + 1
        if alignTick % 2 == 0 then
            pcall(function()
                if not adoptUserWidth(cx) then
                    alignAllWidths(cx)
                end
            end)
        end
        local handled = readKv(view.KEYS.handled, {})
        if (tonumber(handled.seq) or 0) > state.lastIntent then
            state.lastIntent = tonumber(handled.seq) or state.lastIntent
        end
    end
    tern.timer(settings().sampleMs, tick)
end

local function startSampling()
    if timerRunning then
        return
    end
    timerRunning = true
    tern.timer(settings().sampleMs, tick)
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
        pcall(build, cx)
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
    -- layout:focus 不保证触发窗口的 focus 事件；立即采样一次，侧栏的
    -- 选中态才不会干等到下一轮 sampleMs 才跟上新焦点。
    if confirmFocus(cx, pane) then
        pcall(build, cx)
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
        pcall(build, workCx)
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
        pcall(build, workCx)
        return
    end
    if workCx.session:pane(pane) then
        -- 原生对话框取消时窗格仍在，不应误报成功或弹出错误。
        pcall(build, workCx)
        return
    end
    local key = tostring(pane)
    state.activity[key], state.seen[key], state.done[key] = nil, nil, nil
    writeSeenActivity()
    pcall(closeOrphanTabs, workCx)
    pcall(build, workCx)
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
    if not valid then pcall(build, cx); return end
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
            pcall(build, nextCx)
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
        if pane then processClose(cx, latest, pane) else pcall(build, cx) end
        return
    end
    if latest.act == "tool" then
        processToolIntent(cx, latest)
        pcall(build, cx)
        return
    end
    if latest.act == "actions" then
        processActions(cx, latest)
        return
    end
    if not pane or not workPane(cx, pane) then
        pcall(build, cx)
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
    if tool ~= "omp" and tool ~= "terminal" and tool ~= "lazygit" then return end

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
        local ok, tools = pcall(require, "./tools")
        if ok and tools.openObject then
            tools.openObject(cx, intent)
        else
            cx:toast("error", "无法打开工具", "工具启动模块不可用。")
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

local function intentTick(cx)
    if not state.enabled then
        intentRunning = false
        return
    end
    if cx then
        pcall(processIntent, cx)
        pcall(watchFocus, cx)
    end
    tern.timer(settings().readMs, intentTick)
end

local function startIntents()
    if intentRunning then
        return
    end
    intentRunning = true
    tern.timer(settings().readMs, intentTick)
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

local function applyWidth(cx, pane)
    local columns = tonumber(settings().columns) or 0
    if columns <= 10 then
        return
    end
    -- Tern has no pane column count and resize moves "about" the requested
    -- cells, so the split is clamped to its minimum first and widened after
    -- the layout settles. The exact width remains user-draggable.
    pcall(function() cx.layout:resize(pane, "right", -1000) end)
    local grow = math.max(1, math.floor((columns - 8) / 1.5))
    tern.timer(80, function(nextCx)
        if nextCx then
            pcall(function() nextCx.layout:resize(pane, "right", grow) end)
        end
    end)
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

--- 把某个标签页的侧栏对齐到参照的整窗比例。resize 作用在侧栏的父分隔线上，
--- 方向由它在父分隔线哪一侧决定；步长按“每列比例”估算并限制上限。
local function alignTab(cx, tabId, reference)
    local hit = locateSidebar(cx, tabId)
    if not hit or hit.container <= 0 then
        return false
    end
    state.widthKnown = state.widthKnown or {}
    if math.abs(hit.abs - reference) <= view.WIDTH_TOLERANCE then
        state.widthKnown[tabId] = hit.abs
        return false
    end
    state.widthKnown[tabId] = hit.abs
    local dir = hit.side == 1 and "right" or "left"
    local current, pane = hit.abs, hit.pane
    local changed = false
    for _ = 1, 3 do
        if math.abs(current - reference) <= view.WIDTH_TOLERANCE then
            break
        end
        local cells = view.widthCells(current, reference)
        if cells > view.WIDTH_MAX_STEP then cells = view.WIDTH_MAX_STEP end
        if cells < -view.WIDTH_MAX_STEP then cells = -view.WIDTH_MAX_STEP end
        pcall(function() cx.layout:resize(pane, dir, cells) end)
        changed = true
        local moved = locateSidebar(cx, tabId)
        if not moved then
            break
        end
        current = moved.abs
        state.widthKnown[tabId] = current
    end
    return changed
end

--- 所有标签页（含其他 session）统一到参照比例；不需要切换焦点。
alignAllWidths = function(cx)
    if not state.enabled or not state.widthRef then
        return 0
    end
    local aligned = 0
    for _, tab in ipairs(cx.session:tabs()) do
        if alignTab(cx, tab.id, state.widthRef) then
            aligned = aligned + 1
        end
    end
    return aligned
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
        if hit then
            local known = state.widthKnown[tab.id]
            if known and math.abs(hit.abs - known) > view.WIDTH_TOLERANCE and tab.id == activeTab then
                adopted = hit.abs
            end
            state.widthKnown[tab.id] = hit.abs
        end
    end
    if not adopted then
        return false
    end
    state.widthRef = adopted
    alignAllWidths(cx)
    return true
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

local function persistRegistry()
    writeKv(view.KEYS.panes, state.registry)
end

local function ensureSidebars(cx)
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
            end
        end
        local sessions = {}
        for _, session in ipairs(cx.sessions:list()) do
            sessions[session.id] = session
        end
        for _, tab in ipairs(cx.session:tabs()) do
            local session = sessions[tab.session]
            local existing = sidebarInTab(panes, tab.id)
            if session and session.host == localHost and existing then
                state.registry[tostring(existing.pane)] = {
                    host = localHost, session = tab.session, tab = tab.id,
                }
            elseif session and session.host == localHost then
                local anchor = anchorOf(cx, tab.id)
                if anchor and anchor ~= 0 then
                    local pane = cx.layout:split(anchor, "left", { block = "kiku.agents" }, { focus = false })
                    if pane then
                        state.registry[tostring(pane)] = {
                            host = localHost, session = tab.session, tab = tab.id,
                        }
                        applyWidth(cx, pane)
                        if not state.widthRef then
                            local createdTab = tab.id
                            tern.timer(220, function(nextCx)
                                if nextCx and not state.widthRef then
                                    local settled = locateSidebar(nextCx, createdTab)
                                    if settled then
                                        state.widthRef = settled.abs
                                        pcall(alignAllWidths, nextCx)
                                    end
                                end
                            end)
                        end
                    end
                end
            end
        end
        persistRegistry()
    end)
    injecting = false
    if not ok then
        tern.log.error("Kiku agents injection failed:", tostring(err))
    end
end

local function closeSidebars(cx)
    local panes = {}
    for _, pane in ipairs(cx.session:panes()) do
        panes[pane.pane] = pane
    end
    for key in pairs(state.registry) do
        local id = tonumber(key)
        local pane = id and panes[id]
        if pane and pane.block == "kiku.agents" then
            pcall(function() cx.layout:close(id) end)
        end
    end
    state.registry = {}
    persistRegistry()
end

local function enable(cx)
    if loadError then
        cx:toast("error", "Kiku Agent 侧栏配置错误", loadError)
        return
    end
    state.enabled = true
    state.lastSignature = nil
    writeKv(view.KEYS.enabled, true)
    ensureSidebars(cx)
    build(cx)
    startSampling()
    startIntents()
    cx:toast("info", "已启用 Agent 侧栏", "左侧栏列出所有会话与标签页的 Agent。")
end

local function disable(cx)
    state.enabled = false
    writeKv(view.KEYS.enabled, false)
    closeSidebars(cx)
    writeKv(view.KEYS.model, nil)
    cx:toast("info", "已停用 Agent 侧栏")
end

local function nextAttention(cx)
    -- The jump command works with the sidebar closed: sample now instead of
    -- relying on a model that only the sampling loop writes.
    build(cx)
    local candidates, agents = {}, 0
    for _, row in ipairs(state.rows or {}) do
        if row.kind == "agent" then
            agents = agents + 1
            if row.status == "waiting_input" or row.status == "done" then
                table.insert(candidates, row)
            end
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
    tern.on("focus", function(_ev, cx)
        if not state.enabled then
            return
        end
        local focused = cx and cx.session:focused()
        if focused then
            confirmFocus(cx, focused)
        end
        schedule(cx)
        ensureSidebars(cx)
        pcall(alignFocusedWidth, cx)
    end)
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
            schedule(cx)
        end
    end)
    tern.on("cwd", function(_ev, cx)
        if state.enabled then
            schedule(cx)
        end
    end)
    tern.on("tab_created", function(_ev, cx)
        if state.enabled then
            ensureSidebars(cx)
            schedule(cx)
        end
    end)
    tern.on("pane_created", function(_ev, cx)
        if state.enabled then
            ensureSidebars(cx)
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
        local key = tostring(ev.pane)
        local known = state.registry[key] ~= nil
        state.registry[key] = nil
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
}
return M
