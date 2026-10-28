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
    toast(cx, "error", title, tostring(err or "操作失败。"))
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
        return nil, "目标窗格已关闭", "未执行跳转。"
    end
    local host, hostMatches = findHost(hosts, item.pane)
    if hostMatches ~= 1 or not host or host.id ~= item.hostId or host.kind ~= item.hostKind then
        return nil, "目标主机已变化", "无法唯一确认所选窗格的主机；未执行跳转。"
    end
    if host.kind ~= "local" and host.state ~= "connected" then
        return nil, "目标主机未连接", "请在 Tern 中恢复连接后重新打开 Kiku Bar。"
    end
    if item.parked ~= true and pane.parked == true then
        return nil, "目标已停放", "未执行恢复；请重新打开 Kiku Bar。"
    end
    local tab = pane.parked == true and nil or pane.tab
    local sessionId = tab and sessionForTab(tabs, tab) or nil
    if tab and not sessionId then
        return nil, "目标位置已变化", "无法确认目标标签页所属会话；未执行跳转。"
    end
    if sessionId then
        local exists = false
        for _, session in ipairs(sessions or {}) do
            if session.id == sessionId then exists = true; break end
        end
        if not exists then
            return nil, "目标位置已变化", "目标会话已关闭；未执行跳转。"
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
        fail(cx, title, checked and "切换后目标未成为当前上下文。" or value)
        return false
    end
    return true
end

local function navigate(cx, item)
    local ok, target, title, detail = pcall(checkedTarget, cx, item)
    if not ok then
        fail(cx, "无法确认目标窗格", target)
        return
    end
    if not target then
        toast(cx, "error", title, detail)
        return
    end

    if target.currentHost == nil or target.currentHost.id ~= target.host.id then
        if not switch(cx, function(id) return cx.hosts:switch(id) end,
            function() return cx.hosts:current() end, target.host.id, "无法切换主机") then return end
    end

    if target.pane.parked == true then
        if item.hostKind == "local" and target.pane.exited == nil then
            local restoreOk, status, restoreError = pcall(tools.restoreSelected, cx, item.pane)
            if not restoreOk then
                fail(cx, "无法恢复工具", status)
                return
            end
            if status == "restored" or status == "failed" then return end
            if status ~= "unmanaged" and status ~= "fallback" then
                fail(cx, "无法恢复工具", restoreError or "工具恢复状态未知。")
                return
            end
        end
        local unparkOk, result, unparkError = pcall(function() return cx.layout:unpark(item.pane) end)
        if not unparkOk or result == false then
            fail(cx, "无法恢复窗格", unparkOk and unparkError or result)
            return
        end
        local focusedOk, nowFocused = pcall(function() return cx.session:focused() end)
        if not focusedOk then
            fail(cx, "窗格已恢复但无法确认焦点", nowFocused)
            return
        end
        if nowFocused ~= item.pane then
            local focusOk, focusResult, focusError = pcall(function() return cx.layout:focus(item.pane) end)
            if not focusOk or focusResult == false then
                fail(cx, "窗格已恢复但无法聚焦", focusOk and focusError or focusResult)
            end
        end
        return
    end

    if target.session then
        local sessionOk, currentSession = pcall(function() return cx.sessions:current() end)
        if not sessionOk then
            fail(cx, "无法确认当前会话", currentSession)
            return
        end
        if not currentSession or currentSession.id ~= target.session then
            if not switch(cx, function(id) return cx.sessions:switch(id) end,
                function() return cx.sessions:current() end, target.session, "无法切换会话") then
                return
            end
        end
    end

    local focusOk, result, focusError = pcall(function() return cx.layout:focus(item.pane) end)
    if not focusOk or result == false then fail(cx, "无法聚焦目标窗格", focusOk and focusError or result) end
end

function M.open(cx)
    if opening then
        toast(cx, "info", "Kiku Bar 已打开", "请先完成或按 Esc 取消当前选择。")
        return
    end
    local token = {}
    opening = token
    local collected, snapshot = pcall(collect, cx)
    if not collected then
        finish(token)
        fail(cx, "无法打开 Kiku Bar", snapshot)
        return
    end
    local built, items = pcall(view.build, snapshot)
    if not built then
        finish(token)
        fail(cx, "无法打开 Kiku Bar", items)
        return
    end
    if #items == 0 then
        finish(token)
        toast(cx, "info", "没有可切换的工作窗格")
        return
    end
    local ok, picker = pcall(function()
        return cx:pick({
            placeholder = "搜索 Agent 或工作窗格",
            icon = "list",
            action = "跳转",
            items = items,
        })
    end)
    if not ok then
        finish(token)
        fail(cx, "无法打开 Kiku Bar", picker)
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
                fail(nextCx, "Kiku Bar 选择失败", err)
                return
            end
            if item == nil then
                finish(token)
                return
            end
            local selectedOk, selectedError = pcall(navigate, nextCx, item)
            finish(token)
            if not selectedOk then fail(nextCx, "Kiku Bar 跳转失败", selectedError) end
        end)
    end)
    if not callbackOk then
        finish(token)
        fail(cx, "无法打开 Kiku Bar", callbackError)
    end
end

function M.register(config, configError)
    tern.command({
        id = "kiku_bar", title = "Kiku：快速切换工作窗格", group = "Kiku 助手",
        keys = config.barKeybinding ~= "" and { config.barKeybinding } or {},
        run = function(cx)
            if configError then
                toast(cx, "error", "Kiku 配置错误", configError)
                return
            end
            M.open(cx)
        end,
    })
end

return M
