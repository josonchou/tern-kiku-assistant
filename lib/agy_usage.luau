-- AGY 订阅用量纯逻辑模块：解析 `agy usage --json`、UTC 重置时间计算、
-- 防风控轮询/冷却/退避策略，以及 Tern Widget Bar 视图与卡片构造。
local M = {}

M.WIDGET_ID = "agy-usage"
M.CACHE_KEY = "agy_usage_cache"
M.PREFS_KEY = "agy_usage_prefs"

M.INTERVAL_PRESETS = {
    { id = "300", label = "5m", sec = 300 },
    { id = "600", label = "10m", sec = 600 },
    { id = "900", label = "15m", sec = 900 },
    { id = "1800", label = "30m", sec = 1800 },
    { id = "3600", label = "1h", sec = 3600 },
    { id = "0", label = "手动", sec = 0 },
}

M.DEFAULTS = {
    enabled = true,
    intervalSec = 300,
    manualCooldownSec = 30,
    timeoutMs = 15000,
    maxBackoffSec = 1800,
    rateLimitMinBackoffSec = 900,
}

local function isValidIntervalSec(value)
    return type(value) == "number" and value == value and (value == 0 or (value >= 60 and value <= 86400))
end

function M.parseIntervalAction(actionId)
    if type(actionId) ~= "string" then
        return nil
    end
    for _, preset in ipairs(M.INTERVAL_PRESETS) do
        if preset.id == actionId then
            return preset.sec
        end
    end
    return nil
end

function M.effectiveIntervalSec(state, cfg)
    if state and isValidIntervalSec(state.intervalSec) then
        return state.intervalSec
    end
    if cfg and isValidIntervalSec(cfg.intervalSec) then
        return cfg.intervalSec
    end
    return M.DEFAULTS.intervalSec
end

-- 从持久化偏好恢复刷新频率；若用户在 config.json 改动了基础 intervalSec，则让新配置生效。
function M.resolveStoredInterval(saved, cfg)
    local configInterval = (cfg and isValidIntervalSec(cfg.intervalSec)) and cfg.intervalSec or M.DEFAULTS.intervalSec
    if type(saved) == "table" and isValidIntervalSec(saved.intervalSec) then
        if saved.baseIntervalSec == nil or saved.baseIntervalSec == configInterval then
            return saved.intervalSec
        end
    end
    return configInterval
end

function M.formatInterval(intervalSec)
    if type(intervalSec) ~= "number" or intervalSec ~= intervalSec or intervalSec <= 0 then
        return "手动"
    end
    if intervalSec % 3600 == 0 then
        return string.format("%dh", math.floor(intervalSec / 3600))
    end
    local totalMinutes = math.max(1, math.floor(intervalSec / 60 + 0.5))
    if totalMinutes >= 60 then
        local hours = math.floor(totalMinutes / 60)
        local minutes = totalMinutes % 60
        if minutes > 0 then
            return string.format("%dh %dm", hours, minutes)
        end
        return string.format("%dh", hours)
    end
    return string.format("%dm", totalMinutes)
end

local function clamp(value, lo, hi)
    if value < lo then return lo end
    if value > hi then return hi end
    return value
end

-- Howard Hinnant days-from-civil 算法：将 UTC 日期转成 Unix 纪元天数。
-- Tern Luau 的 os.time(table) 按本地时区解析，故 Z 时间戳必须独立计算 UTC 秒数。
local function daysFromCivil(year, month, day)
    local y = year
    if month <= 2 then
        y = y - 1
    end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local mAdj = month
    if month > 2 then
        mAdj = month - 3
    else
        mAdj = month + 9
    end
    local doy = math.floor((153 * mAdj + 2) / 5) + day - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

function M.parseUtcIso8601(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    local y, mo, d, h, mi, s = text:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)T(%d%d):(%d%d):(%d%d)")
    if not y then
        return nil
    end
    local year = tonumber(y)
    local month = tonumber(mo)
    local day = tonumber(d)
    local hour = tonumber(h)
    local minute = tonumber(mi)
    local second = tonumber(s)
    if not year or not month or not day or not hour or not minute or not second then
        return nil
    end
    if month < 1 or month > 12 or day < 1 or day > 31 or hour > 23 or minute > 59 or second > 60 then
        return nil
    end
    -- 支持 Z 或 ±HH:MM 偏移
    local tzOffsetSec = 0
    local tail = text:sub(20)
    if tail:sub(1, 1) == "." then
        tail = tail:gsub("^%.%d+", "")
    end
    if tail == "Z" or tail == "z" or tail == "" then
        tzOffsetSec = 0
    else
        local sign, tzH, tzM = tail:match("^([%+%-])(%d%d):?(%d%d)$")
        if not sign then
            return nil
        end
        local offset = (tonumber(tzH) or 0) * 3600 + (tonumber(tzM) or 0) * 60
        if sign == "+" then
            tzOffsetSec = offset
        else
            tzOffsetSec = -offset
        end
    end
    local days = daysFromCivil(year, month, day)
    return days * 86400 + hour * 3600 + minute * 60 + second - tzOffsetSec
