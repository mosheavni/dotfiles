vim.pack.add {
  'https://github.com/nvim-lua/plenary.nvim',
  'https://github.com/tpope/vim-fugitive',
  'https://github.com/sindrets/diffview.nvim',
}

local git_funcs = require 'user.git'

local function print_branch_to_line()
  git_funcs.get_branch(function(branch)
    vim.schedule(function()
      local current_line = vim.api.nvim_get_current_line()
      vim.api.nvim_set_current_line(current_line .. branch)
    end)
  end)
end

local function copy_branch_to_clipboard()
  git_funcs.get_branch(function(branch)
    vim.schedule(function()
      vim.fn.setreg('+', branch)
      git_funcs.prnt('Copied current branch "' .. branch .. '" to clipboard.')
    end)
  end)
end

-- defer: closing an fzf picker leaves a pending |stopinsert| that would drop the input into Normal mode
local function after_fzf_close(fn)
  vim.defer_fn(fn, 100)
end

local function create_worktree()
  local main = git_funcs.get_worktrees_sync()[1]
  if not main then
    return git_funcs.prnt('Not in a git repository', true)
  end
  vim.ui.input({ prompt = 'Worktree directory❯ ', default = main, completion = 'dir' }, function(dir)
    if not dir or vim.trim(dir) == '' then
      return
    end
    local NEW_BRANCH = '[New branch]'
    local choices = vim.list_extend({ NEW_BRANCH }, git_funcs.get_free_branches_sync())
    -- schedule: the input's pending |stopinsert| would otherwise drop the picker into Normal mode
    vim.schedule(function()
      vim.ui.select(choices, { title = 'Worktree branch', prompt = 'Branch❯ ' }, function(choice)
        if not choice then
          return
        end
        local function create(branch)
          local created = git_funcs.add_worktree(vim.trim(dir), branch)
          if not created then
            return
          end
          vim.ui.select({ 'Yes', 'No' }, { prompt = 'Go to the new worktree?❯ ' }, function(go)
            if go == 'Yes' then
              require('user.projects').open_project(created)
            end
          end)
        end
        if choice ~= NEW_BRANCH then
          return create(choice)
        end
        after_fzf_close(function()
          vim.ui.input({ prompt = 'New branch name❯ ' }, function(branch)
            branch = vim.trim(branch or '')
            if branch ~= '' then
              create(branch)
            end
          end)
        end)
      end)
    end)
  end)
end

local actions = function()
  return {
    ['Create Pull Request'] = git_funcs.create_pull_request,
    ['Create worktree'] = create_worktree,
    ['List worktrees'] = function()
      local branches = {}
      require('user.projects').pick_project {
        dirs = function()
          branches = git_funcs.get_worktree_branches_sync()
          return git_funcs.get_worktrees_sync()
        end,
        label = function(dir)
          return branches[dir]
        end,
        prompt = 'Worktrees❯ ',
        actions = {
          ['ctrl-x'] = { fn = git_funcs.remove_worktree, reload = true, header = 'delete worktree' },
          ['ctrl-a'] = {
            fn = function()
              after_fzf_close(create_worktree)
            end,
            header = 'create worktree',
          },
        },
      }
    end,
    ['Checkout new branch (:Gcb {new_branch})'] = function()
      git_funcs.create_new_branch { args = '' }
    end,
    ['Set upstream to HEAD'] = git_funcs.set_upstream_head,
    ['Print current branch to buffer (<leader>gb)'] = print_branch_to_line,
    ['Copy current branch to clipboard (<leader>gB)'] = copy_branch_to_clipboard,
    ['Fetch all remotes and tags'] = git_funcs.fetch_all,
    ['Pull origin default branch (:Gpom)'] = function()
      git_funcs.pull_default_branch 'origin'
    end,
    ['Revert last commit (soft)'] = git_funcs.soft_revert,
    ['Pull {remote} {branch}'] = git_funcs.ui_select_pull_remote_branch,
    ['Merge {remote} {branch}'] = git_funcs.ui_select_merge_remote_branch,
    ['Pull {remote} default branch'] = git_funcs.ui_select_pull_default_branch,
    ['Merge {remote} default branch'] = git_funcs.ui_select_merge_default_branch,
    ['Merge origin default branch (:Gmom)'] = function()
      git_funcs.merge_default_branch 'origin'
    end,
    ['Open GitHub on this line (<leader>gh or :ToGithub)'] = function()
      vim.cmd 'ToGithub'
    end,
    ['Log'] = function()
      vim.cmd 'Git log --all --decorate --oneline'
    end,
    ['See all tags'] = function()
      git_funcs.ui_select_tags(function(tag)
        vim.fn.setreg('+', tag)
        git_funcs.prnt('Copied ' .. tag .. ' to clipboard.')
      end)
    end,
    ['Create tag'] = git_funcs.ui_select_create_tag,
    ['Delete tag'] = git_funcs.ui_select_delete_tag,
    ['Push (:Gp)'] = git_funcs.push,
    ['Pull (:Gl)'] = git_funcs.pull,
    ['Add (Stage) All'] = function()
      vim.cmd 'Git add -A'
    end,
    ['Unstage All'] = function()
      vim.cmd 'Git reset'
    end,
  }
