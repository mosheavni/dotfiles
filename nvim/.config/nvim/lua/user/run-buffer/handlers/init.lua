-- Builtin run-buffer handlers and registry.
local M = {}

---@type table<string, RunHandler>
local handlers = {}

--- Lookup a registered handler by filetype.
---@param ft string
---@return RunHandler|nil
function M.get(ft)
  return handlers[ft]
end

---@type RunHandlerModule[]
local modules = {
  require 'user.run-buffer.handlers.make',
  require 'user.run-buffer.handlers.yaml_ghaction',
  require 'user.run-buffer.handlers.yaml_precommit',
  require 'user.run-buffer.handlers.yaml',
  require 'user.run-buffer.handlers.terraform',
  require 'user.run-buffer.handlers.lua',
  require 'user.run-buffer.handlers.groovy',
  require 'user.run-buffer.handlers.markdown',
  require 'user.run-buffer.handlers.html',
  require 'user.run-buffer.handlers.brewfile',
  require 'user.run-buffer.handlers.requirements',
  require 'user.run-buffer.handlers.helm',
  require 'user.run-buffer.handlers.package_json',
}

for _, mod in ipairs(modules) do
  handlers[mod.ft] = mod.handler
end

handlers['yaml.chart'] = M.get 'helm'

return M
