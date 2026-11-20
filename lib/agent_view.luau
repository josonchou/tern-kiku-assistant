-- Shared vocabulary for the Agent sidebar: kv keys, status mapping and pure helpers.
local tern = require("tern")

local M = {}

--- 结构片（agents.rows）与状态片（agents.state）各自带 rev；旧键只用于一次性清理。
M.KEYS = {
    rows = "agents.rows", state = "agents.state",
    model = "agents.model", enabled = "agents.enabled", panes = "agents.panes",
    seen = "agents.seen", done = "agents.done", activity = "agents.activity",
    intent = "agents.intent", handled = "agents.handled", view = "agents.view",
}

--- 配置校验与窗口半部补全共用这一份默认值，避免两处漂移。
M.AGENT_DEFAULTS = {
    columns = 34, sampleMs = 1000, readMs = 40, visibleRows = 30,
    fastReadMs = 40, idleReadMs = 250,
    showModel = true,
    toggleKeybinding = "ctrl+b>shift+a", nextKeybinding = "ctrl+b>a",
    previousKeybinding = "",
    staleRecentMs = 120000, staleIdleMs = 3600000, staleOldMs = 86400000,
}

function M.latestIntent(state, ...)
    local latest
    for index = 1, select("#", ...) do
        local intent = select(index, ...)
        local seq = tonumber(intent and intent.seq) or 0
        if seq > (tonumber(state.lastSeq) or 0) and (not latest or seq > (tonumber(latest.seq) or 0)) then latest = intent end
    end
    if latest then state.lastSeq = tonumber(latest.seq) end
    return latest
end

