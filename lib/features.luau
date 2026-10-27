-- 功能开关。Agent 侧栏于 2026-10-27 下线：实现完整保留在
-- lib/agents.luau（窗口半部）、lib/agent_block.luau（Block）、
-- lib/agent_view.luau 与 lib/style.luau，测试也原样保留。
-- 关闭时 window 半部不注册侧栏命令、事件与采样定时器，host 半部不定义 Block，
-- 也不注册侧栏样式。重新启用时把 agentsSidebar 改为 true，并在 plugin.toml
-- 恢复 [[blocks]]（id = "agents"）声明，两者必须同时生效。
local M = {
    agentsSidebar = false,
}

return M
