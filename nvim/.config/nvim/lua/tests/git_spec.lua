---@diagnostic disable: undefined-field, invisible
--# selene: allow(undefined_variable)
local eq = assert.are.same
local git = require 'user.git'

describe('user.git', function()
  describe('git.extract_owner_repo (URL parsing for gh api)', function()
    it('parses SSH URL with .git extension', function()
      local result = git.extract_owner_repo 'git@github.com:user/repo.git'
      eq(result, 'user/repo')
    end)

    it('parses SSH URL without .git extension', function()
      local result = git.extract_owner_repo 'git@github.com:user/repo'
      eq(result, 'user/repo')
    end)

    it('parses HTTPS URL with .git extension', function()
      local result = git.extract_owner_repo 'https://github.com/user/repo.git'
      eq(result, 'user/repo')
    end)

    it('parses HTTPS URL without .git extension', function()
      local result = git.extract_owner_repo 'https://github.com/user/repo'
      eq(result, 'user/repo')
    end)

    it('parses GitLab SSH URL', function()
      local result = git.extract_owner_repo 'git@gitlab.com:organization/project.git'
      eq(result, 'organization/project')
    end)

    it('parses GitLab HTTPS URL', function()
      local result = git.extract_owner_repo 'https://gitlab.com/organization/project'
      eq(result, 'organization/project')
    end)

    it('handles repos with hyphens', function()
      local result = git.extract_owner_repo 'git@github.com:my-org/my-repo.git'
      eq(result, 'my-org/my-repo')
    end)

    it('handles repos with underscores', function()
      local result = git.extract_owner_repo 'git@github.com:my_org/my_repo.git'
      eq(result, 'my_org/my_repo')
    end)

    it('handles repos with numbers', function()
      local result = git.extract_owner_repo 'git@github.com:user123/repo456.git'
      eq(result, 'user123/repo456')
    end)

    it('handles enterprise GitHub URLs', function()
      local result = git.extract_owner_repo 'git@github.mycompany.com:team/project.git'
      eq(result, 'team/project')
    end)

    it('handles HTTPS with username prefix', function()
      local result = git.extract_owner_repo 'https://username@github.com/user/repo.git'
      eq(result, 'user/repo')
    end)
  end)

  describe('git.parse_symbolic_ref', function()
    it('parses main branch from symbolic-ref output', function()
      local result = git.parse_symbolic_ref('refs/remotes/origin/main\n', 'origin')
      eq(result, 'main')
    end)

    it('parses master branch from symbolic-ref output', function()
      local result = git.parse_symbolic_ref('refs/remotes/origin/master\n', 'origin')
      eq(result, 'master')
    end)

    it('parses develop branch from symbolic-ref output', function()
      local result = git.parse_symbolic_ref('refs/remotes/origin/develop\n', 'origin')
      eq(result, 'develop')
    end)

    it('handles branch names with slashes', function()
      local result = git.parse_symbolic_ref('refs/remotes/origin/feature/branch\n', 'origin')
      eq(result, 'feature/branch')
    end)

    it('handles different remote names', function()
      local result = git.parse_symbolic_ref('refs/remotes/upstream/main\n', 'upstream')
      eq(result, 'main')
    end)

    it('trims whitespace from output', function()
      local result = git.parse_symbolic_ref('  refs/remotes/origin/main  \n', 'origin')
      eq(result, 'main')
    end)

    it('returns nil for non-matching output', function()
      local result = git.parse_symbolic_ref('not a valid ref', 'origin')
      assert.is_nil(result)
    end)

    it('returns nil for empty output', function()
      local result = git.parse_symbolic_ref('', 'origin')
      assert.is_nil(result)
    end)

    it('defaults remote to origin', function()
      local result = git.parse_symbolic_ref 'refs/remotes/origin/main\n'
      eq(result, 'main')
    end)
  end)

  describe('get_default_branch fallback logic', function()
    it('filters common branches from available branches', function()
      local branches = { 'main', 'master', 'develop', 'feature/test', 'bugfix/issue' }
      local common = { 'main', 'master', 'develop' }
      local choices = vim.tbl_filter(function(b)
        return vim.tbl_contains(branches, b)
      end, common)
      eq(choices, { 'main', 'master', 'develop' })
    end)

    it('returns all branches when no common branches exist', function()
      local branches = { 'trunk', 'release', 'staging' }
      local common = { 'main', 'master', 'develop' }
      local choices = vim.tbl_filter(function(b)
        return vim.tbl_contains(branches, b)
      end, common)
      if #choices == 0 then
        choices = branches
      end
      eq(choices, { 'trunk', 'release', 'staging' })
    end)

    it('returns partial common branches when some exist', function()
      local branches = { 'main', 'staging', 'production' }
      local common = { 'main', 'master', 'develop' }
      local choices = vim.tbl_filter(function(b)
        return vim.tbl_contains(branches, b)
      end, common)
      eq(choices, { 'main' })
    end)
  end)

  describe('git.extract_owner_repo edge cases', function()
    it('handles Bitbucket SSH URL', function()
      local result = git.extract_owner_repo 'git@bitbucket.org:workspace/repo.git'
      eq(result, 'workspace/repo')
    end)

    it('handles Azure DevOps SSH URL', function()
      local result = git.extract_owner_repo 'git@ssh.dev.azure.com:v3/org/project/repo'
      eq(result, 'org/project/_git/repo')
    end)

    it('handles URL with port number', function()
      local result = git.extract_owner_repo 'ssh://git@github.com:22/user/repo.git'
      eq(result, 'user/repo')
    end)

    it('handles nested groups (GitLab subgroups)', function()
      local result = git.extract_owner_repo 'git@gitlab.com:group/subgroup/repo.git'
      eq(result, 'group/subgroup/repo')
    end)

    it('returns nil for invalid URL', function()
      local result = git.extract_owner_repo 'not-a-url'
      assert.is_nil(result)
    end)

    it('returns nil for empty string', function()
      local result = git.extract_owner_repo ''
      assert.is_nil(result)
    end)
  end)

  describe('git.build_pull_request_url', function()
    it('uses the GitHub compare URL for github hosts', function()
      eq(
        git.build_pull_request_url('github.com', 'user', 'repo', 'feat/x', 'main'),
        'https://github.com/user/repo/compare/main...feat/x?expand=1&title=feat:%20x'
      )
    end)

    it('uses a merge request URL on a self-hosted GitLab host', function()
      local host = 'logan-01.securithings.com'
      eq(
        git.build_pull_request_url(host, 'devops', 'status_quorium_fish', 'feat/x', 'master'),
        'https://logan-01.securithings.com/devops/status_quorium_fish/-/merge_requests/new?merge_request[source_branch]=feat/x&merge_request[title]=feat:%20x'
      )
    end)

    it('resolves host/project/repo from an ssh:// remote with a port', function()
      local url = 'ssh://git@logan-01.securithings.com:2224/devops/status_quorium_fish.git'
      eq(require('user.gitbrowse').get_repo(url):match 'https://([^/]+)', 'logan-01.securithings.com')
      eq(git.extract_owner_repo(url), 'devops/status_quorium_fish')
    end)
  end)

  -- Integration tests (run against this repo)
  describe('integration: sync functions', function()
    it('get_branch_sync returns current branch', function()
      local branch = git.get_branch_sync()
      assert.is_not_nil(branch)
      assert.is_true(#branch > 0)
    end)

    it('get_toplevel_sync returns repo root', function()
      local toplevel = git.get_toplevel_sync()
      assert.is_not_nil(toplevel)
      assert.is_true(toplevel:match 'dotfiles$' ~= nil)
    end)

    it('get_branches_sync returns branches from origin', function()
      local branches = git.get_branches_sync 'origin'
      assert.is_not_nil(branches)
      assert.is_true(#branches > 0)
      -- This repo should have master branch
      assert.is_true(vim.tbl_contains(branches, 'master'))
    end)

    it('get_short_commit_sync returns valid hash', function()
      local hash = git.get_short_commit_sync()
      assert.is_not_nil(hash)
      assert.is_true(hash:match '^%x+$' ~= nil, 'Should be hex characters')
      assert.is_true(#hash >= 7, 'Should be at least 7 chars')
    end)

    it('run_git_sync honors opts.cwd override', function()
      local toplevel = git.get_toplevel_sync()
      local obj = git.run_git_sync({ 'rev-parse', '--show-toplevel' }, nil, { cwd = toplevel })
      assert.are.same(obj.code, 0)
      assert.are.same(vim.trim(obj.stdout), toplevel)
    end)
  end)

  describe('integration: async functions', function()
    it('get_default_branch returns master for this repo', function()
      local done = false
      local result_branch = nil

      git.get_default_branch('origin', function(branch)
        result_branch = branch
        done = true
      end)

      vim.wait(5000, function()
        return done
      end)

      assert.is_true(done, 'Callback should have been called')
      eq(result_branch, 'master')
    end)

    it('get_remotes includes origin', function()
      local done = false
      local result_remotes = nil

      git.get_remotes(function(remotes)
        result_remotes = remotes
        done = true
      end)

      vim.wait(5000, function()
        return done
      end)

      assert.is_true(done, 'Callback should have been called')
      assert.is_not_nil(result_remotes)
      local origin = result_remotes.origin
      assert.is_not_nil(origin)
      assert.is_true(origin:match 'dotfiles' ~= nil)
    end)

    it('get_branch returns current branch', function()
      local done = false
      local result_branch = nil

      git.get_branch(function(branch)
        result_branch = branch
        done = true
      end)

      vim.wait(5000, function()
        return done
      end)

      assert.is_true(done, 'Callback should have been called')
      assert.is_not_nil(result_branch)
      assert.is_true(#result_branch > 0)
    end)

    it('get_branches returns branches for origin', function()
      local done = false
      local result_branches = nil

      git.get_branches('origin', function(branches)
        result_branches = branches
        done = true
      end)

      vim.wait(5000, function()
        return done
      end)

      assert.is_true(done, 'Callback should have been called')
      assert.is_not_nil(result_branches)
      assert.is_true(#result_branches > 0)
      local branches = assert(result_branches)
      assert.is_true(vim.tbl_contains(branches, 'master'))
    end)
  end)

  describe('git.branch_to_pr_title', function()
    it('converts type prefix to conventional commit colon', function()
      eq(git.branch_to_pr_title 'chore/fix-workflows-deprecations', 'chore: fix workflows deprecations')
    end)

    it('handles feat prefix', function()
      eq(git.branch_to_pr_title 'feat/add-new-thing', 'feat: add new thing')
    end)

    it('converts underscores to spaces', function()
      eq(git.branch_to_pr_title 'fix/some_bug_here', 'fix: some bug here')
    end)

    it('turns remaining slashes into spaces', function()
      eq(git.branch_to_pr_title 'feature/JIRA-123/add-thing', 'feature: JIRA 123 add thing')
    end)

    it('handles branch without a type prefix', function()
      eq(git.branch_to_pr_title 'my-feature', 'my feature')
    end)

    it('leaves a single word branch untouched', function()
      eq(git.branch_to_pr_title 'hotfix', 'hotfix')
    end)
  end)

  describe('commit-then-push flows stop when the commit fails', function()
    local orig_run_git, orig_get_branch
    local calls

    --- Stub run_git so every git command "exits" with `code`, recording the commands.
    local function stub_git(code)
      calls = {}
      git.run_git = function(args, _, cb)
        calls[#calls + 1] = args[1]
        if cb then
          cb('', code)
        end
      end
      git.get_branch = function(cb)
        cb 'feat/x'
      end
    end

    before_each(function()
      orig_run_git, orig_get_branch = git.run_git, git.get_branch
    end)
    after_each(function()
      git.run_git, git.get_branch = orig_run_git, orig_get_branch
    end)

    it('enter_wip does not push after a failed commit', function()
      stub_git(1)
      git.enter_wip()
      eq(calls, { 'commit' })
    end)

    it('enter_wip pushes after a successful commit', function()
      stub_git(0)
      git.enter_wip()
      eq(calls, { 'commit', 'push' })
    end)

    it('first_commit does not push after a failed commit', function()
      stub_git(1)
      git.first_commit()
      eq(calls, { 'commit' })
    end)
  end)

  describe('git.read_head_branch', function()
    local tmp
    before_each(function()
      tmp = vim.fn.tempname()
      vim.fn.mkdir(tmp .. '/repo/.git', 'p')
      vim.fn.mkdir(tmp .. '/gitdirs/wt', 'p')
      vim.fn.mkdir(tmp .. '/wt', 'p')
    end)
    after_each(function()
      vim.fn.delete(tmp, 'rf')
    end)

    it('reads the branch from .git/HEAD', function()
      vim.fn.writefile({ 'ref: refs/heads/feat/x' }, tmp .. '/repo/.git/HEAD')
      eq('feat/x', git.read_head_branch(tmp .. '/repo'))
    end)

    it('follows a linked worktree .git file', function()
      vim.fn.writefile({ 'gitdir: ' .. tmp .. '/gitdirs/wt' }, tmp .. '/wt/.git')
      vim.fn.writefile({ 'ref: refs/heads/wt-branch' }, tmp .. '/gitdirs/wt/HEAD')
      eq('wt-branch', git.read_head_branch(tmp .. '/wt'))
    end)

    it('reports detached HEAD and nil for non-git dirs', function()
      vim.fn.writefile({ 'a1b2c3d4' }, tmp .. '/repo/.git/HEAD')
      eq('detached', git.read_head_branch(tmp .. '/repo'))
      eq(nil, git.read_head_branch(tmp .. '/gitdirs'))
    end)
  end)

  describe('git.get_worktrees_sync', function()
    it('lists worktree paths of the current repo', function()
      local paths = git.get_worktrees_sync()
      assert.is_true(#paths >= 1)
      eq(vim.fn.isdirectory(paths[1]), 1)
    end)

    it('maps each worktree path to its branch', function()
      local branches = git.get_worktree_branches_sync()
      local main = git.get_worktrees_sync()[1]
      assert.is_string(branches[main])
    end)

    it('remove_worktree refuses the main worktree', function()
      local notified
      local orig = vim.notify
      vim.notify = function(msg)
        notified = msg
      end
      git.remove_worktree(git.get_worktrees_sync()[1])
      vim.notify = orig
      assert.is_truthy(notified and notified:match 'Cannot remove')
    end)
  end)

  describe('git.add_worktree', function()
    local tmp, orig_cwd
    local function sh(args)
      return vim.system(args, { cwd = tmp .. '/repo', text = true }):wait()
    end
    before_each(function()
      orig_cwd = vim.fn.getcwd()
      tmp = vim.fn.resolve(vim.fn.tempname())
      vim.fn.mkdir(tmp .. '/repo', 'p')
      sh { 'git', 'init', '-q', '-b', 'main' }
      sh { 'git', '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-q', '--allow-empty', '-m', 'init' }
      vim.cmd('cd ' .. tmp .. '/repo')
    end)
    after_each(function()
      vim.cmd('cd ' .. orig_cwd)
      vim.fn.delete(tmp, 'rf')
    end)

    it('creates a new branch worktree at the given path', function()
      eq(tmp .. '/wt-new', git.add_worktree(tmp .. '/wt-new', 'feat/new'))
      eq('feat/new', git.read_head_branch(tmp .. '/wt-new'))
    end)

    it('checks out an existing local branch', function()
      sh { 'git', 'branch', 'existing' }
      eq(tmp .. '/wt-old', git.add_worktree(tmp .. '/wt-old/', 'existing'))
      eq('existing', git.read_head_branch(tmp .. '/wt-old'))
    end)

    it('lists branches not checked out in any worktree', function()
      sh { 'git', 'branch', 'free-one' }
      sh { 'git', 'branch', 'busy' }
      git.add_worktree(tmp .. '/wt-busy', 'busy')
      eq({ 'free-one' }, git.get_free_branches_sync())
    end)

    it('reads worktree branches of another repo via cwd', function()
      local other = vim.fn.resolve(vim.fn.tempname())
      vim.fn.mkdir(other, 'p')
      vim.cmd('cd ' .. other)
      eq({ [tmp .. '/repo'] = 'main' }, git.get_worktree_branches_sync(tmp .. '/repo'))
    end)

    it('skips prunable worktrees whose directory is gone', function()
      git.add_worktree(tmp .. '/wt-gone', 'gone')
      vim.fn.delete(tmp .. '/wt-gone', 'rf')
      eq({ [tmp .. '/repo'] = 'main' }, git.get_worktree_branches_sync(tmp .. '/repo'))
    end)

    it('returns nil when the branch is already checked out', function()
      assert.is_nil(git.add_worktree(tmp .. '/wt-dup', 'main'))
    end)
  end)
end)
