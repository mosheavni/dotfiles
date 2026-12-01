---@diagnostic disable: undefined-field, need-check-nil
--# selene: allow(undefined_variable)
local utils = require 'user.utils'
local eq = assert.are.same

describe('user.utils', function()
  describe('country_os_to_emoji', function()
    for _, case in ipairs { { 'US', '🇺🇸' }, { 'GB', '🇬🇧' }, { 'IL', '🇮🇱' }, { 'DE', '🇩🇪' }, { 'JP', '🇯🇵' } } do
      it('converts ' .. case[1] .. ' to flag emoji', function()
        eq(utils.country_os_to_emoji(case[1]), case[2])
      end)
    end
  end)

  describe('random_emoji', function()
    it('returns different values on multiple calls (probabilistic)', function()
      local emojis = {}
      for _ = 1, 20 do
        table.insert(emojis, utils.random_emoji())
      end
      -- Check that we got at least 2 different emojis in 20 tries
      local unique = {}
      for _, emoji in ipairs(emojis) do
        unique[emoji] = true
      end
      local count = 0
      for _ in pairs(unique) do
        count = count + 1
      end
      assert.is_true(count > 1)
    end)
  end)

  describe('read_json_file', function()
    local test_file = '/tmp/nvim_test_json.json'

    after_each(function()
      os.remove(test_file)
    end)

    it('reads valid JSON file', function()
      vim.fn.writefile({ '{"key": "value", "number": 42}' }, test_file)
      local result = utils.read_json_file(test_file)
      assert.is_not_nil(result)
      eq(result.key, 'value')
      eq(result.number, 42)
    end)

    it('returns nil for non-existent file', function()
      assert.is_nil(utils.read_json_file '/tmp/non_existent_file_12345.json')
    end)

    it('returns nil for invalid JSON', function()
      vim.fn.writefile({ 'invalid json {' }, test_file)
      assert.is_nil(utils.read_json_file(test_file))
    end)
  end)

  describe('for_each_client', function()
    local orig_get_clients

    before_each(function()
      orig_get_clients = vim.lsp.get_clients
    end)

    after_each(function()
      vim.lsp.get_clients = orig_get_clients
    end)

    it('asks get_clients for the clients of the buffer that support the method', function()
      local filter_arg
      vim.lsp.get_clients = function(filter)
        filter_arg = filter
        return { { name = 'a' }, { name = 'b' } }
      end

      local received = {}
      utils.for_each_client(7, 'textDocument/formatting', function(c)
        table.insert(received, c.name)
      end)

      eq(filter_arg, { bufnr = 7, method = 'textDocument/formatting' })
      eq(received, { 'a', 'b' })
    end)

    it('with nil bufnr: filters by method only', function()
      local filter_arg
      vim.lsp.get_clients = function(filter)
        filter_arg = filter
        return {}
      end

      utils.for_each_client(nil, 'workspace/didRenameFiles', function() end)

      eq(filter_arg, { method = 'workspace/didRenameFiles' })
    end)
  end)

  describe('command_for_filetype', function()
    -- { test name, { filetype, expected command }... }
    for _, case in ipairs {
      { 'returns the mapped command for a known filetype', { 'yaml', 'yq' }, { 'python', 'python3' } },
      { 'falls back to the base filetype before the dot', { 'yaml.docker-compose', 'yq' } },
      { 'uses act for GitHub Actions workflow files', { 'yaml.ghaction', 'act' } },
      { 'defaults to bash for unknown filetypes', { 'unknown', 'bash' } },
    } do
      it(case[1], function()
        for i = 2, #case do
          eq(utils.command_for_filetype(case[i][1]), case[i][2])
        end
      end)
    end
  end)
end)
