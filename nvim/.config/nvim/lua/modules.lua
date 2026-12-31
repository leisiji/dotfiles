local m = {
  { "nvim-lua/plenary.nvim" },
  { "MunifTanjim/nui.nvim" },
  { "nvim-tree/nvim-web-devicons" },

  {
    "olimorris/onedarkpro.nvim",
    lazy = false,
    priority = 1000,
    config = function()
      require("plugins.onedark").config()
    end,
  },

  {
    "dmtrKovalenko/fff",
    build = function()
      -- downloads a prebuilt binary or falls back to cargo build
      require("fff.download").download_or_build_binary()
    end,
    opts = {
      debug = {
        enabled = false,
        show_scores = false,
      },
      grep = {
        enable_filename_constraint = true,
        -- first mode is the default one; keeps fuzzy as the initial search mode
        modes = { "fuzzy", "plain", "regex", "definition_only" },
      },
      keymaps = {
        move_up = { "<C-k>", "<S-Tab>" },
        move_down = { "<C-j>", "<Tab>" },
        toggle_select = "<M-w>",
        cycle_grep_modes = "<M-c>",
        select_tab = "<C-t>",
        select = "<CR>",
        preview_scroll_up = "<M-k>",
        preview_scroll_down = "<M-j>",
      },
      layout = {
        prompt_position = "top",
        preview_position = "right",
        flex = {
          size = 130,
          wrap = "bottom",
        },
      },
    },
    lazy = false,
    keys = {
      {
        "<C-f>",
        function()
          require("utils.fff_source").grep_current_file()
        end,
      },
      {
        "<C-p>",
        function()
          require("fff").find_files(require("utils.fff_source").with_dir({
            keymaps = { select = "<C-o>", select_tab = "<CR>" },
          }))
        end,
      },
      {
        "<leader>ff",
        function()
          local word = vim.fn.expand("<cword>")
          require("utils.fff_source").grep_current_file(word)
        end,
        mode = { "n" },
      },
      {
        "<leader><leader>r",
        function()
          require("utils.fff_source").lsp_references()
        end,
      },
      {
        "<C-r>",
        function()
          require("utils.fff_source").symbols()
        end,
      },
      {
        "<leader>ws",
        function()
          require("utils.fff_source").workspace_symbols()
        end,
      },
      {
        "<leader>b",
        function()
          require("utils.fff_source").buffers()
        end,
      },
      -- vim help tags as a custom fff source (replacement for FzfCommand --vim help)
      {
        "<leader><leader>h",
        function()
          require("utils.fff_source").help()
        end,
      },
      {
        "<leader><leader>z",
        function()
          require("utils.fff_source").zoxide()
        end,
      },
      {
        "<leader>fg",
        function()
          require("fff").live_grep(require("utils.fff_source").with_dir())
        end,
      },
      {
        "<leader>m",
        function()
          require("utils.fff_source").oldfiles()
        end,
      },
    },
  },

  {
    "echasnovski/mini.ai",
    version = false,
    event = "VeryLazy",
    config = function()
      require("mini.ai").setup({
        custom_textobjects = {
          p = require("mini.ai").gen_spec.argument({ brackets = { "%b()" } }),
        },
        mappings = {
          goto_left = "M",
          goto_right = "m",
        },
      })
    end,
  },

  {
    "romus204/tree-sitter-manager.nvim",
    config = function()
      require("plugins.treesitter").config()
    end,
    dependencies = {
      {
        "nvim-treesitter/nvim-treesitter-textobjects",
        branch = "main",
        opts = {},
      },
    },
  },

  -- LSP
  {
    "neovim/nvim-lspconfig",
    event = "BufReadPost",
    config = function()
      require("plugins.lspconfig").lsp_config()
    end,
  },
  {
    "folke/lazydev.nvim",
    ft = "lua", -- only load on lua files
    opts = {},
  },

  -- completion
  {
    "kylechui/nvim-surround",
    event = "VeryLazy",
    opts = {},
  },
  {
    "windwp/nvim-autopairs",
    event = "InsertEnter",
    opts = { map_cr = true },
    -- use opts = {} for passing setup options
    -- this is equivalent to setup({}) function
  },
  {
    "saghen/blink.cmp",
    lazy = false,
    dependencies = {
      { "saghen/blink.lib" },
      { "rafamadriz/friendly-snippets" },
      { "xzbdmw/colorful-menu.nvim", opts = {} },
    },
    build = function()
      require("blink.cmp").build():wait(60000)
    end,
    opts = require("plugins.blink").config,
  },

  {
    "stevearc/conform.nvim",
    keys = {
      {
        "<leader>e",
        function()
          require("plugins.conform").format()
        end,
        mode = "",
      },
    },
    config = function()
      require("plugins.conform").config()
    end,
  },

  -- markdown
  {
    "gen4438/nvim-FeMaco.lua",
    config = function()
      require("plugins.femaco").config()
    end,
    cmd = "FeMaco",
    keys = {
      { "<leader><leader>e", "<cmd>FeMaco<CR>" },
    },
  },

  {
    "junegunn/vim-easy-align",
    cmd = "EasyAlign",
  },

  -- Git
  {
    "lewis6991/gitsigns.nvim",
    event = "VeryLazy",
    config = function()
      require("plugins.gitsigns").config()
    end,
    keys = {
      { "<leader><leader>n", "<cmd>Gitsigns next_hunk<CR>" },
      { "<leader><leader>N", "<cmd>Gitsigns prev_hunk<CR>" },
      {
        "<leader><leader>b",
        function()
          require("plugins.gitsigns").blame_line()
        end,
      },
    },
  },
  -- indent
  {
    "nmac427/guess-indent.nvim",
    opts = {
      filetype_exclude = {
        "markdown",
      },
    },
  },
  {
    "shellRaining/hlchunk.nvim",
    lazy = true,
    event = "VeryLazy",
    opts = {
      chunk = {
        enable = true,
      },
      indent = {
        enable = true,
        delay = 800,
        style = {
          "#FF0000",
          "#FF7F00",
          "#FFFF00",
          "#00FF00",
          "#00FFFF",
          "#0000FF",
          "#8B00FF",
        },
      },
      exclude_filetypes = {
        "minifiles",
        "toggleterm",
        "grug-far",
      },
    },
  },

  -- terminal
  {
    "akinsho/toggleterm.nvim",
    config = function()
      require("plugins.toggleterm").config()
    end,
    cmd = { "ToggleTerm", "TermExec" },
  },

  {
    "willothy/flatten.nvim",
    opts = {
      hooks = {
        pipe_path = function()
          for _, arg in ipairs(vim.v.argv) do
            if arg:match("/tmp/fish") then
              return nil
            end
          end
          if vim.env.NVIM then
            return vim.env.NVIM
          end
          return nil
        end,
      },
      window = {
        open = "tab",
      },
    },
    lazy = false,
    priority = 1001,
  },

  {
    "catgoose/nvim-colorizer.lua",
    lazy = true,
    ft = { "html", "css", "help", "lua", "vim" },
    opts = {},
  },

  -- <C-g>: open grug-far
  {
    "mikavilpas/yazi.nvim",
    version = "*",
    event = "VeryLazy",
    keys = {
      {
        "<leader>tj",
        mode = { "n", "v" },
        "<cmd>Yazi<cr>",
      },
      {
        "<leader>tr",
        "<cmd>Yazi cwd<cr>",
      },
      {
        "<C-t>",
        mode = { "n" },
        function()
          require("plugins.yazi").git_changes()
        end,
      },
    },
    opts = {
      open_for_directories = true,
      keymaps = {
        show_help = "<f1>",
        -- open_file_in_tab = "<cr>",
        change_working_directory = "<c-c>",
      },
    },
    init = function()
      vim.g.loaded_netrwPlugin = 1
    end,
  },

  {
    "ethanholz/nvim-lastplace",
    config = function()
      require("nvim-lastplace").setup({
        lastplace_ignore_buftype = { "terminal" },
      })
    end,
  },

  {
    "Mr-LLLLL/interestingwords.nvim",
    lazy = true,
    keys = { { "<leader>k" } },
    config = function()
      require("plugins.words").config()
    end,
  },

  {
    "akinsho/bufferline.nvim",
    opts = {
      options = {
        mode = "tabs",
        tab_size = 1,
        trucate_names = false,
        numbers = function(opts)
          return string.format("%s", opts.ordinal)
        end,
        indicator = {
          style = "underline",
        },
      },
    },
  },

  {
    "Bekaboo/dropbar.nvim",
    event = "BufReadPost",
    config = function()
      require("plugins.dropbar").config()
    end,
    keys = {
      {
        "<leader>u",
        function()
          require("dropbar.api").pick()
        end,
      },
    },
  },

  {
    "MagicDuck/grug-far.nvim",
    lazy = true,
    keys = {
      {
        "<leader>d",
        function()
          require("plugins.grug-far").search_cur_dir()
        end,
      },
      {
        "<leader>x",
        function()
          require("plugins.grug-far").find_refs()
        end,
      },
      {
        "<leader>c",
        function()
          require("plugins.grug-far").find_defs()
        end,
      },
      {
        "<leader>fa",
        function()
          vim.fn.feedkeys(":MyGrugFar " .. vim.fn.expand("<cword>"), "n")
        end,
      },
    },
    cmd = "MyGrugFar",
    config = function()
      require("plugins.grug-far").config()
    end,
  },

  {
    "dnlhc/glance.nvim",
    lazy = true,
    cmd = "Glance",
    config = function()
      require("plugins.glance").config()
    end,
    keys = {
      { "<M-r>", "<cmd>Glance references<cr>" },
      {
        "<leader><leader>p",
        function()
          require("plugins.glance").open_preview()
        end,
      },
    },
  },

  {
    "folke/flash.nvim",
    event = "VeryLazy",
    ---@type Flash.Config
    opts = {},
    keys = {
      {
        "r",
        mode = { "n", "x", "o" },
        function()
          require("flash").jump({
            search = { forward = true, wrap = false, multi_window = false },
          })
        end,
      },
      {
        "R",
        mode = { "n", "x", "o" },
        function()
          require("flash").jump({
            search = { forward = false, wrap = false, multi_window = false },
          })
        end,
      },
    },
  },
  {
    "folke/snacks.nvim",
    priority = 1000,
    lazy = false,
    opts = {
      -- your configuration comes here
      -- or leave it empty to use the default settings
      -- refer to the configuration section below
      bigfile = { enabled = true },
      dashboard = { enabled = true },
      explorer = { enabled = false },
      indent = { enabled = false },
      input = { enabled = true },
      picker = { enabled = true },
      notifier = { enabled = true },
      quickfile = { enabled = true },
      scope = { enabled = false },
      scroll = { enabled = false },
      statuscolumn = { enabled = false },
      styles = {
        notification = {
          focusable = false,
        },
      },
    },
  },
  {
    "esmuellert/codediff.nvim",
    cmd = "CodeDiff",
    -- nvim here links against its own bundled glibc (2.40) whose library search
    -- path does not include /usr/lib/x86_64-linux-gnu, so a libvscode_diff.so
    -- built with OpenMP fails with "libgomp.so.1: cannot open shared object file".
    -- Build without OpenMP to avoid the libgomp dependency.
    build = "cmake -B build -S . -DENABLE_OPENMP=OFF && cmake --build build",
    opts = {
      explorer = {
        untracked = "no",
      },
      diff = {
        compact = true,
      },
      highlights = {
        line_insert = "#1f5c33",
        line_delete = "#6b232e",
        char_insert = "#2e8548",
        char_delete = "#9c3441",
      },
      keymaps = {
        view = {
          quit = "<leader>q",
          toggle_explorer = "<C-b>",
          next_hunk = "<leader><leader>n",
          prev_hunk = "<leader><leader>N",
          next_file = "<leader><leader>f",
          prev_file = "<leader><leader>F",
        },
        explorer = {
          select = "<CR>",
          hover = "K",
          refresh = "R",
          toggle_view_mode = "i",
        },
      },
    },
    keys = {
      { "<leader><leader>o", "<cmd>CodeDiff file HEAD<CR>" },
      { "<leader><leader>l", "<cmd>CodeDiff history %<CR>" },
    },
  },
  {
    "rachartier/tiny-cmdline.nvim",
    init = function()
      vim.o.cmdheight = 0
    end,
  },
  {
    "leisiji/call-hierarchy.nvim",
    cmd = { "CallHierarchy", "CallHierarchyIncoming", "CallHierarchyOutgoing" },
    keys = {
      {
        "<M-c>",
        function()
          require("call-hierarchy").incoming_calls()
        end,
        desc = "Incoming calls",
      },
    },
    opts = {
      keymaps = {
        toggle_expand = { "<CR>" },
        toggle_direction = {},
      },
    },
  },
  -- {
  --   "chrisgrieser/nvim-lsp-endhints",
  --   event = "LspAttach",
  --   opts = {}, -- required, even if empty
  -- },
}

if vim.fn.executable("fcitx5") == 1 then
  m[#m + 1] = { "h-hg/fcitx.nvim", event = "InsertEnter" }
end

require("lazy").setup(m)
