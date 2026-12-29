-- Shared spinner wall for the examples. Not part of the library.
-- Every cli-spinner name is shown, several at once, for a few seconds per page
-- so the short cycles loop more than once.

local nxterm = require('nxterm')
local nxtui = require('nxtui')
local sc = nxterm.color
local cur = nxterm.cursor
local floor = math.floor
local concat = table.concat
local rep = string.rep
local byte, sub = string.byte, string.sub

local M = {}

function M.size()
	-- stty only. nxterm.size() can block on the cursor probe when stdin is not a TTY.
	local cols, rows = 80, 24
	local f = io.popen('stty size 2>/dev/null')
	if f then
		local s = f:read('*a')
		f:close()
		local r, c = (s or ''):match('(%d+)%s+(%d+)')
		if r then cols, rows = tonumber(c), tonumber(r) end
	end
	if cols < 40 then cols = 40 end
	if rows < 8 then rows = 8 end
	return cols, rows
end

local function cp_width(cp)
	if cp < 32 or (cp >= 0x7f and cp < 0xa0) then return 0 end
	if cp == 0x200d or cp == 0xfe0f or cp == 0xfe0e then return 0 end
	if (cp >= 0x1100 and cp <= 0x115f)
		or cp == 0x2329 or cp == 0x232a
		or (cp >= 0x2e80 and cp <= 0xa4cf and cp ~= 0x303f)
		or (cp >= 0xac00 and cp <= 0xd7a3)
		or (cp >= 0xf900 and cp <= 0xfaff)
		or (cp >= 0xfe10 and cp <= 0xfe19)
		or (cp >= 0xfe30 and cp <= 0xfe6f)
		or (cp >= 0xff00 and cp <= 0xff60)
		or (cp >= 0xffe0 and cp <= 0xffe6)
		or (cp >= 0x1f000 and cp <= 0x1faff)
		or (cp >= 0x2600 and cp <= 0x27bf)
	then return 2 end
	return 1
end

