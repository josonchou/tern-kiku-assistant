local tern = require("tern")
local M = {}

local view = require("./agent_view")

local function copyAgents()
    local copy = {}
    for key, value in pairs(view.AGENT_DEFAULTS) do
        copy[key] = value
    end
    return copy
end

local function validateAgents(value)
    assert(type(value) == "table" and value ~= tern.json.null, "agentsSidebar 必须是 JSON 对象")
    for key, item in pairs(value) do
        local default = view.AGENT_DEFAULTS[key]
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
    assert(merged.readMs >= 40 and merged.readMs <= 60000, "agentsSidebar.readMs 超出范围")
    assert(merged.visibleRows >= 5 and merged.visibleRows <= 200, "agentsSidebar.visibleRows 超出范围")
    assert(merged.staleRecentMs > 0 and merged.staleRecentMs < merged.staleIdleMs
        and merged.staleIdleMs < merged.staleOldMs, "agentsSidebar 陈旧阈值必须递增")
    return merged
end

local function validateSize(value, key)
    assert(type(value) == "table" and value ~= tern.json.null and #value == 2,
        key .. " 必须是 [宽度比例, 高度比例]")
    for _, ratio in ipairs(value) do
        assert(type(ratio) == "number" and ratio > 0 and ratio <= 1,
            key .. " 的比例必须大于 0 且不超过 1")
    end
    return value
end

function M.read()
    local config = {
        defaultPath = "", worktreesPath = "~/.tern-kiku/worktrees", keybinding = "", manageKeybinding = "",
        barKeybinding = "ctrl+alt+k",
        lazygitKeybinding = "ctrl+b>alt+g", terminalKeybinding = "ctrl+b>t",
        nvimKeybinding = "ctrl+b>ctrl+e",
        endToolKeybinding = "ctrl+b>shift+q",
        lazygitSize = { 1, 1 }, terminalSize = { 1, 1 },
        executables = { git = "", lazygit = "", nvim = "", realpath = "" },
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
            elseif key == "lazygitSize" or key == "terminalSize" then
                config[key] = validateSize(item, key)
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
