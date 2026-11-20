-- Pure Git-output and path helpers. No shell, filesystem or window state.
local M = {}

function M.chomp(value)
    return (value:gsub("\r?\n$", ""))
end

function M.branchName(value)
    -- Lazygit SanitizedBranchName preserves '/' and only changes ASCII spaces.
    return (value:gsub(" ", "-"))
end

local NAME_MAX = 240
local HASH_LENGTH = 8

local function mul32(a, b)
    local ah, al = bit32.rshift(a, 16), bit32.band(a, 0xffff)
    local bh, bl = bit32.rshift(b, 16), bit32.band(b, 0xffff)
    local low = al * bl
    local mid = al * bh + ah * bl
    return bit32.band(low + bit32.lshift(mid, 16), 0xffffffff)
end

local function hash32(value: string): number
    local hash = 2166136261
    for i = 1, #value do
        hash = bit32.bxor(hash, value:byte(i))
        hash = mul32(hash, 16777619)
    end
    return hash
end

-- A branch keeps its slashes; a directory leaf must not nest.
function M.dirName(value: string): string
    return (value:gsub("/", "-"))
end

-- One path component stays under the filesystem's 255-byte limit while the
-- hash keeps names built from the same input stable and distinct.
function M.fitName(value: string): string
    if #value <= NAME_MAX then return value end
    local suffix = "-" .. string.format("%0" .. HASH_LENGTH .. "x", hash32(value))
    local cut = NAME_MAX - #suffix
    while cut > 0 and cut < #value do
        local following = value:byte(cut + 1)
        -- Stop only at a character boundary: an ASCII byte or a UTF-8 lead byte.
        if following < 0x80 or following >= 0xC0 then break end
        cut -= 1
    end
    return value:sub(1, cut) .. suffix
end

function M.absolute(path, base, home)
    if path == "" or path:find("[%z\r\n]") then
        return nil, "目录不能为空或包含换行符。"
    end
    if path == "~" or path:sub(1, 2) == "~/" then
        if not home or home == "" then
            return nil, "无法确定 HOME，请输入绝对路径。"
        end
        path = home .. path:sub(2)
    elseif path:sub(1, 1) == "~" then
        return nil, "仅支持 ~ 或 ~/，请使用绝对路径。"
    end
    if path:sub(1, 1) ~= "/" then
        path = base .. "/" .. path
    end
    local parts = {}
    for part in path:gmatch("[^/]+") do
        if part == ".." then
            table.remove(parts)
        elseif part ~= "." then
            table.insert(parts, part)
        end
    end
    return "/" .. table.concat(parts, "/")
end

function M.parent(path)
    local parent = path:match("^(.*)/[^/]+$")
    return parent and parent ~= "" and parent or "/"
end

function M.baseName(path)
    return path:match("([^/]+)/*$")
end

function M.worktrees(output)
    local rows, row = {}, nil
    -- --porcelain -z preserves spaces, quotes, tabs, newlines and Unicode in paths.
    for field in output:gmatch("([^%z]*)%z") do
        if field:sub(1, 9) == "worktree " then
            row = { path = field:sub(10) }
            table.insert(rows, row)
        elseif row then
            if field:sub(1, 5) == "HEAD " then
                row.head = field:sub(6)
            elseif field:sub(1, 7) == "branch " then
                row.branch = field:sub(8)
            elseif field == "bare" then
                row.bare = true
            elseif field == "detached" then
                row.detached = true
            elseif field == "locked" or field:sub(1, 7) == "locked " then
                row.locked = true
                row.lockReason = field:sub(8)
            elseif field == "prunable" or field:sub(1, 9) == "prunable " then
                row.prunable = true
                row.prunableReason = field:sub(10)
            end
        end
    end
    return rows
end

function M.branches(output)
    local rows = {}
    for ref, symbolic in output:gmatch("([^%z\n]+)%z([^%z]*)%z\n") do
        if symbolic == "" then
            if ref:sub(1, 11) == "refs/heads/" then
                table.insert(rows, { name = ref:sub(12), ref = ref, remote = false })
            elseif ref:sub(1, 13) == "refs/remotes/" then
                local name = ref:sub(14)
                table.insert(rows, {
                    name = name, ref = ref, remote = true,
                    localName = name:match("^[^/]+/(.+)$"),
                })
            end
        end
    end
    return rows
end

function M.occupied(worktrees)
    local result = {}
    for _, row in ipairs(worktrees) do
        if row.branch then result[row.branch] = row.path end
    end
    return result
end

local function available(path, taken)
    if not taken(path) then return path end
    local index = 2
    while index < 1000 do
        local candidate = path .. "-" .. index
        if not taken(candidate) then return candidate end
        index += 1
    end
    return nil
end

-- opts: { defaultPath, worktreesPath, home, exists }
function M.targets(worktrees, currentRoot, dirName, opts)
    local mainRoot = worktrees[1] and worktrees[1].path or currentRoot
    local leaf = M.fitName(M.dirName(dirName))
    local bases, seen = {}, {}
    local function add(path)
        if path and path ~= "" and not seen[path] then
            seen[path] = true
            table.insert(bases, path)
        end
    end
    local function join(parent, name)
        return M.absolute(name, parent, opts.home)
    end
    -- The centralized directory leads: <worktreesPath>/<project>-<name>.
    if opts.worktreesPath ~= "" then
        local central, err = M.absolute(opts.worktreesPath, mainRoot, opts.home)
        if not central then return nil, err end
        local project = M.baseName(mainRoot)
        if project and worktrees[1] and worktrees[1].bare and project:sub(-4) == ".git" then
            project = project:sub(1, -5)
        end
        local name = leaf
        if project and project ~= "" then
            name = M.fitName(project .. "-" .. M.dirName(dirName))
        end
        local path, pathError = join(central, name)
        if not path then return nil, pathError end
        add(path)
    end
    -- Lazygit's model shows the current tree first, including linked trees.
    for i, row in ipairs(worktrees) do
        if i > 1 and row.path == currentRoot then
            local path, err = join(M.parent(row.path), leaf)
            if not path then return nil, err end
            add(path)
        end
    end
    for i, row in ipairs(worktrees) do
        if i > 1 then
            local path, err = join(M.parent(row.path), leaf)
            if not path then return nil, err end
            add(path)
        end
    end
    if opts.defaultPath ~= "" then
        local parent, err = M.absolute(opts.defaultPath, mainRoot, opts.home)
        if not parent then return nil, err end
        local path, pathError = join(parent, leaf)
        if not path then return nil, pathError end
        add(path)
    end
    if #bases == 0 then
        local path, err = join(M.parent(mainRoot), leaf)
        if not path then return nil, err end
        add(path)
    end
    if not opts.exists then return bases end
    local assigned, result = {}, {}
    local function taken(path)
        return assigned[path] == true or opts.exists(path) == true
    end
    for _, base in ipairs(bases) do
        local path = available(base, taken)
        if not path then return nil, "目标目录已存在且无法生成可用名称：" .. base end
        assigned[path] = true
        table.insert(result, path)
    end
    return result
end

function M.addArgs(flow)
    local args = { "worktree", "add" }
    if flow.mode == "new" then
        table.insert(args, "-b")
        table.insert(args, flow.name)
    elseif flow.mode == "remote" then
        table.insert(args, "--track")
        table.insert(args, "-b")
        table.insert(args, flow.name)
    elseif flow.mode == "detached" then
        table.insert(args, "--detach")
    end
    table.insert(args, "--")
    table.insert(args, flow.path)
    table.insert(args, flow.base)
    return args
end

return M
