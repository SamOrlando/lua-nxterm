-- Progress bars for nxtui.
-- Copyright (c) 2026 Ben Gordon (Benji, @benjix). MIT license.
-- Ported from https://github.com/benjilx/cli-kit/blob/main/bars.js
-- The ink group is original to lua-nxterm.
-- Each drawer is function(p, w, f, h) and returns pieces { text, tone }.
-- tone 1 is plain, 0 is dim, and a color name is that color.
-- p is 0..1, w is a width in code points, f is a tick, h is 0..1 after full.

local floor, ceil = math.floor, math.ceil
local min, max = math.min, math.max
local sin, pi = math.sin, math.pi
local byte, sub, rep, concat = string.byte, string.sub, string.rep, table.concat

local function chars(s)
	local out, i, n = {}, 1, #s
	while i <= n do
		local b = byte(s, i)
		local len = 1
		if b >= 0xF0 then len = 4
		elseif b >= 0xE0 then len = 3
		elseif b >= 0xC0 then len = 2 end
		if i + len - 1 > n then break end
		out[#out + 1] = sub(s, i, i + len - 1)
		i = i + len
	end
	return out
end

local function nchars(s)
	local n, i, len = 0, 1, #s
	while i <= len do
		local b = byte(s, i)
		local w = 1
		if b >= 0xF0 then w = 4
		elseif b >= 0xE0 then w = 3
		elseif b >= 0xC0 then w = 2 end
		i = i + w
		n = n + 1
	end
	return n
end

-- JS String.slice, indexes in code points. `finish` nil means the end.
local function csub(s, start, finish)
	local cs = chars(s)
	local n = #cs
	if start < 0 then start = n + start end
	if start < 0 then start = 0 end
	if finish == nil then finish = n
	elseif finish < 0 then finish = n + finish end
	if finish > n then finish = n end
	if start >= finish then return '' end
	local buf = {}
	for i = start + 1, finish do buf[#buf + 1] = cs[i] end
	return concat(buf)
end

local function ch_at(s, i)
	if i < 0 then return '' end
	return csub(s, i, i + 1)
end

local function crep(s, n)
	n = floor(n)
	if n <= 0 or s == '' then return '' end
	return rep(s, n)
end

local function pad_end(s, w, ch)
	ch = ch or ' '
	local n = nchars(s)
	if n >= w then return s end
	return s .. crep(ch, w - n)
end

local function round(x)
	if x >= 0 then return floor(x + 0.5) end
	return ceil(x - 0.5)
end

local function shr(n, k)
	return floor(n / 2 ^ k)
end

local function hash(a, b)
	b = b or 0
	local s = sin(a * 127.1 + b * 311.7) * 43758.5453
	return s - floor(s)
end

local function join(cells)
	local out = {}
	for i = 1, #cells do
		local ch, tone = cells[i][1], cells[i][2]
		local last = out[#out]
		if last and last[2] == tone then last[1] = last[1] .. ch
		else out[#out + 1] = { ch, tone } end
	end
	return out
end

local EIGHTHS = ' ▏▎▍▌▋▊▉'
local BLOCKS = '▁▂▃▄▅▆▇█'
local PARTS = '▏▎▍▌▋▊▉'

local function part(v)
	local full = floor(v + 1e-9)
	local rest = floor((v - full) * 8 + 1e-9)
	local s = crep('█', full)
	if rest ~= 0 then s = s .. ch_at(PARTS, rest - 1) end
	return pad_end(s, 4)
end

local function tq(set, p, w)
	local cs = chars(set)
	local ns = #cs - 1
	local v = floor(p * w * ns)
	local full = floor(v / ns)
	local partial = ''
	local part_i = v % ns
	if part_i ~= 0 then partial = cs[part_i + 1] end
	if full < w then
		local tail = w - full - (part_i ~= 0 and 1 or 0)
		return { { crep(cs[ns + 1], full) .. partial, 1 }, { crep(cs[1], tail), 0 } }
	end
	return { { crep(cs[ns + 1], w), 1 } }
end

local draw = {}

function draw.smooth(p, w)
	local n = round(p * w * 8)
	local full = shr(n, 3)
	local part_i = n % 8
	local head = crep('█', full)
	if part_i ~= 0 then head = head .. ch_at(EIGHTHS, part_i) end
	local tail = w - full - (part_i ~= 0 and 1 or 0)
	return { { head, 1 }, { crep('·', tail), 0 } }
end

function draw.fade(p, w)
	local x = p * (w + 3)
	local buf, n = {}, 0
	for i = 0, w - 1 do
		local d = x - i
		local ch
		if d >= 4 or p >= 1 then ch = '█'
		elseif d >= 3 then ch = '▓'
		elseif d >= 2 then ch = '▒'
		elseif d >= 1 then ch = '░'
		else break end
		buf[#buf + 1] = ch
		n = n + 1
	end
	return { { concat(buf), 1 }, { crep('·', w - n), 0 } }
end

function draw.water(p, w, f)
	local a = 1.7 * min(1, p * 5) * min(1, (1 - p) * 4)
	local buf = {}
	for i = 0, w - 1 do
		local v = p * 7 + 1
			+ a * sin(i * 0.62 - f * pi * 2 / 40)
			+ a * 0.5 * sin(i * 0.29 + f * pi * 2 / 60)
		local idx = max(0, min(7, round(v) - 1))
		buf[#buf + 1] = ch_at(BLOCKS, idx)
	end
	return { { concat(buf), 1 } }
end

function draw.bricks(p, w)
	local n = floor(w / 2)
	local q = p * n
	local k = min(n, floor(q))
	local r = q - k
	local from = 2 * n - 2
	local at = round(from + (2 * k - from) * (min(1, r * 1.25) ^ 2))
	local body = crep('█▌', k)
	if k < n then body = body .. crep(' ', at - 2 * k) .. '█▌' end
	return { { pad_end(csub(body, 0, w), w), 1 } }
end

function draw.snake(p, w, f)
	local x = min(w - 1, floor(p * w))
	local buf = {}
	local flip = floor(f / 9)
	for i = 0, x - 1 do
		buf[#buf + 1] = (i + flip) % 2 ~= 0 and '~' or '-'
	end
	local food = {}
	for i = x + 1, w - 1 do
		food[#food + 1] = i % 3 == 2 and '•' or ' '
	end
	return { { concat(buf) .. '@', 1 }, { concat(food), 0 } }
end

function draw.train(p, w, f)
	local x = round(p * w)
	local car = floor(f / 9) % 2 ~= 0 and '[oo]-' or '[••]-'
	local t = crep(car, 12) .. '[##>'
	return { { csub(t, nchars(t) - x), 1 }, { crep('─', w - x), 0 } }
end

function draw.domino(p, w)
	local x = floor(p * (w + 2))
	local d = max(0, x - 2)
	local len = min(w, x) - d
	return { { crep('▁', d) .. crep('/', len), 1 }, { crep('|', w - d - len), 0 } }
end

function draw.zip(p, w)
	local x = floor(p * w)
	local head = crep('╪', x)
	if x < w then head = head .. '◆' end
	return { { head, 1 }, { crep(':', w - x - 1), 0 } }
end

function draw.mow(p, w, f)
	local body = csub('\\o=o', max(0, 4 - floor(p * w)))
	local x = floor(p * w)
	local n = x - nchars(body)
	local lead = crep('.', max(0, n - 1))
	if n > 0 then
		lead = lead .. ((p < 1 and shr(f, 2) % 2 ~= 0) and "'" or '.')
	end
	lead = lead .. (p >= 1 and '....' or body)
	return { { lead, 1 }, { crep('"', w - x), 0 } }
end

function draw.lights(p, w, f, h)
	local out = {}
	local n = floor(w / 2)
	local on = floor(p * n + 1e-9)
	for i = 0, n - 1 do
		out[#out + 1] = { '─', 0 }
		local tw = h > 0 and (i + shr(f, 2)) % 3 == 0
		if i < on then out[#out + 1] = { tw and '○' or '●', 1 }
		else out[#out + 1] = { '○', 0 } end
	end
	if w % 2 ~= 0 then out[#out + 1] = { ' ', 0 } end
	return out
end

function draw.fuse(p, w, f, h)
	if p >= 1 then
		local m
		if h < 0.18 then m = '*'
		elseif h < 0.34 then m = '* *'
		elseif h < 0.5 then m = '*  ·  *'
		else m = '*  · boom ·  *' end
		local a = floor((w - nchars(m)) / 2)
		return { { crep(' ', a) .. m .. crep(' ', w - a - nchars(m)), 1 } }
	end
	local x = floor(p * (w - 1))
	return {
		{ crep(' ', x), 1 },
		{ ch_at('*+x+', shr(f, 1) % 4), 1 },
		{ crep('─', w - x - 2), 0 },
		{ '●', 1 },
	}
end

function draw.almost(p, w)
	local x = round(p * w)
	local s = csub(pad_end('i said i was almost there.', w), 0, x)
	if x < w then
		return { { s .. '█', 1 }, { crep('·', w - x - 1), 0 } }
	end
	return { { s, 1 } }
end

function draw.pacman(p, w, f)
	local x = min(w - 1, floor(p * w))
	if p >= 1 then
		return { { crep('-', w - 1), 0 }, { 'C', 1 } }
	end
	local rest = {}
	for i = x + 1, w - 1 do
		rest[#rest + 1] = i % 3 == 1 and '•' or ' '
	end
	local mouth = shr(f, 2) % 2 ~= 0 and 'C' or 'c'
	return { { crep('-', x), 0 }, { mouth, 1 }, { concat(rest), 1 } }
end

function draw.classic(p, w)
	local x = round(p * (w - 2))
	return { { '[' .. crep('#', x), 1 }, { crep('-', w - 2 - x), 0 }, { ']', 1 } }
end

function draw.pong(p, w, f)
	local x = floor(p * (w - 1))
	local room = w - 1 - x
	if room < 1 then return { { crep('█', w - 1) .. '|', 1 } } end
	local span = max(1, room - 1)
	local q = (f * 0.55) % (2 * span)
	local b = min(room - 1, round(q < span and q or (2 * span - q)))
	return { { crep('█', x) .. crep(' ', b) .. 'o' .. crep(' ', room - 1 - b) .. '|', 1 } }
end

function draw.decode(p, w, f)
	local m = csub(pad_end('worth every second of it..', w, '.'), 0, w)
	local x = floor(p * w)
	local alphabet = '#%&$?!/<>*+='
	local tick = shr(f, 1)
	local noise = {}
	for i = x, w - 1 do
		noise[#noise + 1] = ch_at(alphabet, floor(hash(i, tick) * 12))
	end
	return { { csub(m, 0, x), 1 }, { concat(noise), 0 } }
end

function draw.fish(p, w, f)
	local m = shr(f, 3) % 2 ~= 0 and '><(((º>' or '>-(((º>'
	local x = round(p * w)
	local body = csub(m, max(0, 7 - x))
	local n = x - nchars(body)
	local left, right = {}, {}
	local shift = shr(f, 2)
	for i = 0, w - 1 do
		local ch = (i + shift) % 6 < 3 and '~' or '-'
		if i < n then left[#left + 1] = ch
		elseif i >= x then right[#right + 1] = ch end
	end
	return { { concat(left), 0 }, { body, 1 }, { concat(right), 0 } }
end

function draw.hearts(p, w)
	local all = floor(w / 2)
	local n = floor(p * all + 1e-6)
	local odd = w % 2 ~= 0 and 1 or 0
	return { { crep('♥ ', n), 1 }, { crep('♡ ', all - n) .. crep(' ', odd), 0 } }
end

function draw.barcode(p, w, f, h)
	local x = floor(p * w)
	local at = -1
	if h > 0.1 and h < 0.75 then at = floor((h - 0.1) / 0.65 * w) end
	local code = '▌▏█▌▎▌▏██▌▏▎█▌▌▏█▎▌██▏▌▎█▌'
	local out = {}
	for i = 0, w - 1 do
		if i == at then out[#out + 1] = { '│', 'red' }
		elseif i < x then out[#out + 1] = { ch_at(code, i % 26), 1 }
		else out[#out + 1] = { '·', 0 } end
	end
	return out
end

function draw.battery(p, w, f)
	local cells = floor((w - 2) / 3)
	local n = floor(p * cells + 1e-6)
	local a = { { '[', 1 } }
	for i = 0, cells - 1 do
		local on = i < n or (i == n and shr(f, 3) % 2 ~= 0)
		a[#a + 1] = { on and '██' or '░░', on and 1 or 0 }
		if i < cells - 1 then a[#a + 1] = { ' ', 0 } end
	end
	a[#a + 1] = { ']▪', 1 }
	a[#a + 1] = { crep(' ', w - cells * 3 - 2), 0 }
	return a
end

function draw.disco(p, w, f)
	local x = round(p * w)
	local buf = {}
	for i = 0, x - 1 do
		local v = (sin(f * pi * 2 / 20 + i * 1.9) + sin(f * pi * 2 / 30 + i * 0.8) + 2) / 4
		buf[#buf + 1] = ch_at(BLOCKS, min(7, floor(v * 8)))
	end
	return { { concat(buf), 1 }, { crep('▁', w - x), 0 } }
end

function draw.bowling(p, w, f, h)
	local lane = w - 5
	if p >= 1 then
		local pins = h < 0.15 and '\\/i\\/' or (h < 0.3 and '_\\_/_' or '_____')
		local a = floor((w - 9) / 2)
		if h < 0.45 then return { { crep('_', lane), 0 }, { pins, 1 } } end
		return { { crep('_', a), 0 }, { ' strike! ', 1 }, { crep('_', w - 9 - a), 0 } }
	end
	local x = min(lane - 1, floor(p * lane))
	return {
		{ crep('_', x), 0 },
		{ '●', 1 },
		{ crep('_', lane - x - 1), 0 },
		{ 'iiiii', 1 },
	}
end

function draw.popcorn(p, w)
	local n = floor(p * w + 1e-6)
	local order = {}
	for i = 0, w - 1 do order[i + 1] = i end
	table.sort(order, function(a, b) return hash(a, 4) < hash(b, 4) end)
	local rank = {}
	for pos = 1, #order do rank[order[pos]] = pos - 1 end
	local out = {}
	for i = 0, w - 1 do
		local r = rank[i]
		if r >= n then out[#out + 1] = { '.', 0 }
		else
			local ch = 'o'
			if p < 1 and r == n - 1 then ch = '*'
			elseif hash(i, 9) > 0.5 then ch = 'O' end
			out[#out + 1] = { ch, 1 }
		end
	end
	return out
end

function draw.volume(p, w)
	local x = round(p * w)
	local buf = {}
	for i = 0, w - 1 do
		buf[#buf + 1] = ch_at(BLOCKS, min(7, floor(i / w * 8)))
	end
	local all = concat(buf)
	return { { csub(all, 0, x), 1 }, { csub(all, x), 0 } }
end

function draw.bunny(p, w, f, h)
	local x = floor(p * (w - 5))
	local function row(a, b, on)
		local buf = {}
		for i = a, b - 1 do
			if i % 3 == 1 and i ~= x - 1 and i ~= x + 5 then
				buf[#buf + 1] = on and '.' or 'v'
			else
				buf[#buf + 1] = ' '
			end
		end
		return { concat(buf), on and 1 or 0 }
	end
	local face
	if p >= 1 then face = h > 0.4 and '(^.^)' or '(\\_/)'
	else face = x % 3 ~= 0 and '(|_|)' or '(\\_/)' end
	return { row(0, x, true), { face, 1 }, row(x + 5, w, false) }
end

function draw.worm(p, w)
	local k = floor(p * 2 * floor((w - 5) / 2) + 1e-9)
	local x = p >= 1 and (w - 5) or (2 * shr(k, 1))
	if k % 2 ~= 0 then
		return { { crep('_', x + 2), 1 }, { '/\\o', 'green' }, { crep('·', w - x - 5), 0 } }
	end
	return { { crep('_', x), 1 }, { '----o', 'green' }, { crep('·', w - x - 5), 0 } }
end

function draw.frog(p, w)
	local n = floor((w - 2) / 6)
	local s = p * n
	local k = min(n, floor(s + 1e-9))
	local q = k < n and (s - k) or 0
	local air = 0
	if q > 0.6 then air = 1 + min(4, floor((q - 0.6) / 0.4 * 5)) end
	local trail = ".·'·."
	local cells = {}
	for i = 0, w - 1 do
		local j = floor((i - 1) / 6)
		local d = i - 1 - 6 * j
		local cell
		if i < 1 or j > n or (j == n and d ~= 0) then
			cell = { ' ', 0 }
		elseif d == 0 then
			if j == k and air == 0 then cell = { '@', 'green' }
			else cell = { 'o', j <= k and 1 or 0 } end
		elseif j < k then
			cell = { ch_at(trail, d - 1), 1 }
		elseif j == k and air ~= 0 then
			if d == air then cell = { '@', 'green' }
			elseif d < air then cell = { ch_at(trail, d - 1), 1 }
			else cell = { ' ', 0 } end
		else
			cell = { ' ', 0 }
		end
		cells[#cells + 1] = cell
	end
	return join(cells)
end

function draw.lizard(p, w, f, h)
	local reach = w - 6
	local len = p < 1 and floor(p * reach) or floor(reach * (1 - h) + 1e-9)
	local tone = 'green'
	if p < 1 / 3 then tone = 'blue'
	elseif p < 2 / 3 then tone = 'yellow' end
	local body = { '@=(o>', tone }
	if p >= 1 and h >= 1 then
		return { body, { crep(' ', w - 5), 0 } }
	end
	if p < 1 then
		local fly = shr(f, 2) % 2 ~= 0 and '*' or '+'
		return { body, { crep('─', len), 'red' }, { crep(' ', reach - len), 0 }, { fly, 1 } }
	end
	return { body, { crep('─', len) .. '*', 'red' }, { crep(' ', reach - len), 0 } }
end

function draw.spider(p, w, f)
	local x = floor(p * (w - 1))
	local bug = (p < 1 and shr(f, 3) % 2 ~= 0) and 'Ж' or 'ж'
	return { { crep('─', x), 1 }, { bug, 1 }, { crep('·', w - 1 - x), 0 } }
end

function draw.ducks(p, w, f)
	local s = p * 5
	local n = min(5, floor(s + 1e-9))
	local shift = shr(f, 3)
	local cells = {}
	for i = 0, w - 1 do
		cells[i + 1] = { (i + shift) % 4 < 2 and '~' or '-', 0 }
	end
	local function set_at(at, text, tone)
		local cs = chars(text)
		for i = 1, #cs do
			local pos = at + i - 1
			if pos >= 0 and pos < w then cells[pos + 1] = { cs[i], tone } end
		end
	end
	set_at(w - 5, '_(o)>', 1)
	for k = 0, 4 do
		local slot = w - 5 - 4 * (k + 1)
		if k < n then set_at(slot, '_o>', 'yellow')
		elseif k == n then set_at(floor((s - n) * (slot + 3)) - 3, '_o>', 'yellow') end
	end
	return join(cells)
end

function draw.snail(p, w, f, h)
	local x = floor(p * (w - 3))
	local body
	if p >= 1 and h > 0.5 then body = '_@ '
	elseif shr(f, 4) % 4 ~= 0 then body = '_@"'
	else body = "_@'" end
	return { { crep('_', x), 1 }, { body, 1 }, { crep('_', w - 3 - x), 0 } }
end

function draw.bat(p, w, f, h)
	local x = floor(p * (w - 9))
	local function sky(a, b, on)
		local buf = {}
		for i = a, b - 1 do
			if hash(i, 3) > 0.62 then buf[#buf + 1] = on and '*' or '.'
			else buf[#buf + 1] = ' ' end
		end
		return { concat(buf), on and 1 or 0 }
	end
	local wing
	if p >= 1 and h > 0.4 then wing = '\\/^-.-^\\/'
	elseif shr(f, 2) % 2 ~= 0 then wing = '\\/^._.^\\/'
	else wing = '/\\^._.^/\\' end
	return { sky(0, x, true), { wing, 1 }, sky(x + 9, w, false) }
end

function draw.mouse(p, w, f, h)
	local x = floor(p * (w - 10))
	local bite = p < 1 and 0 or min(4, floor(h * 5 + 1e-9))
	local crumbs = {}
	for i = x + 6, (w - 4) - 1 do
		crumbs[#crumbs + 1] = i % 2 ~= 0 and '.' or ' '
	end
	return {
		{ crep(' ', x + bite), 0 },
		{ '~(_)°>', 1 },
		{ concat(crumbs), 0 },
		{ csub('[o°]', bite), 'yellow' },
	}
end

function draw.crab(p, w, f, h)
	local x = floor(p * (w - 7))
	local body
	if p >= 1 then
		body = (shr(f, 2) % 2 ~= 0 and h < 1) and '\\(;,;)/' or 'V(;,;)V'
	else
		body = shr(f, 3) % 2 ~= 0 and 'v(;,;)v' or 'V(;,;)V'
	end
	return { { crep('.', x), 1 }, { body, 'red' }, { crep('.', w - 7 - x), 0 } }
end

function draw.pulse(p, w, f)
	local x = round(p * w)
	local wave = '__/\\__'
	local shift = shr(f, 2)
	local buf = {}
	for i = 0, x - 1 do
		buf[#buf + 1] = ch_at(wave, ((i - shift) % 6 + 6) % 6)
	end
	return { { concat(buf), 'red' }, { crep('_', w - x), 0 } }
end

function draw.drip(p, w, f)
	local n = floor(p * w + 1e-6)
	local free = w - n
	if free ~= 0 then
		local d = floor((f % 18) / 18 * free)
		return {
			{ crep('·', d), 0 },
			{ '•', 'red' },
			{ crep('·', free - d - 1), 0 },
			{ crep('●', n), 'red' },
		}
	end
	return { { crep('●', w), 'red' } }
end

function draw.donor(p, w, f)
	local tube = w - 12
	local cells = {}
	local shift = shr(f, 1)
	for i = 0, tube - 1 do
		local drop = p > 0 and p < 1 and (((i - shift) % 5 + 5) % 5 == 0)
		cells[#cells + 1] = drop and { '•', 'red' } or { '─', 0 }
	end
	local out = { { '[', 1 }, { part((1 - p) * 4), 'red' }, { ']', 1 } }
	local mid = join(cells)
	for i = 1, #mid do out[#out + 1] = mid[i] end
	out[#out + 1] = { '[', 1 }
	out[#out + 1] = { part(p * 4), 'red' }
	out[#out + 1] = { ']', 1 }
	return out
end

function draw.stitch(p, w)
	local x = round(p * w)
	return { { crep('┼', x), 1 }, { crep('─', w - x), 'red' } }
end

function draw.vein(p, w, f)
	local x = round(p * w)
	local pat = '● · '
	local shift = shr(f, 2)
	local buf = {}
	for i = 0, x - 1 do
		buf[#buf + 1] = ch_at(pat, ((i - shift) % 4 + 4) % 4)
	end
	return { { concat(buf), 'red' }, { crep('─', w - x), 0 } }
end

function draw.vials(p, w)
	local out = {}
	for k = 0, 5 do
		local v = max(0, min(1, p * 6 - k))
		local n = floor(v * 8 + 1e-9)
		out[#out + 1] = { '|', 1 }
		out[#out + 1] = { n ~= 0 and ch_at(BLOCKS, n - 1) or ' ', 'red' }
		out[#out + 1] = { '|', 1 }
		out[#out + 1] = { k < 5 and ' ' or crep(' ', w - 23), 0 }
	end
	return out
end

local tqdm = {
	eighths = ' ▏▎▍▌▋▊▉█',
	arrow = ' >=',
	pies = '○◔◑◕●',
	shade = ' ░▒▓█',
	tiles = '▱▰',
	bubbles = ' .oO@',
	braille = ' ⠁⠃⠇⡇⣇⣧⣷⣿',
	lines = '-=≡',
	stars = '☆★',
	rise = ' ▁▂▃▄▅▆▇█',
	dots = '·•●',
	sticks = '_/|',
}

function draw.comet(p, w)
	local x = round(p * w)
	if x < 0 then x = 0 elseif x > w then x = w end
	local body, head = x, ''
	if x > 0 then
		body = x - 1
		head = '●'
	end
	local head_n = head ~= '' and 1 or 0
	return { { crep('━', body) .. head, 1 }, { crep('·', w - body - head_n), 0 } }
end

function draw.pendulum(p, w)
	local n = round(p * w)
	if n < 0 then n = 0 elseif n > w then n = w end
	local left = floor((w - n) / 2)
	return {
		{ crep('·', left), 0 },
		{ crep('█', n), 1 },
		{ crep('·', w - n - left), 0 },
	}
end

function draw.scan(p, w, f)
	local filled = round(p * w)
	if filled < 0 then filled = 0 elseif filled > w then filled = w end
	local win = min(4, w)
	local span = w - win
	local start = 0
	if span > 0 then
		local trip = span * 2
		local step = floor(f) % trip
		if step > span then step = trip - step end
		start = step
	end
	local cells = {}
	for i = 0, w - 1 do
		if i >= start and i < start + win then
			cells[#cells + 1] = { '▓', 1 }
		elseif i < filled then
			cells[#cells + 1] = { '━', 1 }
		else
			cells[#cells + 1] = { '·', 0 }
		end
	end
	return join(cells)
end

function draw.ladder(p, w)
	local x = round(p * w)
	if x < 0 then x = 0 elseif x > w then x = w end
	return { { crep('┬', x), 1 }, { crep('┴', w - x), 0 } }
end

local ink_ladders = {
	heavy = ' ╸━',
	squares = '□▢▣■',
	checks = ' ·✓',
	diamonds = '◇◈◆',
	hash = ' #',
	equals = ' -=',
	braille_h = ' ⢀⣀⣄⣤⣴⣶⣾⣿',
	quarters = ' ▘▀█',
}

for name, set in pairs(tqdm) do
	local pattern = set
	draw[name] = function(p, w)
		return tq(pattern, p, w)
	end
end

for name, set in pairs(ink_ladders) do
	local pattern = set
	draw[name] = function(p, w)
		return tq(pattern, p, w)
	end
end

local group = {}
local scene = {
	'smooth', 'fade', 'water', 'bricks', 'snake', 'train', 'domino', 'zip', 'mow',
	'lights', 'fuse', 'almost', 'pacman', 'classic', 'pong', 'decode', 'fish', 'hearts',
	'barcode', 'battery', 'disco', 'bowling', 'popcorn', 'volume',
}
local zoo = {
	'bunny', 'worm', 'frog', 'lizard', 'spider', 'ducks', 'snail', 'bat', 'mouse', 'crab',
}
local blood = { 'pulse', 'drip', 'donor', 'stitch', 'vein', 'vials' }
local ink = {
	'heavy', 'squares', 'checks', 'diamonds', 'hash', 'equals', 'braille_h', 'quarters',
	'comet', 'pendulum', 'scan', 'ladder',
}
for _, name in ipairs(scene) do group[name] = 'bars' end
for name in pairs(tqdm) do group[name] = 'tqdm' end
for _, name in ipairs(zoo) do group[name] = 'zoo' end
for _, name in ipairs(blood) do group[name] = 'blood' end
for _, name in ipairs(ink) do group[name] = 'ink' end

-- seconds, start offset. The demo clock uses the same pairs as cli-kit's RUN.
local run = {
	smooth = { 12, 0.50 }, fade = { 4, 0.30 }, water = { 12, 0.44 }, bricks = { 12, 0.36 },
	snake = { 6, 0.52 }, train = { 6, 0.60 }, domino = { 4, 0.42 }, zip = { 6, 0.30 },
	mow = { 6, 0.24 }, lights = { 12, 0.62 }, fuse = { 12, 0.46 }, almost = { 12, 0.56 },
	pacman = { 12, 0.42 }, classic = { 12, 0.30 }, pong = { 12, 0.36 }, decode = { 6, 0.40 },
	fish = { 12, 0.52 }, hearts = { 6, 0.48 }, barcode = { 6, 0.42 }, battery = { 6, 0.56 },
	disco = { 12, 0.60 }, bowling = { 4, 0.34 }, popcorn = { 6, 0.30 }, volume = { 4, 0.50 },
	eighths = { 12, 0.52 }, arrow = { 6, 0.30 }, pies = { 12, 0.62 }, shade = { 4, 0.44 },
	tiles = { 12, 0.36 }, bubbles = { 6, 0.56 }, braille = { 12, 0.24 }, lines = { 4, 0.70 },
	stars = { 12, 0.48 }, rise = { 6, 0.40 }, dots = { 12, 0.66 }, sticks = { 4, 0.20 },
	bunny = { 12, 0.40 }, worm = { 12, 0.30 }, frog = { 6, 0.52 }, lizard = { 6, 0.36 },
	spider = { 12, 0.58 }, ducks = { 12, 0.46 }, snail = { 12, 0.24 }, bat = { 6, 0.30 },
	mouse = { 6, 0.62 }, crab = { 4, 0.42 },
	pulse = { 6, 0.40 }, drip = { 12, 0.30 }, donor = { 12, 0.52 }, stitch = { 6, 0.24 },
	vein = { 12, 0.62 }, vials = { 6, 0.46 },
	heavy = { 8, 0.20 }, squares = { 8, 0.35 }, checks = { 6, 0.50 },
	diamonds = { 8, 0.28 }, hash = { 6, 0.40 }, equals = { 6, 0.22 },
	braille_h = { 10, 0.48 }, quarters = { 8, 0.33 },
	comet = { 8, 0.44 }, pendulum = { 8, 0.55 }, scan = { 6, 0.38 },
	ladder = { 6, 0.26 },
}

return { draw = draw, group = group, run = run }
