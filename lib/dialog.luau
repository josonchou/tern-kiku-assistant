-- 窗口端通用原生模态对话框控制器（封装 [ui.dialog] 的挂载、更新、复制与卸载）
local tern = require("tern")

local M = {}

local MOUNT_ID = "kiku-dialog"
local activeToken = nil

function M.close()
    activeToken = nil
    if tern.ui and tern.ui.unmount then
        pcall(tern.ui.unmount, MOUNT_ID)
    end
end

function M.update(model)
    if activeToken == nil or not tern.ui or not tern.ui.update then return false end
    local ok = pcall(tern.ui.update, MOUNT_ID, model)
    return ok
end

--- 打开一个 [ui.dialog] 模态弹窗。
--- handlers:
---   onAction(cx, actionId)
---   onConfirm(cx)
---   onCancel(cx)
---   onNextStep(cx)
---   onBackReview(cx)
---   onSubmitPath(cx, value)
---   onError(cx, err)
function M.open(cx, model, handlers)
    M.close()
    local token = {}
    activeToken = token
    handlers = handlers or {}

    local ok, err = pcall(function()
        tern.ui.mount(MOUNT_ID, {
            ui = "dialog",
            slot = "overlay.modal",
            model = model,
            event = function(ev, nextCx)
                if activeToken ~= token then return end
                if ev.ev == "copy" then
                    local text = ev.value or model.path or ""
                    if nextCx and text ~= "" then
                        pcall(function() nextCx:copy(text) end)
                        pcall(function() nextCx:toast("info", "已复制路径", text) end)
                    end
                    return
                end
                if ev.ev == "cancel" then
                    M.close()
                    if handlers.onCancel then handlers.onCancel(nextCx) end
                    return
                end
                if ev.ev == "confirm" then
                    M.close()
                    if handlers.onConfirm then handlers.onConfirm(nextCx) end
                    return
                end
                if ev.ev == "action" then
                    M.close()
                    if handlers.onAction then handlers.onAction(nextCx, ev.value) end
                    return
                end
                if ev.ev == "next_step" then
                    if handlers.onNextStep then handlers.onNextStep(nextCx) end
                    return
                end
                if ev.ev == "back_review" then
                    if handlers.onBackReview then handlers.onBackReview(nextCx) end
                    return
                end
                if ev.ev == "submit_path" then
                    if handlers.onSubmitPath then handlers.onSubmitPath(nextCx, ev.value or "") end
                    return
                end
                if ev.ev == "pick_select" then
                    M.close()
                    if handlers.onPickSelect then handlers.onPickSelect(nextCx, ev.value) end
                    return
                end
                if ev.ev == "prompt_submit" then
                    M.close()
                    if handlers.onPromptSubmit then handlers.onPromptSubmit(nextCx, ev.value or "") end
                    return
                end
            end,
            closed = function(reason, cerr, nextCx)
                if activeToken ~= token then return end
                activeToken = nil
                if reason == "failed" then
                    if handlers.onError then
                        handlers.onError(nextCx, cerr)
                    elseif nextCx then
                        pcall(function() nextCx:toast("error", "Kiku 对话框渲染失败", tostring(cerr)) end)
                    end
                else
                    if handlers.onCancel then handlers.onCancel(nextCx) end
                end
            end,
        })
    end)
    if not ok then
        activeToken = nil
        if handlers.onError then
            handlers.onError(cx, err)
        elseif cx then
            pcall(function() cx:toast("error", "无法打开 Kiku 对话框", tostring(err)) end)
        end
        return false
    end
    return true
end

--- 打开一个可过滤列表选择模态窗（取代原生 cx:pick）。
function M.pick(cx, opts, handlers)
    opts = opts or {}
    handlers = handlers or {}
    local rawItems = opts.items or {}
    local serialized = {}
    local byId = {}
    for idx, item in ipairs(rawItems) do
        local sid = tostring(idx)
        local label = tostring(item.label or "")
        local detail = type(item.detail) == "string" and item.detail or ""
        local group = type(item.group) == "string" and item.group or ""
        byId[sid] = item
        serialized[idx] = {
            id = sid,
            label = label,
            detail = detail,
            group = group,
            icon = item.icon,
            searchText = string.lower(label .. " " .. detail .. " " .. group),
        }
    end
    return M.open(cx, {
        mode = "pick",
        title = opts.title or opts.placeholder or "Kiku 助手",
        placeholder = opts.placeholder or "输入筛选…",
        action = opts.action,
        icon = opts.icon or "search",
        brand = opts.brand or "Kiku 助手",
        items = serialized,
    }, {
        onPickSelect = function(nextCx, sid)
            local chosen = byId[tostring(sid)]
            if chosen and handlers.onSelect then
                handlers.onSelect(nextCx, chosen)
            elseif handlers.onCancel then
                handlers.onCancel(nextCx)
            end
        end,
        onCancel = handlers.onCancel,
        onError = handlers.onError,
    })
end

--- 打开一个文本输入模态窗（取代原生 cx:prompt）。
function M.prompt(cx, opts, handlers)
    opts = opts or {}
    handlers = handlers or {}
    return M.open(cx, {
        mode = "prompt",
        compact = true,
        title = opts.title or opts.placeholder or "输入内容",
        subtitle = opts.subtitle,
        placeholder = opts.placeholder or "请输入…",
        inputPlaceholder = opts.inputPlaceholder or opts.placeholder or "请输入…",
        fieldLabel = opts.fieldLabel,
        value = opts.value or "",
        action = opts.action or "确认",
        icon = opts.icon or "pen",
        tone = opts.tone or "accent",
        notice = opts.notice,
    }, {
        onPromptSubmit = function(nextCx, value)
            if handlers.onSubmit then
                handlers.onSubmit(nextCx, value)
            end
        end,
        onCancel = handlers.onCancel,
        onError = handlers.onError,
    })
end

return M
