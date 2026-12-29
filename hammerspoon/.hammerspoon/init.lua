--# selene: allow(undefined_variable)
---@diagnostic disable: undefined-global
-- luacheck: globals hs

-- Ctrl+Option+E: edit the focused text box in nvim. :wq pastes the text back, :cq cancels.
local WEZTERM = '/Applications/WezTerm.app/Contents/MacOS/wezterm-gui'
local FILE = hs.fs.temporaryDirectory() .. 'edit-in-nvim.md'
local SAVED = FILE .. '.saved'

local editor

local function write_file(text)
  local file = assert(io.open(FILE, 'w'))
  file:write(text)
  file:close()
end

local function read_file()
  local file = assert(io.open(FILE))
  local text = file:read '*a'
  file:close()
  return (text:gsub('\n$', ''))
end

local function paste_into(app, clipboard)
  hs.pasteboard.setContents(read_file())
  app:activate()
  hs.timer.doAfter(0.3, function()
    hs.eventtap.keyStroke({ 'cmd' }, 'a')
    hs.eventtap.keyStroke({ 'cmd' }, 'v')
    -- the app reads the clipboard after the keystroke, so restore it late
    hs.timer.doAfter(1, function()
      hs.pasteboard.writeAllData(clipboard)
    end)
  end)
end

local function open_editor(on_save, on_cancel)
  os.remove(SAVED)
  -- nvim and its tools are on the PATH only in an interactive login shell
  local command = 'nvim "$0" && touch "$0.saved"'
  local args = { 'start', '--always-new-process', '--', '/bin/zsh', '-lic', command, FILE }
  editor = hs.task.new(WEZTERM, function()
    editor = nil
    if hs.fs.attributes(SAVED) then
      on_save()
    else
      on_cancel()
    end
  end, args)
  editor:start()
  -- a new WezTerm process opens behind the current app
  local app
  hs.timer.waitUntil(function()
    app = editor and hs.application.applicationForPID(editor:pid())
    return not editor or (app and app:mainWindow())
  end, function()
    if editor then
      app:activate()
    end
  end, 0.05)
end

hs.hotkey.bind({ 'ctrl', 'alt' }, 'e', function()
  if editor then
    return
  end
  -- the app, not its window: Electron apps like Claude report no focused window
  local app = hs.application.frontmostApplication()
  local clipboard = hs.pasteboard.readAllData()
  local count = hs.pasteboard.changeCount()
  hs.eventtap.keyStroke({ 'cmd' }, 'a')
  hs.eventtap.keyStroke({ 'cmd' }, 'c')
  hs.timer.doAfter(0.3, function()
    -- an empty text box copies nothing and leaves the old clipboard in place
    local copied = hs.pasteboard.changeCount() ~= count
    write_file(copied and hs.pasteboard.getContents() or '')
    hs.pasteboard.writeAllData(clipboard)
    open_editor(function()
      paste_into(app, clipboard)
    end, function()
      app:activate()
    end)
  end)
end)
