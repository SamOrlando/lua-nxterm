-- Plain-Lua test suite for nxtui (Lua 5.1-5.4, LuaJIT). Run: lua tests/test_nxtui.lua
local dir = (arg and arg[0] or ''):match('^(.*)[/\\]tests[/\\][^/\\]*$') or '.'
package.path = dir .. '/?.lua;' .. package.path

local nxterm = require('nxterm')
local nxtui = require('nxtui')
nxterm.strip = false

local CSI = '\27['
local passed, failed = 0, 0
local function eq(name, got, want)
	if got == want then passed = passed + 1
	else
		failed = failed + 1
		local function show(v)
			if type(v) == 'string' then return (v:gsub('\27', '\\27'):gsub('\7', '\\7')) end
			return tostring(v)
		end
		io.stderr:write(('FAIL %s\n  got:  %s\n  want: %s\n'):format(name, show(got), show(want)))
	end
end
local function errors(name, fn)
	local ok = pcall(fn)
	eq(name .. ' raises', ok, false)
end
local function errmsg(fn)
	local ok, err = pcall(fn)
	eq('call raises', ok, false)
	return tostring(err)
end

local function set(x, y) return CSI .. y .. ';' .. x .. 'H' end

-- metadata
eq('version', nxtui._VERSION, 'lua-nxterm 0.4.0')
eq('same version', nxtui._VERSION, nxterm._VERSION)

-- tobool
local function tb(name, v, want) eq('tobool ' .. name, nxtui.tobool(v), want) end
tb('nil', nil, false)
tb('true', true, true)
tb('false', false, false)
tb('zero', 0, false)
tb('one', 1, true)
tb('neg', -2, true)
for _, word in ipairs({'0', 'false', 'f', 'no', 'n', 'off', 'disable', 'disabled', 'OFF', 'False'}) do
	tb(word, word, false)
end
tb('yes', 'yes', true)
tb('empty', '', true)
tb('table', {}, true)

-- panel defaults, copy, setters
do
	local opt = { x = 4, style = { border = 'double', color = { border = 'red' } } }
	local p = nxtui.panel(opt)
	eq('default y', p.y, 1)
	eq('default z', p.z, 1)
	eq('default w', p.w, 24)
	eq('default h', p.h, 8)
	eq('default visible', p:visible(), false)
	eq('default border', nxtui.panel():border(), 'light')
	eq('copied x', p.x, 4)
	eq('copied border', p.style.border, 'double')
	eq('copied color', p.style.color.border, 'red')
	eq('style not shared', p.style == opt.style, false)
	eq('color not shared', p.style.color == opt.style.color, false)
	eq('size zero', p:size(0, 0):size()[1], 0)
	eq('size zero h', p:size()[2], 0)
	p:pos(1, 0):layer(0):border(0):bold(false):italic('off'):visible('yes'):color('border', 'blue'):width(3):height(4)
	eq('caller x', opt.x, 4)
	eq('caller border', opt.style.border, 'double')
	eq('caller color', opt.style.color.border, 'red')
	eq('chain pos y', p:pos()[2], 0)
	eq('chain pos x', p:pos()[1], 1)
	eq('chain layer', p:layer(), 0)
	eq('chain w', p:size()[1], 3) -- width() after size(); width(3) ran last
	eq('chain h', p:size()[2], 4)
	eq('chain border', p:border(), 0)
	eq('chain bold', p:bold(), false)
	eq('chain italic', p:italic(), false)
	eq('chain visible', p:visible(), true)
	eq('chain color', p:color('border'), 'blue')
	eq('returns self', p:bold(true), p)
	eq('hidden render', nxtui.panel({ title = 'x' }):render(), '')

	local zeros = nxtui.panel({
		x = 0, y = 0, w = 0, h = 0, z = 0, visible = 'off',
		style = { border = 0, bold = 'off', italic = 0 },
	})
	eq('opt x0', zeros.x, 0)
	eq('opt y0', zeros.y, 0)
	eq('opt w0', zeros.w, 0)
	eq('opt z0', zeros.z, 0)
	eq('opt vis off', zeros:visible(), false)
	eq('opt border 0', zeros.style.border, 0)
	eq('opt bold off', zeros.style.bold, false)
	eq('opt italic 0', zeros.style.italic, false)
end

