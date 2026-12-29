-- Host 侧 AGY 订阅剩余用量原生 Widget（`kiku/agy-usage`）：
-- 运行在会话守护进程（单源轮询），通过 `agy usage --json` 获取配额，
-- 具备 tern.kv 持久化缓存、单飞锁、手动刷新冷却与失败指数退避，防止高频请求触发风控。
local tern = require("tern")
local configModule = require("./config")
local usage = require("./agy_usage")

local M = {}

local CLOCK_TICK_MS = 60000
local MAX_SERIES_SAMPLES = 30

local function resolveAgyBinary(configuredPath)
    if type(configuredPath) == "string" and configuredPath ~= "" then
        if configuredPath:sub(1, 1) == "/" then
            return configuredPath
        end
        return tern.plugin.dir .. "/" .. configuredPath
    end
    local home = tern.getenv("HOME")
    if type(home) == "string" and home ~= "" then
        local localBin = home .. "/.local/bin/agy"
        if tern.fs.exists(localBin) then
            return localBin
        end
    end
    return "agy"
end

function M.start()
    local config = configModule.read()
    local cfg = config.agyUsage or usage.DEFAULTS
    if not cfg.enabled then
        return
    end

    local state = {
        snapshot = nil,
        fetchedAt = nil,
        lastAttemptAt = nil,
        lastError = nil,
        inFlight = false,
        consecutiveFailures = 0,
        rateLimited = false,
        cooldownHintUntil = nil,
        intervalSec = cfg.intervalSec,
        series = {},
    }

    -- 恢复跨重载/重启的用户刷新频率偏好（若 config.json 的 intervalSec 变动则以新配置为准）
    pcall(function()
        local savedPrefs = tern.kv.get(usage.PREFS_KEY)
        state.intervalSec = usage.resolveStoredInterval(savedPrefs, cfg)
    end)

    local pollTimer = nil
    local clockTimer = nil
    local hintTimer = nil

    local function pushSample(fraction)
        if type(fraction) ~= "number" or fraction ~= fraction then
            return
        end
        table.insert(state.series, fraction)
        while #state.series > MAX_SERIES_SAMPLES do
            table.remove(state.series, 1)
        end
    end

    -- 恢复跨重载/重启持久化缓存，避免刷新插件或重启 Tern 时立刻重复打接口
    pcall(function()
        local cached = tern.kv.get(usage.CACHE_KEY)
        if type(cached) == "table" and type(cached.fetchedAt) == "number" and type(cached.payload) == "table" then
            local snapshot = usage.parsePayload(cached.payload)
            if snapshot then
                state.snapshot = snapshot
                state.fetchedAt = cached.fetchedAt
                pushSample(snapshot.minFraction)
            end
        end
    end)

    local function cancelTimer(handle)
        if handle then
            pcall(function()
                handle:cancel()
            end)
        end
        return nil
    end

    local function safeRefresh()
        pcall(function()
            tern.chrome.refresh()
        end)
    end

    local scheduleNextPoll

    local function fetchUsage(isManual)
        local nowSec = os.time()
        if isManual then
            local allowed, remainSec, reason = usage.canManualRefresh(state, nowSec, cfg)
            if not allowed then
                if reason == "cooldown" and remainSec > 0 then
                    state.cooldownHintUntil = nowSec + remainSec
                    hintTimer = cancelTimer(hintTimer)
                    hintTimer = tern.timer(math.min(remainSec, 5) * 1000, function()
                        hintTimer = nil
                        state.cooldownHintUntil = nil
                        safeRefresh()
                    end)
                    safeRefresh()
                end
                return
            end
        elseif state.inFlight then
            return
        end

        pollTimer = cancelTimer(pollTimer)
        hintTimer = cancelTimer(hintTimer)
        state.cooldownHintUntil = nil
        state.inFlight = true
        state.lastAttemptAt = nowSec
        safeRefresh()

        local binary = resolveAgyBinary(config.executables and config.executables.agy or "")
        local ok, spawnErr = pcall(function()
            tern.process.run(
                { binary, "usage", "--json" },
                { timeout_ms = cfg.timeoutMs },
                function(result)
                    state.inFlight = false
                    local completedAt = os.time()
                    if result and not result.timed_out and result.status == 0 then
                        local decodeOk, decoded = pcall(tern.json.decode, result.stdout or "")
                        if decodeOk then
                            local snapshot, parseErr = usage.parsePayload(decoded)
                            if snapshot then
                                state.snapshot = snapshot
                                state.fetchedAt = completedAt
                                state.lastError = nil
                                state.consecutiveFailures = 0
                                state.rateLimited = false
                                pushSample(snapshot.minFraction)
                                pcall(function()
                                    tern.kv.set(usage.CACHE_KEY, {
                                        fetchedAt = completedAt,
                                        payload = decoded,
                                    })
                                end)
                                scheduleNextPoll()
                                safeRefresh()
                                return
                            end
                            state.lastError = parseErr or "用量数据解析失败"
                        else
                            state.lastError = "JSON 解析失败"
                        end
                    else
                        state.lastError = usage.summarizeError(result, nil)
                    end

                    state.consecutiveFailures = (state.consecutiveFailures or 0) + 1
                    state.rateLimited = usage.isRateLimitError(state.lastError)
                    scheduleNextPoll()
                    safeRefresh()
                end
            )
        end)

        if not ok then
            state.inFlight = false
            state.lastError = "未找到 agy 命令（请确认已安装或在 config.json 配置 executables.agy）："
                .. tostring(spawnErr)
            state.consecutiveFailures = (state.consecutiveFailures or 0) + 1
            state.rateLimited = false
            scheduleNextPoll()
            safeRefresh()
        end
    end

    local function schedulePollIn(delaySec)
        pollTimer = cancelTimer(pollTimer)
        if type(delaySec) ~= "number" or delaySec ~= delaySec or delaySec <= 0 then
            return
        end
        pollTimer = tern.timer(math.floor(delaySec * 1000), function()
            pollTimer = nil
            fetchUsage(false)
        end)
    end

    scheduleNextPoll = function()
        schedulePollIn(usage.nextPollDelaySec(state, cfg))
    end

    local function applyIntervalChange(newSec)
        if state.intervalSec == newSec then
            return
        end
        state.intervalSec = newSec
        pcall(function()
            tern.kv.set(usage.PREFS_KEY, {
                intervalSec = newSec,
                baseIntervalSec = cfg.intervalSec,
            })
        end)
        if not state.inFlight then
            schedulePollIn(usage.rescheduleDelaySec(state, os.time(), cfg))
        end
        safeRefresh()
    end

    -- 仅用于推进卡片上的相对倒计时与更新时间显示，不发任何请求
    local function scheduleClockTick()
        clockTimer = cancelTimer(clockTimer)
        clockTimer = tern.timer(CLOCK_TICK_MS, function()
            clockTimer = nil
            if state.snapshot then
                safeRefresh()
            end
            scheduleClockTick()
        end)
    end

    local spec = {
        name = "AGY 用量",
        description = "Antigravity 订阅 Gemini / Claude 5h 与 7d 剩余额度（可在卡片内切换刷新频率或手动刷新）",
        icon = "provider-google-antigravity",
        styles = { "text", "ring", "bar", "graph" },
        render = function()
            return usage.buildView(state, os.time(), cfg)
        end,
    }
    local regOk = pcall(function()
        tern.chrome.widget(usage.WIDGET_ID, spec)
    end)
    if not regOk then
        spec.icon = "sparkle"
        tern.chrome.widget(usage.WIDGET_ID, spec)
    end

    tern.on("widget_action", function(ev)
        if type(ev) ~= "table" or ev.widget ~= usage.WIDGET_ID then
            return
        end
        if ev.act == "refresh" then
            fetchUsage(true)
            return
        end
        if ev.row == "interval" then
            local nextSec = usage.parseIntervalAction(ev.act)
            if nextSec ~= nil then
                applyIntervalChange(nextSec)
            end
        end
    end)

    schedulePollIn(usage.initialDelaySec(state, os.time(), cfg))
    scheduleClockTick()
end

return M
