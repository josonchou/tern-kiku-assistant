local tern = require("tern")

-- A tiled editor pane running nvim. Unlike the floating lazygit and scratch
-- terminal tools this pane is native Tern layout: the plugin only creates it,
-- reuses it by tab + launch directory, and closes it after nvim exits.
local M = {}

local KEY = "nvim.panes"
local MAX_RECORDS = 64

local executables, configError

local function isAbsolute(cwd)
    return type(cwd) == "string" and cwd:sub(1, 1) == "/" and not cwd:find("%z")
end

local function quote(value)
    return "'" .. value:gsub("'", "'\\''") .. "'"
end

local function readRecords()
    local ok, value = pcall(tern.kv.get, KEY)
    if not ok or type(value) ~= "table" or value == tern.json.null then return {} end
    local records = {}
    for _, record in ipairs(value) do
        if type(record) == "table" and record ~= tern.json.null
            and type(record.pane) == "number" and type(record.host) == "number"
            and type(record.session) == "number" and type(record.tab) == "number"
            and isAbsolute(record.cwd) then
            table.insert(records, {
                pane = record.pane, host = record.host, session = record.session,
                tab = record.tab, cwd = record.cwd,
            })
        end
    end
    return records
end

local function writeRecords(records)
    while #records > MAX_RECORDS do table.remove(records, 1) end
    pcall(tern.kv.set, KEY, records)
end

local function drop(paneId, hostId, sessionId)
    local records = readRecords()
    local changed = false
    for index = #records, 1, -1 do
        local record = records[index]
        if record.pane == paneId
            and (hostId == nil or (record.host == hostId and record.session == sessionId)) then
            table.remove(records, index)
            changed = true
        end
    end
    if changed then writeRecords(records) end
end

-- A recorded pane only stays the editor instance while it is still a live
-- terminal surface in its launch directory. Pane ids can be reused after a
-- close, but pane_closed drops the record immediately, so kind and directory
-- remain the reliable check; Launch.command reports "exec" as the program.
local function live(cx, record)
    local pane = cx.session:pane(record.pane)
    if not pane then return nil end
    if pane.kind ~= "terminal" and pane.kind ~= "agent" then return nil end
    if pane.cwd ~= record.cwd or pane.parked == true then return nil end
    if pane.exited ~= nil then return nil end
    return pane
end

-- Records of other hosts or sessions are left alone: this window cannot see
-- their panes, so it must not prune them.
local function reusable(cx, host, session, tab, cwd)
    local records = readRecords()
    local keep, changed = {}, false
    local found
    for _, record in ipairs(records) do
        local current = record.host == host and record.session == session
        if not current then
            table.insert(keep, record)
        else
            local pane = live(cx, record)
            if not pane then
                changed = true
            else
                table.insert(keep, record)
                if not found and record.tab == tab and record.cwd == cwd then found = record.pane end
            end
        end
    end
    if changed then writeRecords(keep) end
    return found
end

local function tiledTarget(cx, tab, preferred)
    local layout = cx.session:layout(tab)
    if not layout then return nil end
    local function eligible(id)
        local pane = id and cx.session:pane(id)
        return pane and pane.tab == tab and pane.floating ~= true and pane.parked ~= true
    end
    if eligible(preferred) then return preferred end
    local function leaf(tree)
        if not tree then return nil end
        if eligible(tree.pane) then return tree.pane end
        return leaf(tree[1]) or leaf(tree[2])
    end
    return leaf(layout.root)
end

-- Passing the launch directory matters beyond the process cwd: editor configs
-- commonly read argv(0) and, with no argument, chdir to their own default.
local function launchCommand(path, pathEnv, directory)
    local args = quote(path)
    if type(directory) == "string" and directory ~= "" then
        args ..= " " .. quote(directory)
    end
    if type(pathEnv) == "string" and pathEnv ~= "" then
        return "exec /usr/bin/env PATH=" .. quote(pathEnv) .. " " .. args
    end
    return "exec " .. args
end

-- Tern closes a Launch.command pane as soon as its program exits, so exit
-- needs no timer: pane_closed is the one cleanup signal. window_start only
-- prunes records left behind while the plugin was unloaded.
local function prune(cx)
    local host = cx.hosts:current()
    local session = cx.sessions:current()
    local keep, changed = {}, false
    for _, record in ipairs(readRecords()) do
        if record.host == host.id and record.session == session.id and not live(cx, record) then
            changed = true
        else
            table.insert(keep, record)
        end
    end
    if changed then writeRecords(keep) end
end

