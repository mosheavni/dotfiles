vim.pack.add { 'https://github.com/nvim-tree/nvim-tree.lua' }

local sort_current = 1
local SORT_METHODS = {
  'name',
  'case_sensitive',
  'modification_time',
  'extension',
}

local function on_attach(bufnr)
  local api = require 'nvim-tree.api'

  local function opts(desc)
    return { desc = 'nvim-tree: ' .. desc, buffer = bufnr, noremap = true, silent = true, nowait = true }
  end

  local cycle_sort = function()
    if sort_current >= #SORT_METHODS then
      sort_current = 1
    else
      sort_current = sort_current + 1
    end
    api.tree.reload()
    vim.notify('Sort Method: ' .. SORT_METHODS[sort_current])
  end

  -- toggle the bookmark, then move with `key`
  local function mark_move(key)
    return function()
      api.marks.toggle()
      vim.cmd('norm ' .. key)
    end
  end

  -- run `fn` on every bookmarked node, or on the node under the cursor when nothing is bookmarked
  local function on_marks(fn)
    return function()
      local marks = api.marks.list()
      if #marks == 0 then
        table.insert(marks, api.tree.get_node_under_cursor())
      end
      for _, node in pairs(marks) do
        fn(node)
      end
      api.marks.clear()
      api.tree.reload()
    end
  end

  -- lefty/righty
  local lefty = function()
    local node_at_cursor = api.tree.get_node_under_cursor()
    -- if it's a node and it's open, close
    if node_at_cursor.nodes and node_at_cursor.open then
      api.node.open.edit()
      -- else left jumps up to parent
    else
      api.node.navigate.parent()
    end
  end
  -- function for right to assign to keybindings
  local righty = function()
    local node_at_cursor = api.tree.get_node_under_cursor()
    -- if it's a closed node, open it
    if node_at_cursor.nodes and not node_at_cursor.open then
      api.node.open.edit()
    end
  end

  -- Diffview file history for node under cursor (file or directory)
  local diff_file_history = function()
    local node = api.tree.get_node_under_cursor()
    if not node or not node.absolute_path then
      return
    end
    vim.cmd('DiffviewFileHistory ' .. vim.fn.fnameescape(node.absolute_path))
  end

  api.map.on_attach.default(bufnr)
  vim.keymap.set('n', 'x', api.node.navigate.parent_close, opts 'Close Directory')
  vim.keymap.set('n', 'v', api.node.open.vertical, opts 'Open: Vertical Split')
  vim.keymap.set('n', 'i', api.node.open.horizontal, opts 'Open: Horizontal Split')
  vim.keymap.set('n', 'cd', api.tree.change_root_to_node, opts 'CD')
  vim.keymap.set('n', 'T', cycle_sort, opts 'Cycle Sort')
  for _, lhs in ipairs { 's', '<C-e>', 'bd', 'm', 'bmv', '<Tab>' } do
    vim.keymap.del('n', lhs, { buffer = bufnr })
  end

  vim.keymap.set('n', 'h', lefty, opts 'Left')
  vim.keymap.set('n', '<Left>', lefty, opts 'Left')
  vim.keymap.set('n', '<Right>', righty, opts 'Right')
  vim.keymap.set('n', 'l', righty, opts 'Right')

  -- multi files operations
  vim.keymap.set('n', 'p', api.fs.paste, opts 'Paste')
  vim.keymap.set('n', 'J', mark_move 'j', opts 'Toggle Bookmark Down')
  vim.keymap.set('n', 'K', mark_move 'k', opts 'Toggle Bookmark Up')

  vim.keymap.set('n', 'dd', on_marks(api.fs.cut), opts 'Cut Bookmarked File(s)')
  vim.keymap.set('n', 'yy', on_marks(api.fs.copy.node), opts 'Copy Bookmarked File(s)')

  vim.keymap.set('n', 'mv', api.marks.bulk.move, opts 'Move Bookmarked')

  vim.keymap.set('n', 'r', api.fs.rename_full, opts 'Rename: Full Path')

  vim.keymap.set('n', '<leader>gd', diff_file_history, opts 'Diff File History')

  vim.keymap.set('n', 'Z', function()
    local node = api.tree.get_node_under_cursor()
    local file_path = node['absolute_path']
    local file_dir = vim.fn.fnamemodify(file_path, ':h')
    local file_type = vim.trim(vim.system({ 'file', '--mime-type', '-b', file_path }, { text = true }):wait().stdout)

    local function run(cmd)
      local ok = vim.system(cmd, { text = true }):wait()
      if ok.code ~= 0 then
        vim.notify('Extraction failed: ' .. table.concat(cmd, ' '), vim.log.levels.ERROR)
        return false
      end
      return true
    end

    if file_type == 'application/gzip' then
      run { 'tar', 'xzf', file_path, '-C', file_dir }
    elseif file_type == 'application/zip' then
      run { 'unzip', file_path, '-d', file_dir }
    elseif file_type == 'application/x-bzip2' then
      run { 'tar', 'xjf', file_path, '-C', file_dir }
    else
      vim.notify('Unsupported file type for extraction: ' .. file_type, vim.log.levels.WARN)
      return
    end
    vim.notify('Extracted: ' .. file_path)
  end, opts 'Extract File')

  -- Pin the tree window so it survives `:only`/`<C-w>o`. winpinned is
  -- window-local and nvim-tree recreates/refocuses its window after
  -- `on_attach` runs (and doesn't fire BufWinEnter along the way), so this
  -- uses the same BufEnter/WinEnter pair to reach the window nvim-tree
  -- actually settles on.
  vim.api.nvim_create_autocmd({ 'BufEnter', 'WinEnter' }, {
    buffer = bufnr,
    callback = function()
      vim.wo.winpinned = true
    end,
  })
end

return function()
  local nvim_tree = require 'nvim-tree'
  local api = require 'nvim-tree.api'

  local sort_by = function()
    return SORT_METHODS[sort_current]
  end

  nvim_tree.setup {
    live_filter = { always_show_folders = false },
    ui = { confirm = { trash = false } },
    on_attach = on_attach,
    sort = { sorter = sort_by },
    actions = {
      open_file = {
        resize_window = false,
      },
    },
    git = { enable = false },
    hijack_cursor = true,
    select_prompts = true,
    sync_root_with_cwd = true,
    update_focused_file = { enable = true },
    view = { width = '20%' },
    filters = { custom = { '\\^.git' } },
  }

  api.events.subscribe(api.events.Event.FileCreated, function(file)
    vim.cmd('edit ' .. file.fname)

    local prev = { new_name = '', old_name = '' } -- Prevents duplicate events
    vim.api.nvim_create_autocmd('User', {
      pattern = 'NvimTreeSetup',
      callback = function()
        local events = require('nvim-tree.api').events
        events.subscribe(events.Event.NodeRenamed, function(data)
          if prev.new_name ~= data.new_name or prev.old_name ~= data.old_name then
            data = data
            if _G._notify_lsp_rename then
              _G._notify_lsp_rename(data.old_name, data.new_name)
            end
          end
        end)
      end,
    })
  end)

  vim.keymap.set('n', '<leader>v', function()
    require('nvim-tree.api').tree.find_file { open = true, focus = true }
  end, { silent = true, desc = 'Open Tree under current file' })
  vim.keymap.set('n', '<leader>o', function()
    require('nvim-tree.api').tree.toggle()
  end, { silent = true, desc = 'Open Tree' })
end
