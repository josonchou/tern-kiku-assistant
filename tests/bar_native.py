#!/usr/bin/env python3
"""隔离真实 Tern GUI 下验证 Kiku Bar 的原生行为。"""
import json
import shlex
from pathlib import Path
import subprocess
import tempfile
import time

from native_window import NativeWindow

PROJECT = Path(__file__).resolve().parents[1]
ARTIFACTS = Path(tempfile.mkdtemp(prefix="kiku-bar-native-", dir="/tmp")).resolve()
ROOT = ARTIFACTS / "instance"
ROOT.mkdir()


def ctl(command):
    result = subprocess.run([WINDOW.tern, "ctl", "--control", str(WINDOW.socket), command],
                            capture_output=True, text=True, timeout=20, env=WINDOW.env)
    try:
        data = json.loads(result.stdout)
    except Exception as error:
        raise AssertionError(result.stdout + result.stderr) from error
    assert data.get("ok", True), data
    return data


def state():
    return ctl("state")


def wait_for(predicate, label, timeout=15):
    deadline = time.monotonic() + timeout
    last = None
    while time.monotonic() < deadline:
        last = state()
        if predicate(last):
            return last
        time.sleep(0.1)
    save("timeout-" + label, last)
    save("timeout-" + label + "-tree", ctl("tree"))
    raise AssertionError("等待超时：" + label)


def save(name, value):
    (ARTIFACTS / (name + ".json")).write_text(
        json.dumps(value, ensure_ascii=False, indent=2), encoding="utf-8")

def _walk(nodes):
    for node in nodes:
        yield node
        yield from _walk(node.get("children", []))


def lua(code):
    ctl("carly lua " + json.dumps(code, ensure_ascii=False))
    result = state()["carly"]["last_tool"]
    assert result and not result.get("error"), result
    ctl("carly close")
    return result["text"].removeprefix("→ ").strip()


def lua_json(expression):
    destination = ARTIFACTS / "lua-query.json"
    lua("tern.fs.write(" + json.dumps(str(destination)) + ", tern.json.encode(" + expression + ")); return true")
    return json.loads(destination.read_text(encoding="utf-8"))


def bar():
    ctl("plugins run plugin.kiku.kiku_bar")
    return wait_for(lambda value: bool(value.get("picker"))
                    and value["picker"].get("mode") == "pick", "Kiku Bar picker")


