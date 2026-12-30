-- One-line text effects for nxtui.
-- Copyright (c) 2026 Ben Gordon (Benji, @benjix). MIT license.
-- Ported from https://github.com/benjilx/cli-kit/blob/main/print.js
-- cells(name, text, seconds, tick) returns { character, tone }.
-- tone 1 is plain. A number below 1 is a gray. 'inv', 'red', and 'cyan'
-- are inverse, red, and cyan. nxtui paints the cells.
-- The reveal loop from print.js is not part of this module.
-- redact, spark, mirror, ticker, spell, ghost, beacon, and cascade
-- are original to lua-nxterm.

local floor, ceil = math.floor, math.ceil
local min, max = math.min, math.max
local abs, sin = math.abs, math.sin
local byte, sub = string.byte, string.sub
local sort = table.sort

local NOISE = '#%&$?!/<>*+='
local DROPS = { "'", '·', '.', '_' }
local ABC = 'abcdefghijklmnopqrstuvwxyz'
local NUM = '0123456789'

local names = {
	'typewriter', 'flip', 'decode', 'slide', 'unfold', 'squeeze',
	'wave', 'fade', 'highlight', 'shuffle', 'glitch', 'rain',
	'redact', 'spark', 'mirror', 'ticker', 'spell', 'ghost', 'beacon', 'cascade',
}

-- Loop length in seconds, and where the picture is when it opens.
local run = {
	typewriter = { 4, 0.9 },
	flip = { 3, 0.55 },
	decode = { 2.4, 0.75 },
	slide = { 2, 0.22 },
	unfold = { 2.4, 0.42 },
	squeeze = { 3, 0.1 },
	wave = { 3, 0.85 },
	fade = { 2.4, 0.62 },
	highlight = { 3, 0.95 },
	shuffle = { 3, 0.35 },
	glitch = { 2, 0.4 },
	rain = { 3, 0.62 },
	redact = { 3, 0.4 },
	spark = { 3, 0.5 },
	mirror = { 2.4, 0.3 },
	ticker = { 2.4, 0.2 },
	spell = { 3, 0.55 },
	ghost = { 2.4, 0.7 },
	beacon = { 2.4, 0.45 },
	cascade = { 3, 0.6 },
}

local function rnd(x)
	return floor(x + 0.5)
end

local function clamp(x)
	if x < 0 then return 0 end
	if x > 1 then return 1 end
	return x
end

local function ease(x)
	x = clamp(x)
	return x * x * (3 - 2 * x)
end

local function shr(n, k)
	return floor(n / 2 ^ k)
end

local function hash(a, b)
	local s = sin(a * 127.1 + (b or 0) * 311.7) * 43758.5453
	return s - floor(s)
end

local function codepoints(s)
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

