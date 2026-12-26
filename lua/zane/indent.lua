-- Indentation for Zane files, from the brackets that are open at the start of a
-- line. It reads the text rather than the Tree-sitter tree, because code that is
-- being typed often does not parse, and so it works without the parser too.
local M = {}

local closers = { [")"] = "(", ["]"] = "[", ["}"] = "{" }

-- A state describes the start of a line:
--   open       the innermost open bracket, as { char, line, outer }, or nil
--   in_string  whether a string literal continues from the line before
--   continues  whether the code before ends with `=` or `=>`, so that its
--              expression follows
-- A bracket is never modified, so states share them.

-- The brackets left open once `char` closes one. A closing bracket also closes
-- the unclosed brackets inside its pair, and one without a pair closes nothing.
local function close(open, char)
  local bracket = open
  while bracket do
    if bracket.char == closers[char] then
      return bracket.outer, bracket
    end
    bracket = bracket.outer
  end
  return open
end

-- The state after line `lnum`, which holds `text` and starts in `state`.
local function advance(state, text, lnum)
  local open, in_string = state.open, state.in_string
  local pos, code = 1, text
  while true do
    if in_string then
      pos = text:find('["\\]', pos)
      if not pos then
        break
      end
      if text:sub(pos, pos) == "\\" then
        pos = pos + 2
      else
        in_string = false
        pos = pos + 1
      end
    else
      pos = text:find('[%(%)%[%]{}"/]', pos)
      if not pos then
        break
      end
      local char = text:sub(pos, pos)
      if char == '"' then
        in_string = true
      elseif char == "/" then
        if text:sub(pos + 1, pos + 1) == "/" then
          code = text:sub(1, pos - 1)
          break
        end
      elseif closers[char] then
        open = close(open, char)
      else
        open = { char = char, line = lnum, outer = open }
      end
      pos = pos + 1
    end
  end
  local continues = state.continues
  if code:find("%S") then
    -- The character before the `=` excludes `==`, `~=`, `<=` and `>=`.
    continues = not in_string and (" " .. code):find("[^=~<>]=>?%s*$") ~= nil
  end
  return { open = open, in_string = in_string, continues = continues }
end

-- The states of each buffer's lines, as far as they have been computed. An edit
-- drops the states after the edited line, so indenting a whole file reads each
-- line once instead of reading the file again for each line.
local cache = {}

local function state_at(buf, lnum)
  local states = cache[buf]
  if not states then
    states = { { in_string = false } }
    local attached = vim.api.nvim_buf_attach(buf, false, {
      on_lines = function(_, _, _, first)
        if cache[buf] ~= states then
          return true
        end
        for line = #states, first + 2, -1 do
          states[line] = nil
        end
      end,
      on_reload = function()
        cache[buf] = nil
      end,
      on_detach = function()
        cache[buf] = nil
      end,
    })
    if attached then
      cache[buf] = states
    end
  end
  local known = #states
  if known < lnum then
    for i, text in ipairs(vim.api.nvim_buf_get_lines(buf, known - 1, lnum - 1, false)) do
      local line = known + i - 1
      states[line + 1] = advance(states[line], text, line)
    end
  end
  return states[lnum]
end

-- The indentation of line `lnum` of the current buffer, in columns, or -1 to
-- keep the indentation the line has.
function M.get(lnum)
  local state = state_at(vim.api.nvim_get_current_buf(), lnum)
  if state.in_string then
    -- The line's leading whitespace is part of the string.
    return -1
  end
  local first = vim.fn.getline(lnum):match("^%s*([%)%]}])")
  if first then
    local _, pair = close(state.open, first)
    if pair then
      return vim.fn.indent(pair.line)
    end
  end
  local width = vim.fn.shiftwidth()
  local indent = state.open and vim.fn.indent(state.open.line) + width or 0
  return state.continues and indent + width or indent
end

-- The buffers whose 'preserveindent' is on only for a line inside a string.
local preserving = {}

local function stop_preserving(buf)
  if preserving[buf] then
    preserving[buf] = nil
    if vim.api.nvim_buf_is_valid(buf) then
      vim.bo[buf].preserveindent = false
    end
  end
end

-- The value of 'indentexpr'. For -1, Neovim keeps a line's width but still
-- rewrites its tabs or spaces to fit 'expandtab', which would change a string's
-- value. 'preserveindent' prevents that, and is on for such a line alone.
function M.expr()
  local buf = vim.api.nvim_get_current_buf()
  local indent = M.get(vim.v.lnum)
  if indent ~= -1 then
    stop_preserving(buf)
  elseif not vim.bo[buf].preserveindent then
    vim.bo[buf].preserveindent = true
    preserving[buf] = true
    vim.schedule(function()
      stop_preserving(buf)
    end)
  end
  return indent
end

M.indentexpr = "v:lua.require'zane.indent'.expr()"

-- Many configurations set nvim-treesitter's 'indentexpr' for every filetype.
-- It has no indent query for Zane, so it would move each new line to column 0.
-- This replaces it, once the configuration's own FileType autocommands have run.
function M.replace_nvim_treesitter(buf)
  vim.schedule(function()
    if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].filetype == "zane"
      and vim.bo[buf].indentexpr:find("nvim-treesitter", 1, true) then
      vim.bo[buf].indentexpr = M.indentexpr
    end
  end)
end

return M
