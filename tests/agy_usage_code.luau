return function(usage, eq)
    local function contains(haystack, needle, label)
        local found = type(haystack) == "string" and haystack:find(needle, 1, true) ~= nil
        eq(found, true, label .. " (expected substring: " .. tostring(needle) .. ")")
    end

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

    -- 3. 真实 agy usage --json 样本解析（含 description 精确识别实际模型）
    local sample = {
        status = "SUCCESS",
        command = {
            name = "usage",
            data = {
                groups = {
                    {
                        name = "Gemini Models",
                        description = "Models within this group: Gemini 4 Neon, Gemini 4 Carbon, Gemini 4 Hydrogen",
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
                        description = "Models within this group: Claude Opus 5.5, Claude Sonnet 5.5",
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
    eq(#snap.groups, 2, "2 groups parsed")
    eq(snap.minPercent, 86, "minPercent rounded")
    eq(snap.gemini5h.percent, 98, "gemini 5h percent")
    eq(snap.geminiWeekly.percent, 86, "gemini weekly percent")
    eq(snap.groupsByKey.gemini.name, "Gemini", "gemini group name")
    eq(snap.groupsByKey.claude.name, "Claude", "claude group drops /GPT when description only has Claude")
    eq(snap.buckets[1].id, "gemini-5h", "5h sorted before weekly in Gemini")
    eq(snap.buckets[2].id, "gemini-weekly", "weekly sorted after 5h in Gemini")
    eq(snap.buckets[3].id, "3p-5h", "5h sorted before weekly in Claude")
    eq(snap.buckets[4].id, "3p-weekly", "weekly sorted after 5h in Claude")
    eq(snap.buckets[1].windowLabel, "5h", "5h windowLabel")
    eq(snap.buckets[2].windowLabel, "7d", "weekly windowLabel normalized to 7d")

    -- 若 description 确实包含 GPT，则自动保留 Claude/GPT
    local withGptSnap = usage.parsePayload({
        status = "SUCCESS",
        command = {
            data = {
                groups = {
                    {
                        name = "Claude and GPT models",
                        description = "Models within this group: Claude Opus 5.5, GPT-OSS 120B",
                        buckets = {
                            { id = "3p-5h", window = "5h", remaining_fraction = 0.9 },
                        },
                    },
                },
            },
        },
    })
    eq(withGptSnap.groupsByKey.claude.name, "Claude/GPT", "retains Claude/GPT when description lists GPT")

    -- 4. 原生 tern.chrome.widget（方案 A1）胶囊与分组卡片构造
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
        series = { 0.90, 0.86 },
    }, nowSec, usage.DEFAULTS, fakeDate)

    eq(view.text, "Gemini 98% 86%   Claude 100% 100%", "A1 bar text shows Gemini and Claude with 3-space gap")
    eq(view.tone, nil, "healthy quota has neutral tone")
    eq(view.value, snap.minFraction, "bar/ring value is minFraction")
    eq(#view.series, 2, "series preserved for graph style")
    eq(#view.card, 8, "2 group headers + 4 buckets + meta row + interval tabs row")

    eq(view.card[1].id, "hdr-gemini", "row 1 is Gemini header")
    eq(view.card[1].label, "Gemini", "row 1 label")
    eq(view.card[1].text, "Gemini 4 Neon · Gemini 4 Carbon · Gemini 4 Hydrogen", "row 1 model summary")
    eq(view.card[1].tone, "muted", "row 1 header tone")

    eq(view.card[2].id, "gemini-5h", "row 2 is Gemini 5h")
    eq(view.card[2].label, "5h   4h 45m 后 (15:58)", "row 2 left label has window and reset")
    eq(view.card[2].text, "98%", "row 2 right column is percent")
    eq(view.card[2].tone, nil, "row 2 healthy tone")

    eq(view.card[3].id, "gemini-weekly", "row 3 is Gemini 7d")
    eq(view.card[3].label, "7d   4d 23h 后 (12-21 10:31)", "row 3 left label has 7d and date")
    eq(view.card[3].text, "86%", "row 3 right column is percent")

    eq(view.card[4].id, "hdr-claude", "row 4 is Claude header")
    eq(view.card[4].label, "Claude", "row 4 label")
    eq(view.card[4].text, "Claude Opus 5.5 · Claude Sonnet 5.5", "row 4 model summary")

    eq(view.card[5].id, "3p-5h", "row 5 is Claude 5h")
    eq(view.card[5].label, "5h   满额", "full bucket label shows 满额")
    eq(view.card[5].text, "100%", "full bucket right column is 100%")
    eq(view.card[5].tone, "ok", "full bucket tone ok")

    eq(view.card[6].id, "3p-weekly", "row 6 is Claude 7d")
    eq(view.card[6].label, "7d   满额", "full 7d bucket label shows 满额")
    eq(view.card[6].text, "100%", "full 7d right column is 100%")

    eq(view.card[7].id, "meta", "row 7 is meta")
    eq(view.card[7].label, "同步", "compact meta label avoids truncation")
    eq(view.card[7].text, "15:58 · 2 分钟前 · 每 5m", "compact meta text avoids truncation")
    eq(view.card[7].actions[1].id, "refresh", "meta row has refresh action")
    eq(view.card[7].actions[1].label, "刷新", "refresh action label")

    eq(view.card[8].id, "interval", "row 8 is interval selector")
    eq(view.card[8].label, "频率", "interval row label")
    eq(view.card[8].tabs, true, "interval row uses native tabs segmented control")
    eq(#view.card[8].actions, 6, "6 interval presets (5m/10m/15m/30m/1h/手动)")
    eq(view.card[8].actions[1].id, "300", "preset 1 is 5m")
    eq(view.card[8].actions[1].selected, true, "default 5m preset is selected")
    eq(view.card[8].actions[4].label, "30m", "preset 4 is 30m")
    eq(view.card[8].actions[5].label, "1h", "preset 5 is 1h")
    eq(view.card[8].actions[6].id, "0", "preset 6 is manual (0)")
    eq(view.card[8].actions[6].label, "手动", "preset 6 label")
    eq(view.card[8].actions[6].selected, false, "manual preset not selected by default")

    -- 5. 动态 CSS（胶囊双段底轨 + 卡片组头 SVG 图标 + 4px 彩色进度条 + 告警变色）
    eq(usage.buildDynamicCss(nil), "", "nil snapshot produces empty css")

    local css = usage.buildDynamicCss(snap)
    contains(css, '#widgetbar .wg[data-widget="kiku/agy-usage"]::after', "pill dual-track selector")
    contains(css, "#58a6ff 0%, #58a6ff 41.3%", "Gemini blue segment stop (86% of 48%)")
    contains(css, "#e08460 52%, #e08460 100.0%", "Claude terracotta segment stop (100% of 48%)")
    contains(css, ".wgc-plugin-row:nth-of-type(1) .wgc-k::before", "Gemini icon injected on row 1")
    contains(css, "fill='%2358a6ff'", "Gemini SVG fill")
    contains(css, ".wgc-plugin-row:nth-of-type(4) .wgc-k::before", "Claude icon injected on row 4")
    contains(css, "fill='%23e08460'", "Claude SVG fill")
    contains(css, ".wgc-plugin-row:nth-of-type(2)::after", "Gemini 5h meter on row 2")
    contains(css, "height: 4px;", "4px progress bar height")
    contains(css, "#58a6ff 0%, #58a6ff 98%", "Gemini 5h 98% blue fill")
    contains(css, ".wgc-plugin-row:nth-of-type(6)::after", "Claude 7d meter on row 6")
    contains(css, "#e08460 0%, #e08460 100%", "Claude 7d 100% terracotta fill")

    -- 单桶告警与临界状态：Claude 8% error (var(--bad))，Gemini 22% warn (var(--warn))
    local alertSnap = usage.parsePayload({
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
                    {
                        name = "Claude and GPT models",
                        buckets = {
                            { id = "3p-5h", window = "5h", remaining_fraction = 0.08 },
                        },
                    },
                },
            },
        },
    })
    local alertView = usage.buildView({ snapshot = alertSnap, fetchedAt = nowSec }, nowSec, usage.DEFAULTS, fakeDate)
    eq(alertView.text, "Gemini 70% 22%   Claude 8%", "single-bucket group shows minPercent")
    eq(alertView.tone, "error", "overall tone reflects critical 8% bucket")
    eq(alertView.card[2].tone, nil, "gemini 5h 70% neutral")
    eq(alertView.card[3].tone, "warn", "gemini 7d 22% warn")
    eq(alertView.card[5].tone, "error", "claude 5h 8% error")

    local alertCss = usage.buildDynamicCss(alertSnap)
    contains(alertCss, "var(--warn) 0%, var(--warn) 10.6%", "pill left segment turns warn at 22%")
    contains(alertCss, "var(--bad) 52%, var(--bad) 55.8%", "pill right segment turns bad at 8%")
    contains(alertCss, "var(--warn) 0%, var(--warn) 22%", "row 3 meter turns warn")
    contains(alertCss, "var(--bad) 0%, var(--bad) 8%", "row 5 meter turns bad")

    -- 单组回退：仅 1 个组时胶囊底轨占满 0..100%
    local singleSnap = usage.parsePayload({
        status = "SUCCESS",
        command = {
            data = {
                groups = {
                    {
                        name = "Gemini Models",
                        buckets = {
                            { id = "gemini-5h", window = "5h", remaining_fraction = 0.64 },
                        },
                    },
                },
            },
        },
    })
    local singleCss = usage.buildDynamicCss(singleSnap)
    contains(singleCss, "#58a6ff 0%, #58a6ff 64%, var(--l2) 64%, var(--l2) 100%", "single group spans full pill width")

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
    eq(errView.text, "Gemini 98% 86%   Claude 100% 100%", "keeps cached A1 bar text on error")
    eq(#errView.card, 9, "2 headers + 4 buckets + error row + meta row + interval row")
    eq(errView.card[7].id, "error", "error row present")
    eq(errView.card[7].tone, "error", "error row tone")
    eq(errView.card[8].id, "meta", "meta row follows error row")
    eq(errView.card[9].id, "interval", "interval row stays last")

    -- 8. 无缓存且报错 / 加载中 / 冷却提示
    local noCacheErr = usage.buildView({
        lastError = "not logged in",
        consecutiveFailures = 1,
    }, nowSec, usage.DEFAULTS, fakeDate)
    eq(noCacheErr.text, "AGY !", "no cache error shows AGY !")
    eq(noCacheErr.tone, "error", "no cache error tone")
    eq(#noCacheErr.card, 3, "error row + meta row + interval row")

    local loadingView = usage.buildView({
        inFlight = true,
    }, nowSec, usage.DEFAULTS, fakeDate)
    eq(loadingView.text, "AGY …", "loading shows ellipsis")
    eq(loadingView.tone, "muted", "loading tone muted")
    eq(loadingView.card[1].id, "loading", "loading status row")
    eq(loadingView.card[2].actions[1].label, "刷新中", "loading refresh label")

    local cooldownView = usage.buildView({
        snapshot = snap,
        fetchedAt = nowSec - 10,
        cooldownHintUntil = nowSec + 20,
    }, nowSec, usage.DEFAULTS, fakeDate)
    eq(cooldownView.card[7].text, "冷却中（20s 后可刷新）", "cooldown hint in meta row")

    -- 9. 可配置刷新频率：格式化、KV 偏好恢复、手动模式、1h 档位、切换防抖重排
    eq(usage.formatInterval(0), "手动", "format 0 as manual")
    eq(usage.formatInterval(300), "5m", "format 300s")
    eq(usage.formatInterval(1800), "30m", "format 1800s")
    eq(usage.formatInterval(3600), "1h", "format 3600s")
    eq(usage.formatInterval(5400), "1h 30m", "format 5400s")

    eq(usage.parseIntervalAction("300"), 300, "parse 5m action")
    eq(usage.parseIntervalAction("1800"), 1800, "parse 30m action")
    eq(usage.parseIntervalAction("3600"), 3600, "parse 1h action")
    eq(usage.parseIntervalAction("0"), 0, "parse manual action")
    eq(usage.parseIntervalAction("unknown"), nil, "unknown interval action ignored")

    eq(usage.resolveStoredInterval({ intervalSec = 1800, baseIntervalSec = 300 }, { intervalSec = 300 }), 1800,
        "keeps user card override when config base unchanged")
    eq(usage.resolveStoredInterval({ intervalSec = 1800, baseIntervalSec = 300 }, { intervalSec = 900 }), 900,
        "adopts updated config intervalSec when config.json changes")
    eq(usage.resolveStoredInterval({ intervalSec = 0, baseIntervalSec = 300 }, { intervalSec = 300 }), 0,
        "preserves manual mode (0) from kv")
    eq(usage.resolveStoredInterval(nil, { intervalSec = 600 }), 600, "falls back to config intervalSec")

    -- 1h 档位超越默认 maxBackoffSec(1800) 时正常按 3600s 调度，不会倒退回 1800s
    eq(usage.nextPollDelaySec({ intervalSec = 3600, consecutiveFailures = 0 }, usage.DEFAULTS), 3600, "1h normal poll")
    eq(usage.nextPollDelaySec({ intervalSec = 3600, consecutiveFailures = 1 }, usage.DEFAULTS), 3600,
        "1h failure backoff stays >= intervalSec")
    eq(usage.nextPollDelaySec({ intervalSec = 0, consecutiveFailures = 0 }, usage.DEFAULTS), nil,
        "manual mode disables next poll")
    eq(usage.initialDelaySec({ intervalSec = 0, snapshot = snap, fetchedAt = nowSec - 9999 }, nowSec, usage.DEFAULTS), nil,
        "manual mode disables initial poll")

    -- 切换频率重排：调低顺延剩余时间；调高但已过期留 5s 防抖；切手动返回 nil
    eq(usage.rescheduleDelaySec({ intervalSec = 1800, fetchedAt = nowSec - 120 }, nowSec, usage.DEFAULTS), 1680,
        "lowering frequency to 30m defers to remaining 28m")
    eq(usage.rescheduleDelaySec({ intervalSec = 300, fetchedAt = nowSec - 900 }, nowSec, usage.DEFAULTS), 5,
        "raising frequency when overdue uses 5s debounce")
    eq(usage.rescheduleDelaySec({ intervalSec = 0, fetchedAt = nowSec - 900 }, nowSec, usage.DEFAULTS), nil,
        "switching to manual cancels polling")

    -- 手动模式与 1h 档位卡片展示
    local manualView = usage.buildView({
        snapshot = snap,
        fetchedAt = nowSec - 120,
        intervalSec = 0,
    }, nowSec, usage.DEFAULTS, fakeDate)
    eq(manualView.card[7].text, "15:58 · 2 分钟前 · 手动", "manual mode meta text")
    eq(manualView.card[8].actions[6].selected, true, "manual tab selected")
    eq(manualView.card[8].actions[1].selected, false, "5m tab unselected in manual mode")

    local manualEmpty = usage.buildView({
        intervalSec = 0,
    }, nowSec, usage.DEFAULTS, fakeDate)
    eq(manualEmpty.card[1].text, "当前为手动刷新模式，点击下方「刷新」获取用量", "manual empty hint")
    eq(manualEmpty.card[2].text, "仅手动刷新", "manual empty meta text")

    local hourlyView = usage.buildView({
        snapshot = snap,
        fetchedAt = nowSec - 120,
        intervalSec = 3600,
    }, nowSec, usage.DEFAULTS, fakeDate)
    eq(hourlyView.card[7].text, "15:58 · 2 分钟前 · 每 1h", "hourly mode formats as 每 1h")
    eq(hourlyView.card[8].actions[5].selected, true, "1h tab selected")

    -- 自定义非预设频率（如 config.json 设 20m = 1200s）：文本展示 每 20m，且预设均不高亮
    local customView = usage.buildView({
        snapshot = snap,
        fetchedAt = nowSec - 120,
        intervalSec = 1200,
    }, nowSec, usage.DEFAULTS, fakeDate)
    eq(customView.card[7].text, "15:58 · 2 分钟前 · 每 20m", "custom 20m formats cleanly")
    for idx, act in ipairs(customView.card[8].actions) do
        eq(act.selected, false, "custom interval selects no preset #" .. tostring(idx))
    end
end