-- 0-based [a, b).
local function slice(M, a, b)
	local t = {}
	if a < 0 then a = 0 end
	for i = a, b - 1 do
		t[#t + 1] = M[i + 1]
	end
	return t
end

local function flap(ch, left)
	local low = ch:lower()
	local a = ABC:find(low, 1, true)
	if a and #low == 1 then
		local c = ABC:sub(((a - 1 - left) % 26) + 1, ((a - 1 - left) % 26) + 1)
		if ch == low then return c end
		return c:upper()
	end
	local n = NUM:find(ch, 1, true)
	if n and #ch == 1 then
		return NUM:sub(((n - 1 - left) % 10) + 1, ((n - 1 - left) % 10) + 1)
	end
	return ch
end

local function upper_char(ch)
	if #ch == 1 then return ch:upper() end
	return ch
end

local function noise_at(i)
	return NOISE:sub(i + 1, i + 1)
end

-- Indices 0..L-1 in the order hash(i, 7) gives. Equal hashes keep the smaller index.
local function mixed(L)
	local idx = {}
	for i = 0, L - 1 do idx[i + 1] = i end
	sort(idx, function(a, b)
		local ha, hb = hash(a, 7), hash(b, 7)
		if ha == hb then return a < b end
		return ha < hb
	end)
	return idx
end

local function duration(name, L)
	if name == 'typewriter' then return L * 0.125 end
	if name == 'flip' then return 0.5 + L * 0.08 end
	if name == 'decode' then return 0.3 + L * 0.1 end
	if name == 'slide' then return 0.9 end
	if name == 'unfold' then return 0.9 end
	if name == 'squeeze' then return 1.1 end
	if name == 'wave' then return 1.5 end
	if name == 'fade' then return 0.6 + L * 0.07 end
	if name == 'highlight' then return 1.25 end
	if name == 'shuffle' then return 0.25 + L * 0.08 end
	if name == 'glitch' then return 1.3 end
	if name == 'rain' then return 1.25 end
	if name == 'redact' then return 0.25 + L * 0.08 end
	if name == 'spark' then return 0.4 + L * 0.06 end
	if name == 'mirror' then return 1.0 end
	if name == 'ticker' then return 1.2 end
	if name == 'spell' then return 0.3 + L * 0.07 end
	if name == 'ghost' then return 0.9 end
	if name == 'beacon' then return 1.1 end
	if name == 'cascade' then return 0.5 + L * 0.06 end
end

local function cells_of(name, M, s, f)
	local L = #M
	local out = {}
	local hi = -1
	local function put(c, chars, tone)
		if tone == nil then tone = 1 end
		for i = 1, #chars do
			local at = c + i - 1
			if at >= 0 then
				out[at] = { chars[i], tone }
				if at > hi then hi = at end
			end
		end
	end
	local function each(fn)
		for i = 0, L - 1 do
			local q = fn(i, M[i + 1])
			if q then
				out[i] = q
				if i > hi then hi = i end
			end
		end
	end

	if name == 'typewriter' then
		local n = 0
		if L > 0 then
			n = min(L, floor(s / (L * 0.125) * (L + 1)))
		end
		put(0, slice(M, 0, n))
		local blink = shr(f, 4) % 2 == 0
		if n < L or blink then put(n, { '█' }) end
	elseif name == 'flip' then
		each(function(i, ch)
			if ch == ' ' then return nil end
			local left = ceil((0.5 + i * 0.08 - s) * 15)
			if left <= 0 then return { ch, 1 } end
			return { flap(ch, left), 0.6 }
		end)
	elseif name == 'decode' then
		local band = shr(f, 1)
		each(function(i, ch)
			if s > 0.25 + i * 0.1 then return { ch, 1 } end
			if ch == ' ' then return nil end
			return { noise_at(floor(hash(i, band) * 12)), 0.5 }
		end)
	elseif name == 'slide' then
		local u = 1 - clamp(s / 0.9)
		local x = rnd(14 * u * u * u)
		put(x, M)
		if x ~= 0 then
			local dots = {}
			for i = 1, x do dots[i] = '·' end
			put(0, dots, 0.3)
		end
	elseif name == 'unfold' then
		local half = L / 2
		local n = min(ceil(half), ceil(clamp(s / 0.9) * half))
		local mid = floor(half)
		local a = max(0, mid - n)
		local b = min(L, mid + n)
		put(a, slice(M, a, b))
		if a > 0 or b < L then
			if a >= 1 then put(a - 1, { '[' }, 0.55) end
			if b < L then put(b, { ']' }, 0.55) end
		end
	elseif name == 'squeeze' then
		local g = 1 - ease(s / 1.1)
		for i = 0, L - 1 do
			put(i + rnd(i * g), { M[i + 1] })
		end
	elseif name == 'wave' then
		local x = -2 + (s % 1.5) * (L + 1)
		each(function(i, ch)
			if abs(i - x) < 1.6 then return { upper_char(ch), 1 } end
			return { ch, 0.72 }
		end)
	elseif name == 'fade' then
		each(function(i, ch)
			local v = clamp((s - i * 0.07) / 0.6)
			if v > 0.04 then return { ch, ceil(v * 5) / 5 } end
			return nil
		end)
	elseif name == 'highlight' then
		local n = floor(clamp(s / 0.5) * L)
		local a = floor(clamp((s - 0.75) / 0.5) * L)
		put(0, slice(M, 0, a))
		if n > a then put(a, slice(M, a, n), 'inv') end
	elseif name == 'shuffle' then
		local now = mixed(L)
		local n = min(L, max(0, floor((s - 0.2) / 0.08)))
		for k = 0, n - 1 do
			local j
			for i = 1, #now do
				if now[i] == k then j = i break end
			end
			now[j] = now[k + 1]
			now[k + 1] = k
		end
		for i = 1, #now do
			local ch = M[now[i] + 1]
			if ch ~= ' ' then
				local at = i - 1
				out[at] = { ch, at < n and 1 or 0.6 }
				if at > hi then hi = at end
			end
		end
	elseif name == 'glitch' then
		local band = shr(f, 1)
		each(function(i, ch)
			local h = hash(i, band)
			if s < 1.3 and ch ~= ' ' and h > 0.72 then
				local tone = h > 0.86 and 'red' or 'cyan'
				return { noise_at(floor(hash(i + 40, band) * 12)), tone }
			end
			return { ch, 1 }
		end)
	elseif name == 'rain' then
		each(function(i, ch)
			if ch == ' ' then return nil end
			local k = floor((s - hash(i, 5) * 0.8) / 0.1)
			if k < 0 then return nil end
			if k < 4 then return { DROPS[k + 1], 0.7 } end
			return { ch, 1 }
		end)
	elseif name == 'redact' then
		each(function(i, ch)
			if ch == ' ' then return { ' ', 1 } end
			if s > 0.15 + i * 0.08 then return { ch, 1 } end
			return { '█', 1 }
		end)
	elseif name == 'spark' then
		each(function(i, ch)
			if ch == ' ' then
				if s > i * 0.06 then return { ' ', 1 } end
				return nil
			end
			local k = floor((s - i * 0.06) / 0.1)
			if k < 0 then return nil end
			if k == 0 then return { '·', 0.4 } end
			if k == 1 then return { '✧', 0.7 } end
			if k == 2 then return { '✦', 1 } end
			return { ch, 1 }
		end)
	elseif name == 'mirror' then
		if s >= 0.7 then
			put(0, M)
		else
			local n = min(L, ceil(clamp(s / 0.7) * L))
			local rev = {}
			for i = 1, n do rev[i] = M[n - i + 1] end
			put(0, rev, 0.6)
		end
	elseif name == 'ticker' then
		local x = L - floor(clamp(s / 1.2) * L)
		if x > 0 then
			local dots = {}
			for i = 1, x do dots[i] = '·' end
			put(0, dots, 0.35)
		end
		put(x, M)
	elseif name == 'spell' then
		local band = shr(f, 1)
		each(function(i, ch)
			if s > 0.2 + i * 0.07 then return { ch, 1 } end
			if ch == ' ' or #ch ~= 1 then return { ch, 1 } end
			local b = byte(ch)
			if b >= 48 and b <= 57 then
				local at = min(9, floor(hash(i, band) * 10))
				return { NUM:sub(at + 1, at + 1), 0.55 }
			end
			if (b >= 65 and b <= 90) or (b >= 97 and b <= 122) then
				local at = min(25, floor(hash(i, band) * 26))
				local g = ABC:sub(at + 1, at + 1)
				if b <= 90 then g = upper_char(g) end
				return { g, 0.55 }
			end
			return { ch, 1 }
		end)
	elseif name == 'ghost' then
		local v = clamp(s / 0.9)
		local tone = ceil(v * 5) / 5
		put(0, M, tone)
	elseif name == 'beacon' then
		local width = max(1, floor(L / 4))
		local x = floor(clamp(s / 0.9) * (L + width)) - width
		each(function(i, ch)
			if i >= x and i < x + width then return { ch, 'inv' } end
			return { ch, 1 }
		end)
	elseif name == 'cascade' then
		each(function(i, ch)
			if ch == ' ' then return nil end
			local k = floor((s - i * 0.06) / 0.1)
			if k < 0 then return nil end
			if k < 4 then return { DROPS[k + 1], 0.65 } end
			return { ch, 1 }
		end)
	end

	local cells = {}
	for i = 0, hi do
		cells[#cells + 1] = out[i] or { ' ', 1 }
	end
	return cells
end

local function seconds(name, text)
	return duration(name, #codepoints(tostring(text)))
end

local function cells(name, text, at, tick)
	return cells_of(name, codepoints(tostring(text)), at, tick)
end

-- One row per effect at frame tick f. The clock is the same integer the video steps.
local function demo(frame, text)
	local f = frame
	local M = codepoints(text)
	local rows = {}
	for i = 1, #names do
		local name = names[i]
		local loop = run[name]
		local s = ((f + rnd(loop[2] * 30)) % rnd(loop[1] * 30)) / 30
		rows[i] = { name, cells_of(name, M, s, f) }
	end
	return rows
end

return {
	names = names,
	seconds = seconds,
	cells = cells,
	duration = duration,
	demo = demo,
	rnd = rnd,
}
