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
local function same(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) ~= 'table' then return a == b end
	local n = 0
	for k, v in pairs(a) do
		n = n + 1
		if not same(v, b[k]) then return false end
	end
	local m = 0
	for _ in pairs(b) do m = m + 1 end
	return n == m
end

local function write_tmp(text)
	local name = os.tmpname()
	local f = assert(io.open(name, 'w'))
	f:write(text)
	f:close()
	return name
end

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

-- spinners.json
do
	local json_path = dir .. '/spinners.json'
	local loaded = nxtui.load_spinners(json_path)
	local n = 0
	for _ in pairs(loaded) do n = n + 1 end
	eq('spinner count', n, 116)
	eq('dots interval', loaded.dots.interval, 80)
	eq('dots length', #loaded.dots.frames, 10)
	eq('dots first', loaded.dots.frames[1], '⠋')
	eq('dots last', loaded.dots.frames[10], '⠏')

	local slash = false
	for _, fr in ipairs(loaded.line.frames) do
		if fr == '\\' then slash = true end
	end
	eq('backslash frame', slash, true)

	local ideo = string.char(0xE3, 0x80, 0x80)
	eq('ideographic space', loaded.fistBump.frames[1]:find(ideo, 1, true) ~= nil, true)

	eq('default load matches file', same(nxtui.load_spinners(), loaded), true)

	local embedded = require('nxterm_spinners')
	eq('embedded is string', type(embedded), 'string')
	local tmp = write_tmp(embedded)
	local from_embedded = nxtui.load_spinners(tmp)
	os.remove(tmp)
	eq('embedded matches file', same(from_embedded, loaded), true)

	eq('spinners dots', same(nxtui.spinners('dots'), loaded.dots), true)
	local unknown = errmsg(function() nxtui.spinners('no-such-spinner-xyz') end)
	eq('unknown name', unknown:find("unknown spinner 'no-such-spinner-xyz'", 1, true) ~= nil, true)

	local bad = write_tmp('{"dots":{"interval":"fast","frames":["a"]}}')
	local bad_err = errmsg(function() nxtui.load_spinners(bad) end)
	os.remove(bad)
	eq('bad interval names spinner', bad_err:find("spinner 'dots'", 1, true) ~= nil, true)

	local missing = errmsg(function() nxtui.load_spinners(dir .. '/no-such-spinners.json') end)
	eq('missing file', missing:find('cannot read spinners', 1, true) ~= nil, true)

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

print(('%s: %d passed, %d failed'):format(_VERSION .. (jit and (' / ' .. jit.version) or ''), passed, failed))
os.exit(failed == 0 and 0 or 1)
