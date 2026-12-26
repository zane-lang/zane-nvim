-- Indentation: run with `nvim --headless -u NONE -l tests/indent.lua` from the
-- repository root. It needs neither a parser nor nvim-treesitter.
vim.opt.runtimepath:append(vim.fn.getcwd())
vim.cmd("runtime! plugin/**/*.lua")
vim.cmd("filetype indent on")
vim.notify = function() end
require("zane").setup({ auto_install = false, lsp = false })

-- Opens a Zane buffer that holds `lines`.
local function open(lines)
  vim.cmd("silent! %bwipeout!")
  vim.cmd.edit(vim.fn.tempname() .. ".zn")
  vim.bo.expandtab, vim.bo.tabstop, vim.bo.shiftwidth = false, 4, 4
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
end

local function expect(name, want)
  io.stdout:write("== " .. name .. "\n")
  local got = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  assert(vim.deep_equal(got, want), "expected " .. vim.inspect(want) .. ", got " .. vim.inspect(got))
end

-- Types `keys` in a buffer that holds `lines`, with the cursor on line `row`.
local function typed(name, lines, row, keys, want)
  open(lines)
  vim.api.nvim_win_set_cursor(0, { row, 0 })
  vim.api.nvim_feedkeys(vim.keycode(keys), "tx", false)
  expect(name, want)
end

typed("Enter after an opening brace indents",
  { "type Pos = struct {", "}" }, 1, "A<CR>x Float;",
  { "type Pos = struct {", "\tx Float;", "}" })
typed("Enter after a field keeps the field's indentation",
  { "type Pos = struct {", "\tx Float;", "}" }, 2, "A<CR>y Float;",
  { "type Pos = struct {", "\tx Float;", "\ty Float;", "}" })
typed("Enter on an unindented line in a struct indents",
  { "type Pos = struct {", "x Float;", "}" }, 2, "A<CR>y Float;",
  { "type Pos = struct {", "x Float;", "\ty Float;", "}" })
typed("O above a closing brace indents",
  { "type Pos = struct {", "}" }, 2, "Ox Float;",
  { "type Pos = struct {", "\tx Float;", "}" })
typed("a typed closing brace moves to the line that opened the block",
  { "type Pos = struct {" }, 1, "A<CR>x Float;<CR>}<CR>type",
  { "type Pos = struct {", "\tx Float;", "}", "type" })

-- Each file is indented from no indentation, which reads every line, and again
-- from the right indentation, which must change nothing.
local function formatted(name, want)
  open(vim.tbl_map(function(line) return (line:gsub("^\t+", "")) end, want))
  vim.cmd("silent normal! gg=G")
  expect(name, want)
  vim.cmd("silent normal! gg=G")
  expect(name .. ", again", want)
end

formatted("brackets opened on one line indent once", {
  "Unit main() {",
  "\tbranch(ready, {",
  "\t\treturn list(",
  "\t\t\tInt(1),",
  "\t\t\tInt(2)",
  "\t\t);",
  "\t});",
  "\tcolors [",
  "\t\tred,",
  "\t]",
  "}",
})
formatted("brackets in strings and comments do not count", {
  "Unit main() {",
  '\ta String = "{ \\" ( // [";',
  "\t/// A block opens with {",
  "\tb Int = x / y; // (",
  "\treturn Unit();",
  "}",
})
formatted("an expression after => or = indents", {
  "Int sum(a Int, b Int) => // the sum",
  "",
  "\tadd(a, b);",
  "Unit main() {",
  "\tn Int =",
  "\t\tsum(1, 2);",
  "\treturn Unit();",
  "}",
})
formatted("a comparison operator does not indent the next line", {
  "f(a ==",
  "\tb, c <=",
  "\td, e >=",
  "\tf, g ~=",
  "\th);",
})
formatted("a closing bracket without a pair is ignored", {
  "Unit main() {",
  "\tf(a]);",
  "\tb();",
  "}",
  "}",
  "Unit next();",
})

open({ "Unit main() {", 'a String = "first {', "  second", ' third";', "b();", "}" })
vim.cmd("silent normal! gg=G")
expect("the lines inside a string keep their whitespace",
  { "Unit main() {", '\ta String = "first {', "  second", ' third";', "\tb();", "}" })

for _, expandtab in ipairs({ false, true }) do
  local unit = expandtab and "    " or "\t"
  open({ "f({", 'a = "', "    spaces", "\ttab", '\t";', "    b();", "\tc();", "});" })
  vim.bo.expandtab = expandtab
  vim.cmd("silent normal! gg=G")
  expect("the tabs and spaces inside a string stay, with expandtab = " .. tostring(expandtab),
    { "f({", unit .. 'a = "', "    spaces", "\ttab", '\t";', unit .. "b();", unit .. "c();", "});" })
  vim.wait(50)
  assert(not vim.bo.preserveindent, "preserveindent stayed on")
end

open({ 'a = "', "    spaces" })
vim.cmd("silent normal! gg=G")
vim.wait(50)
assert(not vim.bo.preserveindent, "preserveindent stayed on after a string at the end")

open({ "f(", "a", ")" })
vim.cmd("silent normal! gg=G")
vim.api.nvim_buf_set_lines(0, 0, 1, false, { "f();", "g();" })
vim.cmd("silent normal! gg=G")
expect("an edit above a line changes its indentation", { "f();", "g();", "a", ")" })
vim.api.nvim_buf_set_lines(0, 0, 2, false, { "{" })
vim.cmd("silent normal! gg=G")
expect("so does an edit that removes lines", { "{", "\ta", "\t)" })

vim.api.nvim_create_autocmd("FileType", {
  once = true,
  callback = function()
    vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
  end,
})
open({ "type Pos = struct {", "\tx Float;", "}" })
vim.wait(1000, function() return not vim.bo.indentexpr:find("nvim-treesitter", 1, true) end, 10)
vim.api.nvim_win_set_cursor(0, { 2, 0 })
vim.api.nvim_feedkeys(vim.keycode("A<CR>y Float;"), "tx", false)
expect("nvim-treesitter's indentexpr, which has no Zane query, is replaced",
  { "type Pos = struct {", "\tx Float;", "\ty Float;", "}" })

open({ "f(", "a", ")" })
vim.cmd("silent write")
vim.cmd("silent normal! gg=G")
vim.fn.writefile({ "f();", "\ta", "b" }, vim.api.nvim_buf_get_name(0))
vim.cmd("silent edit!")
vim.cmd("silent normal! gg=G")
expect("a file reloaded from disk is read again", { "f();", "a", "b" })

-- 20000 lines, which would take minutes if each line read the file again.
io.stdout:write("== a long file indents quickly\n")
local long = {}
for _ = 1, 5000 do
  vim.list_extend(long, { "Unit f() {", "g({", "});", "}" })
end
open(long)
local start = vim.uv.hrtime()
vim.cmd("silent normal! gg=G")
local seconds = (vim.uv.hrtime() - start) / 1e9
assert(vim.fn.getline(19999) == "\t});", vim.fn.getline(19999))
assert(seconds < 10, ("indenting took %.1f s"):format(seconds))

io.stdout:write("== all passed\n")
