#!/usr/bin/env python3
"""Exercise the Agent sidebar view model and Block with a narrow Tern fake."""
import argparse
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]


def lua_string(value: str) -> str:
    delimiter = "="
    while "]" + delimiter + "]" in value:
        delimiter += "="
    return "[" + delimiter + "[" + value + "]" + delimiter + "]"


RUNNER = """
local sources = {
    view = %(view)s,
    block = %(block)s,
    tests = %(tests)s,
}
local loaded = {}
local tern
local function module(name)
    if loaded[name] then return loaded[name] end
    local env = setmetatable({ require = function(path)
        if path == "tern" then return tern end
        if path == "./agent_view" then return module("view") end
        error("unsupported require " .. path)
    end }, { __index = _G })
    local chunk, err = loadstring(sources[name], "@" .. name)
    assert(chunk, err)
    setfenv(chunk, env)
    loaded[name] = chunk()
    return loaded[name]
end

local state = { kv = {}, panes = { { pane = 1 } }, timers = {} }

tern = {
    json = { null = setmetatable({}, { __tostring = function() return "null" end }) },
    now = function() return 100000 end,
    kv = {
        get = function(key) return nil end,
        set = function(key, value) end,
    },
    pane = { list = function() return { { pane = 1 } } end },
    -- 可调用对象保留间隔，测试既能触发回调也能断言节流节奏。
    timer = function(ms, fn)
        table.insert(state.timers,
            setmetatable({ ms = ms }, { __call = function(_, ...) return fn(...) end }))
    end,
    ui = {
        span = function(text, style) return { t = text, s = style } end,
        text = function(spans) return { k = "text", p = { text = spans } } end,
        col = function(children) return { k = "col", p = {}, c = children } end,
        row = function(children) return { k = "row", p = {}, c = children } end,
        node = function(kind, props, children) return { k = kind, p = props or {}, c = children } end,
    },
    block = { define = function(id, def) state.block = def end },
    log = { error = function() end, warn = function() end },
}
tern.kv.get = function(key) return state.kv[key] end
tern.kv.set = function(key, value) state.kv[key] = value end
tern.now = function() return state.now or 100000 end

local view = module("view")
local block = module("block")
block.define()
local checks = module("tests")(view, block, tern, state, { pane = 1, render = function() end })
print("checks=" .. tostring(checks))
"""


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--luau", required=True)
    args = parser.parse_args()
    script = RUNNER % {
        "view": lua_string((ROOT / "lib/agent_view.luau").read_text(encoding="utf-8")),
        "block": lua_string((ROOT / "lib/agent_block.luau").read_text(encoding="utf-8")),
        "tests": lua_string((ROOT / "tests/agent_code.luau").read_text(encoding="utf-8")),
    }
    with tempfile.NamedTemporaryFile("w", suffix=".luau", encoding="utf-8") as handle:
        handle.write(script)
        handle.flush()
        subprocess.run([args.luau, handle.name], check=True)


if __name__ == "__main__":
    main()