-- drawing
do
	local rect = set(1, 1) .. '┌──┐' .. set(1, 2) .. '│' .. CSI .. '2C' .. '│' .. set(1, 3) .. '└──┘'
	eq('rect 4x3', nxtui.draw.rect(4, 3, 1, 1, 'light'), rect)
	eq('rect default origin', nxtui.draw.rect(4, 3), rect)
	eq('rect small w', nxtui.draw.rect(1, 3), nil)
	eq('rect small h', nxtui.draw.rect(4, 1), nil)
	eq('hline', nxtui.draw.hline(3, 2, 4, 'light'), set(2, 4) .. '───')
	eq('hline short', nxtui.draw.hline(0), nil)
	local vline = set(5, 6) .. '│' .. set(5, 7) .. '│' .. set(5, 8) .. '│'
	eq('vline', nxtui.draw.vline(3, 5, 6, 'light'), vline)
	eq('vline not horizontal stub', nxtui.draw.vline(3, 1, 1, 'light') == nxtui.draw.hline(3, 1, 1, 'light'), false)
	eq('vline short', nxtui.draw.vline(0), nil)
	eq('double corner', nxtui.draw.rect(4, 3, 1, 1, 'double'):find('╔', 1, true) ~= nil, true)
	eq('double vertical', nxtui.draw.vline(2, 1, 1, 'double'):find('║', 1, true) ~= nil, true)
	eq('double vertical has no horizontal', nxtui.draw.vline(2, 1, 1, 'double'):find('═', 1, true), nil)
	errors('style 0', function() nxtui.draw.rect(4, 3, 1, 1, 0) end)
	errors('style 1', function() nxtui.draw.rect(4, 3, 1, 1, 1) end)
	errors('style 4', function() nxtui.draw.hline(2, 1, 1, 4) end)
	errors('style 5', function() nxtui.draw.hline(2, 1, 1, 5) end)
	errors('style fraction', function() nxtui.draw.vline(2, 1, 1, 1.5) end)
	errors('style string', function() nxtui.draw.rect(4, 3, 1, 1, '1') end)

	eq('name light', nxtui.draw.rect(4, 3, 1, 1, 'light'), rect)
	local ascii = set(1, 1) .. '+-+' .. set(1, 2) .. '|' .. CSI .. '1C' .. '|' .. set(1, 3) .. '+-+'
	eq('ascii rect', nxtui.draw.rect(3, 3, 1, 1, 'ascii'), ascii)
	eq('ascii row', nxtui.draw.rect(3, 3, 1, 1, nxtui.borders.ascii), ascii)
	local hh = nxtui.borders.heavy_h
	eq('heavy_h line', nxtui.draw.hline(2, 1, 1, 'heavy_h'), set(1, 1) .. hh[5] .. hh[5])
	eq('heavy_h side', nxtui.draw.vline(1, 1, 1, 'heavy_h'), set(1, 1) .. hh[6])
	eq('rounded corner', nxtui.draw.rect(3, 3, 1, 1, 'rounded'):find(nxtui.borders.rounded[1], 1, true) ~= nil, true)
	local corners = nxtui.borders.corners_only
	local corner_box = set(1, 1) .. corners[1] .. '  ' .. corners[2]
		.. set(1, 2) .. corners[6] .. CSI .. '2C' .. corners[6]
		.. set(1, 3) .. corners[3] .. '  ' .. corners[4]
	eq('corners only', nxtui.draw.rect(4, 3, 1, 1, 'corners_only'), corner_box)

	local nstyles = 0
	for name, g in pairs(nxtui.borders) do
		nstyles = nstyles + 1
		local ok = #g == 11
		for i = 1, 11 do
			if type(g[i]) ~= 'string' then ok = false end
		end
		eq('border row ' .. name, ok, true)
	end
	eq('border count', nstyles, 63)

	nxtui.borders.custom_test = { 'A', 'B', 'C', 'D', 'e', 'f', 'g', 'h', 'i', 'j', 'k' }
	eq('added name', nxtui.draw.hline(1, 1, 1, 'custom_test'), set(1, 1) .. 'e')
	eq('added row', nxtui.draw.hline(1, 1, 1, nxtui.borders.custom_test), set(1, 1) .. 'e')
	nxtui.borders.custom_test = nil
	errors('removed name', function() nxtui.draw.hline(1, 1, 1, 'custom_test') end)

	local named = errmsg(function() nxtui.draw.rect(4, 3, 1, 1, 'nope') end)
	eq('unknown names itself', named:find("unknown border style 'nope'", 1, true) ~= nil, true)
end

-- panel render
do
	local prefix = nxterm.color('cyan bold')
	local box = nxtui.draw.rect(6, 3, 1, 1, 'light')
	local reset = nxterm.color('reset')
	local colored = nxtui.panel({
		visible = true, w = 6, h = 3,
		style = { border = 'light', bold = true, color = { border = 'cyan' } },
	})
	eq('render colored', colored:render(), prefix .. box .. reset)

	local titled_box = nxtui.draw.rect(10, 4, 2, 3, 'light')
	local titled = nxtui.panel({
		x = 2, y = 3, w = 10, h = 4, visible = true, title = 'Hi', style = { border = 'light' },
	})
	eq('render titled', titled:render(), titled_box .. nxterm.cursor.set(3, 3) .. ' Hi ')

	local bare = nxtui.panel({ visible = true, title = 'Solo', x = 4, y = 5, style = { border = 0 } })
	eq('render borderless', bare:render(), nxterm.cursor.set(4, 5) .. 'Solo')

	local trunc = nxtui.panel({ visible = true, w = 6, h = 3, title = 'Hello' })
	local got = trunc:render()
	eq('title truncated', got:find(' Hel', 1, true) ~= nil, true)
	eq('title not whole', got:find('Hello', 1, true), nil)

	local italic = nxtui.panel({
		visible = true, w = 4, h = 2, style = { border = 'light', italic = true },
	})
	eq('render italic', italic:render():find(nxterm.color('italic'), 1, true) == 1, true)

	local named = nxtui.panel({ visible = true, w = 4, h = 3, style = { border = 'double' } })
	eq('panel stores name', named:border(), 'double')
	eq('panel draws name', named:render():find('╔', 1, true) ~= nil, true)
	eq('panel stores row', named:border(nxtui.borders.ascii), named)
	eq('panel row is the row', named:border(), nxtui.borders.ascii)
	eq('panel draws row', named:render():find('+', 1, true) ~= nil, true)
	errors('panel bad name', function() nxtui.panel({ style = { border = 'nope' } }) end)
	errors('panel bad integer', function() nxtui.panel({ style = { border = 1 } }) end)
	errors('setter bad integer', function() named:border(2) end)
	errors('setter bad name', function() named:border('nope') end)
end

