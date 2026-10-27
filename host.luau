local tern = require("tern")
local identity = require("./lib/tool_identity")
local features = require("./lib/features")

tern.on("spawn", identity.spawn)
-- Agent 侧栏已下线，Block 定义随开关关闭；实现保留在 lib/agent_block.luau。
if features.agentsSidebar then
    require("./lib/agent_block").define()
end
