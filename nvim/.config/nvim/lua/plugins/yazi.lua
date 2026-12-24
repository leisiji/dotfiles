local M = {}

function M.git_changes()
  local dir = vim.fn.expand("%:p:h")

  local git_root =
    vim.fn.systemlist("cd " .. vim.fn.shellescape(dir) .. " && git rev-parse --show-toplevel 2>/dev/null")[1]

  local open_path = (git_root and git_root ~= "") and git_root or dir

  require("yazi").yazi({
    hooks = {
      on_yazi_ready = function(_, _, api)
        api:emit_to_yazi({ "plugin", "vcs-files" })
      end,
      yazi_closed_successfully = nil,
      yazi_opened = nil,
      yazi_opened_multiple_files = nil,
    },
  }, open_path)
end

return M
