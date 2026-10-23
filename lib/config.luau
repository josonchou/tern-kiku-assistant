local tern = require("tern")
local M = {}

local agentDefaults = {
    columns = 34,
    sampleMs = 1000,
    readMs = 100,
    visibleRows = 30,
    showModel = true,
    toggleKeybinding = "ctrl+b>shift+a",
    nextKeybinding = "ctrl+b>a",
    previousKeybinding = "",
    staleRecentMs = 120000,
    staleIdleMs = 3600000,
    staleOldMs = 86400000,
}

local function copyAgents()
    local copy = {}
    for key, value in pairs(agentDefaults) do
        copy[key] = value
    end
    return copy
end

local function validateAgents(value)
    assert(type(value) == "table" and value ~= tern.json.null, "agentsSidebar 必须是 JSON 对象")
    for key, item in pairs(value) do
        local default = agentDefaults[key]
        assert(default ~= nil, "未知配置项：agentsSidebar." .. tostring(key))
        if type(default) == "boolean" then
            assert(type(item) == "boolean", "agentsSidebar." .. key .. " 必须是布尔值")
        elseif type(default) == "number" then
            assert(type(item) == "number" and item == item and item > -1e9 and item < 1e9,
                "agentsSidebar." .. key .. " 必须是数字")
        else
            assert(type(item) == "string", "agentsSidebar." .. key .. " 必须是字符串")
        end
    end
    local merged = copyAgents()
    for key, item in pairs(value) do
        merged[key] = item
    end
    assert(merged.columns >= 0 and merged.columns <= 500, "agentsSidebar.columns 超出范围")
    assert(merged.sampleMs >= 200 and merged.sampleMs <= 60000, "agentsSidebar.sampleMs 超出范围")
    assert(merged.readMs >= 100 and merged.readMs <= 60000, "agentsSidebar.readMs 超出范围")
    assert(merged.visibleRows >= 5 and merged.visibleRows <= 200, "agentsSidebar.visibleRows 超出范围")
    assert(merged.staleRecentMs > 0 and merged.staleRecentMs < merged.staleIdleMs
        and merged.staleIdleMs < merged.staleOldMs, "agentsSidebar 陈旧阈值必须递增")
    return merged
end

function M.read()
    local config = {
        defaultPath = "", keybinding = "", manageKeybinding = "",
        lazygitKeybinding = "ctrl+b>alt+g", terminalKeybinding = "ctrl+b>t",
        hideToolKeybinding = "ctrl+b>q", endToolKeybinding = "ctrl+b>shift+q",
        executables = { git = "", lazygit = "", realpath = "" },
        agentsSidebar = copyAgents(),
    }
    local ok, err = pcall(function()
        local path = tern.plugin.dir .. "/config.json"
        if not tern.fs.exists(path) then return end
        local value = tern.json.decode(tern.fs.read(path, 65536))
        assert(type(value) == "table" and value ~= tern.json.null, "config.json 必须是 JSON 对象")
        for key, item in pairs(value) do
            assert(config[key] ~= nil, "未知配置项：" .. tostring(key))
            if key == "agentsSidebar" then
                config.agentsSidebar = validateAgents(item)
            elseif key == "executables" then
                assert(type(item) == "table" and item ~= tern.json.null, "executables 必须是 JSON 对象")
                for name, executable in pairs(item) do
                    assert(config.executables[name] ~= nil, "未知配置项：executables." .. tostring(name))
                    assert(type(executable) == "string", "executables." .. name .. " 必须是字符串")
                    assert(not executable:find("\0", 1, true), "executables." .. name .. " 不得包含 NUL")
                    config.executables[name] = executable
                end
            else
                assert(type(item) == "string", key .. " 必须是字符串")
                config[key] = item
            end
        end
    end)
    return config, not ok and tostring(err) or nil
end

return M
