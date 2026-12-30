#!/usr/bin/env lua
-- One screen per nxtui function.
--   lua examples/nxtui.lua
--   lua examples/nxtui.lua spinner
--   lua examples/nxtui.lua bar
--   lua examples/nxtui.lua chart
--   lua examples/nxtui.lua print
-- A key advances each screen. Ctrl-C or a Lua error leaves the alternate
-- screen and shows the cursor.

local src = arg and arg[0] or ''
local dir = src:match('^(.*[/\\])') or ''
-- Library before examples/, so require('nxtui') is the module and not this file.
package.path = dir .. '../?.lua;' .. dir .. '?.lua;' .. dir .. '../examples/?.lua;' .. dir .. 'examples/?.lua;' .. package.path

local nxterm = require('nxterm')
local nxtui = require('nxtui')
local gallery = require('gallery')
local sc = nxterm.color
local cur = nxterm.cursor
local write, flush = io.write, io.flush

local order = {
	'tobool', 'panel', 'rect', 'hline', 'vline', 'line',
	'circle', 'eclipse', 'fill', 'clear',
	'dump', 'spinner', 'bar', 'border', 'chart', 'print',
}
local blurbs = {
	tobool = 'nil, numbers, and the false-words (off, no, false, 0, …)',
	panel = 'render() builds the box. Setters return the panel.',
	rect = 'every name in nxtui.borders. A key turns the page.',
	hline = 'draw.hline is one row of the horizontal glyph.',
	vline = 'draw.vline steps down a row per glyph.',
	line = 'draw.line(x1, y1, x2, y2, style) joins the two cells.',
	circle = 'draw.circle(d, x, y, style) is a square eclipse.',
	eclipse = 'draw.eclipse(w, h, x, y, style) is the ellipse outline in that box.',
	fill = 'draw.fill(x, y, w, h, char, style) repeats one cell.',
	clear = 'draw.clear(x, y, w, h) writes spaces and stops at w.',
	dump = 'dump() returns the string. print_table() writes it.',
	spinner = 'all 136 spinners, several on screen. A key turns the page.',
	bar = 'all 64 bars, one per row. A key turns the page.',
	border = 'the window edge is the progress bar. The picture loops.',
	chart = 'line, columns, candles, heat, bars, and a ring. The picture loops.',
	print = 'typewriter, flip, decode, and the rest. The picture loops.',
}

local function restore()
	write(nxterm.mode.sync(false))
	write(nxterm.mode.alt_screen(false))
	write(cur.show())
	write(sc('reset'))
	write('\n')
	flush()
end

local function heading(name)
	write(cur.hide())
	write(nxterm.mode.sync(true))
	write(nxterm.erase())
	write(cur.set(1, 1) .. sc('bg_#102030 white bold') .. ('  nxtui · ' .. name .. '  ') .. sc('reset'))
	write(cur.set(1, 2) .. sc.dim(blurbs[name] or '') .. sc('reset'))
end

local function present()
	write(nxterm.mode.sync(false))
	flush()
end

local sections = {}

function sections.tobool()
	local rows = {
		{ 'nil', nil }, { 'false', false }, { 'true', true },
		{ '0', 0 }, { '1', 1 }, { '"off"', 'off' },
		{ '"no"', 'no' }, { '"yes"', 'yes' }, { '""', '' }, { '{}', {} },
	}
	for i, row in ipairs(rows) do
		local on = nxtui.tobool(row[2])
		local mark = on and sc.green(' true') or sc.red('false')
		write(cur.set(4, 3 + i) .. mark .. sc('reset') .. '   tobool(' .. row[1] .. ')')
	end
end

