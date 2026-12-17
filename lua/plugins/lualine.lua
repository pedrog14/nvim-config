return {
  "nvim-lualine/lualine.nvim",
  event = "VeryLazy",
  opts = function()
    local lualine_require = require("lualine_require")
    lualine_require.require = require

    Snacks.picker.get({ source = "explorer" })

    local snacks_picker = {
      sections = {
        lualine_a = {
          function()
            return "Snacks.picker"
          end,
        },
        lualine_c = {
          function()
            local snacks_picker = require("snacks").picker
            local explorer = snacks_picker.get({ source = "explorer" })[1]

            return explorer.finder.filter.cwd or ""
          end,
        },
      },
      filetypes = {
        "snacks_picker_input",
        "snacks_picker_list",
        "snacks_picker_preview",
      },
    }

    local signs = require("utils.icons").diagnostic.signs

    local breadcrumbs = require("utils.lsp.breadcrumbs").get

    return {
      options = {
        theme = "auto",
        globalstatus = true,
        disabled_filetypes = { statusline = { "snacks_dashboard", "dashboard" } },
      },
      sections = {
        lualine_b = {
          "branch",
          "diff",
          {
            "diagnostics",
            symbols = {
              error = signs[1],
              warn = signs[2],
              info = signs[3],
              hint = signs[4],
            },
          },
        },
        lualine_c = {
          "filename",
          { breadcrumbs },
        },
        lualine_x = {
          "encoding",
          "fileformat",
          "filetype",
          {
            "lsp_status",
            icon = "",
            symbols = { done = "" },
            ignore_lsp = { "stylua" },
          },
        },
      },
      extensions = {
        "lazy",
        "mason",
        "quickfix",
        snacks_picker,
      },
    }
  end,
}