end

local function diffview_file_history_log_flag(flag, prompt_label)
  return function()
    vim.ui.input({ prompt = prompt_label .. '❯ ' }, function(pattern)
      if not pattern or pattern == '' then
        return
      end
      vim.ui.input({ prompt = 'File path (% = current, empty = repo top)❯ ', default = '%' }, function(file)
        if file == nil then
          return
        end
        local log_opt = '-' .. flag .. pattern
        if file == '' then
          vim.cmd { cmd = 'DiffviewFileHistory', args = { log_opt } }
        else
          vim.cmd { cmd = 'DiffviewFileHistory', args = { log_opt, file } }
        end
      end)
    end)
  end
end

--- :DiffPR [url] — PR "Files changed" in Diffview (prompts, prefilled from the clipboard, when no url given).
local function diff_pr(opts)
  if opts and opts.args ~= '' then
    return require('user.github').diff_pr(opts.args)
  end
  vim.ui.input({ prompt = 'GitHub PR URL❯ ', default = vim.fn.getreg '+' }, function(url)
    if url and vim.trim(url) ~= '' then
      require('user.github').diff_pr(vim.trim(url))
    end
  end)
end

local diff_actions = {
  ['[Diffview] PR files changed (:DiffPR)'] = diff_pr,
  ['[Diffview] Diff File History'] = function()
    vim.ui.input({ prompt = 'Enter file path (empty for all files, % for current)❯ ' }, function(file_to_check)
      if not file_to_check then
        return
      end
      vim.cmd('DiffviewFileHistory ' .. file_to_check)
    end)
  end,
  ['[Diffview] Diff with branch'] = function()
    git_funcs.ui_select_remotes(function(remote)
      git_funcs.ui_select_branches(remote, function(branch_to_diff)
        vim.cmd('DiffviewOpen ' .. remote .. '/' .. branch_to_diff .. '..HEAD')
      end)
    end)
  end,
  ['[Diffview] Diff close'] = function()
    vim.cmd 'DiffviewClose'
  end,
  ['[Diffview] stashes'] = function()
    vim.cmd 'DiffviewFileHistory -g --range=stash'
  end,
  ['[Diffview] changes of a single commit'] = function()
    vim.ui.input({ prompt = 'Enter commit hash❯ ' }, function(commit_hash)
      if not commit_hash then
        return
      end
      vim.cmd('DiffviewOpen ' .. commit_hash .. '^!')
    end)
  end,
  ['[Diffview] History: added/removed string (-S pickaxe)'] = diffview_file_history_log_flag('S', 'String whose occurrence count changed (-S)'),
  ['[Diffview] History: patch matches regex (-G)'] = diffview_file_history_log_flag('G', 'Regex matching added/removed lines in patch (-G)'),
}

