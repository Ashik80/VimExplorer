"""Run with: python3 -m unittest discover -s tests -v."""
import json
import shutil
import struct
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NVIM = shutil.which('nvim')


def nvim_has_img(nvim):
    if not nvim:
        return False
    result = subprocess.run(
        [nvim, '--headless', '-u', 'NONE', '-i', 'NONE', '-n', '-c',
         'lua print(vim.fn.has("nvim-0.13") == 1 and vim.ui.img ~= nil)', '-c', 'qa!'],
        capture_output=True, timeout=10)
    return b'true' in result.stdout


def write_png(path, width, height):
    path.write_bytes(b'\x89PNG\r\n\x1a\n' + struct.pack('>I', 13) + b'IHDR'
                     + struct.pack('>II', width, height) + b'\x08\x06\x00\x00\x00')


@unittest.skipUnless(nvim_has_img(NVIM), 'requires Neovim 0.13+ with vim.ui.img')
class ImagePreviewTest(unittest.TestCase):
    def test_preview_split_on_right_and_close(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            directory = tmp / 'files'
            directory.mkdir()
            write_png(directory / 'a.png', 200, 100)
            (directory / 'm.txt').write_text('')
            write_png(directory / 'z.png', 100, 200)
            script = tmp / 'test.vim'
            script.write_text(f'''lua << LUA
vim.opt.rtp:prepend({json.dumps(str(ROOT))})
local calls = {{}}
vim.ui.img._supported = function() return true end
vim.ui.img.set = function(data, opts)
  calls[#calls + 1] = {{ data_len = #data, opts = opts }}
  return 7
end
vim.ui.img.del = function(id) calls[#calls + 1] = {{ del = id }} end
vim.g.vimexplorer_detail = 0
vim.g.vimexplorer_show_header = 0
vim.cmd('runtime plugin/vimexplorer.vim')
local dir = vim.env.TEST_DIR
vim.cmd('VimExplorer ' .. vim.fn.fnameescape(dir))
local ewin = vim.api.nvim_get_current_win()
local snapshots = {{}}
local function snapshot(label)
  local wins = {{}}
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    wins[#wins + 1] = {{ id = w, pos = vim.api.nvim_win_get_position(w),
      width = vim.api.nvim_win_get_width(w), height = vim.api.nvim_win_get_height(w) }}
  end
  snapshots[label] = {{ wins = wins, calls = vim.deepcopy(calls) }}
end
vim.api.nvim_win_set_cursor(0, {{ 1, 0 }})
vim.cmd('doautocmd CursorMoved')
snapshot('png')
vim.api.nvim_win_set_cursor(0, {{ 2, 0 }})
vim.cmd('doautocmd CursorMoved')
snapshot('txt')
vim.api.nvim_win_set_cursor(0, {{ 3, 0 }})
vim.cmd('doautocmd CursorMoved')
snapshot('second_png')
vim.api.nvim_win_set_cursor(0, {{ 1, 0 }})
vim.cmd('doautocmd CursorMoved')
snapshot('reused')
vim.cmd('enew')
snapshot('closed')
vim.fn.writefile({{ vim.json.encode({{ explorer = ewin, snapshots = snapshots }}) }},
  vim.env.RESULT)
vim.cmd('qa!')
LUA
''')
            result_path = tmp / 'result.json'
            import os
            env = dict(os.environ, TEST_DIR=str(directory), RESULT=str(result_path))
            result = subprocess.run(
                [NVIM, '--headless', '-u', 'NONE', '-i', 'NONE', '-n', '-es', '-S', str(script)],
                env=env, capture_output=True, timeout=15)
            self.assertEqual(result.returncode, 0, result.stderr.decode())
            data = json.loads(result_path.read_text())

        explorer = data['explorer']
        png = data['snapshots']['png']
        previews = [w for w in png['wins'] if w['id'] != explorer]
        self.assertEqual(len(previews), 1)
        preview = previews[0]
        explorer_col = [w for w in png['wins'] if w['id'] == explorer][0]['pos'][1]
        self.assertEqual(explorer_col, 0)
        self.assertGreater(preview['pos'][1], explorer_col)
        set_call = png['calls'][0]
        self.assertGreater(set_call['data_len'], 24)
        opts = set_call['opts']
        self.assertEqual((opts['row'], opts['col']), (preview['pos'][0] + 1,
                                                    preview['pos'][1] + 1))
        # 200x100 image fills the half-screen split width (40 cols) at 2:1.
        self.assertEqual((opts['width'], opts['height']), (40, 10))

        txt = data['snapshots']['txt']
        self.assertEqual(len(txt['wins']), 1)
        self.assertEqual(txt['calls'][-1], {'del': 7})

        second = data['snapshots']['second_png']
        self.assertEqual(len(second['wins']), 2)
        portrait = second['calls'][-1]['opts']
        self.assertEqual((portrait['width'], portrait['height']), (22, 22))

        # Moving between images reuses the same preview window.
        reused = data['snapshots']['reused']
        self.assertEqual(
            [w for w in reused['wins'] if w['id'] != explorer][0]['id'],
            [w for w in second['wins'] if w['id'] != explorer][0]['id'])
        self.assertEqual(reused['calls'][-1]['opts']['height'], 10)

        closed = data['snapshots']['closed']
        self.assertEqual(len(closed['wins']), 1)
        self.assertEqual(closed['calls'][-1], {'del': 7})


if __name__ == '__main__':
    unittest.main()