end

-- 根据分组描述中的实际模型优先归类，避免后端旧池名（如 "Claude and GPT models"）
-- 在当前账号并无 GPT 模型时误导展示；仅当 description 实际列出 GPT 时才展示 Claude/GPT。
local function classifyGroup(name, description)
    local rawName = type(name) == "string" and name or ""
    local nameLower = string.lower(rawName)
    local descLower = type(description) == "string" and string.lower(description) or ""

    local descHasGemini = descLower:find("gemini", 1, true) ~= nil
    local descHasClaude = descLower:find("claude", 1, true) ~= nil
    local descHasGpt = descLower:find("gpt", 1, true) ~= nil
    local descHasKnownModel = descHasGemini or descHasClaude or descHasGpt

    if descHasKnownModel then
        if descHasGemini and not descHasClaude and not descHasGpt then
            return "gemini", "Gemini", "G"
        end
        if descHasClaude and descHasGpt then
            return "claude", "Claude/GPT", "C"
        end
        if descHasClaude then
            return "claude", "Claude", "C"
        end
        if descHasGpt then
            return "gpt", "GPT", "GPT"
        end
    end

    if nameLower:find("gemini", 1, true) then
        return "gemini", "Gemini", "G"
    end
    if nameLower:find("claude", 1, true) then
        return "claude", "Claude", "C"
    end
    if nameLower:find("gpt", 1, true) then
        return "gpt", "GPT", "GPT"
    end
    if rawName == "" then
        return "other", "AGY", "A"
    end
    local trimmed = rawName
    if #trimmed > 24 then
        trimmed = trimmed:sub(1, 24)
    end
    return "other", trimmed, trimmed:sub(1, 1)
end

local function windowRank(window)
    if window == "5h" then
        return 1
    end
    if window == "weekly" then
        return 2
    end
    return 3
end

local function shortWindowName(window, fallbackName)
    if window == "5h" then
        return "5h"
    end
    if window == "weekly" then
        return "7d"
    end
    if type(window) == "string" and window ~= "" then
        return window
    end
    if type(fallbackName) == "string" and fallbackName ~= "" then
        return fallbackName
    end
    return "额度"
end

function M.fractionToPercent(fraction)
    if type(fraction) ~= "number" or fraction ~= fraction then
        return 0
    end
    return math.floor(clamp(fraction, 0, 1) * 100 + 0.5)
end

function M.formatDuration(seconds)
    if type(seconds) ~= "number" or seconds ~= seconds then
        return ""
    end
    if seconds <= 0 then
        return "即将重置"
    end
    if seconds < 60 then
        return "<1m"
    end
    local totalMinutes = math.floor((seconds + 30) / 60)
    local days = math.floor(totalMinutes / 1440)
    local hours = math.floor((totalMinutes % 1440) / 60)
    local minutes = totalMinutes % 60
    if days > 0 then
        if hours > 0 then
            return string.format("%dd %dh", days, hours)
        end
        return string.format("%dd", days)
    end
    if hours > 0 then
        if minutes > 0 then
            return string.format("%dh %dm", hours, minutes)
        end
        return string.format("%dh", hours)
    end
    return string.format("%dm", minutes)
end

function M.formatLocalClock(unixSec, nowSec, dateFn)
    local formatter = dateFn or os.date
    if type(unixSec) ~= "number" or unixSec ~= unixSec then
        return ""
    end
    if type(nowSec) == "number" and formatter("%Y-%m-%d", unixSec) == formatter("%Y-%m-%d", nowSec) then
        return tostring(formatter("%H:%M", unixSec))
    end
    return tostring(formatter("%m-%d %H:%M", unixSec))
end

function M.formatAge(ageSec)
    if type(ageSec) ~= "number" or ageSec < 0 then
        return "刚刚"
    end
    if ageSec < 60 then
        return "刚刚"
    end
    if ageSec < 3600 then
        return string.format("%d 分钟前", math.floor(ageSec / 60))
    end
    return string.format("%d 小时前", math.floor(ageSec / 3600))
