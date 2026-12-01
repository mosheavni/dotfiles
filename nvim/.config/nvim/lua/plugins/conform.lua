vim.pack.add { 'https://github.com/stevearc/conform.nvim' }

local function get_lsp_formatters(bufnr)
  local formatting_clients = {}
  require('user.utils').for_each_client(bufnr, 'textDocument/formatting', function(client)
    table.insert(formatting_clients, { name = client.name, type = 'lsp' })
  end)
  return formatting_clients
end

local function get_formatter_names(bufnr)
  local fmts, is_lsp = require('conform').list_formatters_to_run(bufnr)
  local list = is_lsp and get_lsp_formatters(bufnr) or fmts
  -- stylua: ignore
  return table.concat(vim.tbl_map(function(f) return f.name end, list), ', ')
end

return function()
  vim.o.formatexpr = function()
    return require('conform').formatexpr { lsp_format = 'fallback', timeout_ms = 5000 }
  end

  local formatters_by_ft = {
    Jenkinsfile = { 'npm-groovy-lint' },
    go = { 'gofmt' },
    groovy = { 'npm-groovy-lint' },
    hcl = { 'terragrunt_hclfmt' },
    lua = { 'stylua' },
    markdown = { 'prettierd', 'injected', 'markdownlint' },
    python = function(bufnr)
      if require('conform').get_formatter_info('ruff_format', bufnr).available then
        return { 'isort', 'ruff_format' }
      end
      return { 'isort', 'black' }
    end,
    sh = { 'shfmt' },
    terraform = { 'terraform_fmt' },
    toml = { 'tombi' },
    xml = { 'xmllint' },
    zsh = { 'shfmt' },
  }
  local prettierd_filetypes =
    'astro css graphql handlebars html htmlangular javascript javascriptreact json jsonc less scss svelte typescript typescriptreact vue yaml'
  for _, ft in ipairs(vim.split(prettierd_filetypes, ' ')) do
    formatters_by_ft[ft] = { 'prettierd' }
  end

  require('conform').setup {
    log_level = vim.log.levels.INFO,
    formatters_by_ft = formatters_by_ft,
    default_format_opts = { lsp_format = 'fallback' },
    format_on_save = function(bufnr)
      vim.b[bufnr].format_changedtick = vim.api.nvim_buf_get_changedtick(bufnr)
      return { lsp_format = 'fallback', timeout_ms = 5000 }
    end,
    format_after_save = function(bufnr)
      local old_changedtick = vim.b[bufnr].format_changedtick
      local new_changedtick = vim.api.nvim_buf_get_changedtick(bufnr)
      if old_changedtick and new_changedtick > old_changedtick then
        local formatter_names = get_formatter_names(bufnr)
        if formatter_names ~= '' then
          vim.notify(string.format('Formatted using %s', formatter_names))
        end
      end
      vim.b[bufnr].format_changedtick = nil
    end,
  }

  vim.keymap.set('n', '<leader>lp', function()
    local conform_fmts = require('conform').list_formatters()
    local lsp_fmts = get_lsp_formatters(vim.api.nvim_get_current_buf())
    vim.ui.select(vim.list_extend(lsp_fmts, conform_fmts), {
      prompt = 'Select formatter❯ ',
      title = 'Formatters',
      -- stylua: ignore
      format_item = function(client) return client.name end,
    }, function(client)
      -- stylua: ignore
      if not client then return end
      local conform_opts = { formatters = { client.name }, stop_after_first = true }
      if client.type == 'lsp' then
        conform_opts = { formatters = {}, lsp_format = 'prefer' }
      end
      require('conform').format(conform_opts, function(err, did_format)
        if did_format then
          vim.notify(err and ('Error formatting: ' .. err) or ('Formatted using ' .. client.name))
        end
      end)
    end)
  end, { desc = 'Format buffer' })
end
