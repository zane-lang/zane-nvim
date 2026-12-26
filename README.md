# zane-nvim

Neovim support for the [Zane](https://github.com/zane-lang/zane) programming
language:

- `.zn` and `.zane` files get the `zane` filetype;
- Tree-sitter highlighting starts in them, including each use of a
  parameter (through the plugin's `zane-bound?` query predicate);
- the Zane parser is registered with
  [nvim-treesitter](https://github.com/nvim-treesitter/nvim-treesitter), which
  downloads the grammar and highlight queries from `zane-lang/compiler`, builds
  the parser and installs both. The plugin starts that install the first time
  a Zane file is opened without a parser;
- new lines are indented to the depth of the open brackets, and `=` indents
  existing ones. This works without the parser, and uses your `shiftwidth` and
  `expandtab`. `=` keeps the whitespace inside a multi-line string, except on
  lines of only whitespace, which Neovim empties without asking the plugin;
- the Zane language server starts for them, through `zane lsp`: the
  compiler's own diagnostics, hover, go-to-definition, references, rename,
  completion, document symbols and semantic highlighting.

The grammar is not part of this plugin: it comes from the compiler, so the
parser and its queries always come from the same compiler version.

## Requirements

- Neovim 0.12 or newer
- nvim-treesitter, `main` branch
- the [Tree-sitter CLI](https://github.com/tree-sitter/tree-sitter/tree/master/crates/cli)
  0.26.1 or newer (nvim-treesitter's minimum), a C compiler, `curl` and `tar`,
  which nvim-treesitter uses to install parsers. Node is not needed: the CLI
  generates the parser with its built-in JavaScript runtime.
- for the language server, [`zane`](https://github.com/zane-lang/zane#install)
  on `PATH`, and a compiler release that has the server. Without `zane`,
  highlighting works and no server starts.

## Install

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{ "zane-lang/zane-nvim", lazy = false }
```

With Neovim 0.12's built-in `vim.pack`:

```lua
vim.pack.add({ "https://github.com/zane-lang/zane-nvim" })
```

Open a `.zn` file and the parser installs. Don't put `"zane"` in the list you
give to `require("nvim-treesitter").install()`: nvim-treesitter may read that
list before this plugin has registered the parser. `:TSUpdate` (or
`:TSUpdate zane`) fetches the compiler's current grammar and queries again;
restart Neovim afterwards, since a loaded parser is not replaced.

## Options

```lua
require("zane").setup({
  -- Install the parser the first time a Zane file is opened without one.
  -- When false, run :TSInstall zane yourself.
  auto_install = true,
  -- Start the language server: true runs `zane lsp`, false starts none, and
  -- a table changes the server's configuration, such as its command.
  lsp = true,
})
```

With lazy.nvim, pass them as `opts`.

The language server's configuration is `vim.lsp.config("zane")`. Each
`setup` call replaces it with the defaults and the `lsp` table, and a
`vim.lsp.config("zane", ...)` call after `setup` changes it further. The
server starts in the nearest directory above the file that holds
`zane.coda`, so `zane lsp` runs that project's compiler, and checks each file the way `zane check` does.
A file outside every project gets a server with no root, which reports its
syntax errors and lists its declarations. To run another `zane`:

```lua
require("zane").setup({ lsp = { cmd = { "/path/to/zane", "lsp" } } })
```

`:checkhealth zane` checks the setup.

## Moving from a manual install

If you set up Zane highlighting by hand from the compiler repository's
earlier instructions, remove those files, since they would run alongside the
plugin: `zane.lua` (in `plugin/`, or loaded with `dofile`),
`after/queries/zane/highlights.scm`, and `parser/zane.so` and `queries/zane/`
under `~/.config/nvim`. Also remove any `parsers.zane`
registration of your own from an nvim-treesitter `TSUpdate` autocommand.
Then run `:TSUpdate zane`: a parser and queries already copied into
`~/.local/share/nvim/site`, where nvim-treesitter installs, count as
installed, so the plugin would not replace them on its own.

## Development

The highlight queries, and the arguments `zane-bound?` receives, are generated
in `zane-lang/compiler` (`editors/neovim/queries/highlights.scm`, from
`grammar/tree-sitter.coda`); that repository's highlighting tests run Neovim
with this plugin.

`tests/run.lua` tests the plugin end to end: it installs the parser through
nvim-treesitter, then checks highlighting, parameter uses and
`:checkhealth zane`; `tests/failures.lua` checks the plugin's behaviour without
nvim-treesitter and after a failed install; `tests/lsp.lua` checks how the
language server starts and stops, with `tests/stub_server.lua` standing in for
`zane lsp`, and needs neither zane nor nvim-treesitter; `tests/indent.lua`
checks indentation and needs neither as well. CI runs all four on every pull request and every push to `main`,
and daily against the compiler's `main`. To run it locally, with Neovim, the Tree-sitter
CLI and a C compiler installed:

```sh
git clone --depth 1 https://github.com/nvim-treesitter/nvim-treesitter /tmp/nvim-treesitter
home=$(mktemp -d)
XDG_CONFIG_HOME=$home/config XDG_DATA_HOME=$home/data XDG_STATE_HOME=$home/state XDG_CACHE_HOME=$home/cache \
  NVIM_TREESITTER=/tmp/nvim-treesitter nvim --headless -u NONE -l tests/run.lua
```

Set `ZANE_COMPILER_REVISION` to a compiler commit to install from it instead
of `main`; a pull request does that for the compiler's branch of the same name.
`tests/fixtures/parameters.zn` is a copy of the compiler's
`tests/highlighting/parameters.zn`.
