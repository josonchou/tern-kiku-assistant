#!/usr/bin/env python3
"""在最小 Tern 窗口模拟环境中执行真实 agents 模块逻辑。"""
import argparse
import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]


def lua_string(value: str) -> str:
    delimiter = "="
    while "]" + delimiter + "]" in value:
        delimiter += "="
    return "[" + delimiter + "[" + value + "]" + delimiter + "]"


RUNNER = r'''
local source = %(source)s
local stored, callbacks, timers = {}, {}, {}
local view
local tern = {
    json = { null = {} }, now = function() return 1000 end,
    kv = { get = function(key) return stored[key] end,
          set = function(key, value) stored[key] = value end },
    timer = function(ms, fn) timers[#timers + 1] = { ms = ms, fn = fn } end,
    on = function(name, fn) callbacks[name] = fn end,
    command = function() end, log = { error = function() end, warn = function() end },
    git = { repo = function() return { next = function() end } end },
}
local env = setmetatable({ require = function(path)
    if path == "tern" then return tern end
    if path == "./agent_view" then return view end
    error("unexpected module " .. path)
end }, { __index = _G })
local viewChunk = assert(loadstring(%(view_source)s))
setfenv(viewChunk, setmetatable({ require = function() return tern end }, { __index = _G }))
view = viewChunk()
local chunk = assert(loadstring(source, "@lib/agents.luau"))
setfenv(chunk, env)
local agents = chunk()
local panes = {}
local focused = 1
local layoutState = { ratio = 0.2, split = "right", left = 1, right = 2 }
local resizes = {}
local deferredFocus, requestedFocus = false, nil
local paneMap = {}
local cx = {
  session = {
    panes = function() return panes end,
    pane = function(_, id) return paneMap[id] end,
    tab_of = function(_, id) local pane = paneMap[id]; return pane and pane.tab end,
    tabs = function() return layoutState.tabs or { { id = 1, session = 1 } } end,
    focused = function() return focused end,
    layout = function(_, tab)
      local roots = layoutState.roots or {}
      if roots[tab] then
        local focus = layoutState.focus or {}
        return { tab = tab, root = roots[tab], focus = focus[tab] }
      end
      return { tab = tab, root = { split = layoutState.split, ratio = layoutState.ratio,
        [1] = { pane = layoutState.left }, [2] = { pane = layoutState.right } } }
    end,
  },
  hosts = { list = function() return { { id = 1, kind = "local", name = "本机" } } end,
           current = function() return { id = 1 } end,
           switch = function() end },
  sessions = { list = function() return { { id = 1, host = 1, name = "工作" } } end,
               current = function() return { id = 1 } end,
               switch = function() end },
  agents = { list = function() return { { pane = 2, state = "idle", cwd = paneMap[2] and paneMap[2].cwd } } end },
  git = { repo = function() return { next = function() end } end },
  layout = { focus = function(_, id)
      if deferredFocus then requestedFocus = id else focused = id end
    end,
    close = function() end,
    resize = function(_, pane, dir, cells)
      resizes[#resizes + 1] = cells
      -- 朝左扩展减小左侧占比；朝右扩展增大它。
      local delta = cells * 0.00757
      if dir == "left" then delta = -delta end
      layoutState.ratio = layoutState.ratio + delta
    end },
}
local function addPane(id, kind, block)
  local pane = { pane = id, kind = kind or "terminal", block = block, tab = 1,
                 cwd = "/work", title = "pane " .. id, busy = false, running = false }
  panes[#panes + 1], paneMap[id] = pane, pane
end
local function pendingTimers() return #timers end
local function flushTimers(limit)
  local ran = 0
  while #timers > 0 and ran < (limit or 50) do
    local item = table.remove(timers, 1)
    ran += 1
    item.fn(cx)
  end
  return ran
end
local checks = 0
local function eq(a, b, label)
  assert(a == b, label .. ": " .. tostring(a) .. " ~= " .. tostring(b))
  checks += 1
end
local test = assert(loadstring(%(test_source)s))()
test(agents, view, cx, stored, paneMap, function() return focused end,
     function(value) focused = value end, addPane, eq,
     function(value) deferredFocus = value end, function() return requestedFocus end,
     layoutState, resizes, pendingTimers, flushTimers)
print("checks=" .. tostring(checks))
'''


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--luau", required=True)
    args = parser.parse_args()
    runner = RUNNER
    payload = runner.replace(
        "%(source)s", lua_string((ROOT / "lib/agents.luau").read_text(encoding="utf-8"))
    ).replace(
        "%(view_source)s", lua_string((ROOT / "lib/agent_view.luau").read_text(encoding="utf-8"))
    ).replace(
        "%(test_source)s", lua_string((ROOT / "tests/agents_code.luau").read_text(encoding="utf-8"))
    )
    with tempfile.NamedTemporaryFile("w", suffix=".luau", encoding="utf-8") as handle:
        handle.write(payload)
        handle.flush()
        subprocess.run([args.luau, handle.name], check=True)


if __name__ == "__main__":
    main()
