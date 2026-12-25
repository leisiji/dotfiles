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
  -- Try up to 8 candidate start positions (occurrences of the first char).
  while start and tries < 8 do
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
---@param opts? table extra options forwarded to `fff.live_grep` (e.g. `on_submit`);
---   `group_by_file = true` keeps fuzzy results grouped per file (used by workspace symbols)
function M.open(title, items, opts)
  local fuzzy = require("fff.fuzzy")
  local base = M.search_dir()
  local group_by_file = opts and opts.group_by_file

  -- Normalise incoming items once, keeping any extra fields (e.g. `_bufnr`).
  local source = {}
  for _, it in ipairs(items) do
    local abs = vim.fs.normalize(realpath(it.filename or it.relative_path or ""))
    if abs ~= "" then
      local rel = to_relative(abs, base)
      local line_content = it.text or it.line_content or ""
      source[#source + 1] = vim.tbl_extend("force", it, {
        relative_path = rel,
        name = vim.fs.basename(abs),
        line_number = it.lnum or it.line_number or 1,
        col = math.max(0, (it.col or 1) - 1), -- fff expects 0-based byte col
        line_content = line_content,
        is_definition = it.is_definition or false,
        -- cached lowercase forms for the per-keystroke matcher
        _lc_lower = line_content:lower(),
        _rp_lower = rel:lower(),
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
        local text = case_sensitive and item.line_content or item._lc_lower
        local positions
        score, positions = fuzzy_score(needle, text, item.line_content)
        if positions then
          ranges = merge_ranges(positions)
        else
          local path = case_sensitive and item.relative_path or item._rp_lower
          local pscore, ppos = fuzzy_score(needle, path, item.relative_path)
          if ppos then
            -- path hit: keep it, but rank below content hits (and don't
            -- highlight positions that belong to the path, not the line)
            score = pscore - 5
          end
        end
      else -- plain
        local text = case_sensitive and item.line_content or item._lc_lower
        local s, e = text:find(needle, 1, true)
        if s then
          score = 1
          ranges = { { s - 1, e } }
        else
          local path = case_sensitive and item.relative_path or item._rp_lower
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
      if group_by_file then
        -- Keep same-file items adjacent (the grep renderer draws one header
        -- per file group): order files by their best match, items in doc order.
        local best = {}
        for _, m in ipairs(matched) do
          local p = m.item.relative_path
          if not best[p] or m.score > best[p] then
            best[p] = m.score
          end
        end
        table.sort(matched, function(a, b)
          local pa, pb = a.item.relative_path, b.item.relative_path
          if pa ~= pb then
            if best[pa] ~= best[pb] then
              return best[pa] > best[pb]
            end
            return pa < pb
          end
          return a.idx < b.idx
        end)
      else
        table.sort(matched, function(a, b)
          if a.score == b.score then
            return a.idx < b.idx
          end
          return a.score > b.score
        end)
      end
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

  -- fff's grep renderer has no icon support, so colour the symbol icons
  -- (namu.nvim style: item carries `_icon` + `_icon_hl`) by extending its
  -- highlight pass for the lifetime of this picker.
  local grep_renderer
  local original_apply
  local ok_gr, gr_mod = pcall(require, "fff.picker_ui.grep_renderer")
  if ok_gr and gr_mod and type(gr_mod.apply_highlights) == "function" then
    grep_renderer = gr_mod
    original_apply = grep_renderer.apply_highlights
    grep_renderer.apply_highlights = function(item, ctx, item_idx, buf, ns_id, line_idx, line_content)
      original_apply(item, ctx, item_idx, buf, ns_id, line_idx, line_content)
      if not item._icon_hl then
        return
      end
      local fmt = (ctx and ctx.config and ctx.config.grep and ctx.config.grep.location_format) or ":%d:%d"
      local ok_loc, loc = pcall(string.format, fmt, item.line_number or 0, (item.col or 0) + 1)
      if not ok_loc then
        loc = string.format(":%d:%d", item.line_number or 0, (item.col or 0) + 1)
      end
      -- Same layout as grep_renderer's own highlight math: 1 space indent +
      -- location + 2 spaces separator, then the (icon-prefixed) content.
      local content_start = 1 + #loc + 2
      local end_col = content_start + #(item._icon or "")
      if end_col > content_start and line_content and end_col <= #line_content then
        pcall(vim.api.nvim_buf_set_extmark, buf, ns_id, line_idx - 1, content_start, {
          end_col = end_col,
          hl_group = item._icon_hl,
          priority = 190,
        })
      end
    end
  end

  local function restore()
    fuzzy.live_grep = original
    if grep_renderer and original_apply then
      grep_renderer.apply_highlights = original_apply
    end
  end
  vim.api.nvim_create_autocmd("User", { group = group, pattern = "FFFClose", once = true, callback = restore })

  -- A blank query is short-circuited by fff before reaching live_grep, so
  -- pre-fill a single space to render the full list immediately.
  local forward = vim.tbl_extend("force", opts or {}, {})
  forward.group_by_file = nil
  local initial_query = (forward.query and forward.query ~= "") and forward.query or " "
  local open_opts = vim.tbl_extend("force", forward, { title = title, query = initial_query, cwd = base })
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

--- LSP SymbolKind name -> Nerd Font glyph (mirrors namu.nvim `kindIcons`).
local SYMBOL_ICONS = {
  File = "󰈙",
  Module = "󰏗",
  Namespace = "󰌗",
  Package = "󰏖",
  Class = "󰌗",
  Method = "󰆧",
  Property = "󰜢",
  Field = "󰜢",
  Constructor = "󰆧",
  Enum = "󰒻",
  Interface = "󰕘",
  Function = "󰊕",
  Variable = "",
  Constant = "",
  String = "󰀬",
  Number = "󰎠",
  Boolean = "󰨙",
  Array = "󰅪",
  Object = "󰅩",
  Key = "󰌋",
  Null = "󰟢",
  EnumMember = "󰒻",
  Struct = "󰌗",
  Event = "󰉁",
  Operator = "󰆕",
  TypeParameter = "󰊄",
}
local DEFAULT_SYMBOL_ICON = "󱠦"

--- LSP SymbolKind name -> highlight group. Mirrors namu.nvim's kind highlights
--- (`NamuSymbol*`), which link to these @-groups; using them directly keeps
--- working even before namu itself has been loaded.
local SYMBOL_HLS = {
  File = "@namespace",
  Module = "@lsp.type.module",
  Namespace = "@lsp.type.namespace",
  Package = "@lsp.type.namespace",
  Class = "@lsp.type.class",
  Method = "@function.method",
  Property = "@lsp.type.property",
  Field = "@lsp.type.property",
  Constructor = "@function.method",
  Enum = "@lsp.type.enum",
  EnumMember = "@lsp.type.enumMember",
  Interface = "@lsp.type.interface",
  Function = "@function",
  Variable = "@lsp.type.variable",
  Constant = "@lsp.type.constant",
  String = "@string",
  Number = "@number",
  Boolean = "@boolean",
  Array = "@lsp.type.struct",
  Object = "@lsp.type.struct",
  Key = "@lsp.type.variable",
  Null = "@constant",
  Struct = "@lsp.type.class",
  Event = "@constant",
  Operator = "@operator",
  TypeParameter = "@lsp.type.typeParameter",
}
local DEFAULT_SYMBOL_HL = "Identifier"

--- Icon glyph + highlight group for an LSP SymbolKind number.
---@param kind number|nil
---@return string icon, string hl
local function symbol_kind_icon_hl(kind)
  local kind_name = vim.lsp.protocol.SymbolKind[kind or 12] or "Unknown"
  return SYMBOL_ICONS[kind_name] or DEFAULT_SYMBOL_ICON, SYMBOL_HLS[kind_name] or DEFAULT_SYMBOL_HL
end

--- Flatten LSP `documentSymbol` results (either hierarchical DocumentSymbol[]
--- or flat SymbolInformation[]) into fff items, keeping document order.
---@param symbols table[]|nil
---@param out table[]
---@param default_file string file used when a symbol carries no location
---@param parent? string qualified name prefix for nested symbols
local function flatten_symbols(symbols, out, default_file, parent)
  local kind_names = vim.lsp.protocol.SymbolKind
  for _, sym in ipairs(symbols or {}) do
    local name = sym.name
    local range = sym.selectionRange or sym.range or (sym.location and sym.location.range)
    local uri = sym.location and sym.location.uri
    local file = uri and vim.uri.to_fname(uri) or default_file
    local full = parent and (parent .. "." .. name) or name
    if name and range and file and file ~= "" then
      local kind_name = kind_names[sym.kind] or "Unknown"
      local icon = SYMBOL_ICONS[kind_name] or DEFAULT_SYMBOL_ICON
      local icon_hl = SYMBOL_HLS[kind_name] or DEFAULT_SYMBOL_HL
      out[#out + 1] = {
        filename = file,
        lnum = range.start.line + 1,
        col = range.start.character + 1,
        text = icon .. " " .. full,
        _icon = icon,
        _icon_hl = icon_hl,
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

--- Workspace symbols (LSP `workspace/symbol`, replacement for `:Namu workspace`)
--- in the fff picker. Zoomed in with the same kind icons / colours as the buffer
--- symbol picker; results stay grouped per file.
function M.workspace_symbols()
  local clients = vim.lsp.get_clients({ method = "workspace/symbol" })
  if #clients == 0 then
    vim.notify("No LSP client with workspace symbol support", vim.log.levels.WARN)
    return
  end

  local pending = #clients
  local items = {}
  for _, client in ipairs(clients) do
    client:request("workspace/symbol", { query = "" }, function(err, result)
      if err then
        vim.notify("LSP workspace/symbol error: " .. tostring(err.message or err), vim.log.levels.WARN)
      elseif result then
        flatten_symbols(result, items, "")
      end
      pending = pending - 1
      if pending == 0 then
        if #items == 0 then
          vim.notify("No workspace symbols found", vim.log.levels.INFO)
          return
        end
        table.sort(items, function(a, b)
          if a.filename == b.filename then
            if a.lnum == b.lnum then
              return a.col < b.col
            end
            return a.lnum < b.lnum
          end
          return a.filename < b.filename
        end)
        M.open("Workspace Symbols", items, { group_by_file = true })
      end
    end)
  end
end

--- Call hierarchy tree guides, mirroring namu.nvim (`└─`/`├─`/`┆ `).
---@param flags boolean[] one flag per level, `true` = last in its branch
---@return string
local function tree_prefix(flags)
  local parts = {}
  for i, is_last in ipairs(flags) do
    if i == #flags then
      parts[#parts + 1] = is_last and "└─" or "├─"
    else
      parts[#parts + 1] = is_last and "  " or "┆ "
    end
  end
  return table.concat(parts)
end

--- Signature used for cycle detection in the call tree.
---@param item table CallHierarchyItem
---@return string
local function call_signature(item)
  local range = item.selectionRange or item.range
  local line, char = -1, -1
  if range and range.start then
    line, char = range.start.line, range.start.character
  end
  return string.format("%s:%d:%d:%s", item.uri or "", line, char, item.name or "")
end

--- Convert a CallHierarchyItem into a fff item.
---@param item table CallHierarchyItem
---@param text string display text (without the icon)
---@return table
local function call_item_to_fff(item, text)
  local range = item.selectionRange or item.range
  local file = item.uri and vim.uri.to_fname(item.uri) or ""
  local icon, icon_hl = symbol_kind_icon_hl(item.kind)
  return {
    filename = file,
    lnum = range and range.start.line + 1 or 1,
    col = range and range.start.character + 1 or 1,
    text = icon .. " " .. text,
    _icon = icon,
    _icon_hl = icon_hl,
  }
end

--- Recursively fetch `callHierarchy/incomingCalls` and build a call tree.
---@param client vim.lsp.Client
---@param item table CallHierarchyItem to expand
---@param depth number current depth (direct callers are depth 1)
---@param max_depth number
---@param visited table<string, boolean>
---@param on_done fun(nodes: table[])
local function fetch_incoming(client, item, depth, max_depth, visited, on_done)
  if depth > max_depth then
    on_done({})
    return
  end
  client:request("callHierarchy/incomingCalls", { item = item }, function(err, result)
    if err or type(result) ~= "table" or #result == 0 then
      on_done({})
      return
    end
    local ordered = {}
    local pending = #result
    local function one_done()
      pending = pending - 1
      if pending > 0 then
        return
      end
      on_done(ordered)
    end
    for _, call in ipairs(result) do
      local from = call.from
      local sig = from and call_signature(from)
      if not from or visited[sig] then
        one_done()
      else
        local branch_visited = vim.deepcopy(visited)
        branch_visited[sig] = true
        local node = { item = from, children = {} }
        ordered[#ordered + 1] = node
        fetch_incoming(client, from, depth + 1, max_depth, branch_visited, function(children)
          node.children = children
          one_done()
        end)
      end
    end
  end, 0)
end

--- Flatten a call tree into fff items, prefixing nested callers with tree guides.
---@param nodes table[]
---@param parent_flags boolean[]
---@param out table[]
local function emit_call_tree(nodes, parent_flags, out)
  for i, node in ipairs(nodes) do
    local flags = vim.deepcopy(parent_flags)
    flags[#flags + 1] = (i == #nodes)
    local item = node.item
    out[#out + 1] = call_item_to_fff(item, tree_prefix(flags) .. (item.name or "?"))
    if node.children and #node.children > 0 then
      emit_call_tree(node.children, flags, out)
    end
  end
end

--- Incoming call hierarchy for the symbol under the cursor, in the fff picker
--- (replacement for `:Namu call in`). Recurses up to 10 levels of callers.
function M.call_incoming()
  local MAX_DEPTH = 10
  local bufnr = vim.api.nvim_get_current_buf()
  local clients = vim.lsp.get_clients({ bufnr = bufnr, method = "textDocument/prepareCallHierarchy" })
  if #clients == 0 then
    vim.notify("No LSP client with call hierarchy support", vim.log.levels.WARN)
    return
  end
  local client = clients[1]
  local params = vim.lsp.util.make_position_params(0, client.offset_encoding or "utf-16")
  client:request("textDocument/prepareCallHierarchy", params, function(err, result)
    if err then
      vim.notify("LSP prepareCallHierarchy error: " .. tostring(err.message or err), vim.log.levels.WARN)
      return
    end
    if type(result) ~= "table" or #result == 0 then
      vim.notify("No call hierarchy item at cursor position", vim.log.levels.WARN)
      return
    end
    local root_item = result[1]
    local visited = { [call_signature(root_item)] = true }
    fetch_incoming(client, root_item, 1, MAX_DEPTH, visited, function(nodes)
      local items = { call_item_to_fff(root_item, root_item.name or "?") }
      emit_call_tree(nodes, {}, items)
      if #items == 1 then
        vim.notify("No incoming calls found", vim.log.levels.INFO)
        return
      end
      M.open("Incoming Calls", items)
    end)
  end, bufnr)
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

--- `:oldfiles` (files recorded in ShaDa, most recent first) in the fff picker.
function M.oldfiles()
  local items = {}
  for _, path in ipairs(vim.v.oldfiles or {}) do
    local abs = vim.fs.normalize(realpath(path))
    if vim.fn.filereadable(abs) == 1 then
      items[#items + 1] = {
        filename = abs,
        lnum = 1,
        col = 1,
        text = vim.fn.fnamemodify(abs, ":~"),
      }
    end
  end

  if #items == 0 then
    vim.notify("No oldfiles", vim.log.levels.INFO)
    return
  end

  M.open("Oldfiles", items)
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

--- Whether fff's index can see `abs`: it respects .gitignore and, inside a git
--- repo, skips hidden entries (`.*`), so e.g. linux's `.config` is never indexed.
---@param abs string
---@param base string
---@return boolean
local function indexed_by_fff(abs, base)
  local real_base = realpath(base)
  local in_git = vim.uv.fs_stat(real_base .. "/.git") ~= nil
  if not in_git then
    return true -- fff only skips hidden files when a repo is present
  end
  local prefix = real_base == "/" and "/" or (real_base .. "/")
  if vim.startswith(abs, prefix) then
    for seg in abs:sub(#prefix + 1):gmatch("[^/]+") do
      if seg:sub(1, 1) == "." then
        return false
      end
    end
  end
  local ok, res = pcall(vim.system, { "git", "-C", real_base, "check-ignore", "-q", "--", abs }, { text = true })
  if ok and res and res:wait().code == 0 then
    return false
  end
  return true
end

--- Grep the current buffer's file in the fff picker. Uses fff's builtin grep
--- (filename constraint over the indexed tree) when the file is indexed, and a
--- custom per-line source when it is not (hidden / gitignored files such as
--- linux's `.config`, which fff never indexes).
---@param extra? string optional extra query (e.g. the word under the cursor)
function M.grep_current_file(extra)
  local file = vim.fn.expand("%:p")
  if file == "" then
    require("fff").live_grep(M.with_dir())
    return
  end
  local abs = realpath(vim.fs.normalize(file))
  local base = M.search_dir()
  if indexed_by_fff(abs, base) then
    require("fff").live_grep(M.current_file_grep(extra))
    return
  end

  local bufnr = vim.api.nvim_get_current_buf()
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local items = {}
  for i, line in ipairs(lines) do
    items[#items + 1] = { filename = abs, lnum = i, col = 1, text = line }
  end
  if #items == 0 then
    vim.notify("Current file is empty", vim.log.levels.INFO)
    return
  end
  local title = "File: " .. vim.fs.basename(abs)
  M.open(title, items, { query = (extra and extra ~= "") and extra or nil })
end

return M
