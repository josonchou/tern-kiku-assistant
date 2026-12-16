#!/usr/bin/env python3
"""隔离真实 Tern GUI 下验证 Kiku Bar 的原生行为。"""
import json
import shlex
from pathlib import Path
import subprocess
import tempfile
import time

from modal_helpers import find_dialog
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


def bar_dialog():
    return find_dialog(ctl("tree"))


def bar_rows(tree):
    dlg = find_dialog(tree)
    if not dlg:
        return []
    return [node for node in _walk(dlg.get("children", []))
            if "kiku-bar-row" in (node.get("class") or "").split()]


def bar_groups(tree):
    dlg = find_dialog(tree)
    if not dlg:
        return []
    return [node for node in _walk(dlg.get("children", []))
            if "kiku-bar-group" in (node.get("class") or "").split()]


def bar():
    ctl("plugins run plugin.kiku.kiku_bar")
    return wait_for(lambda _value: bar_dialog() is not None, "Kiku Bar modal")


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
        lua("cx.layout:rename_session(cx.sessions:current().id, " + json.dumps(SESSION_NAME) + "); return true")
        # Create a second tab with a real native Git block, not only terminals.
        lua("cx.layout:new_tab({cwd=" + json.dumps(str(ROOT / "alpha")) + "}); return true")
        ctl("ready")
        lua("return await(cx.git:open(" + json.dumps(str(ROOT)) + "))")
        busy_pane = int(lua("local p = cx.layout:split(cx.session:focused(), 'right', {cwd=" + json.dumps(str(ROOT / "alpha")) + "}); cx.layout:focus(p); return p"))
        wait_for(lambda _v: bool((lua_json(f"cx.session:pane({busy_pane})") or {}).get("at_prompt")), "split shell prompt ready")
        # Keep one real shell busy while the other panes remain available to navigate.
        ctl("type " + json.dumps("sleep 300"))
        ctl("key enter")
        beta_pane = int(lua("return cx.layout:new_tab({cwd=" + json.dumps(str(ROOT / "beta")) + "})"))
        wait_for(lambda _v: bool((lua_json(f"cx.session:pane({beta_pane})") or {}).get("at_prompt")), "beta shell prompt ready")
        beta_tab = lua_json(f"cx.session:pane({beta_pane}).tab")
        lua(f"cx.layout:name_tab({beta_tab}, " + json.dumps(BETA_TAB_NAME) + "); return true")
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
        # 1: command opens Kiku Bar native Liquid Glass modal; verify rows, groups and status.
        bar()
        bar_tree = ctl("tree")
        save("01-bar-tree", bar_tree)
        rows = bar_rows(bar_tree)
        headers = bar_groups(bar_tree)
        assert len(rows) == len(panes), (len(rows), len(panes))
        assert len(headers) == len({pane["tab"] for pane in panes}), (headers, panes)
        header_texts = [
            " ".join(child.get("text", "") for child in _walk(h.get("children", [])) if child.get("text"))
            for h in headers
        ]
        assert any(SESSION_NAME in text and BETA_TAB_NAME in text for text in header_texts), header_texts
        for row in rows:
            status_nodes = [child for child in _walk(row.get("children", []))
                            if "kiku-bar-status" in (child.get("class") or "").split()]
            if not status_nodes:
                continue
            status_text = "".join(
                child.get("text", "") for child in _walk(status_nodes[0].get("children", []))
                if child.get("text")
            )
            status_head = status_text.split()[0] if status_text else ""
            assert status_head in {"waiting", "error", "working", "idle", "exited"}, status_text
        save("01-bar-shot", ctl("shot bar-modal"))

        query = (ROOT / "beta").name

        # 2: filtering and Esc leave focus/tab unchanged.
        before = lua_json("{focused=cx.session:focused(),tab=cx.session:tab_of(cx.session:focused()),panes=cx.session:panes()}")
        ctl("type " + json.dumps(query))
        wait_for(lambda _value: len(bar_rows(ctl("tree"))) == 1, "filtered Kiku Bar has one match")
        save("02-filtered-tree", ctl("tree"))
        ctl("shot bar-filtered")
        ctl("key escape")
        wait_for(lambda _value: bar_dialog() is None, "Esc cancellation")
        after = lua_json("{focused=cx.session:focused(),tab=cx.session:tab_of(cx.session:focused()),panes=cx.session:panes()}")
        save("02-cancel-before", before)
        save("02-cancel-after", after)
        assert after["focused"] == before["focused"] and after["tab"] == before["tab"], (before, after)
        assert pane_states_without_elapsed(after["panes"]) == pane_states_without_elapsed(before["panes"]), (
            "取消过滤改变了窗格状态（不计运行时长）", before, after)

        # 3: choose pane in another tab; focus it without creating or unparking.
        bar()
        ctl("type " + json.dumps(query))
        wait_for(lambda _value: len(bar_rows(ctl("tree"))) == 1, "filter beta pane before enter")
        ctl("key enter")
        final = wait_for(lambda _value: bar_dialog() is None, "navigate to another tab")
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
        save("04-bar-tree", parked_tree)
        assert len(bar_rows(parked_tree)) == len(parked_panes), (len(bar_rows(parked_tree)), len(parked_panes))
        ctl("type " + json.dumps(query))
        wait_for(lambda _value: len(bar_rows(ctl("tree"))) == 1, "filter parked pane by its directory")
        ctl("key enter")
        wait_for(lambda _value: bar_dialog() is None, "parked pane restoration")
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

        # 5: two immediate triggers may produce exactly one modal.
        ctl("plugins run plugin.kiku.kiku_bar")
        wait_for(lambda _value: bar_dialog() is not None, "first single-flight modal")
        ctl("plugins run plugin.kiku.kiku_bar")
        single_tree = ctl("tree")
        save("05-single-flight-tree", single_tree)
        dialogs = [node for node in _walk(single_tree.get("tree", []))
                   if node.get("role") == "dialog" and "kiku-modal" in (node.get("class") or "").split()]
        assert len(dialogs) == 1, dialogs
        assert any(node.get("role") == "status" and "toast" in node.get("class", "").split()
                   for node in _walk(single_tree.get("tree", []))), single_tree
        ctl("key escape")
        wait_for(lambda _value: bar_dialog() is None, "single-flight modal cancellation")

        # 6: empty candidate list after excluding Carly and Kiku sidebar.
        remaining = lua_json("cx.session:panes()")
        if len(remaining) == 1:
            ctl("plugins run plugin.kiku.kiku_bar")
            wait_for(lambda _value: bar_dialog() is None, "empty candidate toast")
        else:
            save("06-empty-unverified", {"reason": "隔离窗口仍有多个可选工作窗格", "panes": remaining})
        print("ARTIFACTS=" + str(ARTIFACTS))
    finally:
        WINDOW.close(ctl)


if __name__ == "__main__":
    run()
