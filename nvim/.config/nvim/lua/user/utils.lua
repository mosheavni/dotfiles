---@class Utils
local M = {}

-- Helper functions
vim.cmd [[
function! GetVisualSelection() abort
  let [lnum1, col1] = getpos("'<")[1:2]
  let [lnum2, col2] = getpos("'>")[1:2]
  let lines = getline(lnum1, lnum2)
  let lines[-1] = lines[-1][: col2 - (&selection ==? 'inclusive' ? 1 : 2)]
  let lines[0] = lines[0][col1 - 1:]
  let entire_selection = join(lines, "\n")
  return entire_selection
endfunction

function! GetMotion(motion)
  let saved_register = getreg('a')
  defer setreg('a', saved_register)

  exe 'normal! ' .. a:motion .. '"ay'
  return @a
endfunction

function! ReplaceMotion(motion, text)
  let saved_register = getreg('a')
  defer setreg('a', saved_register)

  let @a = a:text

  exe 'normal! ' .. a:motion .. '"ap'
endfunction
]]

---Returns the current visual selection and exits visual mode
---@return string text The selected text
function M.get_visual_selection()
  local esc = vim.keycode '<esc>'
  vim.api.nvim_feedkeys(esc, 'x', false)
  local vstart = vim.fn.getpos "'<"
  local vend = vim.fn.getpos "'>"
  return table.concat(vim.fn.getregion(vstart, vend), '\n')
end

---Converts country code to emoji of the country flag
---@param country_iso string The country code in 2 uppercase letters (e.g. "US", "GB")
---@return string emoji The country flag emoji
function M.country_os_to_emoji(country_iso)
  local COUNTRY_CODE_OFFSET = 127397
  local flag_icon = {}
  for i = 1, #country_iso do
    table.insert(flag_icon, vim.fn.nr2char(country_iso:byte(i) + COUNTRY_CODE_OFFSET, true))
  end
  return table.concat(flag_icon)
end

-- Static mappings
M.filetype_to_extension = {
  bash = 'sh',
  javascript = 'js',
  javascriptreact = 'jsx',
  kotlin = 'kt',
  markdown = 'md',
  perl = 'pl',
  python = 'py',
  ruby = 'rb',
  rust = 'rs',
  terraform = 'tf',
  typescript = 'ts',
  typescriptreact = 'tsx',
  zsh = 'sh',
}

M.filetype_to_command = {
  go = 'go',
  html = 'open',
  javascript = 'node',
  json = 'jq',
  python = 'python3',
  sh = 'bash',
  terraform = 'terraform plan',
  typescript = 'node',
  typescriptreact = 'node',
  yaml = 'yq',
  -- yaml.ghaction: see user/gh-actions.lua (run-buffer builds the act command)
  ['yaml.ghaction'] = 'act',
  zsh = 'zsh',
}

---@param ft string
---@return string
function M.command_for_filetype(ft)
  local cmd = M.filetype_to_command[ft]
  if cmd then
    return cmd
  end
  local base = ft:match '^([^%.]+)'
  if base and base ~= ft then
    cmd = M.filetype_to_command[base]
    if cmd then
      return cmd
    end
  end
  return 'bash'
end

-- Cache emojis table
local EMOJIS = {
  '★',
  '☘️',
  '⚓️',
  '✨',
  '❄️',
  '🇮🇱',
  '🌍',
  '🌒',
  '🎉',
  '🎯',
  '🐙',
  '👑',
  '👰',
  '👻',
  '👾',
  '💖',
  '💯',
  '🔥',
  '😈',
  '🙉',
  '🚀',
  '🤖',
  '🤠',
  '🤡',
  '🤩',
  '🥨',
  '🥳',
}

---Returns a random emoji from the predefined list
---@return string emoji The random emoji
function M.random_emoji()
  return EMOJIS[math.random(#EMOJIS)]
end

---@param file_name string The filename to load
---@return table|nil The content of the file
function M.read_json_file(file_name)
  local file_path = file_name
  local file = io.open(file_path, 'r')
  if not file then
    return nil
  end

  local json_data = file:read '*a'
  file:close()

  local ok, decoded = pcall(vim.json.decode, json_data, { luanil = { object = true, array = true } })
  if ok then
    return decoded
  end
  return nil
end

---@alias user.utils.PackInstallSpec string|vim.pack.Spec

---@class user.utils.LoadPluginOpts
---@field pack_spec? user.utils.PackInstallSpec Remote install spec for the main plugin (e.g. `version`, `build`). Defaults to `plugin_name`.
---@field additional_plugins? user.utils.PackInstallSpec[] Extra specs passed to `vim.pack.add` after the main plugin when installing remotely.

--- Load a plugin from `~/Repos/<repo>` when present, otherwise via `vim.pack.add`.
---@param plugin_name string GitHub URL or path used to resolve the local dev directory and default remote install.
---@param opts? user.utils.LoadPluginOpts
function M.load_plugin(plugin_name, opts)
  opts = opts or {}
  -- normalized_name is the repo name alone, without the username or URL prefix. For example, "search-replace.nvim" from "https://github.com/mosheavni/search-replace.nvim"
  local normalized_name = plugin_name:match '([^/]+)$'
  local plugin_dev = vim.fn.expand '~/Repos/' .. normalized_name
  if vim.fn.isdirectory(plugin_dev) == 1 then
    vim.opt.runtimepath:prepend(plugin_dev)
  else
    vim.pack.add { opts.pack_spec or plugin_name }
    local additional_plugins = opts.additional_plugins
    if additional_plugins and #additional_plugins > 0 then
      vim.pack.add(additional_plugins)
    end
  end
end

---Calls `fn(client)` for every LSP client that supports `method`.
---@param bufnr integer|nil Buffer to scope clients/support-check to, or nil for all attached clients unfiltered.
---@param method string LSP method name checked via `client:supports_method`.
---@param fn fun(client: vim.lsp.Client)
function M.for_each_client(bufnr, method, fn)
  local clients
  if bufnr then
    clients = vim.lsp.get_clients { bufnr = bufnr }
  else
    clients = vim.lsp.get_clients()
  end
  for _, client in ipairs(clients) do
    local supports
    if bufnr then
      ---@diagnostic disable-next-line: param-type-mismatch
      supports = client:supports_method(method, bufnr)
    else
      supports = client:supports_method(method)
    end
    if supports then
      fn(client)
    end
  end
end

--- Pick one of `options` via `inputlist`; a single option is picked without prompting.
---@param options { text: string, value: string }[]
---@return string|nil value nil when there are no options or the prompt is cancelled
function M.pick_option(options)
  local idx = #options > 1 and vim.fn.inputlist(vim.tbl_map(function(option)
    return option.text
  end, options)) or 1
  return options[idx] and options[idx].value
end

return M
