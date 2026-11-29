local M = {}
M.actions = function()
  return {
    ['Code Actions (<leader>la)'] = vim.lsp.buf.code_action,
    ['Code Lens (<leader>lx)'] = vim.lsp.codelens.run,
    ['Show Definition (gd)'] = vim.lsp.buf.definition,
    ['Show Declaration (gD)'] = vim.lsp.buf.declaration,
    ['Show Type Definition (gy)'] = vim.lsp.buf.type_definition,
    ['Show Implementation (gi)'] = vim.lsp.buf.implementation,
    ['Find References (gR)'] = function()
      vim.lsp.buf.references { includeDeclaration = false }
    end,
    ['Add workspace folder'] = vim.lsp.buf.add_workspace_folder,
    ['Remove workspace folder'] = vim.lsp.buf.remove_workspace_folder,
    ['List workspace folders'] = function()
      print(vim.inspect(vim.lsp.buf.list_workspace_folders()))
    end,
    ['Signature Help (<leader>lk)'] = vim.lsp.buf.signature_help,
    ['Signature Documentation (K)'] = vim.lsp.buf.hover,
    ['Rename symbol (<leader>lr)'] = vim.lsp.buf.rename,
    ['Diagnostics quickfix list (all open buffers)'] = vim.diagnostic.setqflist,
    ['Toggle inlay hints (<leader>lh)'] = function()
      vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled { bufnr = 0 }, { bufnr = 0 })
    end,
    ['Clear Diagnostics'] = vim.diagnostic.reset,
    ['Read Log'] = function()
      vim.cmd.tabnew()
      vim.cmd.edit(vim.lsp.log.get_filename())
    end,
    ['Delete Log'] = function()
      vim.system { 'rm', '-rf', vim.lsp.log.get_filename() }
    end,
  }
end

M.setup = function()
  require('user.menu').add_actions('LSP', M.actions())
end

return M