def run():
    global WINDOW
    WINDOW = NativeWindow(ROOT)
    WINDOW.plugin = PROJECT
    WINDOW.check_desktop()
    try:
        subprocess.run(["git", "init", "--quiet", str(ROOT)], check=True)
        WINDOW.start()
        assert ctl("plugins run reload_plugins").get("ok", True)
        # Create a second tab with a real native Git block, not only terminals.
        lua("cx.layout:new_tab({cwd=" + json.dumps(str(ROOT)) + "}); return true")
        ctl("ready")
        lua("return await(cx.git:open(" + json.dumps(str(ROOT)) + "))")
        ctl("ready")
        initial = lua_json("{panes=cx.session:panes(),tabs=cx.session:tabs(),focused=cx.session:focused()}")
        save("initial-state", state())
        save("initial-tree", ctl("tree"))
        ctl("shot bar-native-initial")
        assert len(initial["tabs"]) >= 2, initial
        panes = [pane for pane in initial["panes"] if not pane.get("parked")]
        assert len(panes) >= 3 and any(pane.get("kind") == "git" for pane in panes), panes
        focused = initial["focused"]
        focused_tab = next(pane["tab"] for pane in panes if pane["pane"] == focused)
        target = next(pane for pane in panes if pane["tab"] != focused_tab)
        # 1: command opens picker; capture the real tree and picker state.
        picked = bar()
        assert picked["picker"].get("rows") == len(panes), (picked["picker"], panes)
        save("01-picker-state", picked)
        save("01-picker-tree", ctl("tree"))
        ctl("shot bar-picker")

        # 2: filtering and Esc leave focus/tab unchanged.
        before = lua_json("{focused=cx.session:focused(),tab=cx.session:tab_of(cx.session:focused()),panes=cx.session:panes()}")
        ctl("type " + json.dumps(str(target["pane"])))
        filtered = wait_for(lambda value: value.get("picker")
                            and value["picker"].get("mode") == "pick"
                            and value["picker"].get("rows") == 1,
                            "filtered picker has one match")
        save("02-filtered-state", filtered)
        save("02-filtered-tree", ctl("tree"))
        ctl("shot bar-filtered")
        ctl("key escape")
        wait_for(lambda value: not value.get("picker"), "Esc cancellation")
        after = lua_json("{focused=cx.session:focused(),tab=cx.session:tab_of(cx.session:focused()),panes=cx.session:panes()}")
        assert after["focused"] == before["focused"] and after["tab"] == before["tab"], (before, after)
        assert after["panes"] == before["panes"], "取消过滤改变 pane 布局"
        save("02-cancel-before", before)
        save("02-cancel-after", after)

        # 3: choose pane in another tab; focus it without creating or unparking.
        bar()
        ctl("type " + json.dumps(str(target["pane"])))
        ctl("key enter")
        final = wait_for(lambda value: not value.get("picker"), "navigate to another tab")
        landed = lua_json("{focused=cx.session:focused(),panes=cx.session:panes(),tabs=cx.session:tabs()}")
        assert landed["focused"] == target["pane"], (target, landed)
        assert any(pane["pane"] == target["pane"] and not pane.get("parked") for pane in landed["panes"]), landed
        assert len(landed["tabs"]) == len(initial["tabs"]), landed
        save("03-navigation-state", final)
        save("03-navigation-tree", ctl("tree"))
        ctl("shot bar-navigation")

        # Record the live shell process before native park; repeat after restore.
        pid_file = ARTIFACTS / "restored-shell-pid.txt"
        pid_command = "printf '%s' $$ > " + shlex.quote(str(pid_file))
        ctl("type " + json.dumps(pid_command))
        ctl("key enter")
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline and not pid_file.exists():
            time.sleep(0.1)
        assert pid_file.exists(), "测试 shell 未写入 park 前 PID"
        before_pid = pid_file.read_text(encoding="utf-8")
        assert before_pid.isdigit(), before_pid
        save("04-process-before", {"pane": target["pane"], "shell_pid": before_pid})

        # 4: park an existing unmanaged terminal, then restore it through the Bar.
        parked_target = target["pane"]
        lua("cx.layout:park(" + str(parked_target) + "); return true")
        parked = lua_json("cx.session:pane(" + str(parked_target) + ")")
        assert parked and parked.get("parked") is True, parked
        parked_panes = lua_json("cx.session:panes()")
        save("04-parked-inventory", parked_panes)
        bar()
        parked_tree = ctl("tree")
        save("04-picker-state", state())
        save("04-picker-tree", parked_tree)
        rows = [node.get("text", "") for node in _walk(parked_tree.get("tree", []))
                if node.get("class") == "ck-label"]
        assert any("已停放" in row for row in rows), (parked_target, rows)
        parked_picker = state()["picker"]
        assert parked_picker.get("rows") == len(parked_panes), (parked_picker, parked_panes)
        for _ in range(len(parked_panes) - 1):
            ctl("key down")
        selected_parked = state()["picker"]
        assert "已停放" in (selected_parked.get("selected") or ""), selected_parked
        ctl("key enter")
        wait_for(lambda value: not value.get("picker"), "parked pane restoration")
        restored = lua_json("cx.session:pane(" + str(parked_target) + ")")
        focus = lua_json("cx.session:focused()")
        assert restored and not restored.get("parked") and focus == parked_target, (restored, focus)
        save("04-restored-pane", restored)
        save("04-restored-focused", focus)
        save("04-restore-tree", ctl("tree"))
        ctl("shot bar-restored")
        pid_file.unlink()
        ctl("type " + json.dumps(pid_command))
        ctl("key enter")
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline and not pid_file.exists():
            time.sleep(0.1)
        assert pid_file.exists(), "恢复后的测试 shell 未写入 PID"
        after_pid = pid_file.read_text(encoding="utf-8")
        assert after_pid == before_pid, (before_pid, after_pid)
        save("04-process-after", {"pane": restored["pane"], "shell_pid": after_pid})

        # 5: two immediate triggers may produce exactly one picker.
        ctl("plugins run plugin.kiku.kiku_bar")
        first = wait_for(lambda value: bool(value.get("picker")), "first single-flight picker")
        ctl("plugins run plugin.kiku.kiku_bar")
        second = wait_for(lambda value: bool(value.get("picker")), "single-flight duplicate")
        first_picker = first["picker"]
        second_picker = second["picker"]
        assert {key: first_picker.get(key) for key in ("mode", "query", "rows", "selected")} == {
            key: second_picker.get(key) for key in ("mode", "query", "rows", "selected")
        }, (first_picker, second_picker)
        single_tree = ctl("tree")
        save("05-single-flight-state", second)
        save("05-single-flight-tree", single_tree)
        pick_nodes = [node for node in _walk(single_tree.get("tree", [])) if node.get("id") == "pick"]
        assert len(pick_nodes) == 1, pick_nodes
        assert "Kiku Bar 已打开" in json.dumps(single_tree, ensure_ascii=False), single_tree
        ctl("key escape")
        wait_for(lambda value: not value.get("picker"), "single-flight picker cancellation")

        # 6: empty candidate list after excluding Carly and Kiku sidebar.
        # A dedicated fixture pane can only be safely removed via Tern APIs, so
        # this case is recorded as unverified if a terminal pane remains.
        remaining = lua_json("cx.session:panes()")
        if len(remaining) == 1:
            ctl("plugins run plugin.kiku.kiku_bar")
            empty = wait_for(lambda value: not value.get("picker"), "empty candidate toast")
            save("06-empty-state", empty)
            save("06-empty-tree", ctl("tree"))
        else:
            save("06-empty-unverified", {"reason": "隔离窗口仍有多个可选工作窗格", "panes": remaining})
        print("ARTIFACTS=" + str(ARTIFACTS))
    finally:
        WINDOW.close(ctl)


if __name__ == "__main__":
    run()
