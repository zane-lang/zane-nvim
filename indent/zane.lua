-- Neovim runs this file for each Zane buffer while `:filetype indent on` is in
-- effect, which is Neovim's default.
if vim.b.did_indent then
  return
end
vim.b.did_indent = true

vim.bo.indentexpr = require("zane.indent").indentexpr
-- Neovim evaluates 'indentexpr' for a new line, for CTRL-F, and when a closing
-- bracket is typed as the first character of a line.
vim.bo.indentkeys = "0},0),0],!^F,o,O"
vim.b.undo_indent = "setlocal indentexpr< indentkeys<"
