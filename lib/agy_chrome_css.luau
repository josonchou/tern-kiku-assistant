-- 窗口侧 AGY 原生 Widget 运行时样式同步器：
-- 读取 Host 侧单源轮询写入 tern.kv 的最新配额快照，
-- 仅在百分比变化时通过 tern.css 更新胶囊底部 2px 双段底轨与悬停卡片 4px 彩色进度条。
local tern = require("tern")
local usage = require("./agy_usage")

local M = {}

local SHEET_NAME = "agy-usage-meters"
local SYNC_INTERVAL_MS = 3000

function M.start(config, configError)
    if configError or not tern.css then
        return
    end
    local cfg = (config and config.agyUsage) or usage.DEFAULTS
    if not cfg.enabled then
        pcall(function()
            tern.css(SHEET_NAME, "")
        end)
        return
    end

    local lastCss = nil
    local lastFetchedAt = nil

    local function syncCss()
        pcall(function()
            local cached = tern.kv.get(usage.CACHE_KEY)
            if type(cached) ~= "table" or type(cached.payload) ~= "table" then
                return
            end
            if type(cached.fetchedAt) == "number" and cached.fetchedAt == lastFetchedAt and lastCss ~= nil then
                return
            end
            local snapshot = usage.parsePayload(cached.payload)
            if not snapshot then
                return
            end
            lastFetchedAt = cached.fetchedAt
            local css = usage.buildDynamicCss(snapshot)
            if css ~= lastCss then
                lastCss = css
                tern.css(SHEET_NAME, css)
            end
        end)
    end

    syncCss()

    local function scheduleNext()
        tern.timer(SYNC_INTERVAL_MS, function()
            syncCss()
            scheduleNext()
        end)
    end
    scheduleNext()
end

return M
