-- Kiku 通用原生 Liquid Glass 对话框 UI（[ui.dialog]）
-- 支持五种模式：
--   1. actions: Worktree 管理操作菜单（原生危险项样式，不依赖 picker nth-child）
--   2. confirm: 统一安全确认弹窗（关闭环境 / 普通移除 / 失效登记清理 / 结束工具 / 工具恢复冲突）
--   3. risk:    强制移除一体化三步弹窗（可滚动风险清单 -> 完整路径核验 -> 外部使用最终确认）
--   4. pick:    统一可过滤列表选择弹窗（Worktree 列表 / 创建模式 / 分支 / 基准 / 目录 / 工具恢复等）
--   5. prompt:  统一文本输入弹窗（分支名 / 自定义 Worktree 路径等）
local M = {}

local ALLOWED_ICONS = {
    sparkle = true, search = true, terminal = true, branch = true, folder = true,
    ["folder-plus"] = true, columns = true,
    box = true, commit = true, ["file-code"] = true, globe = true, database = true,
    cards = true, puzzle = true, ["app-claude"] = true, ["app-codex"] = true,
    ["app-hermes"] = true, ["app-omp"] = true, check = true, x = true,
    ["x-circle"] = true, trash = true, ["shield-alert"] = true, warn = true,
    eye = true, pen = true, open = true, plus = true, list = true,
    ["tabs-h"] = true, copy = true, ["chev-r"] = true, lock = true, info = true,
}

local state = {
    model = nil,
    generation = 0,
    dynamicKeys = {},
    actionRows = {},
    actionIds = {},
    keyToAction = {},
    activeIndex = 1,
    focusedButton = "cancel",
    inputValue = "",
    pickQuery = "",
    pickFiltered = {},
    pickListKeys = {},
    pickRowKeys = {},
    pickKeyToId = {},
    pickListGen = 0,
    pickListContainer = nil,
    pickCountKey = nil,
}

local function safeIcon(name)
    if type(name) == "string" and ALLOWED_ICONS[name] then
        return name
    end
    return "sparkle"
end

local function clearDynamic(ui)
    for _, key in ipairs(state.dynamicKeys) do
        ui.remove(key)
    end
    state.dynamicKeys = {}
    state.actionRows = {}
    state.actionIds = {}
    state.keyToAction = {}
    state.pickListKeys = {}
    state.pickRowKeys = {}
    state.pickKeyToId = {}
    state.pickFiltered = {}
    state.pickListContainer = nil
    state.pickCountKey = nil
end