end

function M.isRateLimitError(message)
    if type(message) ~= "string" or message == "" then
        return false
    end
    local lower = string.lower(message)
    if lower:find("429", 1, true) then return true end
    if lower:find("too many requests", 1, true) then return true end
    if lower:find("rate limit", 1, true) then return true end
    if lower:find("resource_exhausted", 1, true) then return true end
    if lower:find("resource exhausted", 1, true) then return true end
    return false
end

function M.toneForFraction(fraction)
    if type(fraction) ~= "number" or fraction ~= fraction then
        return nil
    end
    if fraction <= 0.10 then
        return "error"
    end
    if fraction <= 0.25 then
        return "warn"
    end
    return nil
end

function M.cardToneForFraction(fraction)
    local base = M.toneForFraction(fraction)
    if base then
        return base
    end
    if type(fraction) == "number" and fraction >= 0.995 then
        return "ok"
    end
    return nil
end

-- 解析 `agy usage --json` 输出，返回 snapshot, errMessage
function M.parsePayload(decoded)
    if type(decoded) ~= "table" then
        return nil, "返回内容不是有效 JSON 对象"
    end
    if decoded.status and decoded.status ~= "SUCCESS" then
        local detail = decoded.error or decoded.message or decoded.response or decoded.status
        return nil, "查询失败：" .. tostring(detail)
    end
    local command = decoded.command
    local data = type(command) == "table" and command.data or nil
    local groups = type(data) == "table" and data.groups or nil
    if type(groups) ~= "table" or #groups == 0 then
        return nil, "未返回订阅额度分组"
    end

    local buckets = {}
    local parsedGroups = {}
    local groupsByKey = {}
    local minFraction = 1
    local minBucket = nil
    local gemini5h = nil
    local geminiWeekly = nil
    local otherMin = nil

    for gIndex, group in ipairs(groups) do
        if type(group) == "table" and type(group.buckets) == "table" then
            local gKey, gName, gPrefix = classifyGroup(group.name, group.description)
            local isGemini = gKey == "gemini"
            local groupBuckets = {}
            local groupMinFraction = 1
            local groupMinBucket = nil
            local group5h = nil
            local groupWeekly = nil

            for bIndex, raw in ipairs(group.buckets) do
                if type(raw) == "table" and type(raw.remaining_fraction) == "number" then
                    local frac = clamp(raw.remaining_fraction, 0, 1)
                    local window = tostring(raw.window or "")
                    local resetTime = type(raw.reset_time) == "string" and raw.reset_time or nil
                    local entry = {
                        id = tostring(raw.id or (string.format("g%d-b%d", gIndex, bIndex))),
                        groupKey = gKey,
                        group = gName,
                        rawGroup = tostring(group.name or ""),
                        window = window,
                        windowLabel = shortWindowName(window, raw.name),
                        fraction = frac,
                        percent = M.fractionToPercent(frac),
                        resetTime = resetTime,
                        resetAt = M.parseUtcIso8601(resetTime),
                        isGemini = isGemini,
                        _order = bIndex,
                    }
                    table.insert(groupBuckets, entry)
                    if frac < groupMinFraction or groupMinBucket == nil then
                        groupMinFraction = frac
                        groupMinBucket = entry
                    end
                    if window == "5h" then
                        group5h = entry
                    elseif window == "weekly" then
                        groupWeekly = entry
                    end
                    if frac < minFraction or minBucket == nil then
                        minFraction = frac
                        minBucket = entry
                    end
                    if isGemini then
                        if window == "5h" then
                            gemini5h = entry
                        elseif window == "weekly" then
                            geminiWeekly = entry
                        end
                    else
                        if otherMin == nil or frac < otherMin.fraction then
                            otherMin = entry
                        end
                    end
                end
            end

            if #groupBuckets > 0 then
                table.sort(groupBuckets, function(a, b)
                    local ra = windowRank(a.window)
                    local rb = windowRank(b.window)
                    if ra ~= rb then
                        return ra < rb
                    end
                    return a._order < b._order
                end)
                for _, entry in ipairs(groupBuckets) do
                    entry._order = nil
                    table.insert(buckets, entry)
                end

                local groupSummary = {
                    key = gKey,
                    name = gName,
                    rawName = tostring(group.name or ""),
                    description = type(group.description) == "string" and group.description or "",
                    barPrefix = gPrefix,
                    buckets = groupBuckets,
                    bucket5h = group5h,
                    bucketWeekly = groupWeekly,
                    minFraction = groupMinFraction,
                    minPercent = M.fractionToPercent(groupMinFraction),
                    minBucketId = groupMinBucket and groupMinBucket.id or nil,
                }
                table.insert(parsedGroups, groupSummary)
                if groupsByKey[gKey] == nil then
                    groupsByKey[gKey] = groupSummary
                end
            end
        end
    end

    if #buckets == 0 then
        return nil, "订阅额度列表为空"
    end

    return {
        buckets = buckets,
        groups = parsedGroups,
        groupsByKey = groupsByKey,
        minFraction = minFraction,
        minPercent = M.fractionToPercent(minFraction),
        minBucketId = minBucket and minBucket.id or nil,
        gemini5h = gemini5h,
        geminiWeekly = geminiWeekly,
        otherMin = otherMin,
    }, nil