-- dump / print_table
do
	nxterm.strip = true
	local fn = function() end
	local s = nxtui.dump({ b = 1, a = 'x', ok = true, fn = fn })
	local ia = s:find("a = 'x'", 1, true)
	local ib = s:find('b = 1', 1, true)
	eq('dump string', ia ~= nil, true)
	eq('dump number', ib ~= nil, true)
	eq('dump order', ia ~= nil and ib ~= nil and ia < ib, true)
	eq('dump bool', s:find('ok = true', 1, true) ~= nil, true)
	eq('dump fn', s:find('fn = 0x', 1, true) ~= nil, true)
	eq('dump fn call', s:find('()', 1, true) ~= nil, true)
	eq('dump nested', nxtui.dump({ outer = { inner = 1 } }):find('inner = 1', 1, true) ~= nil, true)
	local cyc = {}
	cyc.self = cyc
	local cs = nxtui.dump(cyc)
	eq('dump cycle marker', cs:find('!self:origin!', 1, true) ~= nil, true)
	eq('dump cycle count', cs:find('c:1', 1, true) ~= nil, true)
	local deep = nxtui.dump({ secret = 1 }, { depth = 0 })
	eq('dump depth 0 hides key', deep:find('secret', 1, true), nil)
	eq('dump depth 0 dots', deep:find('{...}', 1, true) ~= nil, true)
	local mid = nxtui.dump({ child = { secret = 1 } }, { depth = 1 })
	eq('dump depth 1 hides nested', mid:find('secret', 1, true), nil)
	eq('dump depth 1 marker', mid:find('child = {...}', 1, true) ~= nil, true)
	eq('dump scalar string', nxtui.dump('hi'), 'hi')
	eq('dump scalar number', nxtui.dump(3), '3')
	eq('dump scalar false', nxtui.dump(false), 'false')
	eq('dump strip has no esc', s:find('\27'), nil)

	nxterm.strip = false
	local colored = nxtui.dump({ n = 1 })
	eq('dump number color', colored:find(CSI .. '38;5;2m1', 1, true) ~= nil, true)
	eq('dump ends reset', colored:sub(-4), CSI .. '0m')

	nxterm.strip = true
	local t = { a = 1 }
	local buf, flushed = {}, false
	local ow, of = io.write, io.flush
	io.write = function(chunk) buf[#buf + 1] = chunk end
	io.flush = function() flushed = true end
	nxtui.print_table(t)
	io.write, io.flush = ow, of
	eq('print_table writes dump', table.concat(buf), nxtui.dump(t) .. nxterm.color('reset') .. '\r\n')
	eq('print_table flushes', flushed, true)
	nxterm.strip = false
end

-- spinners
do
	local names = nxtui.spinners()
	eq('spinner count', #names, 116)
	eq('spinner first', names[1], 'dots')
	eq('spinner last', names[116], 'done')
	names[1] = 'nope'
	eq('spinner order copy', nxtui.spinners()[1], 'dots')
	local dots = nxtui.spinners('dots')
	eq('dots interval', dots.interval, 80)
	eq('dots length', #dots.frames, 10)
	eq('dots first', dots.frames[1], '⠋')
	eq('dots last', dots.frames[10], '⠏')

	local slash = false
	for _, fr in ipairs(nxtui.spinners('line').frames) do
		if fr == '\\' then slash = true end
	end
	eq('backslash frame', slash, true)

	local ideo = string.char(0xE3, 0x80, 0x80)
	eq('ideographic space', nxtui.spinners('fistBump').frames[1]:find(ideo, 1, true) ~= nil, true)

	local unknown = errmsg(function() nxtui.spinners('no-such-spinner-xyz') end)
	eq('unknown name', unknown:find("unknown spinner 'no-such-spinner-xyz'", 1, true) ~= nil, true)

	local s = nxtui.spinner({ name = 'dots', text = 'load', color = 'cyan' })
	eq('frame 1', s:frame(1), '⠋')
	eq('frame wrap', s:frame(11), '⠋')
	eq('frame 0 is last', s:frame(0), '⠏')
	eq('at 0', s:at(0), '⠋')
	eq('at 80', s:at(80), '⠙')
	eq('at 800', s:at(800), '⠋')
	local render = CSI .. '36m' .. '⠋ load' .. CSI .. '0m' .. CSI .. '0K'
	eq('render', s:render(1), render)
	eq('render current', s:render(), render)
	local placed = nxtui.spinner({ name = 'dots', text = 'load', color = 'cyan', x = 4, y = 2 })
	eq('render positioned', placed:render(1), nxterm.cursor.set(4, 2) .. render)
	eq('advance', s:advance(), CSI .. '36m' .. '⠙ load' .. CSI .. '0m' .. CSI .. '0K')

	local custom = nxtui.spinner({ frames = { 'a', 'b', 'c' }, interval = 10, text = 't' })
	eq('custom frame', custom:frame(2), 'b')
	eq('custom at', custom:at(20), 'c')
	eq('custom at wrap', custom:at(30), 'a')
	custom:advance()
	custom:advance()
	eq('custom advance wrap', custom:advance(), 'a t' .. CSI .. '0m' .. CSI .. '0K')

	nxterm.strip = true
	local stripped = nxtui.spinner({ name = 'dots', text = 'load', color = 'cyan' })
	eq('strip render', stripped:render(1), '⠋ load' .. CSI .. '0K')
	nxterm.strip = false

	errors('no frames', function() nxtui.spinner({ frames = {} }) end)
	errors('bad interval', function() nxtui.spinner({ frames = { 'a' }, interval = 0 }) end)
end

-- bars
do
	local function plain(name, p, frame, hold)
		local prev = nxterm.strip
		nxterm.strip = true
		local s = nxtui.bar({ name = name, width = 26, progress = p }):render(frame or 0, hold or 0)
		nxterm.strip = prev
		return s
	end
	local tail = ' ' .. CSI .. '0K'

	local names = nxtui.bars()
	eq('bar count', #names, 52)
	local groups = { bars = 0, tqdm = 0, zoo = 0, blood = 0 }
	local ordered = true
	for i, name in ipairs(names) do
		if i > 1 and names[i] < names[i - 1] then ordered = false end
		local info = nxtui.bars(name)
		if type(info.seconds) ~= 'number' or info.seconds <= 0 or not groups[info.group] then
			ordered = false
		else
			groups[info.group] = groups[info.group] + 1
		end
	end
	eq('bar names sorted', ordered, true)
	eq('bar group bars', groups.bars, 24)
	eq('bar group tqdm', groups.tqdm, 12)
	eq('bar group zoo', groups.zoo, 10)
	eq('bar group blood', groups.blood, 6)
	local unknown = errmsg(function() nxtui.bars('no-such-bar') end)
	eq('unknown bar', unknown:find("unknown bar 'no-such-bar'", 1, true) ~= nil, true)
	errors('bar bad name', function() nxtui.bar({ name = 'nope' }) end)

	local fresh = nxtui.bar()
	eq('default bar', fresh.name, 'classic')
	eq('default bar width', fresh.width, 26)
	eq('default bar progress', fresh.progress, 0)
	local zero = nxtui.bar({ progress = 0, width = 'wide' })
	eq('progress zero', zero.progress, 0)
	eq('width fallback', zero.width, 26)
	eq('width zero', nxtui.bar({ width = 0, progress = 1 }):render(), '')

	eq('classic 0', plain('classic', 0), '[' .. string.rep('-', 24) .. ']' .. tail)
	eq('classic half', plain('classic', 0.5), '[' .. string.rep('#', 12) .. string.rep('-', 12) .. ']' .. tail)
	eq('classic full', plain('classic', 1), '[' .. string.rep('#', 24) .. ']' .. tail)
	eq('hearts 0', plain('hearts', 0), string.rep('♡ ', 13) .. tail)
	eq('hearts half', plain('hearts', 0.5), string.rep('♥ ', 6) .. string.rep('♡ ', 7) .. tail)
	eq('hearts full', plain('hearts', 1), string.rep('♥ ', 13) .. tail)
	eq('eighths 0', plain('eighths', 0), string.rep(' ', 26) .. tail)
	eq('eighths half', plain('eighths', 0.5), string.rep('█', 13) .. string.rep(' ', 13) .. tail)
	eq('eighths full', plain('eighths', 1), string.rep('█', 26) .. tail)
	eq('smooth full', plain('smooth', 1), string.rep('█', 26) .. tail)
	eq('decode frame', plain('decode', 0.4, 7), 'worth ever!?=+#/>%<<=*++?=' .. tail)
	eq('water moves', plain('water', 0.5, 0) ~= plain('water', 0.5, 10), true)

	nxterm.strip = false
	local dimmed = nxtui.bar({ name = 'hearts', progress = 0, width = 26 }):render()
	eq('hearts dim', dimmed:find(CSI .. '2m', 1, true) ~= nil, true)
	local red = nxtui.bar({ name = 'pulse', progress = 1, width = 26 }):render()
	eq('pulse red', red:find(CSI .. '31m', 1, true) ~= nil, true)
	nxterm.strip = true
	eq('hearts strip', plain('hearts', 0):find(CSI .. '2m', 1, true), nil)
	eq('pulse strip', plain('pulse', 1):find(CSI .. '31m', 1, true), nil)
	eq('hearts glyphs stay', plain('hearts', 1):find('♥', 1, true) ~= nil, true)
	nxterm.strip = false

	local placed = nxtui.bar({ name = 'classic', progress = 0, x = 3, y = 4 })
	eq('bar cursor', placed:render():sub(1, #set(3, 4)), set(3, 4))
	local p0, h0 = fresh:cycle(0)
	eq('cycle start', p0, math.min(1, 0.30 / 0.86))
	eq('cycle start hold', h0, 0)
	local p1, h1 = fresh:cycle(7.2)
	eq('cycle full', p1, 1)
	eq('cycle hold', math.abs(h1 - (0.04 / 0.14)) < 1e-12, true)

	local smoke = true
	nxterm.strip = true
	for _, name in ipairs(names) do
		local b = nxtui.bar({ name = name, width = 26 })
		for _, p in ipairs({ 0, 0.5, 1 }) do
			b.progress = p
			if type(b:render(7, 0.4)) ~= 'string' then smoke = false end
		end
	end
	nxterm.strip = false
	eq('every bar renders', smoke, true)
end

-- charts. Goldens are cli-kit charts.js with color off (Ben Gordon, MIT).
do
local gold = {
	['line'] = [===[
           ⡠⠒⠑⠢⢄
        ⢀⠤⠋     ⠉⠒⠤⡀                  ⣀⡠
     ⢀⡠⠊⠁          ⠈⠑⠢⣀         ⢀⣀⠤⠔⠊⠉
  ⢀⡠⠒⠁                 ⠉⠒⢄⡀⣀⡠⠴⠒⠉⠁
⡠⠔⠁                       ⠈]===],
	['line-wh'] = [===[
   ⡠⠢⢄     ⢀
⢀⠔⠉   ⠓⢄⠤⠒⠊⠁
⠁]===],
	['line-one'] = [===[


⡀]===],
	['line-flat'] = [===[


⣀⣀⣀⣀⣀⣀⣀⣀]===],
	['line-low0'] = [===[

⠤⠤⠤⠤⠤⠤⠤⠤
]===],
	['cols'] = [===[
   █   ▁
   █   █
 ▃ █ ▆ █
 █ █ █ █]===],
	['cols-neg'] = [===[
   ▁ █
   █ █
 ▁ █ █]===],
	['candles-down'] = [===[
 │
 ░
 ░

]===],
	['heat'] = [===[
·░▒▒
▒██░
·░▒█
█▒░·
▒▒▒▒]===],
	['bars'] = [===[
mon ████████
tue ████████████▋
wed ████
thu ████████████████
fri]===],
	['bars-long'] = [===[
wednes █▉
thu    █████]===],
	['ring0'] = [===[
  ⣠⠖⠚⠉⠓⠲⣄
 ⡞⠁     ⠈⢳
⢸⡁       ⢈⡇
 ⢧⡀     ⢀⡼
  ⠙⠦⢤⣀⡤⠴⠋]===],
	['ring'] = [===[
  ⣠⠖⠚⢹⣿⣶⣤⡀
 ⡞⠁   ⠈⠙⣿⣷⡀
⢸⡁      ⢸⣿⡇
 ⢧⣴⣄⡀ ⢀⣠⣿⡿⠁
 ⠈⠛⠿⣿⣿⣿⠿⠛⠁]===],
	['ring1'] = [===[
 ⢀⣴⣶⣿⣶⣦⡀
⢀⣿⡏   ⢹⣿⡀
⠈⣿⣇   ⣸⣿⠁
 ⠈⠻⠿⣿⠿⠟⠁]===],
	['demo-0'] = [===[
line           $186   columns          34
                         ▂
⣠⠒⠒⠢⢄   ⢀⣀               █ ▅ ▄ ▆
     ⠉⠉⠉⠁ ⠑⢦      ⡰    ▄ █ █ █ █
            ⠱⡀   ⡜⠁    █ █ █ █ █ ▇   ▃ ▇
             ⠈⠢⠤⠊      █ █ █ █ █ █ ▃ █ █

candles        98.1   heat            145
 │ │ │ │ █ █ ░        ▒██████▒░░····░░░░▒
 █ ░ ░ █ █ │ ░ ░      ▒▒▒▒▒▒▒▒░▒▒▒▒████▒▒
 █   │ │     │ ░ █    ▒░░······░░▒█████▒▒
               │ │    █▒░░····░░░░▒░░░░·░
                      ▒░░░▒▒▒████▒▒░░····

bars            45h   ring            65%
mon ██████▌                 ⣠⠖⠚⢹⣿⣶⣤⡀
tue ███████████▏           ⡞⠁   ⠈⠙⣿⣷⡀
wed ██████▉               ⢸⡁      ⢸⣿⡇
thu ████▎                  ⢧⣴⣄⡀ ⢀⣠⣿⡿⠁
fri ████▉                  ⠈⠛⠿⣿⣿⣿⠿⠛⠁]===],
}
	local prev = nxterm.strip
	nxterm.strip = true

	local function plain(name, data, opt)
		opt = opt or {}
		opt.name = name
		opt.data = data
		return nxtui.chart(opt):render()
	end

	local function split_lines(text)
		local lines, start, n = {}, 1, #text
		while true do
			local nl = text:find('\n', start, true)
			if not nl then
				lines[#lines + 1] = text:sub(start)
				break
			end
			lines[#lines + 1] = text:sub(start, nl - 1)
			start = nl + 1
		end
		return lines
	end

	local function strip_sgr(s)
		return (s:gsub('\27%[[0-9;]*m', ''))
	end

	local names = nxtui.charts()
	eq('chart count', #names, 6)
	eq('chart order', table.concat(names, ','), 'line,columns,candles,heat,bars,ring')
	names[1] = 'nope'
	eq('chart order copy', nxtui.charts()[1], 'line')
	local unknown = errmsg(function() nxtui.chart({ name = 'no-such-chart' }) end)
	eq('unknown chart', unknown:find("unknown chart 'no-such-chart'", 1, true) ~= nil, true)

	local fresh = nxtui.chart()
	eq('default chart', fresh.name, 'line')
	eq('default chart width', fresh.width, 40)
	eq('default chart height', fresh.height, 5)
	eq('default chart low', fresh.low, nil)
	local zero = nxtui.chart({ low = 0, high = 0, width = 'wide', height = 'tall', data = { 1, 2 } })
	eq('chart low zero', zero.low, 0)
	eq('chart high zero', zero.high, 0)
	eq('chart width fallback', zero.width, 40)
	eq('chart height fallback', zero.height, 5)
	eq('chart high zero renders', type(zero:render()), 'string')

	eq('chart empty line', plain('line', {}), '')
	eq('chart empty nil', plain('line', nil), '')
	eq('chart empty bars', plain('bars', {}), '')
	eq('chart ring nil', plain('ring', nil), gold['ring0'])

	eq('chart line', plain('line', { 3, 9, 4, 7 }), gold['line'])
	eq('chart line wh', plain('line', { 3, 9, 4, 7 }, { width = 12, height = 3, low = 0, high = 10 }), gold['line-wh'])
	eq('chart line one', plain('line', { 4 }, { width = 6, height = 3 }), gold['line-one'])
	eq('chart line flat', plain('line', { 5, 5, 5 }, { width = 8, height = 3 }), gold['line-flat'])
	eq('chart line low', plain('line', { 5, 5, 5 }, { width = 8, height = 3, low = 0, high = 10 }), gold['line-low0'])
	eq('chart columns', plain('columns', { 3, 9, 4, 7 }, { width = 20, height = 4 }), gold['cols'])
	eq('chart columns negative', plain('columns', { -2, 5, 8 }, { width = 10, height = 3 }), gold['cols-neg'])
	local candles = { { 10, 14, 9, 12 }, { 12, 13, 8, 9 }, { 9, 11, 7, 10 }, { 10, 15, 8, 14 }, { 14, 16, 11, 12 }, { 12, 13, 9, 11 } }
	eq('chart candle down', plain('candles', { { 12, 14, 8, 9 } }, { width = 4, height = 5, low = 0, high = 16 }), gold['candles-down'])
	local heat = { { 1, 2, 3, 4 }, { 4, 5, 6, 2 }, { 0, 2, 4, 6 }, { 6, 4, 2, 0 }, { 3, 3, 3, 3 } }
	eq('chart heat', plain('heat', heat, { width = 10, height = 9, low = 0, high = 6 }), gold['heat'])
	eq('heat ignores height', plain('heat', heat, { width = 10, height = 1, low = 0, high = 6 }), gold['heat'])
	local series = { { 'mon', 6 }, { 'tue', 9.5 }, { 'wed', 3 }, { 'thu', 12 }, { 'fri', 0 } }
	eq('chart hbars', plain('bars', series, { width = 20, height = 9 }), gold['bars'])
	eq('hbars ignore height', plain('bars', series, { width = 20, height = 1 }), gold['bars'])
	eq('chart hbars long', plain('bars', { { 'wednesday', 3 }, { 'thu', 8 } }, { width = 12 }), gold['bars-long'])
	eq('chart hbars points', plain('bars', { { '█abc', 3 }, { 'x', 1 } }, { width = 8, low = 0, high = 4 }), '█abc ██▎\nx    ▊')
	eq('chart ring 0', plain('ring', 0, { width = 40, height = 5 }), gold['ring0'])
	eq('chart ring', plain('ring', 0.65, { width = 3, height = 5 }), gold['ring'])
	eq('ring ignores width', plain('ring', 0.65, { width = 80, height = 5 }), gold['ring'])
	eq('chart ring full', plain('ring', 1, { width = 9, height = 4 }), gold['ring1'])
	eq('chart width floor',
		plain('heat', { { 1, 2, 3, 4, 5 } }, { width = 4.9, low = 0, high = 5 }),
		plain('heat', { { 1, 2, 3, 4, 5 } }, { width = 4, low = 0, high = 5 }))
	local at_one = plain('columns', { 3 }, { width = 0, height = 1 })
	eq('chart width at least one', at_one, plain('columns', { 3 }, { width = 1, height = 1 }))
	eq('chart width zero draws', at_one ~= '', true)

	local body = plain('line', { 1, 2 }, { width = 4, height = 2 })
	local parts = {}
	for i, line in ipairs(split_lines(body)) do
		parts[i] = set(5, 5 + i) .. line .. CSI .. '0K'
	end
	local placed = nxtui.chart({ name = 'line', data = { 1, 2 }, width = 4, height = 2, x = 5, y = 6 })
	eq('chart cursor', placed:render(), table.concat(parts))
	eq('chart cursor has no newline', placed:render():find('\n', 1, true), nil)
	eq('chart one coordinate',
		nxtui.chart({ name = 'columns', data = { 1 }, width = 1, height = 1, x = 2 }):render(),
		plain('columns', { 1 }, { width = 1, height = 1 }))

	local moving = nxtui.chart({ name = 'columns', data = { 1, 2 }, width = 4, height = 2 })
	local before = moving:render()
	moving.data = { 8, 1 }
	eq('chart data updates', moving:render() == before, false)

	eq('demo 0', nxtui.chart_demo(0), gold['demo-0'])
	eq('demo default', nxtui.chart_demo(), gold['demo-0'])
	eq('demo moves', nxtui.chart_demo(1.5) == gold['demo-0'], false)
	local _, newlines = gold['demo-0']:gsub('\n', '')
	eq('demo lines', newlines, 19)
	eq('chart strip has no esc', plain('line', { 3, 9, 4, 7 }):find('\27', 1, true), nil)
	eq('demo strip has no esc', nxtui.chart_demo(0):find('\27', 1, true), nil)

	nxterm.strip = false
	local wick = nxtui.chart({
		name = 'candles', data = { { 12, 14, 8, 9 } }, width = 4, height = 5, low = 0, high = 16,
	}):render()
	eq('candle dim', wick:find(CSI .. '2m', 1, true) ~= nil, true)
	eq('candle wick glyph', wick:find('│', 1, true) ~= nil, true)
	eq('candle dim glyphs', strip_sgr(wick), gold['candles-down'])
	local label = nxtui.chart({ name = 'bars', data = { { 'mon', 0 } }, width = 10, low = 0, high = 1 }):render()
	eq('hbar label dim', label:find(CSI .. '2mmon ', 1, true) ~= nil, true)
	eq('demo title dim', nxtui.chart_demo(0):find(CSI .. '2mline' .. CSI .. '0m', 1, true) ~= nil, true)
	nxterm.strip = true
	eq('hbar label strips', plain('bars', { { 'mon', 0 } }, { width = 10, low = 0, high = 1 }), 'mon')

	local samples = {
		line = { 3, 9, 4, 7 },
		columns = { 3, 9, 4, 7 },
		candles = candles,
		heat = heat,
		bars = series,
		ring = 0.65,
	}
	local smoke = true
	for _, name in ipairs(nxtui.charts()) do
		if type(plain(name, samples[name], { width = 12, height = 4 })) ~= 'string' then smoke = false end
	end
	eq('every chart renders', smoke, true)
	nxterm.strip = prev
end

-- Text effects. Pictures are effect() and textRows() from cli-kit print.js.
do
	local prev = nxterm.strip
	nxterm.strip = true

	local gold = {
		['typewriter-0'] = [===[
█]===],
		['typewriter-0.4'] = [===[
hel█]===],
		['flip-0'] = [===[
zvbzb, gwyri]===],
		['flip-0.4'] = [===[
fbhfh, mcexo]===],
		['decode-0'] = [===[
#$*>+/ ?&&#>]===],
		['decode-0.4'] = [===[
he!&/+ =+!&=]===],
		['slide-0'] = [===[
··············hello, world]===],
		['slide-0.4'] = [===[
··hello, world]===],
		['unfold-0'] = [===[
     []]===],
		['unfold-0.4'] = [===[
  [lo, wo]]===],
		['squeeze-0'] = [===[
h e l l o ,   w o r l d]===],
		['squeeze-0.4'] = [===[
h el l o,   w or l d]===],
		['wave-0'] = [===[
hello, world]===],
		['wave-0.4'] = [===[
heLLO, world]===],
		['fade-0'] = '',
		['fade-0.4'] = [===[
hello,]===],
		['highlight-0'] = '',
		['highlight-0.4'] = [===[
hello, wo]===],
		['shuffle-0'] = [===[
wdhlrl elo,o]===],
		['shuffle-0.4'] = [===[
hewlrl dlo,o]===],
		['glitch-0'] = [===[
he*!>, worl!]===],
		['glitch-0.4'] = [===[
!#llo/ $#rl>]===],
		['rain-0'] = '',
		['rain-0.4'] = [===[
 .  __ . ·..]===],
		['typewriter-1.2'] = [===[
hello, wor█]===],
		['typewriter-1.5'] = [===[
hello, world]===],
		['highlight-c'] = [===[
[7mhello, wo[27m]===],
		['glitch-c'] = [===[
he[38;5;80m$[39mlo, world]===],
		['decode-t0'] = [===[
h$*>+/ ?&&#>]===],
		['decode-t7'] = [===[
h$*/#% $!<!?]===],
		['rows-0'] = [===[
typewriter   hello, █
flip         hdjik, ofhaq
decode       hello, ?&&#>
slide        ······hello, world
unfold         [lo, wo]
squeeze      h e l l o ,   w o r l d
wave         hello, wORLd
fade         hello, wo
highlight    hello, world
shuffle      hewlrl dlo,o
glitch       he*!>, worl!
rain         ·e.·o, w _ld]===],
		['rows-40'] = [===[
typewriter   hello, world█
flip         hello, world
decode       hello, world
slide        hello, world
unfold       hello, world
squeeze      hello, world
wave         hello, WOrld
fade         hello, world
highlight    hello, world
shuffle      hello, world
glitch       hello, world
rain         hello, world]===],
		['rows-c-0'] = [===[
[38;5;244mtypewriter   [39mhello, █
[38;5;244mflip         [39mh[38;5;245mdjik,[39m [38;5;245mofhaq[39m
[38;5;244mdecode       [39mhello, [38;5;243m?&&#>[39m
[38;5;244mslide        [39m[38;5;238m······[39mhello, world
[38;5;244munfold       [39m  [38;5;244m[[39mlo, wo[38;5;244m][39m
[38;5;244msqueeze      [39mh e l l o ,   w o r l d
[38;5;244mwave         [39m[38;5;247mhello, w[39mORL[38;5;247md[39m
[38;5;244mfade         [39mhel[38;5;249ml[39m[38;5;245mo,[39m[38;5;240m w[39m[38;5;236mo[39m
[38;5;244mhighlight    [39mhello[7m, world[27m
[38;5;244mshuffle      [39mhe[38;5;245mwlrl[39m [38;5;245mdlo,o[39m
[38;5;244mglitch       [39mhe[38;5;80m*![39m[38;5;203m>[39m, worl[38;5;80m![39m
[38;5;244mrain         [39m[38;5;247m·[39me[38;5;247m.·[39mo, w [38;5;247m_[39mld]===],
	}

	local function line(name, text, at, tick)
		return nxtui.print({ name = name, text = text }):render(at, tick)
	end

	local names = nxtui.prints()
	eq('print count', #names, 12)
	eq('print order', table.concat(names, ','), 'typewriter,flip,decode,slide,unfold,squeeze,wave,fade,highlight,shuffle,glitch,rain')
	names[1] = 'nope'
	eq('print order copy', nxtui.prints()[1], 'typewriter')
	local unknown = errmsg(function() nxtui.print({ name = 'no-such-print' }) end)
	eq('unknown print', unknown:find("unknown print 'no-such-print'", 1, true) ~= nil, true)

	local fresh = nxtui.print()
	eq('default print name', fresh.name, 'typewriter')
	eq('default print text', fresh.text, 'hello, world')
	eq('empty print text', nxtui.print({ text = '' }).text, '')
	eq('nil print opt', nxtui.print(nil).name, 'typewriter')

	local hello = 'h\195\169llo'
	eq('seconds typewriter', fresh:seconds(), 12 * 0.125)
	eq('seconds flip', nxtui.print({ name = 'flip' }):seconds(), 0.5 + 12 * 0.08)
	eq('seconds decode', nxtui.print({ name = 'decode' }):seconds(), 0.3 + 12 * 0.1)
	eq('seconds slide', nxtui.print({ name = 'slide' }):seconds(), 0.9)
	eq('seconds unfold', nxtui.print({ name = 'unfold' }):seconds(), 0.9)
	eq('seconds squeeze', nxtui.print({ name = 'squeeze' }):seconds(), 1.1)
	eq('seconds wave', nxtui.print({ name = 'wave' }):seconds(), 1.5)
	eq('seconds fade', nxtui.print({ name = 'fade' }):seconds(), 0.6 + 12 * 0.07)
	eq('seconds highlight', nxtui.print({ name = 'highlight' }):seconds(), 1.25)
	eq('seconds shuffle', nxtui.print({ name = 'shuffle' }):seconds(), 0.25 + 12 * 0.08)
	eq('seconds glitch', nxtui.print({ name = 'glitch' }):seconds(), 1.3)
	eq('seconds rain', nxtui.print({ name = 'rain' }):seconds(), 1.25)
	eq('seconds empty', nxtui.print({ name = 'typewriter', text = '' }):seconds(), 0)
	eq('seconds code points', nxtui.print({ name = 'typewriter', text = hello }):seconds(), 5 * 0.125)
	eq('unicode render', type(nxtui.print({ name = 'wave', text = hello }):render(0.2)), 'string')

	eq('newline kept', nxtui.print({ name = 'fade', text = 'a\nb' }):render(10), 'a\nb')
	eq('newline length', nxtui.print({ name = 'typewriter', text = 'a\nb' }):seconds(), 3 * 0.125)
	eq('finished spaces', nxtui.print({ name = 'slide', text = 'hi  ' }):render(5), 'hi  ')

	local moving = nxtui.print({ name = 'slide', text = 'ab' })
	eq('text before', moving:render(5), 'ab')
	moving.text = 'xyz'
	eq('text after', moving:render(5), 'xyz')

	local done = true
	for _, name in ipairs(nxtui.prints()) do
		local w = nxtui.print({ name = name, text = 'hello, world' })
		if w:render(5) ~= 'hello, world' then done = false end
		if type(w:render(0)) ~= 'string' then done = false end
		if type(w:seconds()) ~= 'number' then done = false end
	end
	eq('every print finishes', done, true)

	for _, name in ipairs(nxtui.prints()) do
		for _, at in ipairs({ 0, 0.4 }) do
			local key = name .. '-' .. (at == 0 and '0' or '0.4')
			eq('print ' .. key, line(name, 'hello, world', at), gold[key])
		end
	end
	eq('print typewriter-1.2', line('typewriter', 'hello, world', 1.2), gold['typewriter-1.2'])
	eq('print typewriter-1.5', line('typewriter', 'hello, world', 1.5), gold['typewriter-1.5'])
	eq('print typewriter done', gold['typewriter-1.5'], 'hello, world')
	eq('at default', nxtui.print({ name = 'typewriter' }):render(), gold['typewriter-0'])
	eq('at fallback', nxtui.print({ name = 'typewriter', text = 'hello, world' }):render('nope'), gold['typewriter-0'])
	eq('tick default', line('decode', 'hello, world', 0.4), line('decode', 'hello, world', 0.4, math.floor(0.4 * 30 + 1e-6)))
	eq('tick zero distinct', line('decode', 'hello, world', 0.35, 0) == line('decode', 'hello, world', 0.35), false)
	eq('decode tick 0', line('decode', 'hello, world', 0.35, 0), gold['decode-t0'])
	eq('decode tick 7', line('decode', 'hello, world', 0.35, 7), gold['decode-t7'])
	eq('typewriter blink on', line('typewriter', 'ab', 0.2, 0), 'ab' .. gold['typewriter-0'])
	eq('typewriter blink off', line('typewriter', 'ab', 0.2, 16), 'ab')
	eq('flip strip has no esc', line('flip', 'hello, world', 0):find('\27', 1, true), nil)

	eq('print finished plain', nxtui.print({ name = 'typewriter', text = 'hi' }):render(10), 'hi')
	eq('print cursor', nxtui.print({ name = 'typewriter', text = 'hi', x = 4, y = 6 }):render(10), set(4, 6) .. 'hi' .. CSI .. '0K')
	eq('print one x', nxtui.print({ name = 'typewriter', text = 'hi', x = 4 }):render(10), 'hi')
	eq('print one y', nxtui.print({ name = 'typewriter', text = 'hi', y = 6 }):render(10), 'hi')

	eq('demo 0', nxtui.print_demo(0), gold['rows-0'])
	eq('demo default frame', nxtui.print_demo(), gold['rows-0'])
	eq('demo 40', nxtui.print_demo(40), gold['rows-40'])
	eq('demo moves', nxtui.print_demo(40) == gold['rows-0'], false)
	local _, newlines = gold['rows-0']:gsub('\n', '')
	eq('demo lines', newlines, 11)
	local picture = nxtui.print_demo(0)
	local seen = true
	for _, name in ipairs(nxtui.prints()) do
		if not picture:find(name, 1, true) then seen = false end
	end
	eq('demo names', seen, true)
	local empty_demo = nxtui.print_demo(0, '')
	eq('demo empty differs', empty_demo == nxtui.print_demo(0), false)
	local _, empty_lines = empty_demo:gsub('\n', '')
	eq('demo empty lines', empty_lines, 11)
	local empty_names = true
	for _, name in ipairs(nxtui.prints()) do
		if not empty_demo:find(name, 1, true) then empty_names = false end
	end
	eq('demo empty names', empty_names, true)
	eq('empty typewriter finished', nxtui.print({ name = 'typewriter', text = '' }):render(0), '')
	eq('demo strip has no esc', nxtui.print_demo(0):find('\27', 1, true), nil)

	nxterm.strip = false
	eq('finished spaces in color', nxtui.print({ name = 'slide', text = 'hi  ' }):render(5), 'hi  ')
	eq('highlight color', line('highlight', 'hello, world', 0.4), gold['highlight-c'])
	eq('highlight inverse on', gold['highlight-c']:find(CSI .. '7m', 1, true) ~= nil, true)
	eq('highlight inverse off', gold['highlight-c']:find(CSI .. '27m', 1, true) ~= nil, true)
	eq('glitch color', line('glitch', 'hello, world', 0.2), gold['glitch-c'])
	local glitch = gold['glitch-c']
	eq('glitch palette', (glitch:find('38;5;203', 1, true) or glitch:find('38;5;80', 1, true)) ~= nil, true)
	eq('rows color', nxtui.print_demo(0), gold['rows-c-0'])
	eq('rows label color', gold['rows-c-0']:find(CSI .. '38;5;244m', 1, true) ~= nil, true)
	nxterm.strip = prev
end

print(('%s: %d passed, %d failed'):format(_VERSION .. (jit and (' / ' .. jit.version) or ''), passed, failed))
os.exit(failed == 0 and 0 or 1)
