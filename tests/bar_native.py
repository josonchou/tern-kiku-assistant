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
SESSION_NAME = "Kiku metadata session with a deliberately long descriptive name"
BETA_TAB_NAME = "Review workspace group"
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


def pane_states_without_elapsed(panes):
    """命令持续运行时 ms 会增长；仍比较其余身份、状态和布局字段。"""
    snapshots = []
    for pane in panes:
        snapshot = dict(pane)
        if isinstance(snapshot.get("running"), dict):
            snapshot["running"] = dict(snapshot["running"])
            snapshot["running"].pop("ms", None)
        snapshots.append(snapshot)
    return snapshots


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
        (ROOT / "alpha").mkdir()
        (ROOT / "beta").mkdir()
        WINDOW.start()
        assert ctl("plugins run reload_plugins").get("ok", True)
        ctl("session rename " + json.dumps(SESSION_NAME))
        # Create a second tab with a real native Git block, not only terminals.
        lua("cx.layout:new_tab({cwd=" + json.dumps(str(ROOT / "alpha")) + "}); return true")
        ctl("ready")
        lua("return await(cx.git:open(" + json.dumps(str(ROOT)) + "))")
        ctl("ready")
        ctl("split right")
        ctl("ready")
        # Keep one real shell busy while the other panes remain available to navigate.
        ctl("type " + json.dumps("sleep 300"))
        ctl("key enter")
        lua("cx.layout:new_tab({cwd=" + json.dumps(str(ROOT / "beta")) + "}); return true")
        ctl("ready")
        ctl("rename " + json.dumps(BETA_TAB_NAME))
        # Return to the first tab so the Bar navigates across tabs, not within one.
        setup_panes = lua_json("cx.session:panes()")
        origin = next(pane for pane in setup_panes
                      if pane.get("kind") == "terminal" and pane.get("cwd") == str(ROOT))
        lua("cx.layout:focus(" + str(origin["pane"]) + "); return true")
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
        # 1: command opens picker; capture the real tree and picker state.
        picked = bar()
        assert picked["picker"].get("rows") == len(panes), (picked["picker"], panes)
        save("01-picker-state", picked)
        picker_tree = ctl("tree")
        save("01-picker-tree", picker_tree)
        detail_dump = ctl("dump .tn-pk .ck-sub")
        save("01-detail-layout", detail_dump)
        detail_font_size = float(detail_dump["elements"][0]["fontSize"].removesuffix("px"))
        rows = [node for node in _walk(picker_tree.get("tree", []))
                if "tn-pk-item" in node.get("class", "").split()]
        headers = [node for node in _walk(picker_tree.get("tree", []))
                   if node.get("class") == "ck-group"]
        assert len(headers) == len({pane["tab"] for pane in panes}), (headers, panes)
        assert len({header["text"] for header in headers}) == len(headers), headers
        assert any(SESSION_NAME in header["text"] and BETA_TAB_NAME in header["text"]
                   for header in headers), headers
        for row in rows:
            label = next(child for child in row["children"] if child.get("class") == "ck-label")
            details = [child for child in label.get("children", []) if child.get("class") == "ck-sub"]
            assert SESSION_NAME not in label.get("text", ""), label
            assert BETA_TAB_NAME not in label.get("text", ""), label
            if not details:
                continue
            detail = details[0]
            assert detail.get("text") in {"waiting", "error", "working", "idle", "exited"}, detail
            row_x, row_y, row_width, row_height = row["rect"]
            label_x, label_y, label_width, label_height = label["rect"]
            detail_x, detail_y, detail_width, detail_height = detail["rect"]
            row_right = row_x + row_width
            row_bottom = row_y + row_height
            detail_right = detail_x + detail_width
            detail_bottom = detail_y + detail_height
            # The label's clip box includes padding for its nested right column.
            assert detail_x > label_x and detail_right <= label_x + label_width, (label, detail)
            assert detail_y >= label_y and detail_bottom <= label_y + label_height, (label, detail)
            assert detail_x >= row_x and detail_right <= row_right, (row, detail)
            assert detail_y >= row_y and detail_bottom <= row_bottom, (row, detail)
            assert detail_height < 2 * detail_font_size, ("辅助信息不应撑高 detail 行", detail)
        save("01-picker-shot", ctl("shot bar-picker"))

        # Session names are group-only context and do not participate in native filtering.
        ctl("type " + json.dumps(SESSION_NAME))
        session_filtered = wait_for(lambda value: value.get("picker")
                                    and value["picker"].get("rows") == 0,
                                    "session metadata is not searchable")
        save("01-session-filter", session_filtered)
        ctl("key escape")
        wait_for(lambda value: not value.get("picker"), "session filter cancellation")
        bar()
        query = (ROOT / "beta").name

        # 2: filtering and Esc leave focus/tab unchanged.
        before = lua_json("{focused=cx.session:focused(),tab=cx.session:tab_of(cx.session:focused()),panes=cx.session:panes()}")
        ctl("type " + json.dumps(query))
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
        save("02-cancel-before", before)
        save("02-cancel-after", after)
        assert after["focused"] == before["focused"] and after["tab"] == before["tab"], (before, after)
        assert pane_states_without_elapsed(after["panes"]) == pane_states_without_elapsed(before["panes"]), (
            "取消过滤改变了窗格状态（不计运行时长）", before, after)

        # 3: choose pane in another tab; focus it without creating or unparking.
        bar()
        ctl("type " + json.dumps(query))
        ctl("key enter")
        final = wait_for(lambda value: not value.get("picker"), "navigate to another tab")
        landed = lua_json("{focused=cx.session:focused(),panes=cx.session:panes(),tabs=cx.session:tabs()}")
        assert landed["focused"] != before["focused"], landed
        before_tab = next(pane["tab"] for pane in before["panes"] if pane["pane"] == before["focused"])
        target = next((pane for pane in landed["panes"] if pane["pane"] == landed["focused"]), None)
        assert target and not target.get("parked"), landed
        assert target["tab"] != before_tab, (before_tab, target)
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
        parked_picker = state()["picker"]
        assert parked_picker.get("rows") == len(parked_panes), (parked_picker, parked_panes)
        ctl("type " + json.dumps(query))
        selected_parked = wait_for(lambda value: value.get("picker")
                                   and value["picker"].get("rows") == 1,
                                   "filter parked pane by its directory")
        save("04-parked-filtered", selected_parked)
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
        assert any(node.get("role") == "status" and "toast" in node.get("class", "").split()
                   for node in _walk(single_tree.get("tree", []))), single_tree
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