end

function M.summarizeError(result, decodeErr)
    if decodeErr then
        return decodeErr
    end
    if type(result) ~= "table" then
        return "agy 进程调用失败"
    end
    if result.timed_out then
        return "agy usage 超时"
    end
    local raw = (result.stderr or "") ~= "" and result.stderr or (result.stdout or "")
    local firstLine = ""
    for line in tostring(raw):gmatch("[^\r\n]+") do
        local trimmed = line:gsub("^%s+", ""):gsub("%s+$", "")
        if trimmed ~= "" then
            firstLine = trimmed
            break
        end
    end
    if firstLine ~= "" then
        if #firstLine > 120 then
            firstLine = firstLine:sub(1, 117) .. "..."
        end
        return firstLine
    end
    return string.format("agy 退出码 %s", tostring(result.status))
end

-- 防风控调度：正常按有效 intervalSec（0 表示仅手动，返回 nil）；
-- 失败按 2x 指数退避至 max(maxBackoffSec, intervalSec)；
-- 疑似限流（429/rate limit）直接跳到至少 rateLimitMinBackoffSec。
function M.nextPollDelaySec(state, cfg)
    local interval = M.effectiveIntervalSec(state, cfg)
    if interval <= 0 then
        return nil
    end
    local maxBackoff = (cfg and cfg.maxBackoffSec) or M.DEFAULTS.maxBackoffSec
    if maxBackoff < interval then
        maxBackoff = math.min(86400, interval)
    end
    local rateLimitFloor = (cfg and cfg.rateLimitMinBackoffSec) or M.DEFAULTS.rateLimitMinBackoffSec

    local failures = (state and state.consecutiveFailures) or 0
    if failures <= 0 then
        return interval
    end
    local exponent = math.min(failures, 4)
    local delay = interval * (2 ^ exponent)
    if state and state.rateLimited and delay < rateLimitFloor then
        delay = rateLimitFloor
    end
    if delay > maxBackoff then
        delay = maxBackoff
    end
    return delay
end

-- 计算启动/重载时的首次拉取延迟：
-- 手动模式返回 nil；若已有未过期缓存则顺延至剩余窗口，避免重载触发重复请求。
function M.initialDelaySec(state, nowSec, cfg)
    local interval = M.effectiveIntervalSec(state, cfg)
    if interval <= 0 then
        return nil
    end
    if state and state.snapshot and type(state.fetchedAt) == "number" then
        local elapsed = nowSec - state.fetchedAt
        if elapsed >= 0 and elapsed < interval then
            local remaining = math.ceil(interval - elapsed)
            if remaining < 5 then
                return 5
            end
            return remaining
        end
    end
    return 1.5
end

-- 切换刷新频率后的重新调度延迟：
-- 切至手动返回 nil；未到新间隔则顺延至剩余窗口，已过期则留出短暂防抖，防止连点档位触发多次请求。
function M.rescheduleDelaySec(state, nowSec, cfg)
    local interval = M.effectiveIntervalSec(state, cfg)
    if interval <= 0 then
        return nil
    end
    if state and (state.consecutiveFailures or 0) > 0 then
        return M.nextPollDelaySec(state, cfg)
    end
    local lastTime = state and (state.lastAttemptAt or state.fetchedAt) or nil
    if type(lastTime) == "number" then
        local elapsed = nowSec - lastTime
        if elapsed >= 0 and elapsed < interval then
            local remaining = math.ceil(interval - elapsed)
            if remaining < 5 then
                return 5
            end
            return remaining
        end
    end
    local cooldown = (cfg and cfg.manualCooldownSec) or M.DEFAULTS.manualCooldownSec
    if type(lastTime) == "number" then
        local elapsed = nowSec - lastTime
        if elapsed >= 0 and elapsed < cooldown then
            return math.max(5, math.ceil(cooldown - elapsed))
        end
    end
    return 5
