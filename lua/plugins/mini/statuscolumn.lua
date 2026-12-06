return {
  "nvim-mini/mini.statuscolumn",
  lazy = false,
  opts = function()
    local statuscolumn = require("mini.statuscolumn")
    return {
      content = statuscolumn.gen_content.main({
        { format = "s=lf", sep = " " },
        { ltype = "text", fold = " %C" },
        { ltype = "virt", format = "=l", lnum = "•" },
        { ltype = "wrap", format = "=l", lnum = "↳" },
      }),
      dim_inactive = false,
    }
  end,
}
