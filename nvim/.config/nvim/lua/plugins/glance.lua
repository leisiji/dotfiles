local M = {}

function M.config()
  -- Lua configuration
  local glance = require("glance")
  local actions = glance.actions

  glance.setup({
    zindex = 30,
    folds = {
      folded = false,
    },
    detached = true,
    preview_win_opts = {
      number = false,
    },
    height = 40,
    border = {
      enable = true,
      top_char = "─",
      bottom_char = "─",
    },
    mappings = {
      list = {
        ["<M-k>"] = actions.preview_scroll_win(5),
        ["<M-j>"] = actions.preview_scroll_win(-5),
        ["<C-v>"] = actions.jump_vsplit,
        ["<C-s>"] = actions.jump_split,
        ["<C-t>"] = actions.jump_tab,
        ["<M-a>"] = actions.enter_win("preview"),
        ["<C-u>"] = false,
        ["<C-d>"] = false,
      },
      preview = {
        ["<M-a>"] = actions.enter_win("list"),
        ["q"] = actions.close,
      },
    },
  })
end

function M.open_preview()
  local glance = require("glance")
  glance.open("definitions", {
    hooks = {
      before_open = function(_, open_fn, _, _)
        open_fn()
        -- Trigger CursorMoved on the list buffer so Preview:update()
        -- positions the cursor at the definition instead of file top
        local list_buf = vim.api.nvim_get_current_buf()
        vim.api.nvim_exec_autocmds("CursorMoved", { buffer = list_buf })
        glance.actions.enter_win("preview")()
      end,
    },
  })
end

return M