end

-- 手动刷新冷却判断：返回 allowed, remainSec
function M.canManualRefresh(state, nowSec, cfg)
    if state and state.inFlight then
        return false, 0, "in_flight"
    end
    local cooldown = (cfg and cfg.manualCooldownSec) or M.DEFAULTS.manualCooldownSec
    local lastAttempt = state and (state.lastAttemptAt or state.fetchedAt) or nil
    if type(lastAttempt) == "number" then
        local elapsed = nowSec - lastAttempt
        if elapsed >= 0 and elapsed < cooldown then
            return false, math.ceil(cooldown - elapsed), "cooldown"
        end
    end
    return true, 0, nil
end

local function buildBarText(snapshot)
    if not snapshot then
        return "AGY …"
    end
    local groups = snapshot.groups
    if type(groups) == "table" and #groups >= 1 then
        local parts = {}
        for _, group in ipairs(groups) do
            if group.bucket5h and group.bucketWeekly then
                table.insert(parts, string.format("%s %d%% %d%%", group.name, group.bucket5h.percent, group.bucketWeekly.percent))
            else
                table.insert(parts, string.format("%s %d%%", group.name, group.minPercent))
            end
        end
        return table.concat(parts, "   ")
    end
    return string.format("AGY %d%%", snapshot.minPercent)
end

local function formatBucketReset(bucket, nowSec, dateFn)
    if type(bucket.resetAt) == "number" then
        local remain = bucket.resetAt - nowSec
        local dur = M.formatDuration(remain)
        if remain <= 0 then
            return dur
        end
        local clock = M.formatLocalClock(bucket.resetAt, nowSec, dateFn)
        return string.format("%s 后 (%s)", dur, clock)
    end
    if bucket.percent >= 100 then
        return "满额"
    end
    return ""
end

local function formatBucketLabel(bucket, nowSec, dateFn)
    local resetText = formatBucketReset(bucket, nowSec, dateFn)
    if resetText ~= "" then
        return string.format("%s   %s", bucket.windowLabel, resetText)
    end
    return bucket.windowLabel
end

local function appendErrorAndMetaRows(card, hasSnapshot, state, nowSec, cfg, dateFn)
    local inFlight = state and state.inFlight == true
    local lastError = state and state.lastError or nil
    local fetchedAt = state and state.fetchedAt or nil
    local intervalSec = M.effectiveIntervalSec(state, cfg)
    local intervalText = M.formatInterval(intervalSec)

    if lastError and lastError ~= "" then
        local prefix = hasSnapshot and "上次刷新失败（展示缓存）：" or "获取失败："
        local errText = prefix .. lastError
        if #errText > 196 then
            errText = errText:sub(1, 193) .. "..."
        end
        table.insert(card, {
            id = "error",
            label = "异常",
            text = errText,
            tone = "error",
        })
    end

    local statusText
    if inFlight then
        statusText = "正在刷新…"
    elseif state and state.cooldownHintUntil and nowSec < state.cooldownHintUntil then
        local remain = math.max(1, math.ceil(state.cooldownHintUntil - nowSec))
        statusText = string.format("冷却中（%ds 后可刷新）", remain)
    elseif intervalSec > 0 and state and (state.consecutiveFailures or 0) > 0 then
        local nextDelay = M.nextPollDelaySec(state, cfg) or intervalSec
        statusText = string.format("退避中（约 %s 后重试）", M.formatInterval(nextDelay))
    elseif type(fetchedAt) == "number" then
        local clock = M.formatLocalClock(fetchedAt, nowSec, dateFn)
        if intervalSec <= 0 then
            statusText = string.format("%s · %s · 手动", clock, M.formatAge(nowSec - fetchedAt))
        else
            statusText = string.format("%s · %s · 每 %s", clock, M.formatAge(nowSec - fetchedAt), intervalText)
        end
    elseif intervalSec <= 0 then
        statusText = "仅手动刷新"
    else
        statusText = string.format("每 %s 自动刷新", intervalText)
    end

    local refreshLabel = "刷新"
    if inFlight then
        refreshLabel = "刷新中"
    end
    table.insert(card, {
        id = "meta",
        label = "同步",
        text = statusText,
        tone = "muted",
        actions = {
            { id = "refresh", label = refreshLabel },
        },
    })

    local intervalActions = {}
    for _, preset in ipairs(M.INTERVAL_PRESETS) do
        table.insert(intervalActions, {
            id = preset.id,
            label = preset.label,
            selected = preset.sec == intervalSec,
        })
    end
    table.insert(card, {
        id = "interval",
        label = "频率",
        tabs = true,
        actions = intervalActions,
    })
