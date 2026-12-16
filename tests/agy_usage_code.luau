return function(usage, eq)
    -- 1. UTC ISO 8601 解析验证（含闰年与时区偏移）
    eq(usage.parseUtcIso8601("1970-01-01T00:00:00Z"), 0, "epoch Z")
    eq(usage.parseUtcIso8601("2024-02-29T12:30:45Z"), 1709209845, "leap day Z")
    eq(usage.parseUtcIso8601("2026-12-16T07:58:38Z"), 1797407918, "real 5h reset Z")
    eq(usage.parseUtcIso8601("2026-12-16T15:58:38+08:00"), 1797407918, "offset +08:00")
    eq(usage.parseUtcIso8601("bad-date"), nil, "invalid date returns nil")
    eq(usage.parseUtcIso8601(""), nil, "empty date returns nil")

    -- 2. 倒计时格式化
    eq(usage.formatDuration(0), "即将重置", "zero duration")
    eq(usage.formatDuration(30), "<1m", "under 1 min")
    eq(usage.formatDuration(45 * 60), "45m", "minutes only")
    eq(usage.formatDuration(4 * 3600 + 43 * 60), "4h 43m", "hours and minutes")
    eq(usage.formatDuration(4 * 86400 + 23 * 3600), "4d 23h", "days and hours")

    -- 3. 真实 agy usage --json 样本解析
    local sample = {
        status = "SUCCESS",
        command = {
            name = "usage",
            data = {
                groups = {
                    {
                        name = "Gemini Models",
                        buckets = {
                            {
                                id = "gemini-weekly",
                                name = "Weekly Limit Remaining",
                                window = "weekly",
                                remaining_fraction = 0.85842365026474,
                                reset_time = "2026-12-21T02:31:53Z",
                            },
                            {
                                id = "gemini-5h",
                                name = "Five Hour Limit Remaining",
                                window = "5h",
                                remaining_fraction = 0.9809522032737732,
                                reset_time = "2026-12-16T07:58:38Z",
                            },
                        },
                    },
                    {
                        name = "Claude and GPT models",
                        buckets = {
                            {
                                id = "3p-weekly",
                                name = "Weekly Limit Remaining",
                                window = "weekly",
                                remaining_fraction = 1,
                            },
                            {
                                id = "3p-5h",
                                name = "Five Hour Limit Remaining",
                                window = "5h",
                                remaining_fraction = 1,
                            },
                        },
                    },
                },
            },
        },
    }

    local snap, err = usage.parsePayload(sample)
    eq(err, nil, "parse sample no error")
    eq(#snap.buckets, 4, "4 buckets parsed")
    eq(snap.minPercent, 86, "minPercent rounded")
    eq(snap.gemini5h.percent, 98, "gemini 5h percent")
    eq(snap.geminiWeekly.percent, 86, "gemini weekly percent")

    -- 4. 视图与卡片构造（正常态）
    local nowSec = 1797390800 -- 2026-12-16T03:13:20Z
    local fakeDate = function(fmt, ts)
        if fmt == "%Y-%m-%d" then
            return ts < 1797500000 and "2026-12-16" or "2026-12-21"
        end
        if fmt == "%H:%M" then
            return "15:58"
        end
        return "12-21 10:31"
    end

    local view = usage.buildView({
        snapshot = snap,
        fetchedAt = nowSec - 120,
        inFlight = false,
        consecutiveFailures = 0,
    }, nowSec, usage.DEFAULTS, fakeDate)

    eq(view.text, "AGY 98% · 86%", "bar text shows Gemini 5h & weekly")
    eq(view.tone, nil, "healthy quota has neutral tone")
    eq(view.value, snap.minFraction, "bar/ring value is minFraction")
    eq(#view.card, 5, "4 buckets + 1 meta row")
    eq(view.card[1].label, "Gemini · 周", "row 1 label")
    eq(view.card[2].label, "Gemini · 5h", "row 2 label")
    eq(view.card[3].label, "Claude/GPT · 周", "row 3 label")
    eq(view.card[3].text, "100% · 满额", "full bucket shows 满额")
    eq(view.card[3].tone, "ok", "full bucket tone ok")
    eq(view.card[5].id, "meta", "last row is meta")
    eq(view.card[5].actions[1].id, "refresh", "meta row has refresh action")

    -- 5. 第三方模型更低且触发告警色
    local lowSample = {
        status = "SUCCESS",
        command = {
            data = {
                groups = {
                    {
                        name = "Gemini Models",
                        buckets = {
                            { id = "gemini-weekly", window = "weekly", remaining_fraction = 0.80 },
                            { id = "gemini-5h", window = "5h", remaining_fraction = 0.90 },
                        },
                    },
                    {
                        name = "Claude and GPT models",
                        buckets = {
                            { id = "3p-5h", window = "5h", remaining_fraction = 0.08 },
                        },
                    },
                },
            },
        },
    }
    local lowSnap = usage.parsePayload(lowSample)
    local lowView = usage.buildView({ snapshot = lowSnap, fetchedAt = nowSec }, nowSec, usage.DEFAULTS, fakeDate)
    eq(lowView.text, "AGY 8% (Claude/GPT)", "highlights lower 3p group in bar")
    eq(lowView.tone, "error", "8% triggers error tone")

    local warnSample = {
        status = "SUCCESS",
        command = {
            data = {
                groups = {
                    {
                        name = "Gemini Models",
                        buckets = {
                            { id = "gemini-weekly", window = "weekly", remaining_fraction = 0.22 },
                            { id = "gemini-5h", window = "5h", remaining_fraction = 0.70 },
                        },
                    },
                },
            },
        },
    }
    local warnSnap = usage.parsePayload(warnSample)
    local warnView = usage.buildView({ snapshot = warnSnap, fetchedAt = nowSec }, nowSec, usage.DEFAULTS, fakeDate)
    eq(warnView.tone, "warn", "22% triggers warn tone")

    -- 6. 防风控调度：缓存未过期顺延、手动冷却、失败指数退避、429 强退避
    eq(usage.initialDelaySec({ snapshot = snap, fetchedAt = nowSec - 60 }, nowSec, { intervalSec = 300 }), 240,
        "fresh cache delays initial poll to remaining window")
    eq(usage.initialDelaySec({ snapshot = snap, fetchedAt = nowSec - 400 }, nowSec, { intervalSec = 300 }), 1.5,
        "expired cache starts quickly")
    eq(usage.initialDelaySec({}, nowSec, { intervalSec = 300 }), 1.5, "no cache starts quickly")

    local ok1, rem1, reason1 = usage.canManualRefresh({ inFlight = true }, nowSec, { manualCooldownSec = 30 })
    eq(ok1, false, "inFlight blocks manual refresh")
    eq(reason1, "in_flight", "reason in_flight")
    eq(rem1, 0, "inFlight remain 0")

    local ok2, rem2, reason2 = usage.canManualRefresh({ lastAttemptAt = nowSec - 10 }, nowSec, { manualCooldownSec = 30 })
    eq(ok2, false, "within cooldown blocks manual refresh")
    eq(rem2, 20, "cooldown remaining seconds")
    eq(reason2, "cooldown", "reason cooldown")

    local ok3, rem3 = usage.canManualRefresh({ lastAttemptAt = nowSec - 35 }, nowSec, { manualCooldownSec = 30 })
    eq(ok3, true, "after cooldown allows manual refresh")
    eq(rem3, 0, "after cooldown remain 0")

    eq(usage.nextPollDelaySec({ consecutiveFailures = 0 }, usage.DEFAULTS), 300, "0 failures -> 5m")
    eq(usage.nextPollDelaySec({ consecutiveFailures = 1 }, usage.DEFAULTS), 600, "1 failure -> 10m")
    eq(usage.nextPollDelaySec({ consecutiveFailures = 2 }, usage.DEFAULTS), 1200, "2 failures -> 20m")
    eq(usage.nextPollDelaySec({ consecutiveFailures = 3 }, usage.DEFAULTS), 1800, "3 failures -> capped 30m")
    eq(usage.nextPollDelaySec({ consecutiveFailures = 1, rateLimited = true }, usage.DEFAULTS), 900,
        "rate limit jumps to >= 15m floor")

    eq(usage.isRateLimitError("HTTP 429 Too Many Requests"), true, "detects 429")
    eq(usage.isRateLimitError("RESOURCE_EXHAUSTED: quota"), true, "detects RESOURCE_EXHAUSTED")
    eq(usage.isRateLimitError("connection reset"), false, "normal network error not rate limit")

    -- 7. 报错时保留缓存视图并展示异常行
    local errView = usage.buildView({
        snapshot = snap,
        fetchedAt = nowSec - 360,
        lastError = "HTTP 429 Too Many Requests",
        consecutiveFailures = 1,
        rateLimited = true,
    }, nowSec, usage.DEFAULTS, fakeDate)
    eq(errView.text, "AGY 98% · 86%", "keeps cached bar text on error")
    eq(#errView.card, 6, "4 buckets + error row + meta row")
    eq(errView.card[5].id, "error", "error row present")
    eq(errView.card[5].tone, "error", "error row tone")

    -- 8. 无缓存且报错
    local noCacheErr = usage.buildView({
        lastError = "not logged in",
        consecutiveFailures = 1,
    }, nowSec, usage.DEFAULTS, fakeDate)
    eq(noCacheErr.text, "AGY !", "no cache error shows AGY !")
    eq(noCacheErr.tone, "error", "no cache error tone")
end
