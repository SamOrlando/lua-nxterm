#!/usr/bin/env lua
-- Formal tour of nxterm and nxtui.
--   lua examples/demo.lua
-- Opens on colors and a handful of spinners, then a few progress bars,
-- then the window edge, then six charts, then the text effects, then a wall of all 136 spinners. Each page keeps moving. A key advances
-- to the next screen. Ctrl-C quits and restores the terminal.

local src = arg and arg[0] or ''
local dir = src:match('^(.*[/\\])') or ''
-- Library before examples/, so require('nxtui') is the module and not this tree's nxtui.lua.
package.path = dir .. '../?.lua;' .. dir .. '?.lua;' .. dir .. '../examples/?.lua;' .. dir .. 'examples/?.lua;' .. package.path

local nxterm = require('nxterm')
local nxtui = require('nxtui')
local gallery = require('gallery')
local sc = nxterm.color
local cur = nxterm.cursor
local write, flush = io.write, io.flush
local floor = math.floor

-- The lively ones first. An 80x24 screen fits 18 of these beside the color panel.
local featured = {
	'shark', 'material', 'soccerHeader', 'pong', 'fistBump', 'bouncingBall',
	'earth', 'moon', 'weather', 'bouncingBar', 'toggle', 'hamburger',
	'christmas', 'mindblown', 'dqpb', 'arc', 'star', 'arrow',
}

local function restore()
	write(nxterm.mode.sync(false))
	write(nxterm.mode.alt_screen(false))
	write(cur.show())
	write(sc('reset'))
	write(nxterm.title(''))
	write('\n')
	flush()
end