end

local function extractModelSummary(description)
    if type(description) ~= "string" or description == "" then
        return ""
    end
    local body = description:gsub("^[Mm]odels%s+within%s+this%s+group:%s*", "")
    local items = {}
    for part in body:gmatch("[^,]+") do
        local trimmed = part:gsub("^%s+", ""):gsub("%s+$", "")
        if trimmed ~= "" then
            table.insert(items, trimmed)
            if #items >= 3 then
                break
            end
        end
    end
    return table.concat(items, " · ")
end

local function meterColorFor(fraction, groupKey)
    if type(fraction) == "number" and fraction <= 0.10 then
        return "var(--bad)"
    end
    if type(fraction) == "number" and fraction <= 0.25 then
        return "var(--warn)"
    end
    if groupKey == "gemini" then
        return "#58a6ff"
    end
    if groupKey == "claude" then
        return "#e08460"
    end
    return "var(--t2)"
end

local GEMINI_ICON_URI = "data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%3E%3Cpath%20d='M20.616%2010.835a14.147%2014.147%200%2001-4.45-3.001%2014.111%2014.111%200%2001-3.678-6.452.503.503%200%2000-.975%200%2014.134%2014.134%200%2001-3.679%206.452%2014.155%2014.155%200%2001-4.45%203.001c-.65.28-1.318.505-2.002.678a.502.502%200%20000%20.975c.684.172%201.35.397%202.002.677a14.147%2014.147%200%20014.45%203.001%2014.112%2014.112%200%20013.679%206.453.502.502%200%2000.975%200c.172-.685.397-1.351.677-2.003a14.145%2014.145%200%20013.001-4.45%2014.113%2014.113%200%20016.453-3.678.503.503%200%20000-.975%2013.245%2013.245%200%2001-2.003-.678z'%20fill='%2358a6ff'/%3E%3C/svg%3E"

local CLAUDE_ICON_URI = "data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20viewBox='0%200%2024%2024'%3E%3Cpath%20d='M4.709%2015.955l4.72-2.647.08-.23-.08-.128H9.2l-.79-.048-2.698-.073-2.339-.097-2.266-.122-.571-.121L0%2011.784l.055-.352.48-.321.686.06%201.52.103%202.278.158%201.652.097%202.449.255h.389l.055-.157-.134-.098-.103-.097-2.358-1.596-2.552-1.688-1.336-.972-.724-.491-.364-.462-.158-1.008.656-.722.881.06.225.061.893.686%201.908%201.476%202.491%201.833.365.304.145-.103.019-.073-.164-.274-1.355-2.446-1.446-2.49-.644-1.032-.17-.619a2.97%202.97%200%2001-.104-.729L6.283.134%206.696%200l.996.134.42.364.62%201.414%201.002%202.229%201.555%203.03.456.898.243.832.091.255h.158V9.01l.128-1.706.237-2.095.23-2.695.08-.76.376-.91.747-.492.584.28.48.685-.067.444-.286%201.851-.559%202.903-.364%201.942h.212l.243-.242.985-1.306%201.652-2.064.73-.82.85-.904.547-.431h1.033l.76%201.129-.34%201.166-1.064%201.347-.881%201.142-1.264%201.7-.79%201.36.073.11.188-.02%202.856-.606%201.543-.28%201.841-.315.833.388.091.395-.328.807-1.969.486-2.309.462-3.439.813-.042.03.049.061%201.549.146.662.036h1.622l3.02.225.79.522.474.638-.079.485-1.215.62-1.64-.389-3.829-.91-1.312-.329h-.182v.11l1.093%201.068%202.006%201.81%202.509%202.33.127.578-.322.455-.34-.049-2.205-1.657-.851-.747-1.926-1.62h-.128v.17l.444.649%202.345%203.521.122%201.08-.17.353-.608.213-.668-.122-1.374-1.925-1.415-2.167-1.143-1.943-.14.08-.674%207.254-.316.37-.729.28-.607-.461-.322-.747.322-1.476.389-1.924.315-1.53.286-1.9.17-.632-.012-.042-.14.018-1.434%201.967-2.18%202.945-1.726%201.845-.414.164-.717-.37.067-.662.401-.589%202.388-3.036%201.44-1.882.93-1.086-.006-.158h-.055L4.132%2018.56l-1.13.146-.487-.456.061-.746.231-.243%201.908-1.312-.006.006z'%20fill='%23e08460'%20fill-rule='nonzero'/%3E%3C/svg%3E"

