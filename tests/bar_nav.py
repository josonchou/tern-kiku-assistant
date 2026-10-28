#!/usr/bin/env python3
"""Run Kiku Bar navigation against an observable fake Tern SDK boundary."""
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
local sources = {
    bar = %(bar)s,
    view = %(view)s,
    tests = %(tests)s,
}
local tern = { commands = {} }
local tools = { restoreSelected = function() return "unmanaged" end }
local loaded = {}
local function module(name)
    if loaded[name] then return loaded[name] end
    local env = setmetatable({
        require = function(path)
            if path == "tern" then return tern end
            if path == "./bar_view" then return module("view") end
            if path == "./tools" then return tools end
            error("unexpected module " .. path)
        end,
    }, { __index = _G })
    local chunk, err = loadstring(sources[name], "@" .. name)
    assert(chunk, err)
    setfenv(chunk, env)
    local value = chunk()
    loaded[name] = value
    return value
end
local checks = 0
local function eq(actual, expected, label)
    assert(actual == expected, label .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
    checks += 1
end
local function truth(value, label)
    assert(value, label)
    checks += 1
end
module("tests")(module("bar"), module("view"), tools, tern, eq, truth)
print("checks=" .. tostring(checks))
'''


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--luau", required=True)
    args = parser.parse_args()
    values = {
        "bar": (ROOT / "lib/bar.luau").read_text(encoding="utf-8"),
        "view": (ROOT / "lib/bar_view.luau").read_text(encoding="utf-8"),
        "tests": (ROOT / "tests/bar_nav_code.luau").read_text(encoding="utf-8"),
    }
    payload = RUNNER
    for name, source in values.items():
        payload = payload.replace("%(" + name + ")s", lua_string(source))
    with tempfile.NamedTemporaryFile("w", suffix=".luau", encoding="utf-8") as handle:
        handle.write(payload)
        handle.flush()
        subprocess.run([args.luau, handle.name], check=True)


if __name__ == "__main__":
    main()
