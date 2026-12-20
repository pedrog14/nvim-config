---@alias range.Position { line: integer, character: integer }

---@class range.Data
---@field start range.Position
---@field end   range.Position

---@class breadcrumbs.Cache
---@field current_win integer?
---@field breadcrumbs string[]
---@field request_res any[]

local M = {}
local augroup = nil ---@type integer?
local config = require("utils.lsp.breadcrumbs.config")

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

---@param buf  integer
---@param row  integer
---@param col  integer
---@return string
local get_breadcrumbs = function(buf, row, col)
  local res = M.cache.request_res[buf] ---@type table?
  if not res then
    return ""
  end

  local symbols = config.opts.icons.symbols
  local path = {}

  while res do
    local symbol = nil ---@type table?
    for _, sym in ipairs(res) do
      if sym.range and range_contains_pos(sym.range, row, col) then
        local kind = vim.lsp.protocol.SymbolKind[sym.kind]
        path[#path + 1] = ("%s %s"):format(symbols[kind], sym.name)
        symbol = sym.children
        break
      end
    end
    res = symbol
  end

  local separator = config.opts.icons.separator

  return table.concat(path, (" %s "):format(separator))
end

---@param buf  integer
---@param win  integer
local update_str = function(buf, win)
  local cursor = vim.api.nvim_win_get_cursor(win)
  local row, col = cursor[1] - 1, cursor[2]

  M.cache.breadcrumbs[win] = get_breadcrumbs(buf, row, col)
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

  req_limit = req_limit or 10
  timeout = timeout or 500

  _, request = client:request("textDocument/documentSymbol", params, function(err, res)
    if err or not res then
      if vim.api.nvim_buf_is_valid(buf) and req_limit > 0 then
        vim.defer_fn(function()
          update_result(client, params, buf, win, request, timeout, req_limit - 1)
        end, timeout)
      end
      return
    end

    M.cache.request_res[buf] = res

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
    callback = function(_args)
      win = _args.win
    end,
  })
end

---@param args vim.api.keyset.create_autocmd.callback_args
local on_detach = function(args)
  local buf, win = args.buf, args.win

  M.cache.request_res[buf] = nil
  M.cache.breadcrumbs[win] = nil

  vim.api.nvim_clear_autocmds({ group = augroup, buf = buf })
end

---@param args vim.api.keyset.create_autocmd.callback_args
local on_win_enter = function(args)
  local buf, win = args.buf, args.win

  if vim.bo[buf].buftype == "" or vim.fn.win_gettype(win) == "" then
    M.cache.current_win = win
  end
end

---@param args vim.api.keyset.create_autocmd.callback_args
local on_win_closed = function(args)
  M.cache.breadcrumbs[args.win] = nil
end

---@param opts utils.lsp.breadcrumbs.Opts?
M.setup = function(opts)
  M.cache = { breadcrumbs = {}, request_res = {} } ---@type breadcrumbs.Cache

  config.opts = vim.tbl_deep_extend("force", config.default, opts or {})
  augroup = vim.api.nvim_create_augroup("Breadcrumbs", { clear = true })

  local setup_augroup = vim.api.nvim_create_augroup("BreadcrumbsSetup", { clear = true })

  vim.api.nvim_create_autocmd("LspAttach", { group = setup_augroup, callback = on_attach })
  vim.api.nvim_create_autocmd("LspDetach", { group = setup_augroup, callback = on_detach })

  vim.api.nvim_create_autocmd({ "BufWinEnter", "WinEnter" }, { group = setup_augroup, callback = on_win_enter })
  vim.api.nvim_create_autocmd("WinClosed", { group = setup_augroup, callback = on_win_closed })
end

---@return string
M.get = function()
  local win = M.cache.current_win
  return M.cache.breadcrumbs[win] or ""
end

return M