local fugitive_config = function()
  -----------------
  -- Pull / Push --
  -----------------
  vim.api.nvim_create_user_command('Gp', git_funcs.push, {})
  vim.keymap.set('n', '<leader>gp', '<cmd>Gp<cr>', { desc = 'Git push' })
  vim.api.nvim_create_user_command('Gl', git_funcs.pull, {})
  vim.keymap.set('n', '<leader>gl', '<cmd>Gl<cr>', { desc = 'Git pull' })
  vim.api.nvim_create_user_command('Gf', git_funcs.fetch_all, {})
  vim.keymap.set('n', '<leader>gf', '<cmd>Gf<cr>', { desc = 'Git fetch all' })

  ---------------------
  -- Toggle fugitive --
  ---------------------
  vim.keymap.set('n', '<leader>gg', function()
    local to_close = {}
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].filetype == 'fugitive' then
        to_close[#to_close + 1] = win
      end
    end
    if #to_close > 0 then
      for _, win in ipairs(to_close) do
        if vim.api.nvim_win_is_valid(win) then
          vim.npcall(vim.api.nvim_win_close, win, true)
        end
      end
      return
    end
    vim.cmd 'Git'
  end, { desc = 'Toggle Git status' })

  --------------------------------
  -- Pull / Merge origin master --
  --------------------------------
  vim.api.nvim_create_user_command('Gmom', function()
    git_funcs.merge_default_branch 'origin'
  end, {})
  vim.api.nvim_create_user_command('Gpom', function()
    git_funcs.pull_default_branch 'origin'
  end, {})

  -------------------------
  -- Create a new branch --
  -------------------------
  vim.api.nvim_create_user_command('Gcb', git_funcs.create_new_branch, { nargs = '?' })
  vim.keymap.set('n', '<leader>gb', print_branch_to_line, { desc = 'Print current branch to buffer' })
  vim.keymap.set('n', '<leader>gB', copy_branch_to_clipboard, { desc = 'Copy current branch to clipboard' })

  ------------------
  -- Git checkout --
  ------------------
  vim.api.nvim_create_user_command('Gco', function(d)
    vim.cmd('Git checkout ' .. d.args)
  end, {
    nargs = '+',
    complete = function()
      return git_funcs.get_branches_sync()
    end,
  })

  ----------------------------
  -- Git cd to root of repo --
  ----------------------------
  vim.keymap.set('n', '<leader>gc', function()
    vim.cmd 'Gcd'
    local cwd = vim.fn.getcwd()
    git_funcs.prnt('Changed directory to Git root' .. cwd)
  end, { desc = 'CD to Git root' })

  -------------------------
  -- Create Pull Request --
  -------------------------
  vim.api.nvim_create_user_command('Cpr', git_funcs.create_pull_request, {})
  vim.api.nvim_create_user_command('DiffPR', diff_pr, { nargs = '?' })

  ----------------------
  -- Git actions menu --
  ----------------------
  -- add default git actions
  require('user.menu').add_actions('Git', vim.tbl_extend('force', actions(), diff_actions))
  vim.keymap.set('n', '<leader>gm', function()
    local git_actions = require('user.menu').get_actions { prefix = 'Git' }

    vim.ui.select(vim.tbl_keys(git_actions), { title = 'Git actions', prompt = 'Choose git action❯ ' }, function(choice)
      if not choice then
        vim.notify('Canceled.', vim.log.levels.INFO, { title = 'Git Actions', icon = '' })
        return
      end
      vim.defer_fn(git_actions[choice], 100)
    end)
  end, { desc = 'Git actions menu' })
end

return function()
  fugitive_config()

  require 'diffview'
  vim.keymap.set('n', '<leader>gd', diff_actions['[Diffview] Diff File History'], { desc = 'Diffview files' })
  vim.keymap.set('v', '<leader>gd', ':DiffviewFileHistory<cr>', { desc = 'Diffview selection' })
end