-- List of { bytes, width } for each codepoint. Stops on a short sequence.
local function chars(s)
	local out, i, n = {}, 1, #s
	while i <= n do
		local b = byte(s, i)
		local len = 1
		if b >= 0xF0 then len = 4
		elseif b >= 0xE0 then len = 3
		elseif b >= 0xC0 then len = 2 end
		if i + len - 1 > n then break end
		local cp = b
		if len == 2 then
			cp = (b - 0xC0) * 64 + (byte(s, i + 1) - 0x80)
		elseif len == 3 then
			cp = (b - 0xE0) * 4096 + (byte(s, i + 1) - 0x80) * 64 + (byte(s, i + 2) - 0x80)
		elseif len == 4 then
			cp = (b - 0xF0) * 262144
				+ (byte(s, i + 1) - 0x80) * 4096
				+ (byte(s, i + 2) - 0x80) * 64
				+ (byte(s, i + 3) - 0x80)
		end
		out[#out + 1] = { bytes = sub(s, i, i + len - 1), width = cp_width(cp) }
		i = i + len
	end
	return out
end

function M.cells(s)
	local n = 0
	for _, ch in ipairs(chars(s)) do n = n + ch.width end
	return n
end

function M.fit(s, max_cells)
	if max_cells <= 0 then return '', 0 end
	local n, buf = 0, {}
	for _, ch in ipairs(chars(s)) do
		if n + ch.width > max_cells then break end
		buf[#buf + 1] = ch.bytes
		n = n + ch.width
	end
	return concat(buf), n
end

function M.ink(i)
	local h = (i * 37) % 360
	local c, x = 0.85, 0.85 * (1 - math.abs((h / 60) % 2 - 1))
	local r, g, b
	if h < 60 then r, g, b = c, x, 0
	elseif h < 120 then r, g, b = x, c, 0
	elseif h < 180 then r, g, b = 0, c, x
	elseif h < 240 then r, g, b = 0, x, c
	elseif h < 300 then r, g, b = x, 0, c
	else r, g, b = c, 0, x end
	local m = 0.12
	return string.format('r%dg%db%d', floor((r + m) * 255), floor((g + m) * 255), floor((b + m) * 255))
end

-- Exactly `width` visible cells: colored glyph, name, and the interval when it fits.
-- The widest cli-spinners frame is 20 cells (material). A normal column is wider
-- than that plus a short name, so the glyph is shown whole.
function M.paint_cell(glyph, name, interval, color, width)
	if width < 1 then return '' end
	-- Leave a gap and a few name cells. Never let the glyph itself spill the cell.
	local gmax = width - 7
	if gmax < 1 then gmax = 1 end
	if gmax > width - 1 then gmax = width - 1 end
	local g, gw = M.fit(glyph, gmax)
	local iv = tostring(interval)
	local room = width - gw - 1
	if room < 0 then room = 0 end
	local show_iv = room >= #iv + 2
	local name_room = show_iv and (room - #iv - 1) or room
	if name_room < 0 then name_room = 0 end
	local nm, nw = M.fit(name, name_room)
	local extra = show_iv and (1 + #iv) or 0
	local pad = room - nw - extra
	if pad < 0 then pad = 0 end
	local parts = { sc(color), g, sc('reset'), ' ', sc('g14'), nm, sc('reset') }
	if pad > 0 then parts[#parts + 1] = rep(' ', pad) end
	if show_iv then
		parts[#parts + 1] = ' '
		parts[#parts + 1] = sc.dim(iv)
	end
	return concat(parts)
end

function M.rainbow(cols, y, shift)
	local parts = { cur.set(1, y) }
	local n = math.max(1, cols - 1)
	for x = 0, n - 1 do
		parts[#parts + 1] = sc(M.ink(floor((x + shift) / 2)))
		parts[#parts + 1] = '▀'
	end
	parts[#parts + 1] = sc('reset')
	return concat(parts)
end

-- Columns of at least 34 cells, with one blank cell between them.
-- The returned width already excludes that gap.
function M.columns(usable)
	local min_w, gap = 34, 1
	local n = math.max(1, floor((usable + gap) / (min_w + gap)))
	local col_w = floor((usable - (n - 1) * gap) / n)
	if col_w < 1 then col_w = math.max(1, usable) end
	return n, col_w, gap
end

local cached_names

function M.sorted_names()
	if cached_names then return cached_names end
	local map = nxtui.spinners()
	local names = {}
	for name in pairs(map) do names[#names + 1] = name end
	table.sort(names)
	cached_names = names
	return names
end

local function emit_of(opt)
	local write = opt.write or function(s) io.write(s) end
	local flush = opt.flush or function() io.flush() end
	local sleep = opt.sleep or function(sec) os.execute(string.format('sleep %.3f', sec)) end
	return write, flush, sleep
end

-- stty -g succeeds only when stdin is a terminal. Cached for the process.
local tty_state

local function terminal_modes()
	if tty_state ~= nil then return tty_state end
	local path = os.tmpname()
	os.execute('stty -g > ' .. path .. ' 2>/dev/null')
	local f = io.open(path)
	local saved
	if f then
		saved = f:read('*l')
		f:close()
	end
	os.remove(path)
	if not saved or not saved:find('%S') then
		tty_state = false
	else
		tty_state = saved
	end
	return tty_state
end

local function command_ok(status, why, code)
	if status == true or status == 0 then return true end
	if status == nil and why == 'exit' and code == 0 then return true end
	return false
end

-- true: a key was pressed. false: timed out on a terminal. nil: no terminal
-- (the timeout was spent in sleep, so the caller must not sleep again).
function M.poll_key(timeout)
	timeout = timeout or 0.08
	if not terminal_modes() then
		os.execute(string.format('sleep %.3f', timeout))
		return nil
	end
	-- bash, because a plain sh often has no read -n / read -t.
	local cmd = string.format("bash -c 'read -r -s -t %.3f -n 1'", timeout)
	local status, why, code = os.execute(cmd)
	if not command_ok(status, why, code) then return false end
	-- An arrow key is more than one byte. Drop the rest so the next screen
	-- does not see them as another press.
	os.execute('dd bs=1 count=16 iflag=nonblock status=none of=/dev/null 2>/dev/null')
	return true
end

-- Paint every spinner. Caller owns the alternate screen.
-- opt.cols, opt.rows, opt.hold (seconds per page), opt.tick, opt.passes,
-- opt.steps (override the frame count, for a fast check), opt.top, opt.bot.
-- opt.until_key keeps each page in motion until a key, then advances.
-- With no terminal that falls back to opt.hold.
function M.run(opt)
	opt = opt or {}
	local write, flush, sleep = emit_of(opt)
	local cols, rows = opt.cols, opt.rows
	if not cols then cols, rows = M.size() end
	local names = M.sorted_names()
	local spins = {}
	for i, name in ipairs(names) do
		spins[i] = nxtui.spinner({ name = name, color = 'g18' })
	end

	local rainbow_row, top
	if opt.top then
		top = opt.top
	elseif rows >= 10 then
		rainbow_row = 2
		top = 3
	else
		top = 2
	end
	local bot = opt.bot or (rows - 1)
	if bot < top then bot = top end
	local body = bot - top + 1
	local usable = cols - 1
	local ncols, col_w, gap = M.columns(usable)
	local per = ncols * body
	local pages = math.max(1, floor((#names + per - 1) / per))
	local passes = opt.passes
	if opt.until_key then
		if not passes then passes = 1 end
	elseif not passes then
		passes = (pages == 1) and 3 or 1
	end
	local tick = opt.tick or 0.08
	local steps = opt.steps or math.max(1, floor((opt.hold or 4) / tick))
	local title = opt.title or 'lua-nxterm'
	-- A one-cell glyph so the footer cannot wrap the line.
	local foot = nxtui.spinner({ name = 'dots', color = 'cyan', x = 1, y = rows })

	for _pass = 1, passes do
		for page = 1, pages do
			local first = (page - 1) * per + 1
			local last = math.min(#names, first + per - 1)
			local step = 0
			while true do
				local ms = step * tick * 1000
				write(nxterm.mode.sync(true))
				local banner = string.format('  %s    %d–%d of %d    page %d/%d',
					title, first, last, #names, page, pages)
				if #banner > usable then banner = sub(banner, 1, usable) end
				write(cur.set(1, 1) .. sc('bg_#0f172a white bold') .. banner
					.. rep(' ', usable - #banner) .. sc('reset'))
				if rainbow_row then write(M.rainbow(cols, rainbow_row, step)) end
				if step == 0 then
					for y = top, bot do
						write(cur.set(1, y) .. rep(' ', usable))
					end
				end
				for slot = 0, per - 1 do
					local idx = first + slot
					if idx > #names then break end
					local col = slot % ncols
					local row = floor(slot / ncols)
					local x = 1 + col * (col_w + gap)
					local y = top + row
					local spin = spins[idx]
					write(cur.set(x, y) .. M.paint_cell(
						spin:at(ms), names[idx], spin.interval, M.ink(idx), col_w))
				end
				local label = opt.until_key
					and string.format('press a key  page %d/%d  %d spinners', page, pages, #names)
					or string.format('render()  page %d/%d  %d spinners  Ctrl-C', page, pages, #names)
				if #label > usable - 2 then label = sub(label, 1, usable - 2) end
				foot.text = label
				foot.y = rows
				local nframes = #foot.frames
				local frame_i = floor(ms / foot.interval) % nframes + 1
				write(foot:render(frame_i))
				write(nxterm.mode.sync(false))
				flush()
				if opt.until_key then
					local key = M.poll_key(tick)
					if key then break end
					if key == nil and step + 1 >= steps then break end
				else
					sleep(tick)
					if step + 1 >= steps then break end
				end
				step = step + 1
			end
		end
	end
end

-- Block until one key. No wait when stdin is not a terminal, so a redirected
-- run still finishes. Ctrl-C stays a signal (canonical mode is off, ISIG stays on).
function M.wait_key()
	local saved = terminal_modes()
	if not saved then return end
	os.execute('stty -icanon -echo min 1 time 0')
	io.stdin:setvbuf('no')
	local ok, err = pcall(function() io.read(1) end)
	-- Drop the rest of an escape sequence so an arrow key does not leak to the shell.
	os.execute('dd bs=1 count=16 iflag=nonblock status=none of=/dev/null 2>/dev/null')
	os.execute('stty ' .. saved)
	if not ok then error(err, 0) end
end

-- Last line of a spinner page. Then wait_key().
function M.hold_for_key(cols, rows)
	local usable = math.max(0, (cols or 80) - 1)
	local msg = '  press a key'
	if #msg > usable then msg = msg:sub(1, usable) end
	io.write(cur.show())
	io.write(cur.set(1, rows or 24))
	io.write(sc.dim(msg) .. sc('reset') .. nxterm.line.erase(0))
	io.flush()
	M.wait_key()
end

return M
