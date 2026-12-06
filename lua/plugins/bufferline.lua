return {
  "akinsho/bufferline.nvim",
  event = "VeryLazy",
  ---@module "bufferline"
  ---@type bufferline.UserConfig
  opts = {
    options = {
      numbers = function(num)
        return ("%s%s"):format(num.raise(num.id), num.lower(num.ordinal))
      end,
      close_command = function(n)
        Snacks.bufdelete(n)
      end,
      right_mouse_command = function(n)
        Snacks.bufdelete(n)
      end,
      buffer_close_icon = "",
      modified_icon = "",
      close_icon = "",
      always_show_bufferline = false,
      diagnostics = "nvim_lsp",
      diagnostics_indicator = function(_, _, errors)
        local indicator = ""
        local signs = require("utils.icons").diagnostic.signs

        local dict = {
          error = vim.diagnostic.severity.ERROR,
          warning = vim.diagnostic.severity.WARN,
          info = vim.diagnostic.severity.INFO,
          hint = vim.diagnostic.severity.HINT,
        }

        for type, number in pairs(errors) do
          local icon = signs[dict[type]]

          indicator = ("%s%s%s "):format(indicator, icon, number)
        end

        return vim.trim(indicator)
      end,
      offsets = {
        { filetype = "snacks_layout_box" },
      },
    },
  },
}
