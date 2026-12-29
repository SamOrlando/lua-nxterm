-- Charts for nxtui.
-- Copyright (c) 2026 Ben Gordon (Benji, @benjix). MIT license.
-- Ported from https://github.com/benjilx/cli-kit/blob/main/charts.js
-- Each drawer returns rows of { text, tone }.
-- tone 0 is plain. tone 1 is dim, and only when the piece contains a
-- non-space. nxtui paints the rows. The text reader and the write loop
-- from charts.js are not part of this module.

local floor, ceil = math.floor, math.ceil
local min, max = math.min, math.max
local abs, sin, cos, pi = math.abs, math.sin, math.cos, math.pi
local byte, char, rep = string.byte, string.char, string.rep
local concat = table.concat

local UP = { '▁', '▂', '▃', '▄', '▅', '▆', '▇', '█' }
local LEFT = { ' ', '▏', '▎', '▍', '▌', '▋', '▊', '▉' }
local SHADE = { '·', '░', '▒', '█' }
-- BIT[x % 2 + 1][y % 4 + 1], the braille bit for that dot.
local BIT = { { 1, 2, 4, 64 }, { 8, 16, 32, 128 } }

local names = { 'line', 'columns', 'candles', 'heat', 'bars', 'ring' }

local function rnd(x)
	return floor(x + 0.5)
end

local function clamp(x, a, b)
	if a == nil then a = 0 end
	if b == nil then b = 1 end
	if x < a then return a end
	if x > b then return b end
	return x
end

local function shr(n, k)
	return floor(n / 2 ^ k)
end

local function bor(a, bit)
	if a % (bit * 2) >= bit then return a end
	return a + bit
end

local function braille(bits)
	local cp = 0x2800 + bits
	return char(
		0xE0 + floor(cp / 0x1000),
		0x80 + floor(cp / 0x40) % 0x40,
		0x80 + cp % 0x40)
end

local function cp_len(s)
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

local function cp_take(s, n)
	if n <= 0 then return '' end
	local i, count, len = 1, 0, #s
	while i <= len and count < n do
		local b = byte(s, i)
		local w = 1
		if b >= 0xF0 then w = 4
		elseif b >= 0xE0 then w = 3
		elseif b >= 0xC0 then w = 2 end
		if i + w - 1 > len then break end
		i = i + w
		count = count + 1
	end
	return s:sub(1, i - 1)
end

