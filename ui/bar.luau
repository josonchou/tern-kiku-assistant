-- Kiku Bar v2 原生 Liquid Glass 模态 UI（[ui.bar]）
-- 左右双栏（窄屏自动折叠）：
--   左侧：Filter Tabs + @/#/~ 语义搜索 + 分组保持 + 命中高亮 + Tab色点 + 状态两极化 + ⌘1–9
--   右侧：实时只读预览（Agent 对话 / 终端尾部 / 文件 / 浏览器 / Git）+ #PaneID 复制 + 行内快回 + ⌘K 原地动作
local M = {}

local ALLOWED_ICONS = {
    sparkle = true, search = true, terminal = true, branch = true, folder = true,
    box = true, commit = true, ["file-code"] = true, globe = true, database = true,
    cards = true, puzzle = true, canvas = true, grid = true, activity = true,
    gauge = true, monitor = true, note = true, ["app-claude"] = true, ["app-codex"] = true,
    ["app-hermes"] = true, ["app-omp"] = true,
    ["provider-google-antigravity"] = true, ["provider-github-copilot"] = true,
    ["provider-gemini"] = true, ["provider-opencode"] = true, ["provider-cursor"] = true,
    check = true, x = true,
    ["x-circle"] = true, trash = true, ["shield-alert"] = true, warn = true,
    eye = true, pen = true, open = true, plus = true, list = true,
    ["tabs-h"] = true, copy = true, ["chev-r"] = true, lock = true, info = true,
    hash = true, send = true, stop = true, more = true, pin = true,
}

local FILTER_TABS = {
    { id = "all", label = "全部" },
    { id = "attention", label = "待处理", dot = true },
    { id = "agent", label = "Agent" },
    { id = "terminal", label = "终端" },
    { id = "panel", label = "面板" },
    { id = "parked", label = "已停放" },
}

local state = {
    items = {},
    filtered = {},
    query = "",
    activeTab = "all",
    activePane = nil,
    mruPane = nil,
    preview = nil,
    replyOpen = false,
    replyText = "",
    actionMenuOpen = false,
    actionMenuIndex = 1,
    actionMenuEntries = {},
    -- DOM tracking
    chipKeys = {},
    chipGen = 0,
    tabKeys = {},
    tabGen = 0,
    listKeys = {},
    listGen = 0,
    rowKeys = {},
    keyToPane = {},
    keyToTab = {},
    previewKeys = {},
    previewGen = 0,
    previewActions = {},
    menuKeys = {},
    menuGen = 0,
    menuKeyToAct = {},
    requestedPreviewPane = nil,
}

local function safeIcon(name)
    if type(name) == "string" and ALLOWED_ICONS[name] then
        return name
    end
    return "puzzle"
end

local function clearKeys(ui, list)
    for _, key in ipairs(list) do
        ui.remove(key)
    end
end

local function isAttention(item)
    return item.status == "waiting" or item.status == "error" or item.alert == true
end

local function matchesScope(item, scope)
    if scope == "all" then return true end
    if scope == "attention" then return isAttention(item) end
    if scope == "agent" then return item.agent == true or item.kind == "agent" end
    if scope == "terminal" then return item.kind == "terminal" end
    if scope == "panel" then
        return item.agent ~= true and item.kind ~= "agent" and item.kind ~= "terminal"
    end
    if scope == "git" then return item.kind == "git" end
    if scope == "file" then return item.kind == "file" end
    if scope == "browser" then return item.kind == "browser" end
    if scope == "parked" then return item.parked == true end
    if scope == "remote" then return item.hostKind == "remote" end
    return true
end

