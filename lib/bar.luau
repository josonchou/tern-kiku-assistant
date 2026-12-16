local tern = require("tern")
local view = require("./bar_view")
local tools = require("./tools")

local M = {}
local opening = false
local activeSession = nil
local mruOrder = {}
local MAX_MRU = 64

local function recordMru(paneId)
    if paneId == nil then return end
    local nextOrder = { paneId }
    for _, existing in ipairs(mruOrder) do
        if existing ~= paneId then
            nextOrder[#nextOrder + 1] = existing
            if #nextOrder >= MAX_MRU then break end
        end
    end
    mruOrder = nextOrder
end

local function removeMru(paneId)
    if paneId == nil then return end
    local nextOrder = {}
    for _, existing in ipairs(mruOrder) do
        if existing ~= paneId then
            nextOrder[#nextOrder + 1] = existing
        end
    end
    mruOrder = nextOrder
end

local function buildMruRankMap()
    local ranks = {}
    for idx, paneId in ipairs(mruOrder) do
        ranks[paneId] = idx
    end
    return ranks
end

local function cancelTimer(handle)
    if handle then
        pcall(function() handle:cancel() end)
    end
    return nil
end

local function toast(cx, kind, title, detail)
    pcall(function() cx:toast(kind, title, detail) end)
end

local function finish(token)
    if opening == token then
        opening = false
        if activeSession and activeSession.token == token then
            activeSession.liveTimer = cancelTimer(activeSession.liveTimer)
            activeSession.gitTimer = cancelTimer(activeSession.gitTimer)
            activeSession = nil
        end
    end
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

local MOUNT_ID = "kiku-bar"

local function closeMount()
    if tern.ui and tern.ui.unmount then
        pcall(tern.ui.unmount, MOUNT_ID)
    end
end

local function serializeItems(items)
    local out = {}
    for _, item in ipairs(items) do
        out[#out + 1] = {
            id = item.id,
            pane = item.pane,
            paneText = item.paneText,
            kind = item.kind,
            kindBadge = item.kindBadge,
            agent = item.agent == true,
            model = item.model,
            alert = item.alert == true,
            tabColor = item.tabColor,
            runningLine = item.runningLine,
            runningSec = item.runningSec,
            lastMessage = item.lastMessage,
            url = item.url,
            cwdFull = item.cwdFull,
            title = item.title,
            disambiguator = item.disambiguator,
            group = item.group,
            icon = item.icon,
            current = item.current == true,
            parked = item.parked == true,
            branch = item.branch,
            cwd = item.cwd,
            project = item.project,
            hostName = item.hostName,
            hostKind = item.hostKind,
            status = item.status,
            searchText = item.searchText,
        }
    end
    return out
end

local function clipText(text, limit)
    if type(text) ~= "string" then return "" end
    local trimmed = text:gsub("^%s+", ""):gsub("%s+$", "")
    if #trimmed > limit then
        return trimmed:sub(1, limit - 3) .. "..."
    end
    return trimmed
end

local function tailLines(lines, maxLines, maxCharsPerLine)
    local out = {}
    if type(lines) ~= "table" then return out end
    -- 从末尾往前跳过纯空行，最多取 maxLines 行
    local lastNonEmpty = #lines
    while lastNonEmpty > 0 do
        local ln = lines[lastNonEmpty]
        if type(ln) == "string" and ln:match("%S") then break end
        lastNonEmpty -= 1
    end
    local startIdx = math.max(1, lastNonEmpty - maxLines + 1)
    for idx = startIdx, lastNonEmpty do
        local ln = lines[idx]
        if type(ln) == "string" then
            if #ln > maxCharsPerLine then
                ln = ln:sub(1, maxCharsPerLine - 1) .. "…"
            end
            out[#out + 1] = ln
        end
    end
    return out
end

local function readPreview(cx, item)
    if not cx or not item or item.pane == nil then return nil end
    local preview = {
        pane = item.pane,
        paneText = item.paneText,
        kind = item.kind,
        agent = item.agent == true,
        messages = {},
        lines = {},
        facts = {},
        note = nil,
    }

    if item.agent and cx.agents and cx.agents.transcript then
        local ok, transcript = pcall(function()
            return cx.agents:transcript(item.pane, { last = 4 })
        end)
        if ok and type(transcript) == "table" and #transcript > 0 then
            for _, turn in ipairs(transcript) do
                if type(turn) == "table" then
                    local text = clipText(turn.text or "", 420)
                    local toolCount = type(turn.tools) == "table" and #turn.tools or 0
                    if text == "" and toolCount > 0 then
                        text = string.format("执行了 %d 个工具调用", toolCount)
                    elseif text ~= "" and toolCount > 0 then
                        text = text .. string.format("（含 %d 个工具调用）", toolCount)
                    end
                    if text ~= "" then
                        preview.messages[#preview.messages + 1] = {
                            role = tostring(turn.role or "assistant"),
                            text = text,
                        }
                    end
                end
            end
        end
    end

    if #preview.messages == 0 and item.agent and type(item.lastMessage) == "string" and item.lastMessage ~= "" then
        preview.messages[1] = {
            role = item.status == "waiting" and "ask" or "assistant",
            text = item.lastMessage,
        }
    end

    if #preview.messages == 0 and cx.session and cx.session.read then
        local ok, data = pcall(function()
            return cx.session:read(item.pane, { as = "table", lines = 18, max_chars = 3200, scrollback = true })
        end)
        if ok and type(data) == "table" then
            if data.kind == "terminal" or data.kind == "agent" then
                preview.lines = tailLines(data.lines, 14, 160)
                if item.runningLine and item.runningLine ~= "" then
                    local dur = item.runningSec and (" · " .. tostring(item.runningSec) .. "s") or ""
                    preview.facts[#preview.facts + 1] = { label = "运行中", value = item.runningLine .. dur }
                end
            elseif data.kind == "file" then
                if type(data.path) == "string" and data.path ~= "" then
                    preview.facts[#preview.facts + 1] = { label = "路径", value = data.path }
                end
                if data.dirty == true then
                    preview.facts[#preview.facts + 1] = { label = "状态", value = "有未保存修改" }
                end
                preview.lines = tailLines(data.lines, 14, 160)
            elseif data.kind == "browser" then
                if type(data.url) == "string" and data.url ~= "" then
                    preview.facts[#preview.facts + 1] = { label = "URL", value = data.url }
                end
                if type(data.error) == "string" and data.error ~= "" then
                    preview.facts[#preview.facts + 1] = { label = "错误", value = data.error }
                end
            elseif data.kind == "git" then
                if type(data.head) == "string" and data.head ~= "" then
                    preview.facts[#preview.facts + 1] = { label = "HEAD", value = data.head }
                end
                if type(data.root) == "string" and data.root ~= "" then
                    preview.facts[#preview.facts + 1] = { label = "仓库", value = data.root }
                end
                local staged = type(data.staged) == "table" and #data.staged or 0
                local unstaged = type(data.unstaged) == "table" and #data.unstaged or 0
                local conflicts = type(data.conflicts) == "table" and #data.conflicts or 0
                preview.facts[#preview.facts + 1] = {
                    label = "变更",
                    value = string.format("暂存 %d · 未暂存 %d · 冲突 %d", staged, unstaged, conflicts),
                }
            elseif type(data.text) == "string" and data.text ~= "" then
                local split = {}
                for ln in data.text:gmatch("[^\r\n]+") do
                    split[#split + 1] = ln
                end
                preview.lines = tailLines(split, 12, 160)
            end
        end
    end

    if #preview.messages == 0 and #preview.lines == 0 and #preview.facts == 0 then
        if item.url and item.url ~= "" then
            preview.facts[1] = { label = "URL", value = item.url }
        elseif item.cwdFull and item.cwdFull ~= "" then
            preview.facts[1] = { label = "目录", value = item.cwdFull }
        else
            preview.note = "暂无可预览内容"
        end
    end

    return preview
end

local function buildModel(session, includeInitialSelection)
    local snapshot = session.snapshot
    snapshot.branches = session.branches
    snapshot.projects = session.projects
    snapshot.mruRank = buildMruRankMap()
    local items = view.build(snapshot)
    local byId = {}
    local byPane = {}
    for _, item in ipairs(items) do
        byId[tostring(item.id)] = item
        if item.pane ~= nil then
            byPane[tostring(item.pane)] = item
        end
    end
    session.items = items
    session.byId = byId
    session.byPane = byPane

    local mruPaneId = nil
    for _, paneId in ipairs(mruOrder) do
        if paneId ~= snapshot.focusedPane and byPane[tostring(paneId)] then
            mruPaneId = paneId
            break
        end
    end

    local model = {
        items = serializeItems(items),
        mruPane = mruPaneId,
        preview = session.preview,
    }
    if includeInitialSelection then
        local defaultId = view.pickDefaultId(items, mruOrder, snapshot.focusedPane)
        local defaultItem = defaultId and byId[tostring(defaultId)] or items[1]
        model.initialPane = defaultItem and defaultItem.pane or nil
    end
    return model, items
end

local function pushUpdate(session)
    if opening ~= session.token then return end
    if not tern.ui or not tern.ui.update then return end
    local ok, model = pcall(buildModel, session, false)
    if not ok or not model then return end
    pcall(tern.ui.update, MOUNT_ID, model)
end

local function refreshSnapshot(cx, session, refreshPreview)
    if not cx or opening ~= session.token then return end
    local ok, snapshot = pcall(collect, cx)
    if not ok or type(snapshot) ~= "table" then return end
    session.snapshot = snapshot
    if refreshPreview and session.previewPane ~= nil then
        buildModel(session, false)
        local item = session.byPane[tostring(session.previewPane)]
        if item then
            session.preview = readPreview(cx, item)
        else
            session.preview = nil
        end
    end
    pushUpdate(session)
end

local function scheduleLiveRefresh(session)
    if not tern.timer then return end
    session.liveTimer = cancelTimer(session.liveTimer)
    local ok, handle = pcall(tern.timer, 1500, function(nextCx)
        if opening ~= session.token then return end
        session.liveTimer = nil
        if nextCx then
            refreshSnapshot(nextCx, session, true)
        end
        scheduleLiveRefresh(session)
    end)
    if ok then
        session.liveTimer = handle
    end
end

local function openModal(cx, session)
    local built, model, items = pcall(buildModel, session, true)
    if not built then
        finish(session.token)
        fail(cx, "cannot open Kiku Bar", model)
        return
    end
    if #items == 0 then
        finish(session.token)
        toast(cx, "info", "no panes to switch to")
        return
    end
    -- 同步预读初始高亮项的预览，实现 0ms 打开即可见右侧预览
    local initialItem = model.initialPane ~= nil and session.byPane[tostring(model.initialPane)] or items[1]
    if initialItem then
        session.previewPane = initialItem.pane
        local pvOk, pvRes = pcall(readPreview, cx, initialItem)
        if pvOk then
            session.preview = pvRes
            model.preview = pvRes
        end
    end

    local ok, err = pcall(function()
        tern.ui.mount(MOUNT_ID, {
            ui = "bar",
            slot = "overlay.modal",
            model = model,
            event = function(ev, nextCx)
                if opening ~= session.token then return end
                if ev.ev == "cancel" then
                    closeMount()
                    finish(session.token)
                    return
                end
                if ev.ev == "preview" then
                    if not nextCx then return end
                    local selected = session.byPane[tostring(ev.value)] or session.byId[tostring(ev.value)]
                    if not selected then return end
                    session.previewPane = selected.pane
                    session.preview = readPreview(nextCx, selected)
                    pushUpdate(session)
                    return
                end
                if ev.ev == "select" then
                    local selected = session.byId[tostring(ev.value)] or session.byPane[tostring(ev.value)]
                    closeMount()
                    finish(session.token)
                    if not selected or not nextCx then return end
                    local selectedOk, selectedError = pcall(navigate, nextCx, selected)
                    if not selectedOk then
                        fail(nextCx, "Kiku Bar jump failed", selectedError)
                    else
                        recordMru(selected.pane)
                    end
                    return
                end
                if ev.ev == "copy_id" then
                    local selected = session.byPane[tostring(ev.value)] or session.byId[tostring(ev.value)]
                    closeMount()
                    finish(session.token)
                    if not selected or not nextCx then return end
                    local text = selected.paneText or tostring(selected.pane or "")
                    if text ~= "" then
                        pcall(function() nextCx:copy(text) end)
                        toast(nextCx, "info", "已复制 Pane ID · " .. text, selected.title or "")
                    end
                    return
                end
                if ev.ev == "copy_ref" then
                    local selected = session.byPane[tostring(ev.value)] or session.byId[tostring(ev.value)]
                    closeMount()
                    finish(session.token)
                    if not selected or not nextCx then return end
                    local ref = view.formatCollabRef(selected)
                    if ref ~= "" then
                        pcall(function() nextCx:copy(ref) end)
                        toast(nextCx, "info", "已复制 Agent 协作引用", ref)
                    end
                    return
                end
                if ev.ev == "copy_path" then
                    local selected = session.byPane[tostring(ev.value)] or session.byId[tostring(ev.value)]
                    closeMount()
                    finish(session.token)
                    if not selected or not nextCx then return end
                    local target = selected.cwdFull or selected.url or selected.title or ""
                    if target ~= "" then
                        pcall(function() nextCx:copy(target) end)
                        toast(nextCx, "info", "已复制路径", target)
                    end
                    return
                end
                if ev.ev == "quick_reply" then
                    if not nextCx then return end
                    local raw = tostring(ev.value or "")
                    local idPart, message = raw:match("^([^\n]+)\n(.*)$")
                    local selected = idPart and (session.byPane[idPart] or session.byId[idPart]) or nil
                    if not selected or not selected.agent or not message or message == "" then return end
                    local askOk, askErr = pcall(function()
                        nextCx.agents:ask(selected.pane, message)
                    end)
                    if not askOk then
                        fail(nextCx, "行内回复失败", askErr)
                    else
                        toast(nextCx, "info", "已发送回复至 " .. (selected.title or "Agent"), message)
                        refreshSnapshot(nextCx, session, true)
                    end
                    return
                end
                if ev.ev == "clear_alert" then
                    if not nextCx then return end
                    local selected = session.byPane[tostring(ev.value)] or session.byId[tostring(ev.value)]
                    if not selected then return end
                    local okClear, cleared = pcall(function()
                        return nextCx.session:clear_alert(selected.pane)
                    end)
                    if okClear and cleared then
                        toast(nextCx, "info", "已清除提醒", selected.title or "")
                    end
                    refreshSnapshot(nextCx, session, true)
                    return
                end
                if ev.ev == "interrupt" then
                    if not nextCx then return end
                    local selected = session.byPane[tostring(ev.value)] or session.byId[tostring(ev.value)]
                    if not selected or not selected.agent then return end
                    local intOk, intErr = pcall(function()
                        nextCx.agents:interrupt(selected.pane)
                    end)
                    if not intOk then
                        fail(nextCx, "中断失败", intErr)
                    else
                        toast(nextCx, "info", "已发送中断信号", selected.title or "")
                        refreshSnapshot(nextCx, session, true)
                    end
                    return
                end
                if ev.ev == "toggle_park" then
                    if not nextCx then return end
                    local selected = session.byPane[tostring(ev.value)] or session.byId[tostring(ev.value)]
                    if not selected then return end
                    if selected.parked then
                        local handled = false
                        if selected.hostKind == "local" then
                            local rok, rstat = pcall(tools.restoreSelected, nextCx, selected.pane)
                            if rok and (rstat == "restored" or rstat == "failed") then
                                handled = true
                            end
                        end
                        if not handled then
                            local uok, ures, uerr = pcall(function() return nextCx.layout:unpark(selected.pane) end)
                            if not uok or ures == false then
                                fail(nextCx, "恢复窗格失败", uok and uerr or ures)
                                return
                            end
                        end
                        toast(nextCx, "info", "已恢复停放窗格", selected.title or "")
                    else
                        local pok, pres, perr = pcall(function() return nextCx.layout:park(selected.pane) end)
                        if not pok or pres == false then
                            fail(nextCx, "停放窗格失败", pok and perr or pres)
                            return
                        end
                        toast(nextCx, "info", "已停放窗格", selected.title or "")
                    end
                    refreshSnapshot(nextCx, session, true)
                    return
                end
                if ev.ev == "close_pane" then
                    if not nextCx then return end
                    local selected = session.byPane[tostring(ev.value)] or session.byId[tostring(ev.value)]
                    if not selected then return end
                    local cok, cerr = pcall(function() nextCx.layout:close(selected.pane) end)
                    if not cok then
                        fail(nextCx, "关闭窗格失败", cerr)
                        return
                    end
                    removeMru(selected.pane)
                    toast(nextCx, "info", "已关闭窗格", selected.title or "")
                    refreshSnapshot(nextCx, session, true)
                    return
                end
            end,
            closed = function(reason, cerr, nextCx)
                if reason == "failed" and tern.log and tern.log.error then
                    tern.log.error("Kiku Bar UI failed:", tostring(cerr))
                end
                if opening ~= session.token then return end
                finish(session.token)
                if reason == "failed" and nextCx then
                    fail(nextCx, "Kiku Bar UI failed", cerr)
                end
            end,
        })
    end)
    if not ok then
        if tern.log and tern.log.error then
            tern.log.error("Kiku Bar mount failed:", tostring(err))
        end
        finish(session.token)
        fail(cx, "cannot open Kiku Bar", err)
        return
    end
    session.mounted = true
    scheduleLiveRefresh(session)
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

    if snapshot.focusedPane ~= nil then
        recordMru(snapshot.focusedPane)
    end

    local session = {
        token = token,
        snapshot = snapshot,
        branches = {},
        projects = {},
        items = {},
        byId = {},
        byPane = {},
        preview = nil,
        previewPane = nil,
        mounted = false,
        liveTimer = nil,
        gitTimer = nil,
    }
    activeSession = session

    local cwds = localCwds(snapshot)
    if #cwds == 0 then
        openModal(cx, session)
        return
    end

    -- 发起本地 Git 查询：若全部同步返回则直接带齐挂载；否则 0ms 瞬开并在异步返回后原地增量补全。
    local pending = #cwds
    for _, cwd in ipairs(cwds) do
        local repoOk, req = pcall(function() return cx.git:repo(cwd) end)
        if repoOk and req and req.next then
            req:next(function(repo, err, nextCx)
                if opening ~= token then return end
                if repo and not err then
                    if type(repo.branch) == "string" and repo.branch ~= "" then
                        session.branches[cwd] = repo.branch
                    end
                    local project = projectName(repo.root)
                    if project and project ~= "" then
                        session.projects[cwd] = project
                    end
                end
                pending -= 1
                if session.mounted then
                    if pending <= 0 then
                        session.gitTimer = cancelTimer(session.gitTimer)
                        pushUpdate(session)
                    elseif not session.gitTimer and tern.timer then
                        local tok, handle = pcall(tern.timer, 50, function()
                            session.gitTimer = nil
                            if opening == token and session.mounted then
                                pushUpdate(session)
                            end
                        end)
                        if tok then session.gitTimer = handle end
                    end
                end
            end)
        else
            pending -= 1
        end
    end

    if opening == token and not session.mounted then
        openModal(cx, session)
    end
end

function M.register(config, configError)
    if tern.on then
        pcall(tern.on, "focus", function(ev)
            if type(ev) == "table" and ev.pane ~= nil then
                recordMru(ev.pane)
            end
        end)
        pcall(tern.on, "pane_closed", function(ev)
            if type(ev) == "table" and ev.pane ~= nil then
                removeMru(ev.pane)
            end
        end)
    end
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