-- Neighbors share a column, as their average. n is the room, in samples.
local function squeeze(v, n)
	local len = #v
	if len <= n then return v end
	local out = {}
	for i = 0, n - 1 do
		local a = floor(i * len / n)
		local b = floor((i + 1) * len / n)
		local sum = 0
		for k = a, b - 1 do sum = sum + v[k + 1] end
		out[#out + 1] = sum / (b - a)
	end
	return out
end

-- nil low or high is filled from v. A high that is not above low becomes low + 1.
local function range(v, low, high)
	if low == nil or high == nil then
		local lo, hi
		for i = 1, #v do
			local q = v[i]
			if lo == nil or q < lo then lo = q end
			if hi == nil or q > hi then hi = q end
		end
		if low == nil then low = lo end
		if high == nil then high = hi end
	end
	if low == nil then low = 0 end
	if high == nil or not (high > low) then high = low + 1 end
	return low, high
end

local function dots(w, h)
	local b = {}
	local function set(x, y)
		x = rnd(x)
		y = rnd(y)
		if x >= 0 and y >= 0 and x < w * 2 and y < h * 4 then
			local idx = shr(y, 2) * w + shr(x, 1)
			local bit = BIT[x % 2 + 1][y % 4 + 1]
			b[idx] = bor(b[idx] or 0, bit)
		end
	end
	local function line(x0, y0, x1, y1)
		local n = max(1, ceil(max(abs(x1 - x0), abs(y1 - y0))))
		for i = 0, n do
			set(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n)
		end
	end
	local function rows()
		local out = {}
		for r = 0, h - 1 do
			local parts = {}
			for c = 0, w - 1 do
				local bits = b[r * w + c] or 0
				if bits ~= 0 then parts[#parts + 1] = braille(bits)
				else parts[#parts + 1] = ' ' end
			end
			out[#out + 1] = { { concat(parts), 0 } }
		end
		return out
	end
	return { set = set, line = line, rows = rows }
end

local function flat_numbers(v)
	local out = {}
	for i = 1, #v do
		local row = v[i]
		if type(row) == 'table' then
			for j = 1, #row do out[#out + 1] = row[j] end
		else
			out[#out + 1] = row
		end
	end
	return out
end

local draw = {}

function draw.line(v, w, h, low, high)
	v = squeeze(v, w * 2)
	low, high = range(v, low, high)
	local d = dots(w, h)
	local len = #v
	local span = high - low
	local function y_at(q)
		return (h * 4 - 1) * (1 - (q - low) / span)
	end
	local function x_at(i)
		if len > 1 then return i * (w * 2 - 1) / (len - 1) end
		return 0
	end
	for i = 0, len - 1 do
		local prev = i > 0 and i - 1 or 0
		d.line(x_at(prev), y_at(v[prev + 1]), x_at(i), y_at(v[i + 1]))
	end
	return d.rows()
end

function draw.columns(v, w, h, low, high)
	v = squeeze(v, w)
	if low == nil then
		low = 0
		for i = 1, #v do
			if v[i] < low then low = v[i] end
		end
	end
	low, high = range(v, low, high)
	local gap = #v * 2 <= w and 2 or 1
	local span = high - low
	local e = {}
	for i = 1, #v do
		e[i] = clamp(rnd((v[i] - low) / span * h * 8), 1, h * 8)
	end
	local rows = {}
	for r = 0, h - 1 do
		local parts = {}
		local base = (h - 1 - r) * 8
		for i = 1, #e do
			local k = clamp(e[i] - base, 0, 8)
			local cell = k > 0 and UP[k] or ' '
			if gap > 1 then cell = ' ' .. cell end
			parts[#parts + 1] = cell
		end
		rows[#rows + 1] = { { concat(parts), 0 } }
	end
	return rows
end

function draw.candles(v, w, h, low, high)
	local gap = #v * 2 <= w and 2 or 1
	if #v > w then
		local cut = {}
		local start = #v - w
		for i = 1, w do cut[i] = v[start + i] end
		v = cut
	end
	low, high = range(flat_numbers(v), low, high)
	local span = high - low
	local function row_of(q)
		return clamp(floor((high - q) / span * h), 0, h - 1)
	end
	local rows = {}
	for r = 0, h - 1 do
		local pieces = {}
		for i = 1, #v do
			local cndl = v[i]
			local o, hi, lo, c = cndl[1], cndl[2], cndl[3], cndl[4]
			pieces[#pieces + 1] = { gap > 1 and ' ' or '', 0 }
			local top = row_of(max(o, c))
			local bot = row_of(min(o, c))
			if r >= top and r <= bot then
				pieces[#pieces + 1] = { c >= o and '█' or '░', 0 }
			elseif r >= row_of(hi) and r <= row_of(lo) then
				pieces[#pieces + 1] = { '│', 1 }
			else
				pieces[#pieces + 1] = { ' ', 0 }
			end
		end
		rows[#rows + 1] = pieces
	end
	return rows
end

-- The row count is #v. h is accepted so every drawer shares one signature.
function draw.heat(v, w, h, low, high)
	low, high = range(flat_numbers(v), low, high)
	local span = high - low
	local rows = {}
	for i = 1, #v do
		local samples = squeeze(v[i], w)
		local pieces = {}
		for j = 1, #samples do
			local k = clamp(floor((samples[j] - low) / span * 4), 0, 3)
			-- k = 0 is the lightest cell and the one dim piece.
			pieces[#pieces + 1] = { SHADE[k + 1], k > 0 and 0 or 1 }
		end
		rows[#rows + 1] = pieces
	end
	return rows
end

-- One labeled row per item. h is unused; the row count is #v.
function draw.bars(v, w, h, low, high)
	local labels = {}
	local widest = 0
	for i = 1, #v do
		labels[i] = tostring(v[i][1])
		local n = cp_len(labels[i])
		if n > widest then widest = n end
	end
	local wide = min(widest, max(1, shr(w, 1)))
	local room = max(1, w - wide - 1)
	if low == nil then low = 0 end
	local values = {}
	for i = 1, #v do values[i] = v[i][2] end
	low, high = range(values, low, high)
	local span = high - low
	local rows = {}
	for i = 1, #v do
		local name = cp_take(labels[i], wide)
		local pad = wide - cp_len(name) + 1
		local e = clamp(rnd((values[i] - low) / span * room * 8), 0, room * 8)
		local full = shr(e, 3)
		local part = e % 8
		local bar = rep('█', full)
		if part ~= 0 then bar = bar .. LEFT[part + 1] end
		rows[#rows + 1] = {
			{ name .. rep(' ', pad), 1 },
			{ bar, 0 },
		}
	end
	return rows
end

-- The picture is h rows and h*2+1 columns. w, low, and high are unused.
function draw.ring(p, w, h, low, high)
	if type(p) ~= 'number' then p = tonumber(p) or 0 end
	p = clamp(p)
	local d = dots(h * 2 + 1, h)
	local cx = h * 2 + 0.5
	local cy = h * 2 - 0.5
	local R = h * 2 - 0.6
	local r0 = R * 32 / 47
	local n = max(240, h * 48)
	for a = 0, n - 1 do
		local q = a / n
		local an = q * 2 * pi - pi / 2
		local co, sn = cos(an), sin(an)
		if q <= p and p > 0 then
			local k = 0
			while r0 + k * 0.5 <= R + 0.01 do
				local rad = r0 + k * 0.5
				d.set(cx + rad * co, cy + rad * sn)
				k = k + 1
			end
		else
			d.set(cx + (R - 0.2) * co, cy + (R - 0.2) * sn)
		end
	end
	return d.rows()
end

local function one_decimal(x)
	local tenths = floor(x * 10 + 0.5)
	local sign = ''
	if tenths < 0 then
		sign = '-'
		tenths = -tenths
	end
	local whole = floor(tenths / 10)
	local frac = tenths - whole * 10
	return sign .. whole .. '.' .. frac
end

local function title_row(kind, value)
	return {
		{ kind, 1 },
		{ rep(' ', 19 - #kind - #value) .. value, 0 },
	}
end

-- The six-up picture. T is seconds. Every wave repeats inside 8 seconds.
local function demo(T)
	local TAU = 2 * pi
	local function wave(k, ph)
		return sin(TAU * (k * T / 8) + (ph or 0))
	end
	local function hash(a, b)
		local s = sin(a * 127.1 + b * 311.7) * 43758.5453
		return s - floor(s)
	end
	local function P(i)
		return 10 + 5.6 * sin(TAU * i / 16) + 2.6 * sin(TAU * 3 * i / 16 + 0.8)
	end

	local line = {}
	for x = 0, 37 do
		line[x + 1] = 10
			- 5.2 * sin(TAU * (x / 38 + T / 8))
			- 3 * sin(TAU * (x * 2 / 38 + T / 4) + 1)
	end
	local line_data = {}
	for i = 1, #line do line_data[i] = 19 - line[i] end

	local cols = {}
	for i = 0, 8 do
		cols[i + 1] = 20 + 13 * wave(1, i * 0.7) + 6 * wave(2, i * 1.9)
	end
	local col_max = cols[1]
	for i = 2, #cols do if cols[i] > col_max then col_max = cols[i] end end

	local s = floor(T * 2)
	local u = T * 2 - s
	local ease = u * u * (3 - 2 * u)
	local candles = {}
	for k = 0, 8 do
		local i = s + k
		local o = P(i)
		local c = P(i + 1)
		if k == 8 then c = o + (c - o) * ease end
		candles[k + 1] = {
			o,
			max(o, c) + 1.4 + 1.8 * hash(i % 16, 3),
			min(o, c) - 1.4 - 1.8 * hash(i % 16, 5),
			c,
		}
	end
	local last = 90 + candles[9][4]

	local heat = {}
	local sum = 0
	for y = 0, 4 do
		local row = {}
		for x = 0, 18 do
			local q = (2 + wave(1, x * 0.45 + y * 0.9) + wave(1, -x * 0.22 + y * 1.7 + 2)) / 4
			row[x + 1] = q
			sum = sum + min(3, floor(q * 4))
		end
		heat[y + 1] = row
	end

	local day_name = { 'mon', 'tue', 'wed', 'thu', 'fri' }
	local days = {}
	local day_max = 0
	for i = 0, 4 do
		local q = 6.5 + 3.4 * wave(1, i * 1.3) + 1.6 * wave(2, i * 2.1)
		days[i + 1] = { day_name[i + 1], q }
		if q > day_max then day_max = q end
	end
	local ring = 0.58 + 0.2 * wave(1, 0.4)

	local function put(kind, value, data, low, high, pad)
		local body = draw[kind](data, 19, 5, low, high)
		local rows = { title_row(kind, value) }
		for i = 1, #body do
			local row = { { rep(' ', pad or 0), 0 } }
			local src = body[i]
			for j = 1, #src do row[#row + 1] = src[j] end
			rows[#rows + 1] = row
		end
		return rows
	end

	local pairs_ = {
		{
			put('line', '$' .. rnd(184 + (10 - line[38]) * 2.1), line_data, 0, 19, 0),
			put('columns', tostring(rnd(col_max)), cols, 0, 40, 0),
		},
		{
			put('candles', one_decimal(last), candles, -0.1, 19.9, 0),
			put('heat', tostring(sum), heat, 0, 1, 0),
		},
		{
			put('bars', rnd(day_max * 4) .. 'h', days, 0, 15, 0),
			put('ring', floor(ring * 100 + 1e-9) .. '%', ring, nil, nil, 4),
		},
	}

	local rows = {}
	for i = 1, #pairs_ do
		if i > 1 then rows[#rows + 1] = {} end
		local left, right = pairs_[i][1], pairs_[i][2]
		for r = 1, #left do
			local row = {}
			local src = left[r]
			local n = 0
			for j = 1, #src do
				row[#row + 1] = src[j]
				n = n + cp_len(src[j][1])
			end
			local gap = 22 - n
			if gap < 0 then gap = 0 end
			row[#row + 1] = { rep(' ', gap), 0 }
			local other = right[r]
			for j = 1, #other do row[#row + 1] = other[j] end
			rows[#rows + 1] = row
		end
	end
	return rows
end

return {
	names = names,
	draw = draw,
	demo = demo,
}
