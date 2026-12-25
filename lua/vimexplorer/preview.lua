-- Image preview split for Neovim 0.13+ using vim.ui.img.
local M = {}

local state = {
  win = nil,
  img_id = nil,
  path = nil,
  supported = nil,
  busy = false,
}

local function close_image()
  if state.img_id then
    pcall(vim.ui.img.del, state.img_id)
    state.img_id = nil
  end
end

local function close_win()
  close_image()
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    pcall(vim.api.nvim_win_close, state.win, true)
  end
  state.win = nil
  state.path = nil
end

local function supported()
  if state.supported == nil then
    local ok, res = pcall(vim.ui.img._supported, { timeout = 300 })
    state.supported = ok and res or false
    if not state.supported then
      vim.notify(
        'VimExplorer: terminal does not support image preview (Kitty graphics protocol)',
        vim.log.levels.WARN
      )
    end
  end
  return state.supported
end

-- Return PNG pixel dimensions, or nil if not a valid PNG.
local function png_size(path)
  if path:lower():sub(-4) ~= '.png' then
    return nil
  end
  local f = io.open(path, 'rb')
  if not f then
    return nil
  end
  local hdr = f:read(24)
  f:close()
  if not hdr or #hdr < 24 or hdr:sub(1, 8) ~= '\137PNG\r\n\26\n' then
    return nil
  end
  local w = hdr:byte(17) * 16777216 + hdr:byte(18) * 65536 + hdr:byte(19) * 256 + hdr:byte(20)
  local h = hdr:byte(21) * 16777216 + hdr:byte(22) * 65536 + hdr:byte(23) * 256 + hdr:byte(24)
  if w <= 0 or h <= 0 then
    return nil
  end
  return w, h
end

function M.close()
  close_win()
end

function M.preview(path, explorer_win)
  if state.busy then
    return
  end
  state.busy = true
  local function finish()
    state.busy = false
  end
  if path == '' then
    close_win()
    return finish()
  end
  if state.path == path and state.win and vim.api.nvim_win_is_valid(state.win) then
    return finish()
  end
  if not supported() then
    close_win()
    return finish()
  end
  local w, h = png_size(path)
  if not w then
    close_win()
    return finish()
  end

  local pwin = state.win
  local reused = pwin and vim.api.nvim_win_is_valid(pwin)
  if reused then
    close_image()
    state.path = nil
  else
    close_win()
    if not vim.api.nvim_win_is_valid(explorer_win) then
      return finish()
    end
    vim.api.nvim_set_current_win(explorer_win)
    vim.cmd('noautocmd botright vnew')
    pwin = vim.api.nvim_get_current_win()
    local buf = vim.api.nvim_get_current_buf()
    vim.bo[buf].buftype = 'nofile'
    vim.bo[buf].bufhidden = 'wipe'
    vim.bo[buf].swapfile = false
    vim.bo[buf].buflisted = false
    vim.wo[pwin].number = false
    vim.wo[pwin].relativenumber = false
    vim.wo[pwin].signcolumn = 'no'
    vim.wo[pwin].foldcolumn = '0'
    vim.wo[pwin].wrap = false
    vim.wo[pwin].list = false
    vim.wo[pwin].cursorline = false
    state.win = pwin
    vim.api.nvim_set_current_win(explorer_win)
  end

  -- Terminal cell height is roughly twice its width; use that to keep the
  -- image aspect ratio when fitting it into the preview window.
  local CELL_ASPECT = 2
  local cols = vim.api.nvim_win_get_width(pwin)
  local rows = vim.api.nvim_win_get_height(pwin)
  local pos = vim.api.nvim_win_get_position(pwin)
  local img_aspect = w / h
  local fit_rows = cols / (CELL_ASPECT * img_aspect)
  local width, height
  if fit_rows <= rows then
    width = cols
    height = math.max(1, math.floor(fit_rows + 0.5))
  else
    height = rows
    width = math.max(1, math.floor(CELL_ASPECT * img_aspect * rows + 0.5))
  end

  local f = io.open(path, 'rb')
  local data = f:read('*a')
  f:close()

  local ok, id = pcall(vim.ui.img.set, data, {
    row = pos[1] + 1,
    col = pos[2] + 1,
    width = width,
    height = height,
    zindex = 50,
  })
  if not ok then
    pcall(vim.api.nvim_win_close, pwin, true)
    state.win = nil
    state.img_id = nil
    state.path = nil
    return finish()
  end

  state.win = pwin
  state.img_id = id
  state.path = path
  finish()
end

return M
