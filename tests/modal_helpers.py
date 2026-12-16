"""Shared helpers for driving Kiku's native Tern 0.9.56 modal UIs in tests."""


def _iter_nodes(node):
    if isinstance(node, dict):
        yield node
        for child in node.get("children", []):
            yield from _iter_nodes(child)
    elif isinstance(node, list):
        for item in node:
            yield from _iter_nodes(item)


def find_dialog(tree):
    root = tree.get("tree", tree) if isinstance(tree, dict) else tree
    for node in _iter_nodes(root):
        classes = (node.get("class") or "").split()
        if node.get("role") == "dialog" and "kiku-modal" in classes:
            return node
    return None


def dialog_text(dialog):
    if not dialog:
        return ""
    parts = []
    for node in _iter_nodes(dialog):
        text = node.get("text")
        if isinstance(text, str) and text:
            parts.append(text)
    return "\n".join(parts)


def find_rect(node, text):
    for item in _iter_nodes(node):
        if item.get("text") == text and item.get("rect"):
            rect = item["rect"]
            if len(rect) == 4 and rect[2] > 0 and rect[3] > 0:
                return rect
    return None


def find_input_rect(node):
    for item in _iter_nodes(node):
        if item.get("tag") == "input" and item.get("rect"):
            rect = item["rect"]
            if len(rect) == 4 and rect[2] > 0 and rect[3] > 0:
                return rect
    return None


def wait_dialog(h, *needles, label="Kiku modal dialog"):
    found = {}

    def ready(_state):
        dlg = find_dialog(h.ctl("tree"))
        if not dlg:
            return False
        text = dialog_text(dlg)
        if not all(needle in text for needle in needles):
            return False
        found["dialog"] = dlg
        found["text"] = text
        return True

    h.wait_for(ready, label + (": " + ", ".join(needles) if needles else ""))
    return found["dialog"], found["text"]


def wait_dialog_closed(h, label="Kiku modal dialog closed"):
    h.wait_for(lambda _state: find_dialog(h.ctl("tree")) is None, label)


def find_clickable_rect(node, text):
    def contains_text(item):
        for descendant in _iter_nodes(item):
            if descendant.get("text") == text:
                return True
        return False

    for item in _iter_nodes(node):
        if item.get("tag") == "button" or item.get("role") == "option":
            rect = item.get("rect")
            if rect and len(rect) == 4 and rect[2] > 0 and rect[3] > 0 and contains_text(item):
                return rect
    return find_rect(node, text)


def click_in_dialog(h, text):
    dlg, full_text = wait_dialog(h, text, label=f"dialog contains {text}")
    rect = find_clickable_rect(dlg, text)
    assert rect, (text, full_text)
    h.ctl("click %d %d" % (rect[0] + rect[2] / 2, rect[1] + rect[3] / 2))


def dismiss_error_alerts(h):
    """Tern 0.9.56 marks error toasts as protected against info/success toasts; a warning toast clears them."""
    tree = h.ctl("tree")
    root = tree.get("tree", tree) if isinstance(tree, dict) else tree
    for node in _iter_nodes(root):
        classes = (node.get("class") or "").split()
        rect = node.get("rect")
        if (
            node.get("role") == "alert"
            and "toast" in classes and "err" in classes
            and isinstance(rect, list) and len(rect) == 4
            and rect[2] > 0 and rect[3] > 0
        ):
            h.lua('cx:toast("warning", "test-reset"); return true')
            return True
    return False


def modal_picker_state(tree):
    """Inspect a Kiku [ui.dialog] pick/prompt modal and return a picker-compatible dict."""
    dlg = find_dialog(tree)
    if not dlg:
        return None
    pick_input = None
    prompt_input = None
    options = []
    active_option = None
    has_back_review = False
    for node in _iter_nodes(dlg):
        classes = (node.get("class") or "").split()
        if node.get("tag") == "input":
            if "kiku-bar-input" in classes:
                pick_input = node
            elif "kiku-text-input" in classes:
                prompt_input = node
        if node.get("role") == "option":
            options.append(node)
            if "is-active" in classes:
                active_option = node
        if node.get("text") == "返回风险清单":
            has_back_review = True
    if pick_input is not None:
        selected = None
        if active_option is not None:
            parts = []
            for desc in _iter_nodes(active_option):
                txt = desc.get("text")
                if isinstance(txt, str) and txt:
                    parts.append(txt)
            selected = " ".join(parts)
        query = pick_input.get("value")
        if query is None:
            query = pick_input.get("text") or ""
        return {
            "mode": "pick",
            "selected": selected,
            "query": query,
            "rows": len(options),
        }
    if prompt_input is not None and not has_back_review:
        query = prompt_input.get("value")
        if query is None:
            query = prompt_input.get("text") or ""
        return {
            "mode": "prompt",
            "selected": None,
            "query": query,
            "rows": 0,
        }
    return None
