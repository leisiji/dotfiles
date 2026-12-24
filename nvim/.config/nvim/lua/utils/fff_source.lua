-- Custom "sources" for the fff picker.
--
-- fff has no public API for feeding arbitrary items into its picker: the search
-- path is hard-wired in `fff.picker_ui.search_manager` to either
-- `file_picker.search_files_paginated` (file mode) or `grep_renderer.search`
-- (grep mode), and the latter just calls `fff.fuzzy.live_grep`.
--
-- So to show a custom list (LSP references, diagnostics, quickfix, ...) we
-- temporarily override `fff.fuzzy.live_grep` and open the picker in grep mode.
-- Items must look like grep matches:
--   { relative_path, name, line_number, col (0-based), line_content,
--     match_ranges = { { start_byte, end_byte } }, is_definition }
local M = {}

--- Find the git root containing `dir` (or nil when not inside a repo).
---@param dir string
---@return string|nil
local function git_root(dir)
  if dir == nil or dir == "" or vim.fn.isdirectory(dir) ~= 1 then
    return nil
  end
  local found = vim.fs.find({ ".git" }, { upward = true, path = dir, limit = 1 })[1]
  if not found then
    return nil
  end
  return vim.fs.normalize(vim.fs.dirname(found))
end

local function realpath(path)
  return vim.uv.fs_realpath(path) or path
end

