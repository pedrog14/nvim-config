---@alias range.Position { line: integer, character: integer }

---@class range.Data
---@field start range.Position
---@field end   range.Position

local M = {}
local augroup = nil ---@type integer?
local config = require("utils.lsp.breadcrumbs.config")

M.cache = { request_res = {} } ---@type { request_res: any[] }

---@param range range.Data
---@param row   integer
---@param col   integer
---@return boolean
local range_contains_pos = function(range, row, col)
  local start = range.start
  local stop = range["end"]
  return (row >= start.line and row <= stop.line)
    and (row ~= start.line or col >= start.character)
    and (row ~= stop.line or col <= stop.character)
end

---@param buf integer
---@param row integer
---@param col integer
---@return string
local get_breadcrumbs = function(buf, row, col)
  local res = M.cache.request_res[buf] ---@type table?
  if not res then
    return ""
  end

  local path = { " %t" } ---@type table
  local symbols = config.opts.icons.symbols

  while res do
    local symbol = nil ---@type table?
    for _, sym in ipairs(res) do
      if sym.range and range_contains_pos(sym.range, row, col) then
        local kind = vim.lsp.protocol.SymbolKind[sym.kind]
        path[#path + 1] = (" %%#(%%#LspKind%s#%s%%#) %s"):format(kind, symbols[kind], sym.name)
        symbol = sym.children
        break
      end
    end
    res = symbol
  end

  local separator = config.opts.icons.separator

  return table.concat(path, (" %s"):format(separator))
end

---@param buf integer
---@param win integer
local update_str = function(buf, win)
  local cursor = vim.api.nvim_win_get_cursor(win)
  vim.wo[win].winbar = get_breadcrumbs(buf, cursor[1] - 1, cursor[2])
end

---@param client    vim.lsp.Client
---@param params    table
---@param buf       integer
---@param win       integer
---@param request   integer?
---@param timeout   integer?
---@param req_limit integer?
local function update_result(client, params, buf, win, request, timeout, req_limit)
  -- Cancel old request if it takes more than the value of timeout
  if request then
    client:cancel_request(request)
  end

  req_limit = req_limit or 30
  timeout = timeout or 500

  local request_res = M.cache.request_res

  _, request = client:request("textDocument/documentSymbol", params, function(err, res)
    if err or not res then
      if vim.api.nvim_buf_is_valid(buf) and req_limit > 0 then
        vim.defer_fn(function()
          update_result(client, params, buf, win, request, timeout, req_limit - 1)
        end, timeout)
      end
      return
    end

    request_res[buf] = res

    if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf then
      update_str(buf, win)
    end
  end, buf)
end

---@param args vim.api.keyset.create_autocmd.callback_args
local on_attach = function(args)
  local buf, win = args.buf, args.win

  local client_id = args.data.client_id
  if not client_id then
    return
  end

  local client = vim.lsp.get_client_by_id(client_id)
  if not (client and client:supports_method("textDocument/documentSymbol")) then
    return
  end

  local stat = vim.uv.fs_stat(vim.api.nvim_buf_get_name(buf))
  if stat and stat.size > 1024 * 1024 then
    return
  end

  local uri = vim.uri.from_buf(buf)
  if not uri or vim.split(uri, ":")[1] ~= "file" then
    return
  end

  local res_params = { textDocument = { uri = uri } }

  update_result(client, res_params, buf, win)

  vim.api.nvim_create_autocmd({ "FileChangedShellPost", "ModeChanged", "TextChanged" }, {
    group = augroup,
    buf = buf,
    callback = function()
      update_result(client, res_params, buf, win)
    end,
  })

  vim.api.nvim_create_autocmd("OptionSet", {
    group = augroup,
    pattern = "modified",
    callback = function()
      update_result(client, res_params, buf, win)
    end,
  })

  vim.api.nvim_create_autocmd({ "CursorMoved", "WinResized" }, {
    group = augroup,
    buf = buf,
    callback = function()
      update_str(buf, win)
    end,
  })

  vim.api.nvim_create_autocmd({ "BufWinEnter", "WinEnter" }, {
    group = augroup,
    buf = buf,
    callback = function()
      win = vim.api.nvim_get_current_win()
    end,
  })
end

---@param args vim.api.keyset.create_autocmd.callback_args
local on_detach = function(args)
  local buf, win = args.buf, args.win
  M.cache.request_res[buf] = nil

  if vim.api.nvim_win_get_buf(win) == buf then
    vim.wo[win].winbar = ""
  end

  vim.api.nvim_clear_autocmds({ group = augroup, buf = buf })
end

---@param opts utils.lsp.breadcrumbs.Opts?
M.setup = function(opts)
  config.opts = vim.tbl_deep_extend("force", config.default, opts or {})
  augroup = vim.api.nvim_create_augroup("LspBreadcrumbs", { clear = true })

  local setup_augroup = vim.api.nvim_create_augroup("LspBreadcrumbsSetup", { clear = true })

  vim.api.nvim_create_autocmd("LspAttach", { group = setup_augroup, callback = on_attach })
  vim.api.nvim_create_autocmd("LspDetach", { group = setup_augroup, callback = on_detach })
end

return M
