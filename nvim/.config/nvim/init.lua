vim.g.mapleader = " "
vim.g.maplocalleader = ","

-- avoid loading inner plugins
vim.g.loaded_2html_plugin = 1
vim.g.loaded_gzip = 1
vim.g.loaded_netrwPlugin = 1
vim.g.loaded_tarPlugin = 1
vim.g.loaded_zipPlugin = 1
vim.g.loaded_fzf = 1
vim.g.loaded_gtags = 1
vim.g.loaded_gtags_cscope = 1

vim.opt.laststatus = 3

local mapkey = vim.api.nvim_set_keymap
local keymap_opts = { noremap = true, silent = true }

local function quit()
  local bufnrs = vim.fn.win_findbuf(vim.fn.bufnr())
  if #bufnrs > 1 or vim.fn.expand("%") == "" or vim.fn.tabpagenr("$") == 1 then
    vim.cmd("q")
  else
    vim.cmd("bd")
  end
end

local function show_documents()
  local filetype = vim.bo.filetype
  local word = vim.fn.expand("<cword>")

  if filetype == "vim" or filetype == "lua" or filetype == "help" then
    vim.cmd("vertical h " .. word)
  else
    vim.cmd("vertical Man " .. word)
  end
end

-- Jump to the definition under the cursor, but open it with `open` instead of
-- reusing the current window. `open` runs only when a single location is found;
-- multiple candidates fall back to the quickfix list.
local function definition_in(open)
  return function()
    local from = vim.fn.getpos(".")
    local tagname = vim.fn.expand("<cword>")
    local win = vim.fn.bufwinid(vim.api.nvim_get_current_buf())
    vim.lsp.buf.definition({
      on_list = function(what)
        if #what.items == 0 then
          return
        end
        vim.fn.setqflist({}, " ", what)
        if #what.items == 1 then
          vim.fn.settagstack(win, { items = { { tagname = tagname, from = from } } }, "t")
          open()
          vim.cmd("cfirst")
        else
          vim.cmd("botright copen")
        end
      end,
    })
  end
end

