local ts = vim.treesitter
local M = {}

local BASE_URL = 'https://registry.terraform.io/providers/'
-- Terraform block types -> registry URL segments
local BLOCK_TYPE_URL = { resource = 'resources', data = 'data-sources' }

M.config = {
  -- Provider source for providers not in the map
  default_provider_source = 'hashicorp',
  provider_source_map = {
    cloudflare = 'cloudflare',
    confluent = 'confluentinc',
    fastly = 'fastly',
    github = 'integrations',
    ibm = 'IBM-Cloud',
    mongodbatlas = 'mongodb',
    newrelic = 'newrelic',
    shell = 'scottwinkler',
    spotinst = 'spotinst',
    vcd = 'vmware',
  },
  -- Registry docs slug: most providers drop the prefix (aws_instance -> instance).
  -- Listed providers keep the full resource type name in the URL path.
  full_resource_name_providers = {
    confluent = true,
  },
}

--- Find the enclosing 'block' node (e.g. a 'resource' or 'data' block).
---@param node TSNode? The starting node (cursor position).
---@return TSNode?
local function find_block_node(node)
  while node and node:type() ~= 'block' do
    node = node:parent()
  end
  return node
end

--- Extract the resource identifier (e.g. "aws_instance"): the block's first string_lit child, unquoted.
---@param block_node TSNode
---@param bufnr integer
---@return string?
local function get_resource_identifier_from_block(block_node, bufnr)
  for i = 0, block_node:named_child_count() - 1 do
    local child = block_node:named_child(i)
    if child and child:type() == 'string_lit' then
      return (ts.get_node_text(child, bufnr):gsub('^"(.+)"$', '%1'))
    end
  end
end

--- Get all resource documentation components from the current cursor position.
---@return table? info everything needed to build the URL
local function get_resource_info()
  local bufnr = vim.api.nvim_get_current_buf()
  local cursor_pos = vim.api.nvim_win_get_cursor(0)

  local start_node = ts.get_node { bufnr = bufnr, pos = { cursor_pos[1] - 1, cursor_pos[2] } }
  local block_node = find_block_node(start_node)
  local resource_id = block_node and get_resource_identifier_from_block(block_node, bufnr)
  if not resource_id then
    return nil
  end

  -- Split at the first underscore: aws_instance -> aws, instance
  local provider_prefix, type_suffix = resource_id:match '^([^_]+)_(.*)$'
  if not provider_prefix then
    return nil
  end

  -- The block type ("resource" or "data") selects the URL segment
  local block_type_node = block_node:named_child(0)
  local block_type = block_type_node and ts.get_node_text(block_type_node, bufnr) or ''

  -- The attribute under the cursor becomes the jump anchor
  local argument_name
  ---@type TSNode?
  local current = start_node
  while current and current ~= block_node and not argument_name do
    if current:type() == 'attribute' then
      local arg_id_node = current:named_child(0)
      if arg_id_node and arg_id_node:type() == 'identifier' then
        argument_name = ts.get_node_text(arg_id_node, bufnr)
      end
    end
    current = current:parent()
  end

  return {
    resource_id = resource_id,
    source = M.config.provider_source_map[provider_prefix] or M.config.default_provider_source,
    provider_prefix = provider_prefix,
    type_suffix = type_suffix,
    url_type = BLOCK_TYPE_URL[block_type],
    argument_name = argument_name,
  }
end

--- Registry docs path segment for a resource or data source type.
---@param provider_prefix string
---@param resource_id string
---@param type_suffix string
---@return string
function M.doc_type_slug(provider_prefix, resource_id, type_suffix)
  return M.config.full_resource_name_providers[provider_prefix] and resource_id or type_suffix
end

--- Build the final documentation URL.
---@param info table Resource info.
---@return string
function M.build_url(info)
  local type_slug = M.doc_type_slug(info.provider_prefix, info.resource_id, info.type_suffix)
  local url = string.format('%s%s/%s/latest/docs/%s/%s', BASE_URL, info.source, info.provider_prefix, info.url_type, type_slug)
  return info.argument_name and (url .. '#' .. info.argument_name .. '-1') or url
end

--- Open the terraform documentation from the current cursor position.
M.open_docs = function()
  local info = get_resource_info()

  if not info or not info.url_type then
    vim.notify("Could not find a valid Terraform 'resource' or 'data' block under the cursor.", vim.log.levels.WARN, { title = 'Terraform Docs' })
    return
  end

  vim.ui.open(M.build_url(info))
  vim.notify('Opening documentation for ' .. info.resource_id .. '...', vim.log.levels.INFO, { title = 'Terraform Docs' })
end

--- Register the buffer-local `:OpenDoc` command and its menu action.
M.setup = function()
  vim.api.nvim_buf_create_user_command(0, 'OpenDoc', M.open_docs, { nargs = 0, desc = 'Open Terraform documentation for the resource under the cursor' })

  require('user.menu').add_actions('Terraform', {
    ['Open docs for resource under cursor (:OpenDoc)'] = function()
      vim.cmd 'OpenDoc'
    end,
  })
end

return M