local function open(cx, explicit)
    if tern.runtime.os ~= "macos" and tern.runtime.os ~= "linux" then
        cx:toast("error", "Kiku 的 nvim 仅支持 macOS / Linux 本机。")
        return
    end
    local host = cx.hosts:current()
    local session = cx.sessions:current()
    local focused = cx.session:focused()
    local paneId = explicit and tonumber(explicit.pane) or focused
    local pane = paneId and cx.session:pane(paneId)
    local tab = pane and (pane.tab or cx.session:tab_of(paneId))
    if host.kind ~= "local" or not pane or not isAbsolute(pane.cwd) or type(tab) ~= "number" then
        cx:toast("error", "无法打开 nvim", "当前窗格没有可用的绝对工作目录。")
        return
    end
    if explicit then
        if host.id ~= tonumber(explicit.host) or session.id ~= tonumber(explicit.session)
            or tab ~= tonumber(explicit.tab) or pane.cwd ~= explicit.cwd then
            cx:toast("error", "无法打开 nvim", "对象已变化；请在当前窗格重新操作。")
            return
        end
    end
    local existing = reusable(cx, host.id, session.id, tab, pane.cwd)
    if existing then
        cx.layout:focus(existing)
        return
    end
    if not executables or not executables:ready("nvim") or not executables:path("nvim") then
        cx:toast("error", "无法打开 nvim",
            configError or "本机 nvim 不可用（executables.nvim 与本机 PATH 均不可用）。")
        return
    end
    local anchor = tiledTarget(cx, tab, paneId)
    if not anchor then
        cx:toast("error", "无法打开 nvim", "当前标签页没有可承载编辑器窗格的普通窗格。")
        return
    end
    local known = {}
    for _, info in ipairs(cx.session:panes()) do known[info.pane] = true end
    local pathEnv = executables.env
    if type(pathEnv) ~= "string" or pathEnv == "" then pathEnv = tern.getenv("PATH") or "" end
    local ok, created = pcall(function()
        return cx.layout:split(anchor, "right", {
            cwd = pane.cwd,
            command = launchCommand(executables:path("nvim"), pathEnv, pane.cwd),
        }, { focus = true })
    end)
    if not ok or not created then
        for _, info in ipairs(cx.session:panes()) do
            if not known[info.pane] and (info.kind == "terminal" or info.kind == "agent")
                and info.cwd == pane.cwd then
                created = info.pane
                break
            end
        end
    end
    if type(created) ~= "number" then
        cx:toast("error", "无法打开 nvim",
            ok and "Tern 未返回新窗格。" or tostring(created))
        return
    end
    local records = readRecords()
    table.insert(records, {
        pane = created, host = host.id, session = session.id, tab = tab, cwd = pane.cwd,
    })
    writeRecords(records)
end

function M.openObject(cx, intent)
    local host = cx.hosts:current()
    local session = cx.sessions:current()
    local paneId = tonumber(intent.pane)
    local pane = paneId and cx.session:pane(paneId)
    local tab = pane and (pane.tab or cx.session:tab_of(paneId))
    if host.kind ~= "local" or host.id ~= tonumber(intent.host)
        or session.id ~= tonumber(intent.session) or not pane or tab ~= tonumber(intent.tab)
        or not isAbsolute(intent.cwd) or pane.cwd ~= intent.cwd then
        cx:toast("error", "无法打开 nvim", "对象已变化；远程或缺失目录不允许本机执行。")
        return
    end
    open(cx, {
        host = host.id, session = session.id, pane = paneId, cwd = intent.cwd, tab = tab,
    })
end

function M.register(config, resolver, loadConfigError)
    executables = resolver
    configError = loadConfigError
    tern.command({
        id = "open_nvim", title = "Kiku：在 nvim 中打开当前目录", group = "Kiku 助手",
        keys = { config.nvimKeybinding ~= "" and config.nvimKeybinding or "ctrl+b>ctrl+e" },
        available = function() return executables:ready("nvim") end,
        run = function(cx) open(cx) end,
    })
    tern.on("pane_closed", function(ev, cx)
        if not ev or type(ev.pane) ~= "number" then return end
        local host = cx.hosts:current()
        local session = cx.sessions:current()
        drop(ev.pane, host.id, session.id)
    end)
    tern.on("session_ended", function(ev)
        if not ev or type(ev.session) ~= "number" then return end
        local records = readRecords()
        local keep, changed = {}, false
        for _, record in ipairs(records) do
            if record.session == ev.session then changed = true
            else table.insert(keep, record) end
        end
        if changed then writeRecords(keep) end
    end)
    tern.on("window_start", function(cx) prune(cx) end)
end

return M
