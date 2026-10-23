local tern = require("tern")
local identity = require("./lib/tool_identity")
local agentBlock = require("./lib/agent_block")

tern.on("spawn", identity.spawn)
agentBlock.define()
