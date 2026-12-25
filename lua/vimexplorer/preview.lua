-- Image preview split for Neovim 0.13+ using vim.ui.img.
local M = {}

-- Extensions converted to PNG with ImageMagick before display.
local CONVERTIBLE = {
  jpg = true,
  jpeg = true,
  webp = true,
  gif = true,
  bmp = true,
  tif = true,
  tiff = true,
  avif = true,
  heic = true,
  heif = true,
  ico = true,
}

-- Terminal cell guess used for resizing and fitting images into cells.
local CELL_WIDTH = 8
local CELL_HEIGHT = 16
local CELL_ASPECT = CELL_HEIGHT / CELL_WIDTH

local state = {
  win = nil,
  img_id = nil,
  path = nil,
  supported = nil,
  converter = nil,
  warned_converter = false,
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

local function converter()
  if state.converter == nil then
    if vim.fn.executable('magick') == 1 then
      state.converter = 'magick'
    elseif vim.fn.executable('convert') == 1 then
      state.converter = 'convert'
    else
      state.converter = false
    end
  end
  if not state.converter then
    if not state.warned_converter then
      state.warned_converter = true
      vim.notify(
        'VimExplorer: install ImageMagick (magick or convert) to preview non-PNG images',
        vim.log.levels.WARN
      )
    end
    return nil
  end
  return state.converter
end

local function extension(path)
  return path:lower():match('%.([%w]+)$') or ''
end

-- Return PNG pixel dimensions from raw bytes, or nil if not a valid PNG.
local function png_size(data)
  if not data or #data < 24 or data:sub(1, 8) ~= '\137PNG\r\n\26\n' then
    return nil
  end
  local w = data:byte(17) * 16777216 + data:byte(18) * 65536 + data:byte(19) * 256 + data:byte(20)
  local h = data:byte(21) * 16777216 + data:byte(22) * 65536 + data:byte(23) * 256 + data:byte(24)
  if w <= 0 or h <= 0 then
    return nil
  end
  return w, h
end

local function read_file(path)
  local f = io.open(path, 'rb')
  if not f then
    return nil
  end
  local data = f:read('*a')
  f:close()
  return data
end

-- Convert an image file to PNG bytes in memory, resized to fit the preview.
local function convert_to_png(path, cmd, max_cols, max_rows)
  local box = (max_cols * CELL_WIDTH) .. 'x' .. (max_rows * CELL_HEIGHT) .. '>'
  local res = vim.system(
    { cmd, path, '-auto-orient', '-thumbnail', box, '-strip', 'png:-' },
    { text = false }
  ):wait()
  if res.code ~= 0 or not res.stdout or #res.stdout < 24 then
    return nil
  end
  return res.stdout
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
  local ext = extension(path)
  if ext ~= 'png' and not CONVERTIBLE[ext] then
    close_win()
    return finish()
  end
  if not supported() then
    close_win()
    return finish()
  end
  local cmd = nil
  if ext ~= 'png' then
    cmd = converter()
    if not cmd then
      close_win()
      return finish()
    end
  end
  local data = nil
  if ext == 'png' then
    data = read_file(path)
    if not png_size(data) then
      close_win()
      return finish()
    end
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

  local cols = vim.api.nvim_win_get_width(pwin)
  local rows = vim.api.nvim_win_get_height(pwin)
  local pos = vim.api.nvim_win_get_position(pwin)

  if cmd then
    data = convert_to_png(path, cmd, cols, rows)
  end
  local w, h = png_size(data)
  if not w then
    close_win()
    return finish()
  end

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