local function init_nvim_keys()
  local nn_maps = {
    { "<M-a>", "<C-w>w" },
    { "H", "^" },
    { "L", "$" },
    { "<C-j>", "5j" },
    { "<C-k>", "5k" },
    { "<M-e>", "5e" },
    { "<M-b>", "5b" },
    { "<M-w>", "5w" },
    { "<M-y>", "<C-r>" },
    { "<leader>p", '"*p' },
    { "<M-q>", "g<Tab>" },
  }
  local vn_maps = {
    { "H", "^" },
    { "L", "g_" },
    { "<C-j>", "5j" },
    { "<C-k>", "5k" },
    { "<M-e>", "5e" },
    { "<M-b>", "5b" },
    { "<leader>y", '"*y' },
    { "<leader>y", '"+y' },
  }
  local cmd_maps = {
    { "<leader>s", "w" },
    { "<M-l>", "tabn" },
    { "<M-h>", "tabp" },
    { "<leader><leader>q", "qa" },
    { "<leader>rt", "%retab!" },
    { "<M-s>", [[let _s=@/<Bar>:%s/\s\+$//e<Bar>:let @/=_s<Bar>]] }, -- remove trailing whitespace
    { "<leader>L", "20winc >" },
    { "<leader>H", "20winc <" },
    { "<leader>K", "10winc +" },
    { "<leader>J", "10winc -" },
    { "<Tab>", "nohl" },
  }
  local func_maps = {
    { "<leader>q", quit },
    { "K", show_documents },
    {
      "<CR>",
      function()
        require("utils.open_file_under_cursor").open()
      end,
    },
    { "<leader>rn", vim.lsp.buf.rename },
    { "<leader>ca", vim.lsp.buf.code_action },
    {
      "<leader>a",
      function()
        vim.diagnostic.jump({ count = 1, severity = vim.diagnostic.severity.ERROR })
      end,
    },
    {
      "<M-g>",
      function()
        vim.diagnostic.open_float({ border = "single" })
      end,
    },
    {
      "<leader>tc",
      function()
        require("plugins.toggleterm").cd()
      end,
    },
    -- terminal
    {
      "<C-x>",
      function()
        require("plugins.toggleterm").toggle()
      end,
    },
    -- run fish `repo_files` (fzf over repo_list.sh) in a floating terminal
    {
      "<M-u>",
      function()
        if package.loaded["toggleterm.terminal"] == nil then
          pcall(function()
            require("lazy").load({ plugins = { "toggleterm.nvim" } })
          end)
        end
        local Terminal = require("toggleterm.terminal").Terminal
        local dir = vim.fn.expand("%:p:h")
        local term = Terminal:new({
          cmd = "fish -ic repo_files",
          dir = (dir ~= "" and vim.fn.isdirectory(dir) == 1) and dir or nil,
          direction = "float",
          close_on_exit = true,
          hidden = true,
        })
        term:toggle()
      end,
    },
    {
      "<M-k>",
      function()
        vim.lsp.buf.hover({ border = "rounded" })
      end,
    },
    {
      "<leader>z",
      function()
        require("utils.auto_width").auto_adjust_width()
      end,
    },
    {
      "<M-j>",
      function()
        vim.lsp.buf.definition()
      end,
    },
    -- definition in a vertical split instead of jumping in the current window
    {
      "<M-v>",
      definition_in(function()
        vim.cmd("vsplit")
      end),
    },
    -- definition in a new tab
    {
      "<M-t>",
      definition_in(function()
        vim.cmd("tabnew")
      end),
    },
  }

  local emacs_maps = {
    { "<M-b>", "<C-Left>" },
    { "<M-f>", "<C-Right>" },
    { "<C-b>", "<Left>" },
    { "<C-f>", "<Right>" },
    { "<C-d>", "<Delete>" },
    { "<C-a>", "<Home>" },
    { "<C-e>", "<End>" },
    { "<C-h>", "<Backspace>" },
    { "<C-j>", "<Down>" },
    { "<C-k>", "<Up>" },
    { "<M-b>", "<C-Left>" },
    { "<M-f>", "<C-Right>" },
  }
  vim.keymap.set("i", "<M-d>", '<C-g>u<Cmd>normal! "_dw<CR>', { noremap = true })
  for _, v in ipairs(emacs_maps) do
    vim.keymap.set({ "c", "i" }, v[1], v[2], { noremap = true })
  end

  for _, v in ipairs(nn_maps) do
    mapkey("n", v[1], v[2], keymap_opts)
  end
  for i = 1, 9, 1 do
    mapkey("n", string.format("<M-%d>", i), string.format("<cmd>tabn%d<cr>", i), keymap_opts)
  end
  for _, v in ipairs(vn_maps) do
    mapkey("v", v[1], v[2], keymap_opts)
  end
  for _, v in ipairs(cmd_maps) do
    mapkey("n", v[1], "<cmd>" .. v[2] .. "<cr>", keymap_opts)
  end
  for _, v in ipairs(func_maps) do
    vim.keymap.set("n", v[1], v[2], keymap_opts)
  end

  mapkey("t", "<M-e>", "<C-\\><C-n>", keymap_opts)
end

local function init_plugins_keymaps()
  -- easy align
  mapkey("x", "ga", ":EasyAlign<cr>", {})

  -- lsp
  vim.keymap.set("i", "<M-k>", vim.lsp.buf.signature_help, keymap_opts)

  vim.keymap.set("c", "<C-k>", "<S-Tab>", { noremap = true })
end

init_nvim_keys()

-- options
if vim.g.vscode then
  return
end

local global_cfg = {
  hidden = true,
  backup = false,
  writebackup = false,
  autoread = true,
  autowrite = true,
  smarttab = true,
  smartindent = true,
  scrolloff = 10,
  undofile = true,
  incsearch = true,
  ignorecase = true,
  smartcase = true,
  laststatus = 0,
  showtabline = 2,
  updatetime = 500,
  shortmess = "aoOTIcF",
  completeopt = "menu,menuone,noselect",
  --expandtab = true,
  cmdheight = 0,
  -- tabclose = "uselast"
  -- jumpoptions = "stack",
  -- foldmethod = "expr",
  -- foldexpr = "nvim_treesitter#foldexpr()",
  mouse = "nv",
}
local win_cfg = {
  signcolumn = "yes",
  number = true,
  cul = true,
}
local buf_cfg = {
  tabstop = 4,
  shiftwidth = 4,
  softtabstop = 4,
  swapfile = false,
  undofile = true,
  --expandtab = true,
}
for k, v in pairs(global_cfg) do
  vim.o[k] = v
end
for k, v in pairs(win_cfg) do
  vim.wo[k] = v
end
for k, v in pairs(buf_cfg) do
  vim.opt[k] = v
end

local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
vim.opt.rtp:prepend(lazypath)
require("modules")
require("autocmds")
require("myclipboard")

init_plugins_keymaps()

-- vim.o.mouse not work: https://github.com/neovim/neovim/issues/28992
vim.cmd([[
  set list lcs=tab:→\ ,trail:·
]])

require("vim._core.ui2").enable({})
