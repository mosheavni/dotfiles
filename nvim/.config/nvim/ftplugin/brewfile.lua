vim.bo.commentstring = '# %s'

-- Section order on save; any other line (comments, blanks) goes last, in its original order
local RANK = { tap = 1, brew = 2, go = 3, cargo = 4, cask = 5, mas = 6 }

local function sort_brewfile()
  local buckets = { {}, {}, {}, {}, {}, {}, {} }
  for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
    table.insert(buckets[RANK[line:match '^(%a+) '] or 7], line)
  end
  local sorted = {}
  for i, bucket in ipairs(buckets) do
    if i < 7 then
      table.sort(bucket)
    end
    vim.list_extend(sorted, bucket)
  end
  vim.api.nvim_buf_set_lines(0, 0, -1, false, sorted)
end

local group = vim.api.nvim_create_augroup('SortBrewfile', { clear = false })
vim.api.nvim_clear_autocmds { group = group, buffer = 0 }
vim.api.nvim_create_autocmd('BufWritePre', {
  group = group,
  buffer = 0,
  callback = sort_brewfile,
})