local function act_styles(cols, rows)
	local usable = cols - 1
	local left_w = math.max(28, floor(usable * 0.46))
	if left_w > usable - 30 then left_w = usable - 30 end
	local left = nxtui.panel({
		x = 2, y = 3, w = left_w, h = rows - 4, visible = true, title = 'nxterm',
		style = { border = 'light', color = { border = 'cyan' } },
	})
	local right_x = left.x + left.w + 2
	local right_w = cols - right_x
	local right = nxtui.panel({
		x = right_x, y = 3, w = right_w, h = rows - 4, visible = true, title = 'a few of 136',
		style = { border = 'double', bold = true, color = { border = 'magenta' } },
	})
	local samples = {
		sc.red.bold('red bold'),
		sc.green('green'),
		sc.yellow.italic('yellow italic'),
		sc.blue.ul('blue underline'),
		sc.magenta.dim('magenta dim'),
		sc('r200g120b40') .. 'truecolor',
		sc('#7c5cff') .. 'hex #7c5cff',
		sc('c88 bold') .. 'palette c88',
		nxterm.noReset('%{bright green}embedded%{reset} markup'),
	}
	local shown = {}
	local known = {}
	for _, name in ipairs(nxtui.spinners()) do known[name] = true end
	for _, name in ipairs(featured) do
		if known[name] then
			shown[#shown + 1] = { name = name, spin = nxtui.spinner({ name = name }) }
		end
	end
	local inner_x = right.x + 2
	local inner_w = math.max(1, right.w - 4)
	local note = nxtui.spinner({
		name = 'dots', text = 'press a key', color = 'cyan', x = 1, y = rows,
	})
	local tick = 0.08
	local frame = 0
	while true do
		local ms = frame * tick * 1000
		write(nxterm.mode.sync(true))
		local banner = '  lua-nxterm    colors, then every spinner'
		if #banner > usable then banner = banner:sub(1, usable) end
		write(cur.set(1, 1) .. sc('bg_#0f172a white bold') .. banner
			.. string.rep(' ', usable - #banner) .. sc('reset'))
		write(gallery.rainbow(cols, 2, frame))
		write(left:render())
		write(right:render())
		for i, line in ipairs(samples) do
			local y = left.y + 1 + i
			if y < left.y + left.h - 1 then
				write(cur.set(left.x + 2, y) .. string.rep(' ', math.max(0, left.w - 4)))
				write(cur.set(left.x + 2, y) .. line .. sc('reset'))
			end
		end
		write(cur.set(left.x + 2, left.y + left.h - 2) .. sc.dim('fluent and %{ } markup') .. sc('reset'))
		write(left:render())
		local row = right.y + 1
		local limit = right.y + right.h - 2
		for i, item in ipairs(shown) do
			if row > limit then break end
			write(cur.set(inner_x, row) .. gallery.paint_cell(
				item.spin:at(ms), item.name, item.spin.interval, gallery.ink(i * 5), inner_w))
			row = row + 1
		end
		write(right:render())
		write(note:render(floor(ms / note.interval) + 1))
		write(nxterm.mode.sync(false))
		flush()
		local key = gallery.poll_key(tick)
		if key then break end
		frame = frame + 1
		if key == nil and frame >= 50 then break end
	end
end

local featured_bars = { 'classic', 'smooth', 'hearts', 'pacman', 'fish', 'pulse', 'bunny', 'eighths' }

local function act_bars(cols, rows)
	local usable = cols - 1
	local label_w = 10
	local bar_w = usable - label_w - 5
	if bar_w < 8 then bar_w = 8 end
	local bars = {}
	for i, name in ipairs(featured_bars) do
		bars[i] = nxtui.bar({ name = name, width = bar_w, x = label_w + 1 })
	end
	local note = nxtui.spinner({
		name = 'dots', text = 'press a key', color = 'cyan', x = 1, y = rows,
	})
	local tick = 0.08
	local frame = 0
	while true do
		local seconds = frame * tick
		local tick_i = floor(seconds * 30)
		write(nxterm.mode.sync(true))
		local banner = '  lua-nxterm    a few of 64 bars'
		if #banner > usable then banner = banner:sub(1, usable) end
		write(cur.set(1, 1) .. sc('bg_#0f172a white bold') .. banner
			.. string.rep(' ', usable - #banner) .. sc('reset'))
		write(gallery.rainbow(cols, 2, frame))
		local row = 4
		local limit = rows - 2
		for i, item in ipairs(bars) do
			if row > limit then break end
			local p, h = item:cycle(seconds)
			item.progress = p
			item.y = row
			local pct = string.format('%d%%', floor(p * 100 + 1e-9))
			item.text = string.rep(' ', 4 - #pct) .. pct
			local label = featured_bars[i]
			write(cur.set(1, row) .. sc.dim(label .. string.rep(' ', label_w - #label)) .. sc('reset'))
			write(item:render(tick_i, h))
			row = row + 1
		end
		write(note:render(floor(seconds * 1000 / note.interval) + 1))
		write(nxterm.mode.sync(false))
		flush()
		local key = gallery.poll_key(tick)
		if key then break end
		frame = frame + 1
		if key == nil and frame >= 50 then break end
	end
end

local function act_border(cols, rows)
	local usable = cols - 1
	local top, bot = 3, rows - 1
	if bot < top then bot = top end
	local room = bot - top + 1
	local note = nxtui.spinner({
		name = 'dots', text = 'press a key', color = 'cyan', x = 1, y = rows,
	})
	local tick = 0.08
	local frame = 0
	while true do
		local seconds = (frame * tick) % 8
		write(nxterm.mode.sync(true))
		local banner = '  lua-nxterm    window edge'
		if #banner > usable then banner = banner:sub(1, usable) end
		write(cur.set(1, 1) .. sc('bg_#0f172a white bold') .. banner
			.. string.rep(' ', usable - #banner) .. sc('reset'))
		write(gallery.rainbow(cols, 2, frame))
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
		write(note:render(floor(seconds * 1000 / note.interval) + 1))
		write(nxterm.mode.sync(false))
		flush()
		local key = gallery.poll_key(tick)
		if key then break end
		frame = frame + 1
		if key == nil and frame >= 50 then break end
	end
end

local function act_charts(cols, rows)
	local usable = cols - 1
	local top, bot = 3, rows - 1
	if bot < top then bot = top end
	local room = bot - top + 1
	local note = nxtui.spinner({
		name = 'dots', text = 'press a key', color = 'cyan', x = 1, y = rows,
	})
	local tick = 0.08
	local frame = 0
	while true do
		local seconds = frame * tick
		write(nxterm.mode.sync(true))
		local banner = '  lua-nxterm    six charts'
		if #banner > usable then banner = banner:sub(1, usable) end
		write(cur.set(1, 1) .. sc('bg_#0f172a white bold') .. banner
			.. string.rep(' ', usable - #banner) .. sc('reset'))
		write(gallery.rainbow(cols, 2, frame))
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
		write(note:render(floor(seconds * 1000 / note.interval) + 1))
		write(nxterm.mode.sync(false))
		flush()
		local key = gallery.poll_key(tick)
		if key then break end
		frame = frame + 1
		if key == nil and frame >= 50 then break end
	end
end

local function act_prints(cols, rows)
	local usable = cols - 1
	local top, bot = 3, rows - 1
	if bot < top then bot = top end
	local room = bot - top + 1
	local note = nxtui.spinner({
		name = 'dots', text = 'press a key', color = 'cyan', x = 1, y = rows,
	})
	local tick = 0.08
	local frame = 0
	while true do
		local seconds = frame * tick
		write(nxterm.mode.sync(true))
		local banner = '  lua-nxterm    text effects'
		if #banner > usable then banner = banner:sub(1, usable) end
		write(cur.set(1, 1) .. sc('bg_#0f172a white bold') .. banner
			.. string.rep(' ', usable - #banner) .. sc('reset'))
		write(gallery.rainbow(cols, 2, frame))
		local text = nxtui.print_demo(floor(seconds * 30))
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
		write(note:render(floor(seconds * 1000 / note.interval) + 1))
		write(nxterm.mode.sync(false))
		flush()
		local key = gallery.poll_key(tick)
		if key then break end
		frame = frame + 1
		if key == nil and frame >= 50 then break end
	end
end

local function main()
	local cols, rows = gallery.size()
	write(nxterm.title('lua-nxterm'))
	write(nxterm.mode.alt_screen(true))
	write(cur.hide())
	write(nxterm.erase())
	flush()
	act_styles(cols, rows)
	act_bars(cols, rows)
	act_border(cols, rows)
	act_charts(cols, rows)
	act_prints(cols, rows)
	gallery.run({
		cols = cols,
		rows = rows,
		title = 'every spinner',
		hold = 4,
		until_key = true,
	})
end

local ok, err = pcall(main)
restore()
if not ok and not tostring(err):find('interrupted') then
	io.stderr:write(tostring(err) .. '\n')
	os.exit(1)
end