local function groupIconDataUri(groupKey)
    if groupKey == "gemini" then
        return GEMINI_ICON_URI
    end
    if groupKey == "claude" then
        return CLAUDE_ICON_URI
    end
    return nil
end

-- 为原生 tern.chrome.widget（kiku/agy-usage）生成运行时 CSS：
-- 1) 胶囊底部 2px 双段底轨（Gemini 蓝 / Claude 橙，告警自动切黄/红）；
-- 2) 悬停卡片每个模型组标题行（含品牌 SVG 图标）与每条用量行下方的 4px 彩色进度条。
function M.buildDynamicCss(snapshot)
    if not snapshot or type(snapshot.groups) ~= "table" or #snapshot.groups == 0 then
        return ""
    end

    local rules = {}
    local groups = snapshot.groups
    if #groups >= 2 then
        local g1 = groups[1]
        local g2 = groups[2]
        local c1 = meterColorFor(g1.minFraction, g1.key)
        local c2 = meterColorFor(g2.minFraction, g2.key)
        local stop1 = string.format("%.1f%%", (g1.minPercent / 100) * 48.0)
        local stop2 = string.format("%.1f%%", 52.0 + (g2.minPercent / 100) * 48.0)
        table.insert(rules, string.format(
            '#widgetbar .wg[data-widget="kiku/agy-usage"]::after {\n'
                .. '    background: linear-gradient(90deg, %s 0%%, %s %s, var(--l2) %s, var(--l2) 48%%, transparent 48%%, transparent 52%%, %s 52%%, %s %s, var(--l2) %s, var(--l2) 100%%);\n'
                .. '}',
            c1, c1, stop1, stop1, c2, c2, stop2, stop2
        ))
    else
        local only = groups[1]
        local c1 = meterColorFor(only.minFraction, only.key)
        local stop1 = string.format("%d%%", only.minPercent)
        table.insert(rules, string.format(
            '#widgetbar .wg[data-widget="kiku/agy-usage"]::after {\n'
                .. '    background: linear-gradient(90deg, %s 0%%, %s %s, var(--l2) %s, var(--l2) 100%%);\n'
                .. '}',
            c1, c1, stop1, stop1
        ))
    end

    local rowIndex = 0
    for gIdx, group in ipairs(groups) do
        rowIndex += 1
        local hdrExtra = ""
        if gIdx > 1 then
            hdrExtra = "    margin-top: 8px;\n    padding-top: 9px;\n    border-top: 1px solid var(--l1);\n"
        end
        local iconUri = groupIconDataUri(group.key)
        local iconRule = ""
        if iconUri then
            iconRule = string.format(
                '\n.wgc[data-widget="kiku/agy-usage"] .wgc-plugin-row:nth-of-type(%d) .wgc-k::before {\n'
                    .. '    content: "";\n'
                    .. '    display: inline-block;\n'
                    .. '    flex: none;\n'
                    .. '    width: 12px;\n'
                    .. '    height: 12px;\n'
                    .. '    background-image: url("%s");\n'
                    .. '    background-size: contain;\n'
                    .. '    background-repeat: no-repeat;\n'
                    .. '}',
                rowIndex, iconUri
            )
        end
        table.insert(rules, string.format(
            '.wgc[data-widget="kiku/agy-usage"] .wgc-plugin-row:nth-of-type(%d) {\n'
                .. '%s'
                .. '    min-height: 20px;\n'
                .. '    line-height: 20px;\n'
                .. '    margin-bottom: 3px;\n'
                .. '}\n'
                .. '.wgc[data-widget="kiku/agy-usage"] .wgc-plugin-row:nth-of-type(%d) .wgc-k {\n'
                .. '    display: inline-flex;\n'
                .. '    align-items: center;\n'
                .. '    gap: 6px;\n'
                .. '    flex: none;\n'
                .. '    max-width: none;\n'
                .. '    color: var(--t1);\n'
                .. '    font-weight: 600;\n'
                .. '    font-size: 12px;\n'
                .. '}\n'
                .. '.wgc[data-widget="kiku/agy-usage"] .wgc-plugin-row:nth-of-type(%d) .wgc-plugin-v {\n'
                .. '    color: var(--t4);\n'
                .. '    font-size: 10.5px;\n'
                .. '}%s',
            rowIndex, hdrExtra, rowIndex, rowIndex, iconRule
        ))

        for _, bucket in ipairs(group.buckets or {}) do
            rowIndex += 1
            local bc = meterColorFor(bucket.fraction, group.key)
            local pct = string.format("%d%%", bucket.percent)
            table.insert(rules, string.format(
                '.wgc[data-widget="kiku/agy-usage"] .wgc-plugin-row:nth-of-type(%d) {\n'
                    .. '    position: relative;\n'
                    .. '    padding: 1px 0 11px;\n'
                    .. '    margin-bottom: 3px;\n'
                    .. '}\n'
                    .. '.wgc[data-widget="kiku/agy-usage"] .wgc-plugin-row:nth-of-type(%d) .wgc-k {\n'
                    .. '    flex: 1 1 auto;\n'
                    .. '    max-width: none;\n'
                    .. '    color: var(--t3);\n'
                    .. '    font-size: 11px;\n'
                    .. '    font-variant-numeric: tabular-nums;\n'
                    .. '    white-space: pre;\n'
                    .. '}\n'
                    .. '.wgc[data-widget="kiku/agy-usage"] .wgc-plugin-row:nth-of-type(%d) .wgc-plugin-v {\n'
                    .. '    flex: none;\n'
                    .. '    min-width: 36px;\n'
                    .. '    font-size: 12px;\n'
                    .. '    font-weight: 600;\n'
                    .. '}\n'
                    .. '.wgc[data-widget="kiku/agy-usage"] .wgc-plugin-row:nth-of-type(%d)::after {\n'
                    .. '    content: "";\n'
                    .. '    position: absolute;\n'
                    .. '    left: 0;\n'
                    .. '    right: 0;\n'
                    .. '    bottom: 2px;\n'
                    .. '    height: 4px;\n'
                    .. '    border-radius: 999px;\n'
                    .. '    background: linear-gradient(90deg, %s 0%%, %s %s, var(--fill-3) %s, var(--fill-3) 100%%);\n'
                    .. '}',
                rowIndex, rowIndex, rowIndex, rowIndex, bc, bc, pct, pct
            ))
        end
    end

    return table.concat(rules, "\n")
