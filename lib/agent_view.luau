-- Shared vocabulary for the Agent sidebar: kv keys, status mapping and pure helpers.
local tern = require("tern")

local M = {}

M.KEYS = {
    model = "agents.model", enabled = "agents.enabled", panes = "agents.panes",
    seen = "agents.seen", done = "agents.done", activity = "agents.activity",
    intent = "agents.intent", handled = "agents.handled", view = "agents.view",
}

--- 配置校验与窗口半部补全共用这一份默认值，避免两处漂移。
M.AGENT_DEFAULTS = {
    columns = 34, sampleMs = 1000, readMs = 40, visibleRows = 30,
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
function M.textStyle(tier)
    if tier == "dim" then return "muted" end
    if tier == "faint" then return "dim" end
    return nil
end
function M.rowTone(status, tier)
    if tier == "dim" or tier == "faint" then return "muted" end
    return M.TONE[status]
end
function M.icon(command)
    if M.isNull(command) then return "terminal" end
    local name = tostring(command):lower()
    if name:find("omp", 1, true) then return "app-omp" elseif name:find("claude", 1, true) then return "app-claude" elseif name:find("codex", 1, true) then return "app-codex" elseif name:find("hermes", 1, true) then return "app-hermes" end
    return "brain"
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
        { label = "lazygit", id = "lazygit", detail = reason }, { label = "查看详情", id = "details" },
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
function M.closeButtonText(visible) return visible and "×" or " " end
function M.closeButtonDimensions() return { width = 1, height = 1 } end
function M.selectionMark(selected, attention)
    if selected and attention then return "▶ !" end
    if selected then return "▶" end
    if attention then return "!" end
    return ""
end

--- 侧栏宽度对齐：以 ratio 为准（Tern 没有设置宽度的 API）。
--- 同一窗口内 ratio 与像素宽线性相关，故不同 tab 对齐比例即对齐宽度。
-- 分隔线最小步长是 1 列（本机约 0.0076 比例 / 9.6 px），收敛下限为半列。
M.WIDTH_TOLERANCE = 0.004
M.WIDTH_CELLS_PER_RATIO = 132

function M.widthNeedsAlign(ratio, reference, tolerance)
    if type(ratio) ~= "number" or type(reference) ~= "number" then
        return false
    end
    return math.abs(ratio - reference) > (tolerance or M.WIDTH_TOLERANCE)
end

--- 由比例误差估算要移动的分隔线列数；clamp 避免一次拖动过远。
function M.widthCells(ratio, reference, cellsPerRatio)
    local span = (cellsPerRatio or M.WIDTH_CELLS_PER_RATIO)
    local cells = math.floor((reference - ratio) * span + 0.5)
    if cells > 40 then return 40 end
    if cells < -40 then return -40 end
    return cells
end

--- 上一次校正后实测的 cells→ratio 斜率，用于第二次修正。
function M.widthSlope(before, after, cells)
    if type(before) ~= "number" or type(after) ~= "number" or not cells or cells == 0 then
        return nil
    end
    local slope = (after - before) / cells
    if slope == 0 or math.abs(slope) > 1 then
        return nil
    end
    return slope
end

return M