function sections.panel()
	local light = nxtui.panel({
		x = 4, y = 4, w = 24, h = 9, visible = true, title = 'rounded',
		style = { border = 'rounded', color = { border = 'cyan' } },
	})
	local heavy = nxtui.panel({
		x = 32, y = 4, w = 24, h = 9, visible = true, title = 'double',
		style = { border = 'double', bold = true, color = { border = 'yellow' } },
	})
	local open = nxtui.panel({
		x = 4, y = 15, w = 20, h = 3, visible = true, title = 'no border',
		style = { border = 0, italic = true, color = { border = 'green' } },
	})
	heavy:visible('on'):border('double')
	write(light:render() .. heavy:render() .. open:render())
	local pos = light:pos()
	write(cur.set(6, 6) .. 'pos ' .. pos[1] .. ',' .. pos[2])
	write(cur.set(6, 7) .. 'size ' .. light:width() .. 'x' .. light:height())
	write(cur.set(34, 6) .. (heavy:bold() and 'bold on' or 'bold off'))
	write(cur.set(34, 7) .. 'layer ' .. heavy:layer())
end

local function border_names()
	local names = {}
	for name in pairs(nxtui.borders) do names[#names + 1] = name end
	table.sort(names)
	return names
end

function sections.rect()
	local cols, rows = gallery.size()
	local names = border_names()
	local bw, bh, gap = 18, 3, 1
	local ncols = math.max(1, math.floor((cols - 2 + gap) / (bw + gap)))
	local top = 4
	local nrows = math.max(1, math.floor((rows - top) / (bh + 1)))
	local per = ncols * nrows
	local pages = math.max(1, math.floor((#names + per - 1) / per))
	for page = 1, pages do
		if page > 1 then heading('rect') end
		local first = (page - 1) * per + 1
		local last = math.min(#names, first + per - 1)
		write(cur.set(1, 3) .. sc.dim(string.format('%d-%d of %d', first, last, #names)) .. sc('reset'))
		local slot = 0
		for i = first, last do
			local col = slot % ncols
			local rowi = math.floor(slot / ncols)
			local x = 2 + col * (bw + gap)
			local y = top + rowi * (bh + 1)
			write(nxtui.panel({
				x = x, y = y, w = bw, h = bh, visible = true, title = names[i],
				style = { border = names[i] },
			}):render())
			slot = slot + 1
		end
		present()
		if page < pages then gallery.hold_for_key(cols, rows) end
	end
end

function sections.hline()
	local samples = {
		'light', 'double', 'heavy', 'rounded', 'dash3', 'ascii',
		'braille_line', 'block', 'star', 'corners_only',
	}
	for i, name in ipairs(samples) do
		local y = 3 + i
		write(cur.set(2, y) .. sc.dim(name) .. sc('reset'))
		write(nxtui.draw.hline(24, 18, y, name))
	end
end

function sections.vline()
	local samples = { 'light', 'double', 'heavy', 'ascii', 'block', 'matrix' }
	for i, name in ipairs(samples) do
		local x = 4 + (i - 1) * 12
		write(cur.set(x, 4) .. sc.dim(name) .. sc('reset'))
		write(nxtui.draw.vline(14, x, 6, nxtui.borders[name]))
	end
end

function sections.line()
	write(nxtui.draw.line(4, 4, 40, 4, 'light'))
	write(nxtui.draw.line(4, 6, 40, 14, 'heavy'))
	write(nxtui.draw.line(4, 16, 40, 8, 'double'))
	write(nxtui.draw.line(44, 4, 44, 16, 'ascii'))
	write(nxtui.draw.line(48, 16, 64, 4, 'rounded'))
end

function sections.circle()
	local styles = { 'light', 'heavy', 'double', 'ascii' }
	for i, name in ipairs(styles) do
		local x = 2 + (i - 1) * 14
		write(cur.set(x, 3) .. sc.dim(name) .. sc('reset'))
		write(nxtui.draw.circle(9, x, 4, name))
	end
end

function sections.eclipse()
	write(nxtui.draw.eclipse(28, 8, 2, 4, 'rounded'))
	write(nxtui.draw.eclipse(18, 6, 34, 5, 'double'))
end

function sections.fill()
	write(nxtui.draw.fill(2, 4, 18, 5, nil, 'light'))
	write(nxtui.draw.fill(22, 4, 18, 5, '·'))
	write(nxtui.draw.fill(42, 4, 18, 5, '#'))
	write(cur.set(2, 10) .. sc.dim('style') .. sc('reset'))
	write(cur.set(22, 10) .. sc.dim('one cell') .. sc('reset'))
	write(cur.set(42, 10) .. sc.dim('hash') .. sc('reset'))
end

function sections.clear()
	write(nxtui.draw.fill(2, 4, 36, 9, '·'))
	write(nxtui.draw.clear(10, 6, 18, 4))
	write(nxtui.draw.eclipse(18, 4, 10, 6, 'rounded'))
end

function sections.dump()
	local sample = { zebra = 1, apple = 'red', ok = true, nested = { n = 2 } }
	sample.self = sample
	write(cur.set(1, 4))
	nxtui.print_table(sample)
	write(cur.set(1, 16) .. sc.dim('depth 0  ') .. sc('reset') .. nxtui.dump(sample, { depth = 0 }))
end

function sections.spinner()
	local cols, rows = gallery.size()
	gallery.run({
		cols = cols,
		rows = rows,
		title = 'nxtui spinners',
		hold = 4,
		until_key = true,
	})
end

function sections.bar()
	local cols, rows = gallery.size()
	local names = nxtui.bars()
	local usable = cols - 1
	local label_w = 10
	local bar_w = usable - label_w - 5
	if bar_w < 8 then bar_w = 8 end
	local top, bot = 4, rows - 1
	local body = math.max(1, bot - top + 1)
	local pages = math.max(1, math.floor((#names + body - 1) / body))
	local tick, steps = 0.08, 50
	local bars = {}
	for i, name in ipairs(names) do
		bars[i] = nxtui.bar({ name = name, width = bar_w, x = label_w + 1 })
	end
	local foot = nxtui.spinner({ name = 'dots', color = 'cyan', x = 1, y = rows })
	for page = 1, pages do
		if page > 1 then heading('bar') end
		local first = (page - 1) * body + 1
		local last = math.min(#names, first + body - 1)
		local step = 0
		while true do
			local seconds = step * tick
			local frame = math.floor(seconds * 30)
			write(nxterm.mode.sync(true))
			write(cur.set(1, 3) .. sc.dim(string.format('%d-%d of %d', first, last, #names)) .. sc('reset'))
			if step == 0 then
				for y = top, bot do
					write(cur.set(1, y) .. string.rep(' ', usable))
				end
			end
			for i = first, last do
				local y = top + (i - first)
				local item = bars[i]
				local p, h = item:cycle(seconds)
				item.progress = p
				item.y = y
				local pct = string.format('%d%%', math.floor(p * 100 + 1e-9))
				item.text = string.rep(' ', 4 - #pct) .. pct
				local label = names[i]
				if #label > label_w then label = label:sub(1, label_w) end
				write(cur.set(1, y) .. sc.dim(label .. string.rep(' ', label_w - #label)) .. sc('reset'))
				write(item:render(frame, h))
			end
			local note = string.format('press a key  page %d/%d  %d bars', page, pages, #names)
			if #note > usable - 2 then note = note:sub(1, usable - 2) end
			foot.text = note
			write(foot:render(math.floor(seconds * 1000 / foot.interval) + 1))
			write(nxterm.mode.sync(false))
			flush()
			local key = gallery.poll_key(tick)
			if key then break end
			if key == nil and step + 1 >= steps then break end
			step = step + 1
		end
	end
end

function sections.border()
	local _, rows = gallery.size()
	local top, bot = 3, rows - 1
	if bot < top then bot = top end
	local room = bot - top + 1
	local tick, steps = 0.08, 50
	local step = 0
	local foot = nxtui.spinner({ name = 'dots', color = 'cyan', x = 1, y = rows })
	while true do
		local seconds = (step * tick) % 8
		write(nxterm.mode.sync(true))
		local text = nxtui.border_demo(seconds)
		local start, n, row = 1, #text, 0
		while row < room do
			local nl = text:find('\n', start, true)
			local line
			if nl then
				line = text:sub(start, nl - 1)
				start = nl + 1
			else
				line = text:sub(start)
				start = n + 1
			end
			write(cur.set(1, top + row) .. line .. nxterm.line.erase(0))
			row = row + 1
			if start > n then break end
		end
		while row < room do
			write(cur.set(1, top + row) .. nxterm.line.erase(0))
			row = row + 1
		end
		foot.text = 'press a key'
		write(foot:render(math.floor(seconds * 1000 / foot.interval) + 1))
		write(nxterm.mode.sync(false))
		flush()
		local key = gallery.poll_key(tick)
		if key then break end
		if key == nil and step + 1 >= steps then break end
		step = step + 1
	end
end

function sections.chart()
	local _, rows = gallery.size()
	local top, bot = 3, rows - 1
	if bot < top then bot = top end
	local room = bot - top + 1
	local tick, steps = 0.08, 50
	local step = 0
	local foot = nxtui.spinner({ name = 'dots', color = 'cyan', x = 1, y = rows })
	while true do
		local seconds = step * tick
		write(nxterm.mode.sync(true))
		local text = nxtui.chart_demo(seconds % 8)
		local start, n, row = 1, #text, 0
		while row < room do
			local nl = text:find('\n', start, true)
			local line
			if nl then
				line = text:sub(start, nl - 1)
				start = nl + 1
			else
				line = text:sub(start)
				start = n + 1
			end
			write(cur.set(1, top + row) .. line .. nxterm.line.erase(0))
			row = row + 1
			if start > n then break end
		end
		while row < room do
			write(cur.set(1, top + row) .. nxterm.line.erase(0))
			row = row + 1
		end
		foot.text = 'press a key'
		write(foot:render(math.floor(seconds * 1000 / foot.interval) + 1))
		write(nxterm.mode.sync(false))
		flush()
		local key = gallery.poll_key(tick)
		if key then break end
		if key == nil and step + 1 >= steps then break end
		step = step + 1
	end
end

function sections.print()
	local _, rows = gallery.size()
	local top, bot = 3, rows - 1
	if bot < top then bot = top end
	local room = bot - top + 1
	local tick, steps = 0.08, 50
	local step = 0
	local foot = nxtui.spinner({ name = 'dots', color = 'cyan', x = 1, y = rows })
	while true do
		local seconds = step * tick
		write(nxterm.mode.sync(true))
		local text = nxtui.print_demo(math.floor(seconds * 30))
		local start, n, row = 1, #text, 0
		while row < room do
			local nl = text:find('\n', start, true)
			local line
			if nl then
				line = text:sub(start, nl - 1)
				start = nl + 1
			else
				line = text:sub(start)
				start = n + 1
			end
			write(cur.set(1, top + row) .. line .. nxterm.line.erase(0))
			row = row + 1
			if start > n then break end
		end
		while row < room do
			write(cur.set(1, top + row) .. nxterm.line.erase(0))
			row = row + 1
		end
		foot.text = 'press a key'
		write(foot:render(math.floor(seconds * 1000 / foot.interval) + 1))
		write(nxterm.mode.sync(false))
		flush()
		local key = gallery.poll_key(tick)
		if key then break end
		if key == nil and step + 1 >= steps then break end
		step = step + 1
	end
end

local function usage()
	io.stderr:write('usage: lua examples/nxtui.lua [' .. table.concat(order, '|') .. ']\n')
end

local function main(list)
	write(nxterm.title('nxtui'))
	write(nxterm.mode.alt_screen(true))
	write(cur.hide())
	flush()

	for _, name in ipairs(list) do
		heading(name)
		sections[name]()
		present()
		-- Spinner and bar pages wait for a key themselves, including the last page.
		if name ~= 'spinner' and name ~= 'bar' and name ~= 'border' and name ~= 'chart' and name ~= 'print' then
			local cols, rows = gallery.size()
			gallery.hold_for_key(cols, rows)
		end
	end
end

local want = arg[1]
local list = order
if want then
	list = nil
	for _, name in ipairs(order) do
		if name == want then list = { name } end
	end
	if not list then
		usage()
		os.exit(1)
	end
end

local ok, err = pcall(main, list)
restore()
if not ok and not tostring(err):find('interrupted') then
	io.stderr:write(tostring(err) .. '\n')
	os.exit(1)
end