function M.newHistory() return { visits = {}, index = 0 } end
function M.recordVisit(history, pane, workPane, internal)
    if not workPane or internal then return end
    if history.visits[#history.visits] ~= pane then history.visits[#history.visits + 1] = pane end
    history.index = #history.visits
    -- 新的真实访问把“返回”指回上一个位置，而不是延续上一次往返方向。
    history.direction = -1
end
function M.previousVisit(history, isValid)
    local index, direction = history.index, history.direction or -1
    while true do
        index += direction
        if index < 1 then return nil end
        local pane = history.visits[index]
        if pane and isValid(pane) then
            history.index, history.direction = index, -direction
            return pane
        elseif pane then
            table.remove(history.visits, index)
            if index < history.index then history.index -= 1 end
        else return nil end
    end
end

M.RANK = { waiting_input = 1, working = 2, done = 3, idle = 4, exited = 5 }
M.LABEL = { waiting_input = "等待输入", working = "工作中", done = "完成", idle = "空闲", exited = "已退出" }
M.TONE = { waiting_input = "warning", working = "accent", done = "success", idle = "muted", exited = "muted" }
function M.isNull(value) return value == nil or value == tern.json.null end
function M.status(state, doneAt, seenAt)
    if state == "exited" or state == "waiting_input" or state == "working" then return state end
    if doneAt and doneAt > (seenAt or 0) then return "done" end
    return "idle"
end
function M.rank(status) return M.RANK[status] or M.RANK.idle end
function M.tier(at, now, stale)
    local age, recent = now - (at or now), tonumber(stale and stale.recentMs) or 120000
    local idle, old = tonumber(stale and stale.idleMs) or 3600000, tonumber(stale and stale.oldMs) or 86400000
    if age <= recent then return "recent" elseif age <= idle then return "normal" elseif age <= old then return "dim" end
    return "faint"
end
--- 状态文字的角色名决定 CSS 颜色与状态点；working 用行内动画字形代替静态点。
function M.statusRole(status) return "kiku.status-" .. tostring(status or "idle") end
--- 工作树标签常与窗格标题同名（都取目录 basename），侧栏只保留能补充信息的后半段。
function M.worktreeMeta(label, detail)
    if type(detail) ~= "string" or detail == "" then return "" end
    if type(label) == "string" and label ~= "" then
        local prefix = label .. " · "
        if detail == label then return "" end
        if detail:sub(1, #prefix) == prefix then return detail:sub(#prefix + 1) end
    end
    return detail
end
function M.rowTone(status, tier)
    if tier == "dim" or tier == "faint" then return "muted" end
    return M.TONE[status]
end
--- 图标按线索顺序匹配：agent 上报的 command 可能缺失，就用前台程序或窗格标题兜底。
local ICON_MATCH = {
    { "claude", "app-claude" }, { "codex", "app-codex" },
    { "hermes", "app-hermes" }, { "omp", "app-omp" },
}
function M.icon(...)
    for index = 1, select("#", ...) do
        local value = select(index, ...)
        if not M.isNull(value) then
            local name = tostring(value):lower()
            for _, rule in ipairs(ICON_MATCH) do
                if name:find(rule[1], 1, true) then return rule[2] end
            end
        end
    end
    return nil
end
--- agent 行：omp 是 Tern 的原生 agent，这类窗格常常不上报 command；识别不出别的
--- agent 时按 omp 显示，而不是退回通用图标或 terminal。
function M.agentIcon(...)
    return M.icon(...) or "app-omp"
end
function M.basename(path)
    if type(path) ~= "string" or path == "" then return "" end
    local trimmed = path:gsub("/+$", "")
    if trimmed == "" then return "/" end
    return trimmed:match("([^/]+)$") or trimmed
end
function M.worktreeLabel(cwd, repo, model, showModel)
    local label = M.basename(cwd)
    if repo and not M.isNull(repo) and not M.isNull(repo.root) then
        label = M.basename(repo.root)
        if not M.isNull(repo.branch) and repo.branch ~= "" then label ..= " · " .. repo.branch end
    end
    if showModel and not M.isNull(model) and tostring(model) ~= "" then label ..= " · " .. tostring(model) end
    return label
end
function M.agentRow(row) return row.kind == "agent" end

function M.attentionRows(rows, _collapsed)
    local result = {}
    for _, row in ipairs(rows or {}) do
        if row.kind == "agent" and (row.status == "waiting_input" or row.status == "done") then table.insert(result, row) end
    end
    -- 关注视图是跨 tab 的全局视图，不能沿用 tab 内的屏位顺序。
    table.sort(result, function(a, b)
        local left, right = M.rank(a.status), M.rank(b.status)
        if left ~= right then return left < right end
        if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) > (b.at or 0) end
        return tostring(a.label or "") < tostring(b.label or "")
    end)
    return result
end
function M.location(row)
    return table.concat({ tostring(row.hostName or row.host or "未知主机"), tostring(row.sessionName or row.session or "未知会话"), tostring(row.tab or "未知标签页") }, "／")
end
function M.absoluteCwd(row)
    return type(row.cwd) == "string" and row.cwd:sub(1, 1) == "/" and row.cwd or nil
end
function M.details(row)
    return table.concat({ "标题：" .. tostring(row.label or ""), "主机／会话／标签页：" .. M.location(row), "目录：" .. tostring(row.cwd or "未知"), "分支：" .. tostring(row.detail or "未知"), "模型：" .. tostring(row.model or "未知") }, "\n")
end
function M.confirmationText(row)
    return table.concat({
        tostring(row.label or ""), M.location(row), tostring(row.cwd or "未知目录"), "将结束程序。",
    }, "\n")
end
function M.intentTarget(row) return { pane = row.pane, host = row.host, session = row.session, tab = row.tab } end
function M.nextIntent(previous, at, act, row, extra)
    local intent = M.intentTarget(row)
    intent.seq = type(previous) == "table" and not M.isNull(previous) and (tonumber(previous.seq) or 0) + 1 or 1
    intent.at, intent.act = at, act
    for key, value in pairs(extra or {}) do intent[key] = value end
    return intent
end
function M.closeIntent(previous, at, row) return M.nextIntent(previous, at, "close", row) end
function M.toolIntent(previous, at, row, tool, cwd) return M.nextIntent(previous, at, "tool", row, { tool = tool, cwd = cwd }) end
function M.viewMode(saved, pane)
    return type(saved) == "table" and not M.isNull(saved) and saved[tostring(pane)] == "attention" and "attention" or "tree"
end
function M.setViewMode(saved, pane, mode)
    local result = {}
    if type(saved) == "table" and not M.isNull(saved) then for key, value in pairs(saved) do result[key] = value end end
    result[tostring(pane)] = mode
    return result
end
function M.actionDisabledReason(row, localHost)
    if not localHost then return "仅支持本机对象" end
    if not M.absoluteCwd(row) then return "工作目录未知或不是绝对路径" end
    return nil
end
function M.actionChoices(row, localHost)
    local reason = M.actionDisabledReason(row, localHost)
    return {
        { label = "新 omp", id = "omp", detail = reason }, { label = "临时终端", id = "terminal", detail = reason },
        { label = "lazygit", id = "lazygit", detail = reason },
        { label = "打开 nvim", id = "nvim", detail = reason },
        { label = "查看详情", id = "details" },
    }
end
function M.objectSummary(row)
    return tostring(row.label or "") .. " · " .. M.location(row)
end
function M.confirmClose(risk, confirm)
    if risk == "running" or risk == "waiting" or risk == "unknown" then return confirm() == true end
    return true
end
function M.isRisky(row) return row.risk == "running" or row.risk == "waiting" or row.risk == "unknown" end

--- 侧栏宽度对齐：以 ratio 为准（Tern 没有设置宽度的 API）。
--- 同一窗口内 ratio 与像素宽线性相关，故不同 tab 对齐比例即对齐宽度。
-- Tern 的 resize 接受小数列（实测 0.5 列有效），因此可做到约 1 px 的收敛。
M.WIDTH_TOLERANCE = 0.0015
M.WIDTH_CELLS_PER_RATIO = 132
-- 本机实测 1 列 ≈ 0.00757 比例；不按单次测量改斜率，避免噪声造成来回震荡。
M.WIDTH_MAX_STEP = 8

function M.widthNeedsAlign(ratio, reference, tolerance)
    if type(ratio) ~= "number" or type(reference) ~= "number" then
        return false
    end
    return math.abs(ratio - reference) > (tolerance or M.WIDTH_TOLERANCE)
end

--- 由比例误差估算要移动的分隔线列数；clamp 避免一次拖动过远。
function M.widthCells(ratio, reference, cellsPerRatio)
    local span = (cellsPerRatio or M.WIDTH_CELLS_PER_RATIO)
    local cells = (reference - ratio) * span
    if cells > 40 then return 40 end
    if cells < -40 then return -40 end
    return cells
end

return M
