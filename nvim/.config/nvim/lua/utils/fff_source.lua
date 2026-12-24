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

local function base_path()
  return vim.fs.normalize(require("fff.conf").get().base_path or vim.fn.getcwd())
end

local function to_relative(abs_path)
  local base = base_path()
  if vim.startswith(abs_path, base .. "/") then
    return abs_path:sub(#base + 2)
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

  -- Normalise incoming items once, keeping any extra fields (e.g. `_bufnr`).
  local source = {}
  for _, it in ipairs(items) do
    local abs = vim.fs.normalize(it.filename or it.relative_path or "")
    if abs ~= "" then
      source[#source + 1] = vim.tbl_extend("force", it, {
        relative_path = to_relative(abs),
        name = vim.fs.basename(abs),
        line_number = it.lnum or it.line_number or 1,
        col = math.max(0, (it.col or 1) - 1), -- fff expects 0-based byte col
        line_content = it.text or it.line_content or "",
        is_definition = it.is_definition or false,
      })
    end
  end

  local original = fuzzy.live_grep
  fuzzy.live_grep = function(query, file_offset, page_size)
    local q = vim.trim(query or "")
    local case_sensitive = q:find("%u") ~= nil
    local needle = case_sensitive and q or q:lower()
    local out = {}
    for _, item in ipairs(source) do
      local haystack = case_sensitive and item.line_content or item.line_content:lower()
      local match_ranges
      local keep = q == ""
      if not keep then
        local s, e = haystack:find(needle, 1, true)
        if s then
          keep = true
          match_ranges = { { s - 1, e } }
        else
          local path = case_sensitive and item.relative_path or item.relative_path:lower()
          keep = path:find(needle, 1, true) ~= nil
        end
      end
      if keep then
        item.match_ranges = match_ranges
        out[#out + 1] = item
      end
    end
    local offset = file_offset or 0
    local limit = page_size and page_size > 0 and page_size or #out
    local page = {}
    for i = offset + 1, math.min(offset + limit, #out) do
      page[#page + 1] = out[i]
    end
    local next_offset = offset + #page
    if next_offset >= #out then
      next_offset = 0
    end
    return {
      items = page,
      total_matched = #out,
      total_files_searched = #source,
      total_files = #source,
      next_file_offset = next_offset,
    }
  end

  local group = vim.api.nvim_create_augroup("FFFUserSource", { clear = true })
  local function restore()
    fuzzy.live_grep = original
  end
  vim.api.nvim_create_autocmd("User", { group = group, pattern = "FFFClose", once = true, callback = restore })

  -- A blank query is short-circuited by fff before reaching live_grep, so
  -- pre-fill a single space to render the full list immediately.
  local open_opts = vim.tbl_extend("force", opts or {}, { title = title, query = " " })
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

--- Build `live_grep` options that search the current buffer's file.
--- fff only greps files under its indexed root (`base_path`, normally the cwd)
--- and its filename constraint matches paths relative to that root, so a path
--- relative to the cwd (`%:.`) resolves to nothing when the buffer's file lives
--- elsewhere. In that case re-root the picker at the file's directory and
--- constrain by basename instead.
---@param extra? string extra query appended after the filename constraint
---@return { cwd?: string, query?: string }
function M.current_file_grep(extra)
  local file = vim.fn.expand("%:p")
  if file == "" then
    return { query = extra }
  end
  local abs = vim.uv.fs_realpath(vim.fs.normalize(file)) or vim.fs.normalize(file)
  -- The picker always indexes `cwd` unless we pass `cwd`, so that is the root the
  -- query's filename constraint has to be relative to.
  local base = vim.fs.normalize(vim.fn.getcwd())
  local real_base = vim.uv.fs_realpath(base) or base
  local prefix = real_base == "/" and "/" or (real_base .. "/")
  local opts = {}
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
