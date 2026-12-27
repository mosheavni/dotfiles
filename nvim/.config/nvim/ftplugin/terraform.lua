-- Prompt to run `terraform init` when the file's directory has no `.terraform`
-- directory yet. Dedup per directory so multiple .tf files don't re-prompt.
-- Use the real buffer name (not `%:p:h`, which falls back to cwd for nameless
-- buffers like fzf previews) and only act on on-disk file buffers.
require('user.terraform-docs').setup()
vim.bo.commentstring = '# %s'

local bufname = vim.api.nvim_buf_get_name(0)
local is_real_file = bufname ~= '' and vim.bo.buftype == '' and vim.fn.filereadable(bufname) == 1
local dir = is_real_file and vim.fn.fnamemodify(bufname, ':p:h') or ''

local function terraform_init(init_dir)
  local terminal = require 'user.terminal'
  local buf, job_id = terminal.open { cwd = init_dir, name = 'terraform init', focus = false }
  if job_id and buf then
    vim.schedule(function()
      terminal.send('terraform init', { buf = buf })
    end)
  end
end

vim.api.nvim_buf_create_user_command(0, 'TerraformInit', function()
  terraform_init(dir ~= '' and dir or vim.fn.getcwd())
end, { nargs = 0, desc = "Run terraform init in a split terminal in the file's directory" })

_G.__tf_init_prompted = _G.__tf_init_prompted or {}
local prompted = _G.__tf_init_prompted

local in_module_path = dir:find '/modules?/' or dir:find '/modules?$'

if dir ~= '' and not in_module_path and not prompted[dir] and vim.fn.isdirectory(dir .. '/.terraform') == 0 then
  prompted[dir] = true

  vim.schedule(function()
    local ok, fzf_utils = pcall(require, 'fzf-lua.utils')
    if ok then
      fzf_utils.fzf_exit()
    end
    vim.defer_fn(function()
      local select_opts = {
        title = 'No .terraform in ' .. vim.fn.fnamemodify(dir, ':~'),
        prompt = 'Run "terraform init"?❯ ',
      }
      vim.ui.select({ 'Yes', 'No' }, select_opts, function(choice)
        if choice ~= 'Yes' then
          return
        end
        terraform_init(dir)
      end)
    end, ok and 100 or 0)
  end)
end