local function parseQuery(raw)
    local out = { scope = nil, branches = {}, projects = {}, terms = {}, chips = {} }
    if type(raw) ~= "string" or raw == "" then return out end
    for token in string.gmatch(raw, "%S+") do
        local low = string.lower(token)
        if low == "@w" or low == "@wait" or low == "@waiting" then
            out.scope = "attention"
            out.chips[#out.chips + 1] = "@待处理"
        elseif low == "@a" or low == "@agent" then
            out.scope = "agent"
            out.chips[#out.chips + 1] = "@Agent"
        elseif low == "@t" or low == "@term" then
            out.scope = "terminal"
            out.chips[#out.chips + 1] = "@终端"
        elseif low == "@r" or low == "@remote" then
            out.scope = "remote"
            out.chips[#out.chips + 1] = "@远程"
        elseif low == "@p" or low == "@parked" then
            out.scope = "parked"
            out.chips[#out.chips + 1] = "@停放"
        elseif low == "@g" or low == "@git" then
            out.scope = "git"
            out.chips[#out.chips + 1] = "@Git"
        elseif low == "@f" or low == "@file" then
            out.scope = "file"
            out.chips[#out.chips + 1] = "@文件"
        elseif low == "@b" or low == "@browser" then
            out.scope = "browser"
            out.chips[#out.chips + 1] = "@浏览器"
        elseif low == "@o" or low == "@panel" then
            out.scope = "panel"
            out.chips[#out.chips + 1] = "@面板"
        elseif token:sub(1, 1) == "#" and #token > 1 then
            local tail = token:sub(2)
            -- 纯数字形如 #2040109465647 视为 Pane ID 搜索，其余视为分支筛选
            if tail:match("^%d+$") then
                out.terms[#out.terms + 1] = low
            else
                out.branches[#out.branches + 1] = string.lower(tail)
                out.chips[#out.chips + 1] = token
            end
        elseif token:sub(1, 1) == "~" and #token > 1 then
            out.projects[#out.projects + 1] = string.lower(token:sub(2))
            out.chips[#out.chips + 1] = token
        else
            out.terms[#out.terms + 1] = low
        end
    end
    return out
end

local function matchesItem(item, parsed)
    local effectiveScope = parsed.scope or state.activeTab
    if not matchesScope(item, effectiveScope) then return false end
    for _, br in ipairs(parsed.branches) do
        local itemBr = string.lower(item.branch or "")
        if not string.find(itemBr, br, 1, true) then return false end
    end
    for _, pr in ipairs(parsed.projects) do
        local hay = string.lower((item.project or "") .. " " .. (item.cwd or ""))
        if not string.find(hay, pr, 1, true) then return false end
    end
    local haystack = item.searchText or ""
    for _, term in ipairs(parsed.terms) do
        if not string.find(haystack, term, 1, true) then return false end
    end
    return true
end

local function collectHighlightTerms(parsed)
    local terms = {}
    for _, t in ipairs(parsed.terms) do
        if #t > 0 then terms[#terms + 1] = t end
    end
    for _, t in ipairs(parsed.branches) do
        if #t > 0 then terms[#terms + 1] = t end
    end
    for _, t in ipairs(parsed.projects) do
        if #t > 0 then terms[#terms + 1] = t end
    end
    return terms
end

-- 将文本拆分为普通片段与高亮片段，纯字面量匹配，无命中时不增加额外节点。
local function renderHighlighted(ui, parentKey, prefix, text, terms)
    local src = tostring(text or "")
    if src == "" or #terms == 0 then
        ui.text(parentKey, src)
        return
    end
    local lower = string.lower(src)
    local spans = {}
    for _, term in ipairs(terms) do
        local startAt = 1
        while startAt <= #lower do
            local s, e = string.find(lower, term, startAt, true)
            if not s then break end
            spans[#spans + 1] = { s = s, e = e }
            startAt = e + 1
        end
    end
    if #spans == 0 then
        ui.text(parentKey, src)
        return
    end
    table.sort(spans, function(a, b)
        if a.s ~= b.s then return a.s < b.s end
        return a.e < b.e
    end)
    local merged = { spans[1] }
    for i = 2, #spans do
        local cur = spans[i]
        local last = merged[#merged]
        if cur.s <= last.e + 1 then
            if cur.e > last.e then last.e = cur.e end
        else
            merged[#merged + 1] = cur
        end
    end
    local cursor = 1
    local segIdx = 0
    for _, sp in ipairs(merged) do
        if sp.s > cursor then
            segIdx += 1
            local k = prefix .. "_s" .. tostring(segIdx)
            ui.el(k, parentKey, "span")
            ui.text(k, src:sub(cursor, sp.s - 1))
        end
        segIdx += 1
        local hk = prefix .. "_h" .. tostring(segIdx)
        ui.el(hk, parentKey, "span")
        ui.classes(hk, "kb-hl")
        ui.text(hk, src:sub(sp.s, sp.e))
        cursor = sp.e + 1
    end
    if cursor <= #src then
        segIdx += 1
        local k = prefix .. "_s" .. tostring(segIdx)
        ui.el(k, parentKey, "span")
        ui.text(k, src:sub(cursor))
    end
end

local function findActiveItem()
    if state.activePane == nil then return nil, 0 end
    for idx, item in ipairs(state.filtered) do
        if item.pane == state.activePane then
            return item, idx
        end
    end
    return nil, 0
end

local function schedulePreviewFetch(ui)
    local active = findActiveItem()
    if not active or active.pane == nil then return end
    if state.preview and state.preview.pane == active.pane then
        state.requestedPreviewPane = active.pane
        return
    end
    if state.requestedPreviewPane == active.pane then
        return
    end
    state.requestedPreviewPane = active.pane
    ui.send("bar", "preview", tostring(active.pane))
end

local function addChip(ui, parent, prefix, iconName, text, terms, extraClass)
    ui.el(prefix, parent, "span")
    if extraClass and extraClass ~= "" then
        ui.classes(prefix, "kiku-bar-chip " .. extraClass)
    else
        ui.classes(prefix, "kiku-bar-chip")
    end
    if iconName then
        local icoKey = prefix .. "_i"
        ui.el(icoKey, prefix, "span")
        ui.classes(icoKey, "kiku-bar-chip-icon")
        ui.icon(icoKey, safeIcon(iconName))
    end
    local txtKey = prefix .. "_t"
    ui.el(txtKey, prefix, "span")
    ui.classes(txtKey, "kiku-bar-chip-text")
    renderHighlighted(ui, txtKey, txtKey, text, terms or {})
end

local function statusDisplay(item)
    if item.status == "waiting" then
        return "is-waiting", "waiting", true
    end
    if item.status == "error" then
        return "is-error", "error", true
    end
    if item.status == "working" then
        local label = "working"
        if type(item.runningSec) == "number" and item.runningSec > 0 then
            label = "working " .. tostring(item.runningSec) .. "s"
        end
        return "is-working", label, true
    end
    if item.status == "exited" then
        return "is-exited", "exited", false
    end
    -- idle 降噪：不在右侧堆叠视觉噪声
    return nil, nil, false
end

local function renderSyntaxChips(ui, parsed)
    clearKeys(ui, state.chipKeys)
    state.chipKeys = {}
    state.chipGen += 1
    local cgen = "sc" .. tostring(state.chipGen) .. "_"
    for idx, label in ipairs(parsed.chips) do
        local k = cgen .. tostring(idx)
        ui.el(k, "syntax_chips", "span")
        ui.classes(k, "kb-syntax-chip")
        ui.text(k, label)
        state.chipKeys[#state.chipKeys + 1] = k
    end
end

local function renderFilterTabs(ui, parsed)
    clearKeys(ui, state.tabKeys)
    state.tabKeys = {}
    state.keyToTab = {}
    state.tabGen += 1
    local tgen = "ft" .. tostring(state.tabGen) .. "_"
    local activeScope = parsed.scope or state.activeTab

    for _, tab in ipairs(FILTER_TABS) do
        local count = 0
        for _, item in ipairs(state.items) do
            if matchesScope(item, tab.id) then count += 1 end
        end
        local key = tgen .. tab.id
        ui.el(key, "filter_tabs", "button")
        ui.attr(key, "type", "button")
        local cls = "kb-tab"
        if activeScope == tab.id then cls = cls .. " is-active" end
        if tab.id == "attention" and count > 0 then cls = cls .. " has-alert" end
        ui.classes(key, cls)
        ui.bind(key, "click")

        if tab.dot and count > 0 then
            local dk = key .. "_d"
            ui.el(dk, key, "span")
            ui.classes(dk, "kb-tab-dot")
        end
        local lk = key .. "_l"
        ui.el(lk, key, "span")
        ui.text(lk, tab.label)
        local nk = key .. "_n"
        ui.el(nk, key, "span")
        ui.classes(nk, "kb-tab-num")
        ui.text(nk, tostring(count))

        state.tabKeys[#state.tabKeys + 1] = key
        state.keyToTab[key] = tab.id
    end

    local spKey = tgen .. "sp"
    ui.el(spKey, "filter_tabs", "span")
    ui.classes(spKey, "kb-tabs-spacer")
    state.tabKeys[#state.tabKeys + 1] = spKey

    local tipKey = tgen .. "tip"
    ui.el(tipKey, "filter_tabs", "span")
    ui.classes(tipKey, "kb-syntax-tip")
    ui.text(tipKey, "@w @a @t @g @f #branch")
    state.tabKeys[#state.tabKeys + 1] = tipKey
end

local renderPreview
local renderActionMenu

local function renderList(ui, parsed)
    clearKeys(ui, state.listKeys)
    state.listKeys = {}
    state.rowKeys = {}
    state.keyToPane = {}
    state.listGen += 1
    local gen = "g" .. tostring(state.listGen) .. "_"

    local filtered = {}
    for _, item in ipairs(state.items) do
        if matchesItem(item, parsed) then
            filtered[#filtered + 1] = item
        end
    end
    state.filtered = filtered

    local total = #state.items
    local shown = #filtered
    if state.query ~= "" or state.activeTab ~= "all" or parsed.scope ~= nil then
        ui.text("count", tostring(shown) .. " / " .. tostring(total))
    else
        ui.text("count", tostring(total) .. " 项")
    end

    -- 维持当前选中的 pane；若已不在结果集，回退第一项
    local activeItem = findActiveItem()
    if not activeItem then
        if #filtered > 0 then
            state.activePane = filtered[1].pane
        else
            state.activePane = nil
        end
    end

    if #filtered == 0 then
        local emptyKey = gen .. "empty"
        ui.el(emptyKey, "list", "div")
        ui.classes(emptyKey, "kiku-bar-empty")
        ui.text(emptyKey, state.query ~= "" and "没有匹配的窗格或 Agent" or "当前分类暂无窗格")
        state.listKeys[#state.listKeys + 1] = emptyKey
        return
    end

    local hlTerms = collectHighlightTerms(parsed)

    -- 统计连续分组（A1：搜索时依然保持 Tab/Session 分组）
    local groupCounts = {}
    local groupColors = {}
    local groupOrder = {}
    for _, item in ipairs(filtered) do
        local g = item.group or ""
        if groupOrder[#groupOrder] ~= g then
            groupOrder[#groupOrder + 1] = g
            groupCounts[#groupOrder] = 1
            groupColors[#groupOrder] = item.tabColor
        else
            groupCounts[#groupOrder] += 1
            if not groupColors[#groupOrder] and item.tabColor then
                groupColors[#groupOrder] = item.tabColor
            end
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
                local gKey = gen .. "grp_" .. tostring(groupOrdinal)
                ui.el(gKey, "list", "div")
                ui.classes(gKey, "kiku-bar-group")
                local tColor = groupColors[groupOrdinal]
                if tColor and tColor ~= "" then
                    local dotKey = gKey .. "_dot"
                    ui.el(dotKey, gKey, "span")
                    ui.classes(dotKey, "kb-tab-color kb-tc-" .. tColor)
                end
                local gtKey = gKey .. "_t"
                ui.el(gtKey, gKey, "span")
                ui.classes(gtKey, "kiku-bar-group-title")
                renderHighlighted(ui, gtKey, gtKey, g, hlTerms)
                local gcKey = gKey .. "_c"
                ui.el(gcKey, gKey, "span")
                ui.classes(gcKey, "kiku-bar-group-count")
                ui.text(gcKey, tostring(groupCounts[groupOrdinal]))
                state.listKeys[#state.listKeys + 1] = gKey
            end
        end

        local isSelected = item.pane == state.activePane
        local rowKey = gen .. "row_" .. tostring(idx)
        ui.el(rowKey, "list", "div")
        local rcls = "kiku-bar-row"
        if isSelected then rcls = rcls .. " is-active" end
        if item.status == "waiting" then
            rcls = rcls .. " is-waiting"
        elseif item.status == "error" then
            rcls = rcls .. " is-error"
        end
        ui.classes(rowKey, rcls)
        ui.attr(rowKey, "role", "option")
        ui.attr(rowKey, "aria-selected", isSelected and "true" or "false")
        ui.bind(rowKey, "click")

        local icoKey = rowKey .. "_ico"
        ui.el(icoKey, rowKey, "span")
        ui.classes(icoKey, "kiku-bar-icon")
        ui.icon(icoKey, safeIcon(item.icon))
        if item.alert == true then
            local adKey = rowKey .. "_al"
            ui.el(adKey, icoKey, "span")
            ui.classes(adKey, "kb-alert-dot")
        end

        local mainKey = rowKey .. "_main"
        ui.el(mainKey, rowKey, "div")
        ui.classes(mainKey, "kiku-bar-main")

        local titleLineKey = rowKey .. "_tl"
        ui.el(titleLineKey, mainKey, "div")
        ui.classes(titleLineKey, "kiku-bar-title-line")
        local titleKey = rowKey .. "_t"
        ui.el(titleKey, titleLineKey, "span")
        ui.classes(titleKey, "kiku-bar-title")
        renderHighlighted(ui, titleKey, titleKey, item.title or "", hlTerms)

        if item.disambiguator and item.disambiguator ~= "" then
            local disKey = rowKey .. "_d"
            ui.el(disKey, titleLineKey, "span")
            ui.classes(disKey, "kiku-bar-disambig")
            ui.text(disKey, item.disambiguator)
        end
        if item.model and item.model ~= "" then
            local mKey = rowKey .. "_mod"
            ui.el(mKey, titleLineKey, "span")
            ui.classes(mKey, "kb-model-pill")
            renderHighlighted(ui, mKey, mKey, item.model, hlTerms)
        elseif item.kindBadge and item.kindBadge ~= "" then
            local kbKey = rowKey .. "_kb"
            ui.el(kbKey, titleLineKey, "span")
            ui.classes(kbKey, "kb-model-pill")
            renderHighlighted(ui, kbKey, kbKey, item.kindBadge, hlTerms)
        end
        if state.query == "" and state.mruPane ~= nil and item.pane == state.mruPane then
            local mruKey = rowKey .. "_mru"
            ui.el(mruKey, titleLineKey, "span")
            ui.classes(mruKey, "kb-mru-pill")
            ui.text(mruKey, "上次")
        elseif item.current == true then
            local curKey = rowKey .. "_cur"
            ui.el(curKey, titleLineKey, "span")
            ui.classes(curKey, "kb-cur-pill")
            ui.text(curKey, "当前")
        end

        local hasMeta = (item.branch and item.branch ~= "")
            or (item.cwd and item.cwd ~= "")
            or (item.project and item.project ~= "" and item.project ~= item.cwd)
            or item.parked == true
            or (item.hostName and item.hostName ~= "")
            or (item.url and item.url ~= "")
        if hasMeta then
            local metaKey = rowKey .. "_meta"
            ui.el(metaKey, mainKey, "div")
            ui.classes(metaKey, "kiku-bar-meta")
            if item.branch and item.branch ~= "" then
                addChip(ui, metaKey, rowKey .. "_br", "branch", item.branch, hlTerms)
            end
            if item.cwd and item.cwd ~= "" then
                addChip(ui, metaKey, rowKey .. "_cwd", "folder", item.cwd, hlTerms)
            end
            if item.project and item.project ~= "" and item.project ~= item.cwd then
                addChip(ui, metaKey, rowKey .. "_prj", "box", item.project, hlTerms)
            end
            if item.parked == true then
                addChip(ui, metaKey, rowKey .. "_pk", nil, "parked", hlTerms, "is-parked")
            end
            if item.hostName and item.hostName ~= "" then
                addChip(ui, metaKey, rowKey .. "_h", "globe", item.hostName, hlTerms, "is-host")
            end
            if (not item.branch or item.branch == "") and (not item.cwd or item.cwd == "")
                and item.url and item.url ~= "" then
                addChip(ui, metaKey, rowKey .. "_url", "globe", item.url, hlTerms, "is-host")
            end
        end

        local rightKey = rowKey .. "_r"
        ui.el(rightKey, rowKey, "div")
        ui.classes(rightKey, "kiku-bar-right")
        local stCls, stLabel, showDot = statusDisplay(item)
        if stCls and stLabel then
            local stKey = rowKey .. "_st"
            ui.el(stKey, rightKey, "span")
            ui.classes(stKey, "kiku-bar-status " .. stCls)
            if showDot then
                local dotKey = rowKey .. "_dot"
                ui.el(dotKey, stKey, "span")
                ui.classes(dotKey, "kiku-bar-dot")
            end
            local stTxt = rowKey .. "_stt"
            ui.el(stTxt, stKey, "span")
            ui.text(stTxt, stLabel)
        end
        if idx <= 9 then
            local numKey = rowKey .. "_num"
            ui.el(numKey, rightKey, "span")
            ui.classes(numKey, "kb-num")
            ui.text(numKey, "⌘" .. tostring(idx))
        end

        state.listKeys[#state.listKeys + 1] = rowKey
        state.rowKeys[idx] = rowKey
        state.keyToPane[rowKey] = item.pane
    end
end

local function addPreviewPill(ui, parent, key, iconName, text, extraClass, clickableAction)
    ui.el(key, parent, "span")
    local cls = "pv-pill"
    if extraClass and extraClass ~= "" then cls = cls .. " " .. extraClass end
    ui.classes(key, cls)
    if iconName then
        local ik = key .. "_i"
        ui.el(ik, key, "span")
        ui.classes(ik, "pv-pill-ico")
        ui.icon(ik, safeIcon(iconName))
    end
    local tk = key .. "_t"
    ui.el(tk, key, "span")
    ui.text(tk, text)
    if clickableAction then
        ui.bind(key, "click")
        state.previewActions[key] = clickableAction
    end
end

local function addPreviewButton(ui, parent, key, label, kbd, variant, actionId)
    ui.el(key, parent, "button")
    ui.attr(key, "type", "button")
    local cls = "kb-btn"
    if variant and variant ~= "" then cls = cls .. " " .. variant end
    ui.classes(key, cls)
    ui.bind(key, "click")
    local lk = key .. "_l"
    ui.el(lk, key, "span")
    ui.text(lk, label)
    if kbd and kbd ~= "" then
        local kk = key .. "_k"
        ui.el(kk, key, "span")
        ui.classes(kk, "kb-kbd-mini")
        ui.text(kk, kbd)
    end
    state.previewActions[key] = actionId
end

renderPreview = function(ui)
    clearKeys(ui, state.previewKeys)
    state.previewKeys = {}
    state.previewActions = {}
    state.previewGen += 1
    local pgen = "pv" .. tostring(state.previewGen) .. "_"

    local item = findActiveItem()
    if not item then
        local ek = pgen .. "empty"
        ui.el(ek, "preview", "div")
        ui.classes(ek, "kiku-bar-empty")
        ui.text(ek, "选中左侧任意窗格以预览实时内容")
        state.previewKeys[#state.previewKeys + 1] = ek
        return
    end

    -- 预览头部
    local headKey = pgen .. "head"
    ui.el(headKey, "preview", "div")
    ui.classes(headKey, "pv-head")
    state.previewKeys[#state.previewKeys + 1] = headKey

    local titleRowKey = headKey .. "_tr"
    ui.el(titleRowKey, headKey, "div")
    ui.classes(titleRowKey, "pv-title-row")
    local titleKey = headKey .. "_t"
    ui.el(titleKey, titleRowKey, "span")
    ui.classes(titleKey, "pv-title")
    ui.text(titleKey, item.title or "")

    local stCls, stLabel, showDot = statusDisplay(item)
    if stCls and stLabel then
        local stKey = headKey .. "_st"
        ui.el(stKey, titleRowKey, "span")
        ui.classes(stKey, "kiku-bar-status " .. stCls)
        if showDot then
            local dk = stKey .. "_d"
            ui.el(dk, stKey, "span")
            ui.classes(dk, "kiku-bar-dot")
        end
        local stk = stKey .. "_l"
        ui.el(stk, stKey, "span")
        ui.text(stk, stLabel)
    end

    local metaRowKey = headKey .. "_mr"
    ui.el(metaRowKey, headKey, "div")
    ui.classes(metaRowKey, "pv-meta-row")
    if item.paneText and item.paneText ~= "" then
        addPreviewPill(ui, metaRowKey, headKey .. "_pid", "copy", "#" .. item.paneText, "is-copyable", "copy_id")
    end
    if item.model and item.model ~= "" then
        addPreviewPill(ui, metaRowKey, headKey .. "_mod", "sparkle", item.model)
    elseif item.kindBadge and item.kindBadge ~= "" then
        addPreviewPill(ui, metaRowKey, headKey .. "_kb", item.icon, item.kindBadge)
    end
    if item.branch and item.branch ~= "" then
        addPreviewPill(ui, metaRowKey, headKey .. "_br", "branch", item.branch)
    end
    if item.cwd and item.cwd ~= "" then
        addPreviewPill(ui, metaRowKey, headKey .. "_cwd", "folder", item.cwd)
    end
    if item.hostName and item.hostName ~= "" then
        addPreviewPill(ui, metaRowKey, headKey .. "_hst", "globe", item.hostName)
    end
    if item.parked == true then
        addPreviewPill(ui, metaRowKey, headKey .. "_pk", nil, "已停放", "is-warn")
    end
    if item.alert == true then
        addPreviewPill(ui, metaRowKey, headKey .. "_al", nil, "未读提醒", "is-bad")
    end

    -- 预览主体
    local bodyKey = pgen .. "body"
    ui.el(bodyKey, "preview", "div")
    ui.classes(bodyKey, "pv-body")
    state.previewKeys[#state.previewKeys + 1] = bodyKey

    local pv = state.preview
    if pv and pv.pane == item.pane then
        if type(pv.facts) == "table" and #pv.facts > 0 then
            for fIdx, fact in ipairs(pv.facts) do
                local fk = bodyKey .. "_f" .. tostring(fIdx)
                ui.el(fk, bodyKey, "div")
                ui.classes(fk, "pv-fact")
                local flk = fk .. "_l"
                ui.el(flk, fk, "span")
                ui.classes(flk, "pv-fact-label")
                ui.text(flk, fact.label or "")
                local fvk = fk .. "_v"
                ui.el(fvk, fk, "span")
                ui.classes(fvk, "pv-fact-val")
                ui.text(fvk, fact.value or "")
            end
        end

        if type(pv.messages) == "table" and #pv.messages > 0 then
            local secKey = bodyKey .. "_msl"
            ui.el(secKey, bodyKey, "div")
            ui.classes(secKey, "pv-section-label")
            ui.text(secKey, "最近对话摘要")
            for mIdx, msg in ipairs(pv.messages) do
                local mk = bodyKey .. "_m" .. tostring(mIdx)
                ui.el(mk, bodyKey, "div")
                local mcls = "pv-msg"
                local roleLabel = item.model or "Agent"
                if msg.role == "user" then
                    mcls = "pv-msg is-user"
                    roleLabel = "你"
                elseif msg.role == "ask" then
                    mcls = "pv-msg is-ask"
                    roleLabel = "需要介入"
                end
                ui.classes(mk, mcls)
                local rk = mk .. "_r"
                ui.el(rk, mk, "div")
                ui.classes(rk, "pv-msg-role")
                ui.text(rk, roleLabel)
                local tk = mk .. "_t"
                ui.el(tk, mk, "div")
                ui.classes(tk, "pv-msg-text")
                ui.text(tk, msg.text or "")
            end
        elseif type(pv.lines) == "table" and #pv.lines > 0 then
            local secKey = bodyKey .. "_lsl"
            ui.el(secKey, bodyKey, "div")
            ui.classes(secKey, "pv-section-label")
            ui.text(secKey, item.kind == "file" and "文件内容预览" or "最近输出（只读）")
            local termKey = bodyKey .. "_term"
            ui.el(termKey, bodyKey, "div")
            ui.classes(termKey, "pv-term")
            ui.text(termKey, table.concat(pv.lines, "\n"))
        elseif pv.note and pv.note ~= "" then
            local nk = bodyKey .. "_note"
            ui.el(nk, bodyKey, "div")
            ui.classes(nk, "pv-empty-note")
            ui.text(nk, pv.note)
        end
    else
        local lk = bodyKey .. "_loading"
        ui.el(lk, bodyKey, "div")
        ui.classes(lk, "pv-empty-note")
        ui.text(lk, "正在读取实时预览…")
    end

    -- 行内快回输入框（⌘R 展开）
    if state.replyOpen and item.agent == true then
        local rboxKey = pgen .. "rbox"
        ui.el(rboxKey, "preview", "div")
        ui.classes(rboxKey, "pv-reply-box")
        state.previewKeys[#state.previewKeys + 1] = rboxKey

        local rlblKey = rboxKey .. "_l"
        ui.el(rlblKey, rboxKey, "div")
        ui.classes(rlblKey, "pv-reply-label")
        ui.text(rlblKey, "行内快回 · Enter 发送 · Esc 取消")

        local rrowKey = rboxKey .. "_r"
        ui.el(rrowKey, rboxKey, "div")
        ui.classes(rrowKey, "pv-reply-row")

        local rinpKey = "reply_input"
        ui.el(rinpKey, rrowKey, "input")
        ui.classes(rinpKey, "pv-reply-input")
        ui.attr(rinpKey, "placeholder", "直接回复该 Agent，不离开当前窗格…")
        if state.replyText ~= "" then
            ui.field(rinpKey, state.replyText)
        end
        ui.bind(rinpKey, "input")
        addPreviewButton(ui, rrowKey, rboxKey .. "_send", "发送", "↵", "is-primary", "reply_send")
    end

    -- 底部快捷动作栏
    local actKey = pgen .. "acts"
    ui.el(actKey, "preview", "div")
    ui.classes(actKey, "pv-actions")
    state.previewKeys[#state.previewKeys + 1] = actKey

    addPreviewButton(ui, actKey, actKey .. "_go", item.parked and "跳转并恢复" or "跳转", "↵", "is-primary", "jump")
    addPreviewButton(ui, actKey, actKey .. "_cid", "复制 ID", "⌘I", "", "copy_id")
    if item.agent == true then
        addPreviewButton(ui, actKey, actKey .. "_rep", "快回", "⌘R", "", "open_reply")
    end
    if item.alert == true then
        addPreviewButton(ui, actKey, actKey .. "_clr", "消提醒", "⌘D", "is-warn", "clear_alert")
    end
    if item.agent == true and item.status == "working" then
        addPreviewButton(ui, actKey, actKey .. "_int", "中断", "⌘.", "is-danger", "interrupt")
    end
    addPreviewButton(ui, actKey, actKey .. "_more", "更多", "⌘K", "is-right", "toggle_menu")
end

renderActionMenu = function(ui)
    clearKeys(ui, state.menuKeys)
    state.menuKeys = {}
    state.menuKeyToAct = {}
    state.actionMenuEntries = {}
    state.menuGen += 1

    local item = findActiveItem()
    if not state.actionMenuOpen or not item then
        ui.classes("act_pop", "kb-act-pop")
        return
    end

    local entries = {
        { id = "jump", label = item.parked and "跳转并恢复窗格" or "跳转到窗格", kbd = "↵" },
        { id = "copy_id", label = "复制 Pane ID（并关闭）", kbd = "⌘I" },
        { id = "copy_ref", label = "复制协作引用（并关闭）", kbd = "⇧⌘I" },
    }
    if item.agent == true then
        entries[#entries + 1] = { id = "open_reply", label = "行内回复 Agent…", kbd = "⌘R" }
    end
    if item.alert == true then
        entries[#entries + 1] = { id = "clear_alert", label = "清除未读提醒", kbd = "⌘D" }
    end
    entries[#entries + 1] = {
        id = "toggle_park",
        label = item.parked and "恢复停放窗格" or "停放窗格 (Park)",
        kbd = "⌘P",
    }
    if (item.cwdFull and item.cwdFull ~= "") or (item.url and item.url ~= "") then
        entries[#entries + 1] = { id = "copy_path", label = "复制目录路径", kbd = "" }
    end
    local dangerStart = #entries + 1
    if item.agent == true and item.status == "working" then
        entries[#entries + 1] = { id = "interrupt", label = "中断运行 (Ctrl+C)", kbd = "⌘.", danger = true }
    end
    entries[#entries + 1] = { id = "close_pane", label = "关闭窗格", kbd = "⌘⌫", danger = true }

    state.actionMenuEntries = entries
    if state.actionMenuIndex < 1 or state.actionMenuIndex > #entries then
        state.actionMenuIndex = 1
    end

    ui.classes("act_pop", "kb-act-pop is-open")
    local mgen = "am" .. tostring(state.menuGen) .. "_"
    for idx, entry in ipairs(entries) do
        if idx == dangerStart then
            local sk = mgen .. "sep"
            ui.el(sk, "act_pop", "div")
            ui.classes(sk, "kb-act-sep")
            state.menuKeys[#state.menuKeys + 1] = sk
        end
        local bk = mgen .. "i" .. tostring(idx)
        ui.el(bk, "act_pop", "button")
        ui.attr(bk, "type", "button")
        local cls = "kb-act-item"
        if entry.danger then cls = cls .. " is-danger" end
        if idx == state.actionMenuIndex then cls = cls .. " is-active" end
        ui.classes(bk, cls)
        ui.bind(bk, "click")

        local lk = bk .. "_l"
        ui.el(lk, bk, "span")
        ui.text(lk, entry.label)
        if entry.kbd and entry.kbd ~= "" then
            local kk = bk .. "_k"
            ui.el(kk, bk, "span")
            ui.classes(kk, "kiku-kbd")
            ui.text(kk, entry.kbd)
        end
        state.menuKeys[#state.menuKeys + 1] = bk
        state.menuKeyToAct[bk] = entry.id
    end
end

local function renderAll(ui)
    local parsed = parseQuery(state.query)
    renderSyntaxChips(ui, parsed)
    renderFilterTabs(ui, parsed)
    renderList(ui, parsed)
    renderPreview(ui)
    renderActionMenu(ui)
    schedulePreviewFetch(ui)
end

local function moveActive(ui, delta)
    local count = #state.filtered
    if count == 0 then return end
    local _, prevIndex = findActiveItem()
    if prevIndex == 0 then prevIndex = 1 end
    local nextIndex = prevIndex + delta
    if nextIndex < 1 then
        nextIndex = count
    elseif nextIndex > count then
        nextIndex = 1
    end
    if nextIndex == prevIndex then return end

    local prevKey = state.rowKeys[prevIndex]
    local prevItem = state.filtered[prevIndex]
    if prevKey and prevItem then
        local rcls = "kiku-bar-row"
        if prevItem.status == "waiting" then rcls = rcls .. " is-waiting"
        elseif prevItem.status == "error" then rcls = rcls .. " is-error" end
        ui.classes(prevKey, rcls)
        ui.attr(prevKey, "aria-selected", "false")
    end

    local nextItem = state.filtered[nextIndex]
    state.activePane = nextItem.pane
    state.replyOpen = false
    state.replyText = ""
    state.actionMenuOpen = false

    local nextKey = state.rowKeys[nextIndex]
    if nextKey then
        local rcls = "kiku-bar-row is-active"
        if nextItem.status == "waiting" then rcls = rcls .. " is-waiting"
        elseif nextItem.status == "error" then rcls = rcls .. " is-error" end
        ui.classes(nextKey, rcls)
        ui.attr(nextKey, "aria-selected", "true")
        ui.scroll_into_view(nextKey, "nearest")
    end

    renderPreview(ui)
    renderActionMenu(ui)
    schedulePreviewFetch(ui)
end

local function cycleFilterTab(ui, delta)
    local curIdx = 1
    for i, tab in ipairs(FILTER_TABS) do
        if tab.id == state.activeTab then
            curIdx = i
            break
        end
    end
    local nextIdx = curIdx + delta
    if nextIdx < 1 then nextIdx = #FILTER_TABS
    elseif nextIdx > #FILTER_TABS then nextIdx = 1 end
    state.activeTab = FILTER_TABS[nextIdx].id
    state.replyOpen = false
    state.actionMenuOpen = false
    renderAll(ui)
end

local function runAction(ui, actionId)
    local item = findActiveItem()
    if not item then return end
    state.actionMenuOpen = false
    if actionId == "jump" then
        ui.send("bar", "select", tostring(item.id))
    elseif actionId == "copy_id" then
        ui.send("bar", "copy_id", tostring(item.pane))
    elseif actionId == "copy_ref" then
        ui.send("bar", "copy_ref", tostring(item.pane))
    elseif actionId == "copy_path" then
        ui.send("bar", "copy_path", tostring(item.pane))
    elseif actionId == "open_reply" then
        if item.agent == true then
            state.replyOpen = true
            state.replyText = ""
            renderPreview(ui)
            renderActionMenu(ui)
            ui.focus("reply_input")
        end
    elseif actionId == "reply_send" then
        local trimmed = (state.replyText or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if trimmed ~= "" and item.agent == true then
            ui.send("bar", "quick_reply", tostring(item.pane) .. "\n" .. trimmed)
            state.replyOpen = false
            state.replyText = ""
            renderPreview(ui)
            ui.focus("search")
        end
    elseif actionId == "clear_alert" then
        if item.alert == true then
            ui.send("bar", "clear_alert", tostring(item.pane))
        end
        renderActionMenu(ui)
    elseif actionId == "interrupt" then
        if item.agent == true then
            ui.send("bar", "interrupt", tostring(item.pane))
        end
        renderActionMenu(ui)
    elseif actionId == "toggle_park" then
        ui.send("bar", "toggle_park", tostring(item.pane))
        renderActionMenu(ui)
    elseif actionId == "close_pane" then
        ui.send("bar", "close_pane", tostring(item.pane))
        renderActionMenu(ui)
    elseif actionId == "toggle_menu" then
        state.actionMenuOpen = true
        state.actionMenuIndex = 1
        renderActionMenu(ui)
    end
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

function M.mount(ui, model)
    model = type(model) == "table" and model or {}
    state.items = model.items or {}
    state.mruPane = model.mruPane
    state.preview = model.preview
    state.query = ""
    state.activeTab = "all"
    state.activePane = model.initialPane
    if state.activePane == nil and #state.items > 0 then
        state.activePane = state.items[1].pane
    end
    state.replyOpen = false
    state.replyText = ""
    state.actionMenuOpen = false
    state.actionMenuIndex = 1
    state.requestedPreviewPane = nil

    ui.el("card", "", "div")
    ui.classes("card", "kiku-modal is-bar")
    ui.attr("card", "role", "dialog")
    ui.attr("card", "aria-label", "Kiku Bar")

    ui.el("top", "card", "div")
    ui.classes("top", "kb-top")

    ui.el("head", "top", "div")
    ui.classes("head", "kiku-bar-head")
    ui.el("sico", "head", "span")
    ui.classes("sico", "kiku-bar-search-icon")
    ui.icon("sico", "search")

    ui.el("syntax_chips", "head", "div")
    ui.classes("syntax_chips", "kb-syntax-chips")

    ui.el("search", "head", "input")
    ui.classes("search", "kiku-bar-input")
    ui.attr("search", "placeholder", "Kiku Bar · 搜索窗格、Agent、分支、目录或 Pane ID… (@w @a @t @r #分支)")
    ui.bind("search", "input")

    ui.el("count", "head", "span")
    ui.classes("count", "kiku-bar-count")

    ui.el("filter_tabs", "top", "div")
    ui.classes("filter_tabs", "kb-tabs")

    ui.el("body", "card", "div")
    ui.classes("body", "kb-body")

    ui.el("list", "body", "div")
    ui.classes("list", "kiku-bar-list")
    ui.attr("list", "role", "listbox")

    ui.el("preview", "body", "div")
    ui.classes("preview", "kb-preview-col")

    ui.el("act_pop", "card", "div")
    ui.classes("act_pop", "kb-act-pop")

    ui.el("foot", "card", "div")
    ui.classes("foot", "kiku-bar-foot")
    ui.el("hints", "foot", "div")
    ui.classes("hints", "kiku-hints")
    addHint(ui, "hints", "h_nav", "⌃N/P", "选择")
    addHint(ui, "hints", "h_go", "↵", "跳转")
    addHint(ui, "hints", "h_num", "⌘1–9", "直达")
    addHint(ui, "hints", "h_id", "⌘I", "拷ID")
    addHint(ui, "hints", "h_ref", "⇧⌘I", "拷引用")
    addHint(ui, "hints", "h_rep", "⌘R", "快回")
    addHint(ui, "hints", "h_clr", "⌘D", "消提醒")
    addHint(ui, "hints", "h_more", "⌘K", "更多")
    ui.el("brand", "foot", "span")
    ui.text("brand", "Kiku Bar")

    renderAll(ui)

    ui.shortcut("card", "down", "next")
    ui.shortcut("card", "ctrl+n", "next")
    ui.shortcut("card", "up", "prev")
    ui.shortcut("card", "ctrl+p", "prev")
    ui.shortcut("card", "cmd+]", "next_tab", { label = "下一个分类标签", category = "Kiku Bar" })
    ui.shortcut("card", "cmd+[", "prev_tab", { label = "上一个分类标签", category = "Kiku Bar" })
    ui.shortcut("card", "enter", "submit", { label = "跳转到选中窗格", category = "Kiku Bar" })
    ui.shortcut("card", "escape", "cancel", { label = "关闭 Kiku Bar", category = "Kiku Bar" })
    ui.shortcut("card", "cmd+i", "copy_id", { label = "复制 Pane ID", category = "Kiku Bar" })
    ui.shortcut("card", "cmd+shift+i", "copy_ref", { label = "复制 Agent 协作引用", category = "Kiku Bar" })
    ui.shortcut("card", "cmd+r", "open_reply", { label = "行内回复 Agent", category = "Kiku Bar" })
    ui.shortcut("card", "cmd+d", "clear_alert", { label = "清除未读提醒", category = "Kiku Bar" })
    ui.shortcut("card", "cmd+k", "toggle_menu", { label = "更多窗格操作", category = "Kiku Bar" })
    ui.shortcut("card", "cmd+p", "toggle_park", { label = "停放或恢复窗格", category = "Kiku Bar" })
    ui.shortcut("card", "cmd+.", "interrupt", { label = "中断运行中的 Agent", category = "Kiku Bar" })
    ui.shortcut("card", "cmd+backspace", "close_pane", { label = "关闭选中窗格", category = "Kiku Bar" })
    for n = 1, 9 do
        ui.shortcut("card", "cmd+" .. tostring(n), "quick_" .. tostring(n))
    end
    ui.layer("card", "modal", { trap = "modal", focus = "search" })
    local _, initIdx = findActiveItem()
    local initKey = initIdx and state.rowKeys[initIdx] or nil
    if initKey then
        ui.scroll_into_view(initKey, "nearest")
    end
end

function M.update(ui, model)
    if type(model) ~= "table" then return end
    if model.items ~= nil then state.items = model.items end
    if model.mruPane ~= nil then state.mruPane = model.mruPane end
    if model.preview ~= nil then state.preview = model.preview end
    -- 用户正在行内快回打字或操作次级菜单时，避免重绘销毁输入框焦点
    if state.replyOpen or state.actionMenuOpen then
        local parsed = parseQuery(state.query)
        renderFilterTabs(ui, parsed)
        renderList(ui, parsed)
        return
    end
    renderAll(ui)
end

function M.event(ui, ev)
    if ev.ev == "input" then
        if ev.key == "search" then
            state.query = ev.value or ""
            state.replyOpen = false
            state.actionMenuOpen = false
            renderAll(ui)
        elseif ev.key == "reply_input" then
            state.replyText = ev.value or ""
        end
        return
    end

    if ev.ev == "shortcut" then
        local act = ev.value
        -- 行内快回态：Enter 发送，Esc 退出快回回到搜索框，其余快捷键不干扰打字
        if state.replyOpen then
            if act == "submit" then
                runAction(ui, "reply_send")
            elseif act == "cancel" then
                state.replyOpen = false
                state.replyText = ""
                renderPreview(ui)
                ui.focus("search")
            end
            return
        end

        -- ⌘K 次级动作菜单态：Ctrl+N/P 与 ↑↓ 上下选，Enter 执行，Esc 关闭菜单
        if state.actionMenuOpen then
            if act == "next" and #state.actionMenuEntries > 0 then
                state.actionMenuIndex = (state.actionMenuIndex % #state.actionMenuEntries) + 1
                renderActionMenu(ui)
                return
            elseif act == "prev" and #state.actionMenuEntries > 0 then
                state.actionMenuIndex = ((state.actionMenuIndex - 2) % #state.actionMenuEntries) + 1
                renderActionMenu(ui)
                return
            elseif act == "submit" then
                local chosen = state.actionMenuEntries[state.actionMenuIndex]
                if chosen then runAction(ui, chosen.id) end
                return
            elseif act == "cancel" or act == "toggle_menu" then
                state.actionMenuOpen = false
                renderActionMenu(ui)
                ui.focus("search")
                return
            end
        end

        if act == "next" then
            moveActive(ui, 1)
        elseif act == "prev" then
            moveActive(ui, -1)
        elseif act == "next_tab" then
            cycleFilterTab(ui, 1)
        elseif act == "prev_tab" then
            cycleFilterTab(ui, -1)
        elseif act == "submit" then
            runAction(ui, "jump")
        elseif act == "cancel" then
            ui.send("bar", "cancel", "")
        elseif act == "copy_id" or act == "copy_ref" or act == "open_reply"
            or act == "clear_alert" or act == "interrupt" or act == "toggle_park"
            or act == "close_pane" or act == "toggle_menu" then
            runAction(ui, act)
        elseif type(act) == "string" and act:sub(1, 6) == "quick_" then
            local idx = tonumber(act:sub(7))
            local target = idx and state.filtered[idx] or nil
            if target then
                ui.send("bar", "select", tostring(target.id))
            end
        end
        return
    end

    if ev.ev == "click" then
        local tabId = state.keyToTab[ev.key]
        if tabId then
            state.activeTab = tabId
            state.replyOpen = false
            state.actionMenuOpen = false
            renderAll(ui)
            ui.focus("search")
            return
        end
        local menuAct = state.menuKeyToAct[ev.key]
        if menuAct then
            runAction(ui, menuAct)
            return
        end
        local pvAct = state.previewActions[ev.key]
        if pvAct then
            if pvAct == "toggle_menu" and state.actionMenuOpen then
                state.actionMenuOpen = false
                renderActionMenu(ui)
            else
                runAction(ui, pvAct)
            end
            return
        end
        local clickedPane = state.keyToPane[ev.key]
        if clickedPane ~= nil then
            if clickedPane == state.activePane then
                local cur = findActiveItem()
                if cur then ui.send("bar", "select", tostring(cur.id)) end
            else
                state.activePane = clickedPane
                state.replyOpen = false
                state.actionMenuOpen = false
                renderAll(ui)
            end
            return
        end
    end
end

return M
