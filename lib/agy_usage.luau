-- AGY 订阅用量纯逻辑模块：解析 `agy usage --json`、UTC 重置时间计算、
-- 防风控轮询/冷却/退避策略，以及 Tern Widget Bar 视图与卡片构造。
local M = {}

M.WIDGET_ID = "agy-usage"

M.DEFAULTS = {
    enabled = true,
    intervalSec = 300,
    manualCooldownSec = 30,
    timeoutMs = 15000,
    maxBackoffSec = 1800,
    rateLimitMinBackoffSec = 900,
}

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

local function shortGroupName(name)
    if type(name) ~= "string" or name == "" then
        return "AGY"
    end
    local lower = string.lower(name)
    if lower:find("gemini", 1, true) then
        return "Gemini"
    end
    if lower:find("claude", 1, true) or lower:find("gpt", 1, true) then
        return "Claude/GPT"
    end
    if #name > 24 then
        return name:sub(1, 24)
    end
    return name
end

local function shortWindowName(window, fallbackName)
    if window == "5h" then
        return "5h"
    end
    if window == "weekly" then
        return "周"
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
    local minFraction = 1
    local minBucket = nil
    local gemini5h = nil
    local geminiWeekly = nil
    local otherMin = nil

    for gIndex, group in ipairs(groups) do
        if type(group) == "table" and type(group.buckets) == "table" then
            local gName = shortGroupName(group.name)
            local isGemini = string.lower(tostring(group.name or "")):find("gemini", 1, true) ~= nil
            for bIndex, raw in ipairs(group.buckets) do
                if type(raw) == "table" and type(raw.remaining_fraction) == "number" then
                    local frac = clamp(raw.remaining_fraction, 0, 1)
                    local window = tostring(raw.window or "")
                    local resetTime = type(raw.reset_time) == "string" and raw.reset_time or nil
                    local entry = {
                        id = tostring(raw.id or (string.format("g%d-b%d", gIndex, bIndex))),
                        group = gName,
                        rawGroup = tostring(group.name or ""),
                        window = window,
                        windowLabel = shortWindowName(window, raw.name),
                        fraction = frac,
                        percent = M.fractionToPercent(frac),
                        resetTime = resetTime,
                        resetAt = M.parseUtcIso8601(resetTime),
                        isGemini = isGemini,
                    }
                    table.insert(buckets, entry)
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
        end
    end

    if #buckets == 0 then
        return nil, "订阅额度列表为空"
    end

    return {
        buckets = buckets,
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

-- 防风控调度：正常按 intervalSec；失败按 2x 指数退避至 maxBackoffSec；
-- 疑似限流（429/rate limit）直接跳到至少 rateLimitMinBackoffSec。
function M.nextPollDelaySec(state, cfg)
    local interval = (cfg and cfg.intervalSec) or M.DEFAULTS.intervalSec
    local maxBackoff = (cfg and cfg.maxBackoffSec) or M.DEFAULTS.maxBackoffSec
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

-- 计算启动/重载时的首次拉取延迟：若已有未过期缓存则顺延至剩余窗口，避免重载触发重复请求。
function M.initialDelaySec(state, nowSec, cfg)
    local interval = (cfg and cfg.intervalSec) or M.DEFAULTS.intervalSec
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
    local g5 = snapshot.gemini5h
    local gw = snapshot.geminiWeekly
    local other = snapshot.otherMin

    -- 若第三方模型组额度更紧张且已开始消耗，在栏位直接高亮最低项
    if other and other.fraction < 1 then
        local geminiMin = 1
        if g5 and g5.fraction < geminiMin then geminiMin = g5.fraction end
        if gw and gw.fraction < geminiMin then geminiMin = gw.fraction end
        if other.fraction < geminiMin then
            return string.format("AGY %d%% (%s)", other.percent, other.group)
        end
    end

    if g5 and gw then
        return string.format("AGY %d%% · %d%%", g5.percent, gw.percent)
    end
    return string.format("AGY %d%%", snapshot.minPercent)
end

local function formatBucketDetail(bucket, nowSec, dateFn)
    local pctText = string.format("%d%%", bucket.percent)
    if type(bucket.resetAt) == "number" then
        local remain = bucket.resetAt - nowSec
        local dur = M.formatDuration(remain)
        local clock = M.formatLocalClock(bucket.resetAt, nowSec, dateFn)
        if remain <= 0 then
            return string.format("%s · %s", pctText, dur)
        end
        return string.format("%s · %s后重置 (%s)", pctText, dur, clock)
    end
    if bucket.percent >= 100 then
        return pctText .. " · 满额"
    end
    return pctText
end

function M.buildView(state, nowSec, cfg, dateFn)
    local snapshot = state and state.snapshot or nil
    local inFlight = state and state.inFlight == true
    local lastError = state and state.lastError or nil
    local fetchedAt = state and state.fetchedAt or nil
    local intervalSec = (cfg and cfg.intervalSec) or M.DEFAULTS.intervalSec
    local intervalMin = math.max(1, math.floor(intervalSec / 60 + 0.5))

    local card = {}

    if snapshot and type(snapshot.buckets) == "table" then
        for _, bucket in ipairs(snapshot.buckets) do
            table.insert(card, {
                id = bucket.id,
                label = string.format("%s · %s", bucket.group, bucket.windowLabel),
                text = formatBucketDetail(bucket, nowSec, dateFn),
                tone = M.cardToneForFraction(bucket.fraction),
            })
        end
    elseif inFlight then
        table.insert(card, {
            id = "loading",
            label = "状态",
            text = "正在获取 AGY 订阅剩余用量…",
            tone = "muted",
        })
    elseif not lastError then
        table.insert(card, {
            id = "empty",
            label = "状态",
            text = "等待首次拉取订阅用量",
            tone = "muted",
        })
    end

    if lastError and lastError ~= "" then
        local prefix = snapshot and "上次刷新失败（当前展示缓存）：" or "获取失败："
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
        statusText = string.format("防风控冷却中（%ds 后可再刷）", remain)
    elseif state and (state.consecutiveFailures or 0) > 0 then
        local nextMin = math.max(1, math.floor(M.nextPollDelaySec(state, cfg) / 60 + 0.5))
        statusText = string.format("退避保护中（约 %d 分钟后重试）", nextMin)
    elseif type(fetchedAt) == "number" then
        local clock = M.formatLocalClock(fetchedAt, nowSec, dateFn)
        statusText = string.format("更新于 %s（%s · 每 %d 分钟）", clock, M.formatAge(nowSec - fetchedAt), intervalMin)
    else
        statusText = string.format("每 %d 分钟自动刷新", intervalMin)
    end

    local refreshLabel = "刷新"
    if inFlight then
        refreshLabel = "刷新中"
    end
    table.insert(card, {
        id = "meta",
        label = "AGY 订阅",
        text = statusText,
        tone = "muted",
        actions = {
            { id = "refresh", label = refreshLabel },
        },
    })

    local text
    local tone = nil
    local value = nil
    if snapshot then
        text = buildBarText(snapshot)
        value = snapshot.minFraction
        tone = M.toneForFraction(snapshot.minFraction)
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
        card = card,
    }
end

return M
