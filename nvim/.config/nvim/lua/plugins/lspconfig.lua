local M = {}

function M.lsp_config()
  local servers = {
    "pyright",
    "cmake",
    "bashls",
    "vimls",
    "gopls",
    "rust_analyzer",
    "ts_ls",
    "jsonls",
    "clangd",
    "emmylua_ls",
    "dartls",
    "fish_lsp",
  }
  -- emmylua_ls treats every workspace.library entry as a source root that directly
  -- contains `lua/`. Pointing it at `lazy/` only resolves top-level modules, so
  -- each plugin directory must be listed separately.
  vim.lsp.config("emmylua_ls", {
    settings = {
      emmylua = {
        workspace = {
          library = vim.fn.glob(vim.fn.stdpath("data") .. "/lazy/*", false, true),
        },
      },
    },
  })

  vim.lsp.enable(servers)

  vim.lsp.config("clangd", {
    cmd = { "clangd", "--header-insertion=never" },
  })

  vim.lsp.inlay_hint.enable(true)
  local group = vim.api.nvim_create_augroup("my.lsp", { clear = true })

  vim.api.nvim_create_autocmd("FileType", {
    pattern = "make",
    callback = function()
      vim.lsp.start({
        name = "make-ls",
        cmd = { "make-ls" },
        root_dir = vim.fs.root(0, { "Makefile", "makefile", "GNUmakefile" }),
      })
    end,
  })

  vim.api.nvim_create_autocmd("LspProgress", {
    group = group,
    callback = function(ev)
      if vim.fn.mode() ~= "n" then
        return
      end
      local value = ev.data.params.value
      vim.api.nvim_echo({ { value.message or "done" } }, false, {
        id = "lsp." .. ev.data.client_id,
        kind = "progress",
        source = "vim.lsp",
        title = value.title,
        status = value.kind ~= "end" and "running" or "success",
        percent = value.percentage,
      })
    end,
  })

  vim.api.nvim_create_autocmd("LspAttach", {
    group = group,
    callback = function(args)
      local client = assert(vim.lsp.get_client_by_id(args.data.client_id))
      if client:supports_method("textDocument/documentHighlight") then
        vim.api.nvim_create_autocmd({ "CursorMoved" }, {
          group = group,
          callback = function()
            vim.lsp.buf.clear_references()
          end,
          buffer = args.buf,
        })
        vim.api.nvim_create_autocmd({ "CursorHold" }, {
          group = group,
          callback = function()
            vim.lsp.buf.document_highlight()
          end,
          buffer = args.buf,
        })
      end
    end,
  })

  local lspconfig = require("lspconfig")
  local configs = require("lspconfig.configs")

  if not configs.kmp_lsp then
    configs.kmp_lsp = {
      default_config = {
        cmd = { "kmp-lsp" },
        filetypes = { "kotlin", "java", "swift" },
        root_dir = lspconfig.util.root_pattern(
          "build.gradle",
          "build.gradle.kts",
          "pom.xml",
          "settings.gradle",
          "Package.swift",
          ".git"
        ),
        settings = {},
      },
    }
  end

  lspconfig.kmp_lsp.setup({})
end

return M
