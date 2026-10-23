-- Shared vocabulary for the Agent sidebar: kv keys, status mapping and the
-- small pure helpers both plugin halves need. No window cx here.
local tern = require("tern")

local M = {}

M.KEYS = {
    model = "agents.model",
    enabled = "agents.enabled",
    panes = "agents.panes",
    seen = "agents.seen",
    done = "agents.done",
    activity = "agents.activity",
    intent = "agents.intent",
    handled = "agents.handled",
    view = "agents.view",
}
function M.latestIntent(state, ...)
    local latest
    for index = 1, select("#", ...) do
        local intent = select(index, ...)
        local seq = tonumber(intent and intent.seq) or 0
        if seq > (tonumber(state.lastSeq) or 0)
            and (not latest or seq > (tonumber(latest.seq) or 0)) then
            latest = intent
        end
    end
    if latest then
        state.lastSeq = tonumber(latest.seq)
    end
    return latest
end

function M.newHistory()
    return { visits = {}, index = 0 }
end

function M.recordVisit(history, pane, workPane, internal)
    if not workPane or internal then
        return
    end
    local visits = history.visits
    if visits[#visits] ~= pane then
        visits[#visits + 1] = pane
    end
    history.index = #visits
end

function M.previousVisit(history, isValid)
    local visits = history.visits
    local index = history.index
    local direction = history.direction or -1
    while true do
        index += direction
        if index < 1 then
            return nil
        end
        local pane = visits[index]
        if pane and isValid(pane) then
            history.index = index
            history.direction = -direction
            return pane
        end
        if pane then
            table.remove(visits, index)
            if index < history.index then
                history.index -= 1
            end
        else
            return nil
        end
    end
end

M.RANK = {
    waiting_input = 1,
    working = 2,
    done = 3,
    idle = 4,
    exited = 5,
}

M.LABEL = {
    waiting_input = "等待输入",
    working = "工作中",
    done = "完成",
    idle = "空闲",
    exited = "已退出",
}

M.TONE = {
    waiting_input = "warning",
    working = "accent",
    done = "success",
    idle = "muted",
    exited = "muted",
}

function M.isNull(value)
    return value == nil or value == tern.json.null
end

--- The sidebar status for an agent: Tern's live state plus our own
--- completion acknowledgement. `doneAt`/`seenAt` are millisecond stamps.
function M.status(state, doneAt, seenAt)
    if state == "exited" then
        return "exited"
    end
    if state == "waiting_input" then
        return "waiting_input"
    end
    if state == "working" then
        return "working"
    end
    if doneAt and doneAt > (seenAt or 0) then
        return "done"
    end
    return "idle"
end

function M.rank(status)
    return M.RANK[status] or M.RANK.idle
end

--- "recent" highlights a just-finished agent; "dim" and "faint" are the two
--- quiet tiers past the configured ages.
function M.tier(at, now, stale)
    local age = now - (at or now)
    local recent = tonumber(stale and stale.recentMs) or 120000
    local idle = tonumber(stale and stale.idleMs) or 3600000
    local old = tonumber(stale and stale.oldMs) or 86400000
    if age <= recent then
        return "recent"
    end
    if age <= idle then
        return "normal"
    end
    if age <= old then
        return "dim"
    end
    return "faint"
end

--- Span style for a row at `tier`: nil keeps the normal text color.
function M.textStyle(tier)
    if tier == "dim" then
        return "muted"
    end
    if tier == "faint" then
        return "dim"
    end
    return nil
end

--- Tone used for the row icon and value. Stale rows give up their accent.
function M.rowTone(status, tier)
    if tier == "dim" or tier == "faint" then
        return "muted"
    end
    return M.TONE[status]
end

function M.icon(command)
    if M.isNull(command) then
        return "terminal"
    end
    local name = tostring(command):lower()
    if name:find("omp", 1, true) then
        return "app-omp"
    end
    if name:find("claude", 1, true) then
        return "app-claude"
    end
    if name:find("codex", 1, true) then
        return "app-codex"
    end
    if name:find("hermes", 1, true) then
        return "app-hermes"
    end
    return "brain"
end

function M.basename(path)
    if type(path) ~= "string" or path == "" then
        return ""
    end
    local trimmed = path:gsub("/+$", "")
    if trimmed == "" then
        return "/"
    end
    return (trimmed:match("([^/]+)$")) or trimmed
end

--- "<worktree dir> · <branch>" is enough to tell two checkouts apart; the
--- model follows only when it adds information.
function M.worktreeLabel(cwd, repo, model, showModel)
    local label = M.basename(cwd)
    if repo and not M.isNull(repo) and not M.isNull(repo.root) then
        label = M.basename(repo.root)
        if not M.isNull(repo.branch) and repo.branch ~= "" then
            label = label .. " · " .. repo.branch
        end
    end
    if showModel and not M.isNull(model) and tostring(model) ~= "" then
        label = label .. " · " .. tostring(model)
    end
    return label
end

--- Ordered rows the block draws: groups keep their subtree count.
function M.agentRow(row)
    return row.kind == "agent"
end

return M
