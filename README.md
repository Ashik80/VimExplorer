# VimExplorer

An oil.nvim-style file explorer for Vim. Edit your filesystem like a buffer — rename, delete, create, copy, and move files by editing text and saving with `:w`.

**Demo:** https://youtu.be/5Zo84JBFdoI

**Details On**
![Details On](https://i.imgur.com/3pTVA9I.png)

**Details Off**
![Details Off](https://i.imgur.com/TLpb7RB.png)

## Installation

**Vim** — clone into `~/.vim/pack/plugins/start/`:

```sh
git clone https://github.com/Ashik80/vimexplorer ~/.vim/pack/plugins/start/vimexplorer
```

**Neovim** — clone into `~/.local/share/nvim/site/pack/plugins/start/`:

```sh
git clone https://github.com/Ashik80/vimexplorer ~/.local/share/nvim/site/pack/plugins/start/vimexplorer
```

Both use Vim's built-in package loader (`:h packages`), no plugin manager needed. After cloning, generate the help tags:

```vim
:helptags ALL
```

## Usage

```vim
:VimExplorer          " open explorer for current file's directory
:VimExplorer /path    " open explorer for a specific directory
:VimExplorerCwd       " open explorer for Vim's cwd
```

Recommended mapping:

```vim
nnoremap <silent> - :VimExplorer<CR>
```

## Key Bindings

| Key       | Action                              |
|-----------|-------------------------------------|
| `<CR>`    | Open file / enter directory         |
| `gx`      | Open entry with `xdg-open`           |
| `gcp`     | Copy entry's absolute path          |
| `-`       | Go up one directory                 |
| `<BS>`    | Go up one directory                 |
| `gh`      | Toggle hidden files                 |
| `gd`      | Toggle detail mode (perms + size)   |
| `yy`      | Yank entry (copy intent)            |
| `dd`      | Cut entry (move intent)             |
| `p` / `P` | Paste yanked/cut entry              |
| `R`       | Refresh listing                     |
| `:w`      | Apply all pending edits             |
| `?`       | Show key binding summary            |

## Editing

**Rename** — edit the filename on its line, then `:w`. Confirmation required.

**Delete** — `dd` to remove the line, then `:w`. Confirmation required.

**Create file** — add a new line with the filename, then `:w`. Nested paths are supported; parent dirs are created automatically.
```
notes.txt
docs/notes.txt
```

**Create directory** — add a line ending with `/`, then `:w`. Nested dirs supported.
```
logs/
logs/archive/
```

**Copy** — `yy` on an entry in one explorer buffer, `p` in another, then `:w` in the destination. Works for files and directories (recursive).

**Move** — same as copy but use `dd` instead of `yy`. The file/directory is moved atomically.

`gcp` keeps the path in Vim's unnamed register and tries the system clipboard
using `wl-copy`, `xclip`, `xsel`, `pbcopy`, or the editor's clipboard support.
If those are unavailable, it uses OSC 52 (requires `base64` and a supporting
terminal; tmux must allow passthrough). The OSC 52 message confirms the request
was sent, not that the terminal accepted it. If copying fails, the path remains
in Vim's unnamed register.

## Configuration

```vim
let g:vimexplorer_show_hidden = 0   " show dotfiles by default (default: 0)
let g:vimexplorer_detail      = 1   " show perms + size prefix (default: 1)
let g:vimexplorer_show_header = 1   " show path/hint header lines (default: 1)
let g:vimexplorer_image_preview = 1 " preview images in a right split (default: 1, Neovim 0.13+)
```

## Image Preview (Neovim 0.13+)

In Neovim 0.13 or newer, moving the cursor onto an image file opens a preview
in a vertical split on the right. The image is drawn with `vim.ui.img` (Kitty
graphics protocol), so the terminal must support it. Moving off the image
closes the preview.

PNG works out of the box. For other common formats (jpg, jpeg, webp, gif, bmp,
tif, tiff, avif, heic, heif, ico), VimExplorer converts the image to PNG in
memory using ImageMagick (`magick` or `convert`), which must be installed and
available in `PATH`. Without ImageMagick, non-PNG files are skipped (PNG
preview still works). Only the first frame of animated GIFs is shown.

## Detail Mode

When enabled (`gd` to toggle), each line is prefixed with permissions and size:

```
drwxr-xr-x          src/
-rw-r--r--    42B   README.md
```

Only the filename at the end of the line is used when saving.

## Syntax Highlighting

| Group                | Default link | What it highlights          |
|----------------------|--------------|-----------------------------|
| `VimExplorerHeader`  | `Comment`    | Path and hint lines         |
| `VimExplorerDir`     | `Directory`  | Directory entries           |
| `VimExplorerPerms`   | `NonText`    | Permissions string          |
| `VimExplorerSize`    | `Number`     | File size field             |
| `VimExplorerDotfile` | `Comment`    | Hidden files/directories    |

Override any group after your colorscheme is set:

```vim
highlight VimExplorerDir    ctermfg=cyan   guifg=#89dceb
highlight VimExplorerPerms  ctermfg=240    guifg=#585858
highlight VimExplorerSize   ctermfg=yellow guifg=#f9e2af
highlight VimExplorerDotfile ctermfg=238   guifg=#45475a
```