--- Merge adjacent 1-based byte positions into `{ start0, end_excl }` ranges.
---@param positions number[]
---@return table[]
local function merge_ranges(positions)
  local ranges = {}
  local start, prev = positions[1], positions[1]
  for i = 2, #positions do
    local p = positions[i]
    if p == prev + 1 then
      prev = p
    else
      ranges[#ranges + 1] = { start - 1, prev }
      start, prev = p, p
    end
  end
  if start then
    ranges[#ranges + 1] = { start - 1, prev }
  end
  return ranges
end

--- Bonus for matching at the start of the text, after a non-word char, or at a
--- camelCase hump (uses the original-case text).
---@param orig string
---@param p number 1-based byte index
---@return number
local function boundary_bonus(orig, p)
  if p <= 1 then
    return 10
  end
  local prev = orig:sub(p - 1, p - 1)
  local cur = orig:sub(p, p)
  if not prev:match("%w") then
    return 10
  end
  if prev:match("%l") and cur:match("%u") then
    return 10
  end
  return 0
end

--- Subsequence (fuzzy) match with fzf-like scoring.
---@param q string query, case-folded per mode
---@param text string text, case-folded per mode
---@param orig string text in original case (for camelCase boundary bonus)
---@return number|nil score, number[]|nil positions 1-based byte indexes
local function fuzzy_score(q, text, orig)
  local m, n = #q, #text
  if m == 0 then
    return 0, {}
  end
  if m > n then
    return nil
  end
  local qbytes = { q:byte(1, m) }
  local first = q:sub(1, 1)
  local best_score, best_pos
  local start = text:find(first, 1, true)
  local tries = 0
  -- Try up to 32 candidate start positions (occurrences of the first char).
  while start and tries < 32 do
    tries = tries + 1
    local pos = { start }
    local qi = 2
    local i = start + 1
    while qi <= m and i <= n do
      if text:byte(i) == qbytes[qi] then
        pos[#pos + 1] = i
        qi = qi + 1
      end
      i = i + 1
    end
    if qi > m then
      local score = 0
      for k, p in ipairs(pos) do
        score = score + 16
        if k > 1 then
          local gap = p - pos[k - 1] - 1
          if gap == 0 then
            score = score + 8
          else
            score = score - gap
          end
        end
        score = score + boundary_bonus(orig, p)
      end
      score = score - start -- prefer earlier matches on ties
      if not best_score or score > best_score then
        best_score, best_pos = score, pos
      end
    end
    start = text:find(first, start + 1, true)
  end
  return best_score, best_pos
end

--- Directory every fff picker should search: the git root that contains the
--- current buffer, falling back to the buffer's own directory, then to the
--- process cwd (git root of cwd if there is one).
---@return string
function M.search_dir()
  local file = vim.fn.expand("%:p")
  local dir = file ~= "" and vim.fs.dirname(vim.fs.normalize(file)) or vim.fs.normalize(vim.fn.getcwd())
  return git_root(dir) or dir
end

--- Merge the buffer's git root as `cwd` into fff picker options.
---@param opts? table
---@return table
function M.with_dir(opts)
  return vim.tbl_extend("force", opts or {}, { cwd = M.search_dir() })
end

local function to_relative(abs_path, base)
  local p = realpath(base)
  local prefix = p == "/" and "/" or (p .. "/")
  if vim.startswith(abs_path, prefix) then
    return abs_path:sub(#prefix + 1)
  end
  return abs_path
end

--- Open the fff picker over an arbitrary item list. Typing filters the list
--- (smart-case substring over the line content, falling back to the path).
---@param title string
---@param items table[] grep-shaped items, `relative_path` may be absolute
---@param opts? table extra options forwarded to `fff.live_grep` (e.g. `on_submit`)
function M.open(title, items, opts)
  local fuzzy = require("fff.fuzzy")
  local base = M.search_dir()

  -- Normalise incoming items once, keeping any extra fields (e.g. `_bufnr`).
  local source = {}
  for _, it in ipairs(items) do
    local abs = vim.fs.normalize(realpath(it.filename or it.relative_path or ""))
    if abs ~= "" then
      source[#source + 1] = vim.tbl_extend("force", it, {
        relative_path = to_relative(abs, base),
        name = vim.fs.basename(abs),
        line_number = it.lnum or it.line_number or 1,
        col = math.max(0, (it.col or 1) - 1), -- fff expects 0-based byte col
        line_content = it.text or it.line_content or "",
        is_definition = it.is_definition or false,
      })
    end
  end

  local original = fuzzy.live_grep
  -- Mirrors the Rust `fuzzy.live_grep` argument list:
  -- (query, file_offset, page_size, max_file_size, max_matches_per_file,
  --  smart_case, grep_mode, time_budget_ms, trim_whitespace, enforce_time_budget,
  --  casing, classify_definitions)
  fuzzy.live_grep = function(query, file_offset, page_size, _, _, smart_case, grep_mode, _, _, _, casing)
    local q = vim.trim(query or "")
    local mode = grep_mode or "plain"

    local case_sensitive
    if casing == "sensitive" then
      case_sensitive = true
    elseif casing == "insensitive" then
      case_sensitive = false
    elseif smart_case == false then
      case_sensitive = false
    else
      case_sensitive = q:find("%u") ~= nil
    end
    local needle = case_sensitive and q or q:lower()

    local regex_fallback_error
    local re
    local effective_mode = mode
    if mode == "regex" and q ~= "" then
      -- fff's regex mode is a Rust/PCRE-flavoured regex, so prefer Vim's
      -- "very magic" mode (\v), where ( ) | + ? { } behave like PCRE.
      local ok, compiled = pcall(vim.regex, "\\v" .. q)
      if not ok then
        ok, compiled = pcall(vim.regex, q)
      end
      if ok then
        re = compiled
      else
        effective_mode = "plain"
        regex_fallback_error = tostring(compiled)
      end
    end
    if effective_mode == "definition_only" then
      effective_mode = "plain"
    end

    local matched = {}
    for idx, item in ipairs(source) do
      local score, ranges
      if q == "" then
        score = 0
      elseif effective_mode == "regex" then
        local s, e = re:match_str(item.line_content)
        if s == nil then
          s, e = re:match_str(item.relative_path)
        else
          ranges = { { s, e } }
        end
        if s ~= nil then
          score = #q
        end
      elseif effective_mode == "fuzzy" then
        local text = case_sensitive and item.line_content or item.line_content:lower()
        local positions
        score, positions = fuzzy_score(needle, text, item.line_content)
        if positions then
          ranges = merge_ranges(positions)
        else
          local path = case_sensitive and item.relative_path or item.relative_path:lower()
          local pscore, ppos = fuzzy_score(needle, path, item.relative_path)
          if ppos then
            -- path hit: keep it, but rank below content hits (and don't
            -- highlight positions that belong to the path, not the line)
            score = pscore - 5
          end
        end
      else -- plain
        local text = case_sensitive and item.line_content or item.line_content:lower()
        local s, e = text:find(needle, 1, true)
        if s then
          score = 1
          ranges = { { s - 1, e } }
        else
          local path = case_sensitive and item.relative_path or item.relative_path:lower()
          if path:find(needle, 1, true) then
            score = 0
          end
        end
      end

      if score ~= nil then
        item.match_ranges = ranges
        matched[#matched + 1] = { item = item, score = score, idx = idx }
      end
    end

    if q ~= "" and effective_mode == "fuzzy" then
      table.sort(matched, function(a, b)
        if a.score == b.score then
          return a.idx < b.idx
        end
        return a.score > b.score
      end)
    end

    local offset = file_offset or 0
    local limit = page_size and page_size > 0 and page_size or #matched
    local page = {}
    for i = offset + 1, math.min(offset + limit, #matched) do
      page[#page + 1] = matched[i].item
    end
    local next_offset = offset + #page
    if next_offset >= #matched then
      next_offset = 0
    end
    return {
      items = page,
      total_matched = #matched,
      total_files_searched = #source,
      total_files = #source,
      next_file_offset = next_offset,
      regex_fallback_error = regex_fallback_error,
    }
  end

  local group = vim.api.nvim_create_augroup("FFFUserSource", { clear = true })
  local function restore()
    fuzzy.live_grep = original
  end
  vim.api.nvim_create_autocmd("User", { group = group, pattern = "FFFClose", once = true, callback = restore })

  -- A blank query is short-circuited by fff before reaching live_grep, so
  -- pre-fill a single space to render the full list immediately.
  local open_opts = vim.tbl_extend("force", opts or {}, { title = title, query = " ", cwd = base })
  local ok, err = pcall(require("fff").live_grep, open_opts)
  if not ok then
    restore()
    vim.notify("FFF custom source failed: " .. tostring(err), vim.log.levels.ERROR)
  end
end

--- Show LSP references for the word under the cursor in the fff picker.
function M.lsp_references()
  local bufnr = vim.api.nvim_get_current_buf()
  local clients = vim.lsp.get_clients({ bufnr = bufnr, method = "textDocument/references" })
  if #clients == 0 then
    vim.notify("No LSP client with references support", vim.log.levels.WARN)
    return
  end

  local pending = #clients
  local all = {}
  for _, client in ipairs(clients) do
    local encoding = client.offset_encoding or "utf-16"
    local params = vim.lsp.util.make_position_params(0, encoding)
    params.context = { includeDeclaration = true }
    client:request("textDocument/references", params, function(err, result)
      if err then
        vim.notify("LSP references error: " .. tostring(err.message or err), vim.log.levels.WARN)
      elseif result then
        vim.list_extend(all, vim.lsp.util.locations_to_items(result, encoding))
      end
      pending = pending - 1
      if pending == 0 then
        if #all == 0 then
          vim.notify("No references found", vim.log.levels.INFO)
          return
        end
        table.sort(all, function(a, b)
          if a.filename == b.filename then
            return a.lnum < b.lnum
          end
          return a.filename < b.filename
        end)
        M.open("LSP References", all)
      end
    end, bufnr)
  end
end

--- Flatten LSP `documentSymbol` results (either hierarchical DocumentSymbol[]
--- or flat SymbolInformation[]) into fff items, keeping document order.
---@param symbols table[]|nil
---@param out table[]
---@param default_file string file used when a symbol carries no location
---@param parent? string qualified name prefix for nested symbols
local function flatten_symbols(symbols, out, default_file, parent)
  for _, sym in ipairs(symbols or {}) do
    local name = sym.name
    local range = sym.selectionRange or sym.range or (sym.location and sym.location.range)
    local uri = sym.location and sym.location.uri
    local file = uri and vim.uri_to_fname(uri) or default_file
    local full = parent and (parent .. "." .. name) or name
    if name and range and file and file ~= "" then
      out[#out + 1] = {
        filename = file,
        lnum = range.start.line + 1,
        col = range.start.character + 1,
        text = full,
      }
    end
    if sym.children then
      flatten_symbols(sym.children, out, file, full)
    end
  end
end

--- Show the current buffer's document symbols (LSP `textDocument/documentSymbol`)
--- in the fff picker (replacement for `:Namu symbols`).
function M.symbols()
  local bufnr = vim.api.nvim_get_current_buf()
  local clients = vim.lsp.get_clients({ bufnr = bufnr, method = "textDocument/documentSymbol" })
  if #clients == 0 then
    vim.notify("No LSP client with documentSymbol support", vim.log.levels.WARN)
    return
  end

  local pending = #clients
  local items = {}
  local file = vim.api.nvim_buf_get_name(bufnr)
  local params = { textDocument = vim.lsp.util.make_text_document_params(bufnr) }
  for _, client in ipairs(clients) do
    client:request("textDocument/documentSymbol", params, function(err, result)
      if err then
        vim.notify("LSP documentSymbol error: " .. tostring(err.message or err), vim.log.levels.WARN)
      elseif result then
        flatten_symbols(result, items, file)
      end
      pending = pending - 1
      if pending == 0 then
        if #items == 0 then
          vim.notify("No symbols found", vim.log.levels.INFO)
          return
        end
        table.sort(items, function(a, b)
          if a.lnum == b.lnum then
            return a.col < b.col
          end
          return a.lnum < b.lnum
        end)
        M.open("Symbols", items)
      end
    end, bufnr)
  end
end

--- Switch the current window to a buffer, honouring fff's split actions.
local function focus_buffer(bufnr, action)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  if action == "vsplit" then
    vim.cmd("vsplit")
  elseif action == "split" then
    vim.cmd("split")
  elseif action == "tab" then
    vim.cmd("tabnew")
  end
  vim.api.nvim_win_set_buf(0, bufnr)
end

--- Buffer switcher (replacement for `FzfCommand --buffers`), most recently
--- used first. Supports `<CR>`/`<C-s>`/`<C-v>`/`<C-t>` actions.
function M.buffers()
  local infos = vim.fn.getbufinfo({ buflisted = 1 })
  table.sort(infos, function(a, b)
    return (a.lastused or 0) > (b.lastused or 0)
  end)

  local items = {}
  for _, info in ipairs(infos) do
    local name = info.name or ""
    local display = name ~= "" and vim.fn.fnamemodify(name, ":~:.") or "[No Name]"
    local flags = {}
    if vim.bo[info.bufnr].modified then
      flags[#flags + 1] = "[+]"
    end
    if not vim.api.nvim_buf_is_loaded(info.bufnr) then
      flags[#flags + 1] = "[unloaded]"
    end
    if #flags > 0 then
      display = display .. " " .. table.concat(flags, " ")
    end

    items[#items + 1] = {
      -- keep a non-empty path so fff can canonicalize the item; the real
      -- buffer number is what we act on in `on_submit`
      filename = name ~= "" and name or ("[No Name] " .. info.bufnr),
      lnum = 1,
      col = 1,
      text = display,
      _bufnr = info.bufnr,
    }
  end

  if #items == 0 then
    vim.notify("No listed buffers", vim.log.levels.INFO)
    return
  end

  M.open("Buffers", items, {
    on_submit = function(item, ctx)
      if item._bufnr then
        focus_buffer(item._bufnr, ctx and ctx.action or "edit")
      end
    end,
  })
end

--- Vim/Neovim help tags from every `doc/tags` on the runtimepath.
--- `<CR>` opens help vertically, `<C-t>` in a new tab (like the old fzf_utils source).
function M.help()
  local items = {}
  for _, tags_file in ipairs(vim.api.nvim_get_runtime_file("doc/tags", true)) do
    local doc_dir = vim.fs.dirname(tags_file)
    local f = io.open(tags_file, "r")
    if f then
      for line in f:lines() do
        local tag, doc_file = line:match("^([^\t]+)\t([^\t]+)")
        if tag and doc_file then
          items[#items + 1] = {
            filename = doc_dir .. "/" .. doc_file,
            lnum = 1,
            col = 1,
            text = tag,
            _tag = tag,
          }
        end
      end
      f:close()
    end
  end

  if #items == 0 then
    vim.notify("No help tags found", vim.log.levels.INFO)
    return
  end

  -- group tags of the same doc file together: fff's grep renderer prints a
  -- file header whenever consecutive items come from different files
  table.sort(items, function(a, b)
    if a.filename == b.filename then
      return a._tag < b._tag
    end
    return a.filename < b.filename
  end)

  M.open("Help", items, {
    on_submit = function(item, ctx)
      local windowcmd = (ctx and ctx.action == "tab") and "tab" or "vertical"
      vim.cmd(windowcmd .. " help " .. item._tag)
    end,
  })
end

--- Zoxide directories (most frecent first). Selecting one opens the fff file
--- picker rooted at that directory.
function M.zoxide()
  if vim.fn.executable("zoxide") ~= 1 then
    vim.notify("zoxide executable not found", vim.log.levels.WARN)
    return
  end

  local lines = vim.fn.systemlist({ "zoxide", "query", "-l", "--score" })
  if vim.v.shell_error ~= 0 then
    vim.notify("zoxide query failed: " .. table.concat(lines, " "), vim.log.levels.WARN)
    return
  end

  local items = {}
  for _, line in ipairs(lines) do
    -- `<score> <path>` (score is right-aligned, so allow leading spaces)
    local path = line:match("^%s*[%d%.]+%s+(.+)$")
    if path and vim.fn.isdirectory(path) == 1 then
      items[#items + 1] = {
        filename = path,
        lnum = 1,
        col = 1,
        text = vim.fn.fnamemodify(path, ":~"),
        _dir = path,
      }
    end
  end

  if #items == 0 then
    vim.notify("No zoxide directories", vim.log.levels.INFO)
    return
  end

  M.open("Zoxide", items, {
    on_submit = function(item, ctx)
      local dir = item._dir or (ctx and ctx.path)
      if dir and vim.fn.isdirectory(dir) == 1 then
        require("fff").find_files({ cwd = dir })
      end
    end,
  })
end

--- Run a command, returning trimmed stdout lines on success (nil on failure).
---@param cmd string[]
---@param cwd? string
---@return string[]|nil
local function run_lines(cmd, cwd)
  local ok, res = pcall(vim.system, cmd, { cwd = cwd, text = true })
  if not ok or not res then
    return nil
  end
  res = res:wait()
  if res.code ~= 0 then
    return nil
  end
  return vim.split(res.stdout or "", "\n", { trimempty = true })
end

--- Walk up from `dir` looking for a `repo` workspace root (a `.repo` directory).
---@param dir string
---@return string|nil
local function workspace_root(dir)
  local cur = dir
  while cur and cur ~= "" do
    if vim.fn.isdirectory(cur .. "/.repo") == 1 then
      return cur
    end
    local parent = vim.fs.dirname(cur)
    if not parent or parent == cur then
      break
    end
    cur = parent
  end
  return nil
end

--- Tracked files of every project in a `repo` workspace (mirrors
--- `repo_files.fish` / `repo_list.sh`).
---@param root string workspace root (contains `.repo`)
---@return string[] absolute file paths
local function workspace_files(root)
  local files = {}
  local projects = run_lines({ "repo", "list" }, root)
  if not projects then
    return files
  end
  for _, line in ipairs(projects) do
    local proj = line:match("^(%S+)")
    if proj then
      local dir = vim.startswith(proj, "/") and proj or (root .. "/" .. proj)
      if vim.fn.isdirectory(dir) == 1 then
        local tracked = run_lines({ "git", "-C", dir, "ls-files" })
        for _, rel in ipairs(tracked or {}) do
          files[#files + 1] = dir .. "/" .. rel
        end
      end
    end
  end
  return files
end

--- Tracked files of the git repository containing `dir`.
---@param root string git root
---@return string[] absolute file paths
local function git_files(root)
  local files = {}
  for _, rel in ipairs(run_lines({ "git", "-C", root, "ls-files" }) or {}) do
    files[#files + 1] = root .. "/" .. rel
  end
  return files
end

--- All files of the `repo` workspace (or plain git repository) that contains the
--- current buffer. Selecting a file opens it like any other fff picker result.
function M.repo_files()
  local dir = M.search_dir()
  local root = workspace_root(dir)
  local files
  local base
  if root then
    files = workspace_files(root)
    base = root
  else
    files = git_files(dir)
    base = dir
  end

  if #files == 0 then
    vim.notify("No files found for the current repo", vim.log.levels.INFO)
    return
  end

  local prefix = base == "/" and "/" or (base .. "/")
  local items = {}
  for _, path in ipairs(files) do
    local rel = vim.startswith(path, prefix) and path:sub(#prefix + 1) or path
    items[#items + 1] = {
      filename = path,
      lnum = 1,
      col = 1,
      text = rel,
    }
  end

  local title = root and ("Repo Files: " .. vim.fn.fnamemodify(root, ":t"))
    or ("Git Files: " .. vim.fn.fnamemodify(base, ":t"))
  M.open(title, items)
end

--- Build `live_grep` options that search the current buffer's file.
--- The picker is re-rooted at the buffer's git root (`M.search_dir()`), so the
--- filename constraint is the buffer's path relative to that root. Only when the
--- buffer file lives outside the root (e.g. an unsaved/symlinked path) do we
--- fall back to the file's own directory plus its basename.
---@param extra? string extra query appended after the filename constraint
---@return { cwd: string, query: string }
function M.current_file_grep(extra)
  local dir = M.search_dir()
  local opts = { cwd = dir }
  local file = vim.fn.expand("%:p")
  if file == "" then
    opts.query = extra or ""
    return opts
  end
  local abs = realpath(vim.fs.normalize(file))
  local base = realpath(dir)
  local prefix = base == "/" and "/" or (base .. "/")
  local name
  if vim.startswith(abs, prefix) then
    name = abs:sub(#prefix + 1)
  else
    opts.cwd = vim.fs.dirname(abs)
    name = vim.fs.basename(abs)
  end
  opts.query = name .. " " .. (extra or "")
  return opts
end

return M