end

function M.buildView(state, nowSec, cfg, dateFn)
    local snapshot = state and state.snapshot or nil
    local inFlight = state and state.inFlight == true
    local lastError = state and state.lastError or nil

    local card = {}

    if snapshot and type(snapshot.groups) == "table" and #snapshot.groups > 0 then
        for _, group in ipairs(snapshot.groups) do
            local modelsText = extractModelSummary(group.description)
            if modelsText == "" then
                modelsText = "剩余额度"
            end
            table.insert(card, {
                id = "hdr-" .. tostring(group.key),
                label = group.name,
                text = modelsText,
                tone = "muted",
            })
            for _, bucket in ipairs(group.buckets or {}) do
                table.insert(card, {
                    id = bucket.id,
                    label = formatBucketLabel(bucket, nowSec, dateFn),
                    text = string.format("%d%%", bucket.percent),
                    tone = M.cardToneForFraction(bucket.fraction),
                })
            end
        end
    elseif inFlight then
        table.insert(card, {
            id = "loading",
            label = "状态",
            text = "正在获取 AGY 订阅剩余用量…",
            tone = "muted",
        })
    elseif not lastError then
        local emptyText = M.effectiveIntervalSec(state, cfg) <= 0
            and "当前为手动刷新模式，点击下方「刷新」获取用量"
            or "等待首次拉取订阅用量"
        table.insert(card, {
            id = "empty",
            label = "状态",
            text = emptyText,
            tone = "muted",
        })
    end

    appendErrorAndMetaRows(card, snapshot ~= nil, state, nowSec, cfg, dateFn)

    local text
    local tone = nil
    local value = nil
    local series = nil
    if snapshot then
        text = buildBarText(snapshot)
        value = snapshot.minFraction
        tone = M.toneForFraction(snapshot.minFraction)
        if state and type(state.series) == "table" and #state.series > 0 then
            series = state.series
        end
    elseif lastError then
        text = "AGY !"
        tone = "error"
    else
        text = "AGY …"
        tone = "muted"
    end

    return {
        text = text,
        tone = tone,
        value = value,
        series = series,
        card = card,
    }
end

return M
