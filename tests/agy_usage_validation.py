#!/usr/bin/env python3
"""在真实 Luau VM 中验证 AGY 订阅用量解析、卡片视图与防风控调度逻辑。"""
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
local test_source = %(test_source)s
local chunk = assert(loadstring(source, "@lib/agy_usage.luau"))
local usage = chunk()
local test = assert(loadstring(test_source, "@tests/agy_usage_code.luau"))()
local checks = 0
local function eq(actual, expected, label)
    assert(actual == expected, label .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
    checks += 1
end
test(usage, eq)
print("checks=" .. tostring(checks))
'''


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--luau", required=True)
    args = parser.parse_args()
    payload = RUNNER.replace(
        "%(source)s", lua_string((ROOT / "lib/agy_usage.luau").read_text(encoding="utf-8"))
    ).replace(
        "%(test_source)s", lua_string((ROOT / "tests/agy_usage_code.luau").read_text(encoding="utf-8"))
    )
    with tempfile.NamedTemporaryFile("w", suffix=".luau", encoding="utf-8") as handle:
        handle.write(payload)
        handle.flush()
        subprocess.run([args.luau, handle.name], check=True)


if __name__ == "__main__":
    main()