local function tokenize(query)
    local tokens = {}
    if type(query) ~= "string" then return tokens end
    local lowered = string.lower(query)
    for token in string.gmatch(lowered, "%S+") do
        tokens[#tokens + 1] = token
    end
    return tokens
end

local function matchesPick(item, tokens)
    if #tokens == 0 then return true end
    local haystack = item.searchText or string.lower(
        (item.label or "") .. " " .. (item.detail or "") .. " " .. (item.group or "")
    )
    for _, token in ipairs(tokens) do
        if not string.find(haystack, token, 1, true) then
            return false
        end
    end
    return true
end

local function track(key)
    state.dynamicKeys[#state.dynamicKeys + 1] = key
    return key
end

local function addPathBox(ui, parent, prefix, pathText, copyable)
    local boxKey = track(prefix .. "_pbox")
    ui.el(boxKey, parent, "div")
    ui.classes(boxKey, "kiku-path-box")

    local txtKey = prefix .. "_ptxt"
    ui.el(txtKey, boxKey, "div")
    ui.classes(txtKey, "kiku-path-text")
    ui.text(txtKey, pathText)

    if copyable ~= false then
        local btnKey = prefix .. "_pcopy"
        ui.el(btnKey, boxKey, "button")
        ui.classes(btnKey, "kiku-copy-btn")
        ui.attr(btnKey, "type", "button")
        ui.bind(btnKey, "click")
        local icoKey = btnKey .. "_i"
        ui.el(icoKey, btnKey, "span")
        ui.icon(icoKey, "copy")
        local lblKey = btnKey .. "_l"
        ui.el(lblKey, btnKey, "span")
        ui.text(lblKey, "复制")
        state.keyToAction[btnKey] = "__copy__"
    end
end

local function addNotice(ui, parent, prefix, notice)
    if type(notice) ~= "table" or type(notice.text) ~= "string" or notice.text == "" then
        return
    end
    local nKey = track(prefix .. "_notice")
    ui.el(nKey, parent, "div")
    local cls = "kiku-notice"
    if notice.tone == "danger" then
        cls = "kiku-notice is-danger"
    elseif notice.tone == "warn" then
        cls = "kiku-notice is-warn"
    end
    ui.classes(nKey, cls)
    local iKey = nKey .. "_i"
    ui.el(iKey, nKey, "span")
    ui.classes(iKey, "kiku-notice-icon")
    ui.icon(iKey, safeIcon(notice.icon or (notice.tone == "danger" and "shield-alert" or "info")))
    local tKey = nKey .. "_t"
    ui.el(tKey, nKey, "div")
    ui.classes(tKey, "kiku-notice-text")
    ui.text(tKey, notice.text)
end

local function addButton(ui, parent, key, label, opts)
    opts = opts or {}
    ui.el(key, parent, "button")
    ui.attr(key, "type", "button")
    local cls = "kiku-btn"
    if opts.variant == "danger" then
        cls = cls .. " is-danger"
    elseif opts.variant == "primary" then
        cls = cls .. " is-primary"
    elseif opts.variant == "quiet" then
        cls = cls .. " is-quiet"
    end
    if opts.focused then
        cls = cls .. " is-focused"
    end
    ui.classes(key, cls)
    if opts.icon then
        local iKey = key .. "_i"
        ui.el(iKey, key, "span")
        ui.icon(iKey, safeIcon(opts.icon))
    end
    local tKey = key .. "_t"
    ui.el(tKey, key, "span")
    ui.text(tKey, label)
    ui.bind(key, "click")
    return key
end

local function addHint(ui, parent, keyPrefix, kbdText, labelText)
    ui.el(keyPrefix, parent, "span")
    ui.classes(keyPrefix, "kiku-hint")
    ui.el(keyPrefix .. "_k", keyPrefix, "span")
    ui.classes(keyPrefix .. "_k", "kiku-kbd")
    ui.text(keyPrefix .. "_k", kbdText)
    ui.el(keyPrefix .. "_l", keyPrefix, "span")
    ui.text(keyPrefix .. "_l", labelText)
end

local function setButtonFocus(ui, which)
    local m = state.model
    if not m then return end
    if which ~= "cancel" and which ~= "confirm" then return end
    state.focusedButton = which
    local gen = "d" .. tostring(state.generation) .. "_"
    local cancelKey = gen .. "btn_cancel"
    local confirmKey = gen .. "btn_confirm"
    local confirmVariant = (m.destructive ~= false) and " is-danger" or " is-primary"
    if which == "cancel" then
        ui.classes(cancelKey, "kiku-btn is-focused")
        ui.classes(confirmKey, "kiku-btn" .. confirmVariant)
        ui.focus(cancelKey)
    else
        ui.classes(cancelKey, "kiku-btn")
        ui.classes(confirmKey, "kiku-btn" .. confirmVariant .. " is-focused")
        ui.focus(confirmKey)
    end
end

local function moveAction(ui, delta)
    local count = #state.actionRows
    if count == 0 then return end
    local prevIndex = state.activeIndex
    local nextIndex = prevIndex + delta
    if nextIndex < 1 then
        nextIndex = count
    elseif nextIndex > count then
        nextIndex = 1
    end
    if nextIndex == prevIndex then return end
    local actions = state.model and state.model.actions or {}
    local prevRow = state.actionRows[prevIndex]
    if prevRow then
        local prevAct = actions[prevIndex]
        local base = prevAct and prevAct.destructive and "kiku-action-row is-danger" or "kiku-action-row"
        ui.classes(prevRow, base)
        ui.attr(prevRow, "aria-selected", "false")
    end
    state.activeIndex = nextIndex
    local nextRow = state.actionRows[nextIndex]
    if nextRow then
        local nextAct = actions[nextIndex]
        local base = nextAct and nextAct.destructive and "kiku-action-row is-danger is-active" or "kiku-action-row is-active"
        ui.classes(nextRow, base)
        ui.attr(nextRow, "aria-selected", "true")
        ui.scroll_into_view(nextRow, "nearest")
    end
end

local function renderHead(ui, gen, m)
    local headKey = track(gen .. "head")
    ui.el(headKey, "card", "div")
    ui.classes(headKey, "kiku-dlg-head")

    local icoKey = headKey .. "_ico"
    ui.el(icoKey, headKey, "span")
    local icoCls = "kiku-dlg-icon"
    if m.tone == "danger" then
        icoCls = icoCls .. " is-danger"
    elseif m.tone == "warn" then
        icoCls = icoCls .. " is-warn"
    elseif m.tone == "accent" then
        icoCls = icoCls .. " is-accent"
    end
    ui.classes(icoKey, icoCls)
    ui.icon(icoKey, safeIcon(m.icon))

    local titlesKey = headKey .. "_titles"
    ui.el(titlesKey, headKey, "div")
    ui.classes(titlesKey, "kiku-dlg-titles")

    local tKey = headKey .. "_title"
    ui.el(tKey, titlesKey, "div")
    ui.classes(tKey, "kiku-dlg-title")
    ui.text(tKey, m.title or "Kiku 助手")

    if m.subtitle and m.subtitle ~= "" then
        local sKey = headKey .. "_sub"
        ui.el(sKey, titlesKey, "div")
        ui.classes(sKey, "kiku-dlg-sub")
        ui.text(sKey, m.subtitle)
    end
end

local function renderActions(ui, gen, m)
    local bodyKey = track(gen .. "body")
    ui.el(bodyKey, "card", "div")
    ui.classes(bodyKey, "kiku-dlg-body")

    if m.path and m.path ~= "" then
        addPathBox(ui, bodyKey, gen .. "act", m.path, true)
    end

    if type(m.tags) == "table" and #m.tags > 0 then
        local tagsKey = gen .. "tags"
        ui.el(tagsKey, bodyKey, "div")
        ui.classes(tagsKey, "kiku-tags")
        for idx, tag in ipairs(m.tags) do
            local tk = tagsKey .. "_" .. tostring(idx)
            ui.el(tk, tagsKey, "span")
            local tcls = "kiku-tag"
            if tag.tone == "danger" then
                tcls = tcls .. " is-danger"
            elseif tag.tone == "warn" then
                tcls = tcls .. " is-warn"
            end
            ui.classes(tk, tcls)
            if tag.icon then
                local ik = tk .. "_i"
                ui.el(ik, tk, "span")
                ui.icon(ik, safeIcon(tag.icon))
            end
            local lk = tk .. "_l"
            ui.el(lk, tk, "span")
            ui.text(lk, tag.text or "")
        end
    end

    local listKey = gen .. "actions"
    ui.el(listKey, bodyKey, "div")
    ui.classes(listKey, "kiku-actions")
    ui.attr(listKey, "role", "listbox")
    ui.attr(listKey, "tabindex", "-1")

    local actions = m.actions or {}
    state.activeIndex = #actions > 0 and 1 or 0
    for idx, act in ipairs(actions) do
        if act.separatorBefore then
            local sepKey = gen .. "sep_" .. tostring(idx)
            ui.el(sepKey, listKey, "div")
            ui.classes(sepKey, "kiku-action-sep")
        end
        local rowKey = gen .. "act_" .. tostring(idx)
        ui.el(rowKey, listKey, "div")
        local cls = "kiku-action-row"
        if act.destructive then cls = cls .. " is-danger" end
        if idx == state.activeIndex then cls = cls .. " is-active" end
        ui.classes(rowKey, cls)
        ui.attr(rowKey, "role", "option")
        ui.attr(rowKey, "aria-selected", idx == state.activeIndex and "true" or "false")
        ui.bind(rowKey, "click")

        local icoKey = rowKey .. "_i"
        ui.el(icoKey, rowKey, "span")
        ui.classes(icoKey, "kiku-action-icon")
        ui.icon(icoKey, safeIcon(act.icon))

        local txtKey = rowKey .. "_t"
        ui.el(txtKey, rowKey, "div")
        ui.classes(txtKey, "kiku-action-text")

        local lblKey = rowKey .. "_l"
        ui.el(lblKey, txtKey, "div")
        ui.classes(lblKey, "kiku-action-label")
        ui.text(lblKey, act.label or "")

        if act.desc and act.desc ~= "" then
            local dKey = rowKey .. "_d"
            ui.el(dKey, txtKey, "div")
            ui.classes(dKey, "kiku-action-desc")
            ui.text(dKey, act.desc)
        end

        state.actionRows[idx] = rowKey
        state.actionIds[idx] = act.id
        state.keyToAction[rowKey] = act.id
    end

    local footKey = track(gen .. "foot")
    ui.el(footKey, "card", "div")
    ui.classes(footKey, "kiku-dlg-foot")
    local leftKey = footKey .. "_l"
    ui.el(leftKey, footKey, "div")
    ui.classes(leftKey, "kiku-dlg-foot-left")
    addHint(ui, leftKey, footKey .. "_h1", "↑↓", "选择")
    addHint(ui, leftKey, footKey .. "_h2", "↵", "执行")
    addHint(ui, leftKey, footKey .. "_h3", "Esc", "取消")

    local rightKey = footKey .. "_r"
    ui.el(rightKey, footKey, "div")
    ui.classes(rightKey, "kiku-dlg-foot-right")
    local cancelKey = addButton(ui, rightKey, gen .. "btn_cancel", "取消", { variant = "quiet" })
    state.keyToAction[cancelKey] = "__cancel__"
    return listKey
end

local function renderConfirm(ui, gen, m)
    local bodyKey = track(gen .. "body")
    ui.el(bodyKey, "card", "div")
    ui.classes(bodyKey, "kiku-dlg-body")

    if m.path and m.path ~= "" then
        addPathBox(ui, bodyKey, gen .. "cfm", m.path, true)
    end
    addNotice(ui, bodyKey, gen .. "cfm", m.notice)

    for sIdx, section in ipairs(m.sections or {}) do
        local secKey = gen .. "sec_" .. tostring(sIdx)
        ui.el(secKey, bodyKey, "div")
        ui.classes(secKey, "kiku-section")
        if section.title and section.title ~= "" then
            local shKey = secKey .. "_h"
            ui.el(shKey, secKey, "div")
            ui.classes(shKey, "kiku-section-head")
            local stKey = shKey .. "_t"
            ui.el(stKey, shKey, "span")
            ui.text(stKey, section.title)
            if section.count ~= nil then
                local scKey = shKey .. "_c"
                ui.el(scKey, shKey, "span")
                ui.classes(scKey, "kiku-section-count")
                ui.text(scKey, tostring(section.count))
            end
        end
        local dlKey = secKey .. "_l"
        ui.el(dlKey, secKey, "div")
        ui.classes(dlKey, "kiku-detail-list")
        for iIdx, item in ipairs(section.items or {}) do
            local ik = dlKey .. "_" .. tostring(iIdx)
            ui.el(ik, dlKey, "div")
            ui.classes(ik, "kiku-detail-item")
            if item.icon then
                local iconKey = ik .. "_i"
                ui.el(iconKey, ik, "span")
                ui.classes(iconKey, "kiku-detail-icon")
                ui.icon(iconKey, safeIcon(item.icon))
            end
            local cKey = ik .. "_c"
            ui.el(cKey, ik, "div")
            ui.classes(cKey, "kiku-detail-content")
            local pKey = ik .. "_p"
            ui.el(pKey, cKey, "div")
            ui.classes(pKey, "kiku-detail-primary")
            ui.text(pKey, item.primary or "")
            if item.secondary and item.secondary ~= "" then
                local scKey = ik .. "_s"
                ui.el(scKey, cKey, "div")
                ui.classes(scKey, "kiku-detail-secondary")
                ui.text(scKey, item.secondary)
            end
        end
    end

    local footKey = track(gen .. "foot")
    ui.el(footKey, "card", "div")
    ui.classes(footKey, "kiku-dlg-foot")
    local leftKey = footKey .. "_l"
    ui.el(leftKey, footKey, "div")
    ui.classes(leftKey, "kiku-dlg-foot-left")
    addHint(ui, leftKey, footKey .. "_h1", "←→", "切换")
    addHint(ui, leftKey, footKey .. "_h2", "Esc", "取消")

    local rightKey = footKey .. "_r"
    ui.el(rightKey, footKey, "div")
    ui.classes(rightKey, "kiku-dlg-foot-right")
    ui.shortcut(footKey, "left", "left")
    ui.shortcut(footKey, "right", "right")
    state.focusedButton = "cancel"
    local cancelKey = addButton(ui, rightKey, gen .. "btn_cancel", m.cancelLabel or "取消", {
        icon = "x",
        focused = true,
    })
    local confirmKey = addButton(ui, rightKey, gen .. "btn_confirm", m.confirmLabel or "确认", {
        variant = (m.destructive ~= false) and "danger" or "primary",
        icon = m.confirmIcon,
    })
    state.keyToAction[cancelKey] = "__cancel__"
    state.keyToAction[confirmKey] = "__confirm__"
    return cancelKey
end

local function renderRisk(ui, gen, m)
    local step = m.step or "review"
    local bodyKey = track(gen .. "body")
    ui.el(bodyKey, "card", "div")
    ui.classes(bodyKey, "kiku-dlg-body")

    if m.path and m.path ~= "" then
        addPathBox(ui, bodyKey, gen .. "rk", m.path, step == "review")
    end

    if step == "review" then
        addNotice(ui, bodyKey, gen .. "rn", {
            tone = "warn",
            icon = "warn",
            text = "只读风险清单：滚动阅读全部受影响内容；完成完整路径输入与外部确认后才会执行强制移除。",
        })
        if type(m.groups) == "table" and #m.groups > 0 then
            for gIdx, group in ipairs(m.groups) do
                local secKey = gen .. "rgrp_" .. tostring(gIdx)
                ui.el(secKey, bodyKey, "div")
                ui.classes(secKey, "kiku-section")
                local shKey = secKey .. "_h"
                ui.el(shKey, secKey, "div")
                ui.classes(shKey, "kiku-section-head")
                local stKey = shKey .. "_t"
                ui.el(stKey, shKey, "span")
                ui.text(stKey, group.title or "风险项")
                local scKey = shKey .. "_c"
                ui.el(scKey, shKey, "span")
                ui.classes(scKey, "kiku-section-count")
                ui.text(scKey, tostring(group.count or #(group.items or {})))

                local dlKey = secKey .. "_l"
                ui.el(dlKey, secKey, "div")
                ui.classes(dlKey, "kiku-detail-list")
                for iIdx, line in ipairs(group.items or {}) do
                    local ik = dlKey .. "_" .. tostring(iIdx)
                    ui.el(ik, dlKey, "div")
                    ui.classes(ik, "kiku-detail-item")
                    local pKey = ik .. "_p"
                    ui.el(pKey, ik, "div")
                    ui.classes(pKey, "kiku-detail-primary")
                    ui.text(pKey, line)
                end
                if group.overflowText and group.overflowText ~= "" then
                    local ok = dlKey .. "_more"
                    ui.el(ok, dlKey, "div")
                    ui.classes(ok, "kiku-detail-item")
                    local op = ok .. "_p"
                    ui.el(op, ok, "div")
                    ui.classes(op, "kiku-detail-secondary")
                    ui.text(op, group.overflowText)
                end
            end
        else
            addNotice(ui, bodyKey, gen .. "rempty", {
                icon = "info",
                text = "未发现可丢弃的本地文件或提交风险。",
            })
        end
        if m.truncatedNotice and m.truncatedNotice ~= "" then
            addNotice(ui, bodyKey, gen .. "rtrunc", {
                tone = "danger",
                icon = "warn",
                text = m.truncatedNotice,
            })
        end

        local footKey = track(gen .. "foot")
        ui.el(footKey, "card", "div")
        ui.classes(footKey, "kiku-dlg-foot")
        local leftKey = footKey .. "_l"
        ui.el(leftKey, footKey, "div")
        ui.classes(leftKey, "kiku-dlg-foot-left")
        addHint(ui, leftKey, footKey .. "_h1", "Esc", "取消")

        local rightKey = footKey .. "_r"
        ui.el(rightKey, footKey, "div")
        ui.classes(rightKey, "kiku-dlg-foot-right")
        ui.shortcut(footKey, "left", "left")
        ui.shortcut(footKey, "right", "right")
        state.focusedButton = "cancel"
        local cancelKey = addButton(ui, rightKey, gen .. "btn_cancel", "取消", {
            icon = "x",
            focused = true,
        })
        local nextKey = addButton(ui, rightKey, gen .. "btn_confirm", "继续：输入完整目标路径", {
            variant = "danger",
            icon = "pen",
        })
        state.keyToAction[cancelKey] = "__cancel__"
        state.keyToAction[nextKey] = "__next_step__"
        return cancelKey
    elseif step == "path" then
        addNotice(ui, bodyKey, gen .. "pn", {
            tone = "warn",
            icon = "pen",
            text = "请输入上方完整目标路径以确认继续；直接回车或路径不一致不会移除任何内容。",
        })
        if m.errorMessage and m.errorMessage ~= "" then
            addNotice(ui, bodyKey, gen .. "perr", {
                tone = "danger",
                icon = "shield-alert",
                text = m.errorMessage,
            })
        end
        local fgKey = gen .. "fg"
        ui.el(fgKey, bodyKey, "div")
        ui.classes(fgKey, "kiku-field-group")
        local flKey = fgKey .. "_l"
        ui.el(flKey, fgKey, "label")
        ui.classes(flKey, "kiku-field-label")
        ui.text(flKey, "目标 worktree 完整路径")
        local inpKey = gen .. "path_input"
        ui.el(inpKey, fgKey, "input")
        ui.classes(inpKey, "kiku-text-input")
        ui.attr(inpKey, "placeholder", "输入完整目标路径…")
        state.inputValue = m.initialInput or ""
        if state.inputValue ~= "" then
            ui.field(inpKey, state.inputValue)
        end
        ui.bind(inpKey, "input")

        local footKey = track(gen .. "foot")
        ui.el(footKey, "card", "div")
        ui.classes(footKey, "kiku-dlg-foot")
        local leftKey = footKey .. "_l"
        ui.el(leftKey, footKey, "div")
        ui.classes(leftKey, "kiku-dlg-foot-left")
        local backKey = addButton(ui, leftKey, gen .. "btn_back", "返回风险清单", { variant = "quiet" })
        state.keyToAction[backKey] = "__back_review__"

        local rightKey = footKey .. "_r"
        ui.el(rightKey, footKey, "div")
        ui.classes(rightKey, "kiku-dlg-foot-right")
        local cancelKey = addButton(ui, rightKey, gen .. "btn_cancel", "取消", { icon = "x" })
        local submitKey = addButton(ui, rightKey, gen .. "btn_submit_path", "下一步", {
            variant = "danger",
            icon = "check",
        })
        state.keyToAction[cancelKey] = "__cancel__"
        state.keyToAction[submitKey] = "__submit_path__"
        return inpKey
    else
        addNotice(ui, bodyKey, gen .. "en", {
            tone = "danger",
            icon = "shield-alert",
            text = "最终确认：请确认没有任何外部终端、编辑器或后台工具仍在使用此工作树目录。执行后将永久丢弃该目录内全部未提交、未跟踪、忽略文件及未完成 Git 操作状态（本地分支会保留）。",
        })
        local footKey = track(gen .. "foot")
        ui.el(footKey, "card", "div")
        ui.classes(footKey, "kiku-dlg-foot")
        local leftKey = footKey .. "_l"
        ui.el(leftKey, footKey, "div")
        ui.classes(leftKey, "kiku-dlg-foot-left")
        local backKey = addButton(ui, leftKey, gen .. "btn_back", "返回风险清单", { variant = "quiet" })
        state.keyToAction[backKey] = "__back_review__"

        local rightKey = footKey .. "_r"
        ui.el(rightKey, footKey, "div")
        ui.classes(rightKey, "kiku-dlg-foot-right")
        ui.shortcut(footKey, "left", "left")
        ui.shortcut(footKey, "right", "right")
        state.focusedButton = "cancel"
        local cancelKey = addButton(ui, rightKey, gen .. "btn_cancel", "取消", {
            icon = "x",
            focused = true,
        })
        local confirmKey = addButton(ui, rightKey, gen .. "btn_confirm", "确认无外部使用并强制移除", {
            variant = "danger",
            icon = "trash",
        })
        state.keyToAction[cancelKey] = "__cancel__"
        state.keyToAction[confirmKey] = "__confirm__"
        return cancelKey
    end
end

local function clearPickList(ui)
    for _, key in ipairs(state.pickListKeys) do
        ui.remove(key)
    end
    state.pickListKeys = {}
    state.pickRowKeys = {}
    state.pickKeyToId = {}
end

local function updatePickCount(ui)
    if not state.pickCountKey then return end
    local allItems = (state.model and state.model.items) or {}
    local total = #allItems
    local shown = #state.pickFiltered
    if state.pickQuery ~= "" then
        ui.text(state.pickCountKey, tostring(shown) .. " / " .. tostring(total))
    else
        ui.text(state.pickCountKey, tostring(total) .. " 项")
    end
end

local function renderPickList(ui)
    if not state.pickListContainer then return end
    clearPickList(ui)
    state.pickListGen += 1
    local pgen = "p" .. tostring(state.pickListGen) .. "_"
    local allItems = (state.model and state.model.items) or {}
    local tokens = tokenize(state.pickQuery)
    local filtered = {}
    for _, item in ipairs(allItems) do
        if matchesPick(item, tokens) then
            filtered[#filtered + 1] = item
        end
    end
    state.pickFiltered = filtered
    updatePickCount(ui)

    if #filtered == 0 then
        state.activeIndex = 0
        local emptyKey = pgen .. "empty"
        ui.el(emptyKey, state.pickListContainer, "div")
        ui.classes(emptyKey, "kiku-bar-empty")
        ui.text(emptyKey, state.pickQuery ~= "" and "没有匹配的选项" or "没有可选项")
        state.pickListKeys[#state.pickListKeys + 1] = emptyKey
        return
    end

    if state.activeIndex < 1 or state.activeIndex > #filtered then
        state.activeIndex = 1
    end

    local groupCounts = {}
    local groupOrder = {}
    for _, item in ipairs(filtered) do
        local g = item.group or ""
        if groupOrder[#groupOrder] ~= g then
            groupOrder[#groupOrder + 1] = g
            groupCounts[#groupOrder] = 1
        else
            groupCounts[#groupOrder] += 1
        end
    end

    local currentGroup = nil
    local groupOrdinal = 0
    for idx, item in ipairs(filtered) do
        local g = item.group or ""
        if g ~= currentGroup then
            currentGroup = g
            groupOrdinal += 1
            if g ~= "" then
                local gKey = pgen .. "grp_" .. tostring(groupOrdinal)
                ui.el(gKey, state.pickListContainer, "div")
                ui.classes(gKey, "kiku-bar-group")
                local gtKey = gKey .. "_t"
                ui.el(gtKey, gKey, "span")
                ui.classes(gtKey, "kiku-bar-group-title")
                ui.text(gtKey, g)
                local gcKey = gKey .. "_c"
                ui.el(gcKey, gKey, "span")
                ui.classes(gcKey, "kiku-bar-group-count")
                ui.text(gcKey, tostring(groupCounts[groupOrdinal]))
                state.pickListKeys[#state.pickListKeys + 1] = gKey
            end
        end

        local rowKey = pgen .. "row_" .. tostring(idx)
        ui.el(rowKey, state.pickListContainer, "div")
        local isSelected = idx == state.activeIndex
        ui.classes(rowKey, isSelected and "kiku-bar-row is-active" or "kiku-bar-row")
        ui.attr(rowKey, "role", "option")
        ui.attr(rowKey, "aria-selected", isSelected and "true" or "false")
        ui.bind(rowKey, "click")

        local icoKey = rowKey .. "_i"
        ui.el(icoKey, rowKey, "span")
        ui.classes(icoKey, "kiku-bar-icon")
        ui.icon(icoKey, safeIcon(item.icon or (state.model and state.model.icon) or "sparkle"))

        local mainKey = rowKey .. "_m"
        ui.el(mainKey, rowKey, "div")
        ui.classes(mainKey, "kiku-bar-main")

        local titleLineKey = rowKey .. "_tl"
        ui.el(titleLineKey, mainKey, "div")
        ui.classes(titleLineKey, "kiku-bar-title-line")
        local titleKey = rowKey .. "_t"
        ui.el(titleKey, titleLineKey, "span")
        ui.classes(titleKey, "kiku-bar-title")
        ui.text(titleKey, item.label or "")

        if item.detail and item.detail ~= "" then
            local detailKey = rowKey .. "_d"
            ui.el(detailKey, mainKey, "div")
            ui.classes(detailKey, "kiku-pick-detail")
            ui.text(detailKey, item.detail)
        end

        state.pickListKeys[#state.pickListKeys + 1] = rowKey
        state.pickRowKeys[idx] = rowKey
        state.pickKeyToId[rowKey] = item.id
    end
end

local function movePick(ui, delta)
    local count = #state.pickFiltered
    if count == 0 then return end
    local prevIndex = state.activeIndex
    local nextIndex = prevIndex + delta
    if nextIndex < 1 then
        nextIndex = count
    elseif nextIndex > count then
        nextIndex = 1
    end
    if nextIndex == prevIndex then return end
    local prevKey = state.pickRowKeys[prevIndex]
    if prevKey then
        ui.classes(prevKey, "kiku-bar-row")
        ui.attr(prevKey, "aria-selected", "false")
    end
    state.activeIndex = nextIndex
    local nextKey = state.pickRowKeys[nextIndex]
    if nextKey then
        ui.classes(nextKey, "kiku-bar-row is-active")
        ui.attr(nextKey, "aria-selected", "true")
        ui.scroll_into_view(nextKey, "nearest")
    end
end

local function renderPick(ui, gen, m)
    state.pickQuery = ""
    state.activeIndex = 1

    local headKey = track(gen .. "phead")
    ui.el(headKey, "card", "div")
    ui.classes(headKey, "kiku-bar-head")

    local sicoKey = headKey .. "_i"
    ui.el(sicoKey, headKey, "span")
    ui.classes(sicoKey, "kiku-bar-search-icon")
    ui.icon(sicoKey, safeIcon(m.icon or "search"))

    local searchKey = headKey .. "_in"
    ui.el(searchKey, headKey, "input")
    ui.classes(searchKey, "kiku-bar-input")
    ui.attr(searchKey, "placeholder", m.placeholder or "输入筛选…")
    ui.bind(searchKey, "input")

    local countKey = headKey .. "_cnt"
    ui.el(countKey, headKey, "span")
    ui.classes(countKey, "kiku-bar-count")
    state.pickCountKey = countKey

    local listKey = track(gen .. "plist")
    ui.el(listKey, "card", "div")
    ui.classes(listKey, "kiku-bar-list")
    ui.attr(listKey, "role", "listbox")
    state.pickListContainer = listKey

    renderPickList(ui)

    local footKey = track(gen .. "pfoot")
    ui.el(footKey, "card", "div")
    ui.classes(footKey, "kiku-bar-foot")

    local hintsKey = footKey .. "_h"
    ui.el(hintsKey, footKey, "div")
    ui.classes(hintsKey, "kiku-hints")
    addHint(ui, hintsKey, footKey .. "_h1", "↑↓", "选择")
    addHint(ui, hintsKey, footKey .. "_h2", "↵", m.action or "确认")
    addHint(ui, hintsKey, footKey .. "_h3", "Esc", "取消")

    local brandKey = footKey .. "_b"
    ui.el(brandKey, footKey, "span")
    ui.text(brandKey, m.brand or "Kiku 助手")

    return searchKey
end

local function renderPrompt(ui, gen, m)
    local bodyKey = track(gen .. "body")
    ui.el(bodyKey, "card", "div")
    ui.classes(bodyKey, "kiku-dlg-body")

    addNotice(ui, bodyKey, gen .. "prn", m.notice)

    local fgKey = gen .. "pfg"
    ui.el(fgKey, bodyKey, "div")
    ui.classes(fgKey, "kiku-field-group")

    if m.fieldLabel and m.fieldLabel ~= "" then
        local flKey = fgKey .. "_l"
        ui.el(flKey, fgKey, "label")
        ui.classes(flKey, "kiku-field-label")
        ui.text(flKey, m.fieldLabel)
    end

    local inpKey = gen .. "prompt_input"
    ui.el(inpKey, fgKey, "input")
    ui.classes(inpKey, "kiku-text-input")
    ui.attr(inpKey, "placeholder", m.inputPlaceholder or m.placeholder or "请输入…")
    state.inputValue = m.value or ""
    if state.inputValue ~= "" then
        ui.field(inpKey, state.inputValue)
    end
    ui.bind(inpKey, "input")

    local footKey = track(gen .. "foot")
    ui.el(footKey, "card", "div")
    ui.classes(footKey, "kiku-dlg-foot")
    local leftKey = footKey .. "_l"
    ui.el(leftKey, footKey, "div")
    ui.classes(leftKey, "kiku-dlg-foot-left")
    addHint(ui, leftKey, footKey .. "_h1", "↵", m.action or "确认")
    addHint(ui, leftKey, footKey .. "_h2", "Esc", "取消")

    local rightKey = footKey .. "_r"
    ui.el(rightKey, footKey, "div")
    ui.classes(rightKey, "kiku-dlg-foot-right")
    local cancelKey = addButton(ui, rightKey, gen .. "btn_cancel", "取消", { icon = "x" })
    local submitKey = addButton(ui, rightKey, gen .. "btn_submit_prompt", m.action or "确认", {
        variant = "primary",
        icon = "check",
    })
    state.keyToAction[cancelKey] = "__cancel__"
    state.keyToAction[submitKey] = "__submit_prompt__"
    return inpKey
end

local function render(ui, m, isMount)
    clearDynamic(ui)
    state.model = m
    state.generation += 1
    local gen = "d" .. tostring(state.generation) .. "_"

    local cardClass = "kiku-modal is-dialog"
    if m.mode == "pick" then
        cardClass = "kiku-modal"
    elseif m.compact then
        cardClass = "kiku-modal is-dialog is-compact"
    end
    ui.classes("card", cardClass)
    ui.attr("card", "aria-label", m.title or m.placeholder or "Kiku 助手")

    local focusKey
    if m.mode == "pick" then
        focusKey = renderPick(ui, gen, m)
    elseif m.mode == "prompt" then
        renderHead(ui, gen, m)
        focusKey = renderPrompt(ui, gen, m)
    else
        renderHead(ui, gen, m)
        if m.mode == "actions" then
            focusKey = renderActions(ui, gen, m)
        elseif m.mode == "risk" then
            focusKey = renderRisk(ui, gen, m)
        else
            focusKey = renderConfirm(ui, gen, m)
        end
    end

    if isMount then
        ui.layer("card", "modal", { trap = "modal", focus = focusKey })
    elseif focusKey then
        ui.focus(focusKey)
    end
end

function M.mount(ui, model)
    ui.el("card", "", "div")
    ui.attr("card", "role", "dialog")
    ui.shortcut("card", "down", "next")
    ui.shortcut("card", "ctrl+n", "next")
    ui.shortcut("card", "up", "prev")
    ui.shortcut("card", "ctrl+p", "prev")
    ui.shortcut("card", "enter", "submit")
    ui.shortcut("card", "escape", "cancel", { label = "取消当前对话框", category = "Kiku 助手" })
    render(ui, model or {}, true)
end

function M.update(ui, model)
    render(ui, model or {}, false)
end

function M.event(ui, ev)
    local m = state.model or {}
    if ev.ev == "input" then
        if m.mode == "pick" then
            state.pickQuery = ev.value or ""
            state.activeIndex = 1
            renderPickList(ui)
        else
            state.inputValue = ev.value or ""
        end
        return
    end
    if ev.ev == "shortcut" then
        if ev.value == "cancel" then
            ui.send("dialog", "cancel", "")
            return
        end
        if m.mode == "pick" then
            if ev.value == "next" then
                movePick(ui, 1)
            elseif ev.value == "prev" then
                movePick(ui, -1)
            elseif ev.value == "submit" then
                local selected = state.pickFiltered[state.activeIndex]
                if selected then
                    ui.send("dialog", "pick_select", tostring(selected.id))
                end
            end
            return
        end
        if m.mode == "prompt" then
            if ev.value == "submit" then
                ui.send("dialog", "prompt_submit", state.inputValue)
            end
            return
        end
        if m.mode == "actions" then
            if ev.value == "next" then
                moveAction(ui, 1)
            elseif ev.value == "prev" then
                moveAction(ui, -1)
            elseif ev.value == "submit" then
                local id = state.actionIds[state.activeIndex]
                if id then ui.send("dialog", "action", id) end
            end
            return
        end
        if m.mode == "risk" and m.step == "path" then
            if ev.value == "submit" then
                ui.send("dialog", "submit_path", state.inputValue)
            end
            return
        end
        if ev.value == "left" or ev.value == "prev" then
            setButtonFocus(ui, "cancel")
            return
        elseif ev.value == "right" or ev.value == "next" then
            setButtonFocus(ui, "confirm")
            return
        elseif ev.value == "submit" then
            if state.focusedButton == "confirm" then
                if m.mode == "risk" and (m.step == nil or m.step == "review") then
                    ui.send("dialog", "next_step", "")
                else
                    ui.send("dialog", "confirm", "")
                end
            else
                ui.send("dialog", "cancel", "")
            end
            return
        end
    end
    if ev.ev == "click" then
        if m.mode == "pick" then
            local id = state.pickKeyToId[ev.key]
            if id ~= nil then
                ui.send("dialog", "pick_select", tostring(id))
                return
            end
        end
        local act = state.keyToAction[ev.key]
        if not act then return end
        if act == "__cancel__" then
            ui.send("dialog", "cancel", "")
        elseif act == "__confirm__" then
            ui.send("dialog", "confirm", "")
        elseif act == "__copy__" then
            ui.send("dialog", "copy", m.path or "")
        elseif act == "__next_step__" then
            ui.send("dialog", "next_step", "")
        elseif act == "__back_review__" then
            ui.send("dialog", "back_review", "")
        elseif act == "__submit_path__" then
            ui.send("dialog", "submit_path", state.inputValue)
        elseif act == "__submit_prompt__" then
            ui.send("dialog", "prompt_submit", state.inputValue)
        else
            ui.send("dialog", "action", act)
        end
    end
end

return M
