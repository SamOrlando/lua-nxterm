-- Window-edge progress frame for nxtui.
-- Copyright (c) 2026 Ben Gordon (Benji, @benjix). MIT license.
-- Ported from https://github.com/benjilx/cli-kit/blob/main/border.js
-- pieces() returns rows of { text, tone }.
-- tone 2 is the finished edge (3 when it failed), 1 is the edge still to go,
-- and 0 is the text inside. nxtui paints the rows. The title writer, the
-- alternate-screen loop, and track / borderEach are not part of this module.

local floor, min = math.floor, math.min
local sin, pi = math.sin, math.pi
local byte, sub, rep, gsub = string.byte, string.sub, string.rep, string.gsub
local concat = table.concat

local nxterm = require('nxterm')
local sc = nxterm.color

local LIGHT = { h = '─', v = '│', tl = '╭', tr = '╮', br = '╯', bl = '╰' }
local HEAVY = { h = '━', v = '┃', tl = '┏', tr = '┓', br = '┛', bl = '┗' }

local SECS, PACKAGES = 8, 212
local MISSING = 'lodahs'
local NAMES = {
	'react', 'react-dom', 'vite', 'typescript', 'eslint', 'prettier',
	'tailwindcss', 'postcss', 'zod', 'vitest', 'esbuild', 'rollup',
	'chalk', 'semver', 'glob', 'yaml',
}
local SPIN = { '⠋', '⠙', '⠹', '⠸', '⠼', '⠴', '⠦', '⠧', '⠇', '⠏' }

local function rnd(x)
	return floor(x + 0.5)
end

local function clamp01(x)
	if x < 0 then return 0 end
	if x > 1 then return 1 end
	return x
end

local function whole(n, least, fallback)
	n = tonumber(n)
	if n == nil then n = fallback end
	n = floor(n)
	if n < least then n = least end
	return n
end

local function plain(s)
	return (gsub(s, '\27%[[0-9;]*m', ''))
end

local function codepoints(s)
	local parts, i, n = {}, 1, #s
	while i <= n do
		local b = byte(s, i)
		local size = 1
		if b >= 0xF0 then size = 4
		elseif b >= 0xE0 then size = 3
		elseif b >= 0xC0 then size = 2 end
		if size > 1 then
			if i + size - 1 > n then
				size = 1
			else
				for j = 1, size - 1 do
					local c = byte(s, i + j)
					if c < 0x80 or c >= 0xC0 then
						size = 1
						break
					end
				end
			end
		end
		parts[#parts + 1] = sub(s, i, i + size - 1)
		i = i + size
	end
	return parts
end

-- Keep the plain text inside room code points. A cut line ends with an ellipsis.
local function fit_line(text, room)
	text = tostring(text)
	local parts = codepoints(plain(text))
	local n = #parts
	if n <= room then return text, n end
	if room <= 0 then return '', 0 end
	local keep = {}
	for i = 1, room - 1 do keep[i] = parts[i] end
	return concat(keep) .. '…', room
end

-- i is the step around the box, clockwise from the top left.
local function edge(i, W, H)
	if i < W then
		local k = 'h'
		if i == 0 then k = 'tl'
		elseif i == W - 1 then k = 'tr' end
		return 0, i, k
	end
	i = i - W
	if i < H - 2 then
		return i + 1, W - 1, 'v'
	end
	i = i - (H - 2)
	if i < W then
		local k = 'h'
		if i == 0 then k = 'br'
		elseif i == W - 1 then k = 'bl' end
		return H - 1, W - 1 - i, k
	end
	i = i - W
	return H - 2 - i, 0, 'v'
end

local function add(out, s, tone)
	if s == nil or s == '' then return end
	local last = out[#out]
	if last and last[2] == tone then
		last[1] = last[1] .. s
	else
		out[#out + 1] = { s, tone }
	end
end

local function pieces(progress, width, height, lines, failed)
	local W = whole(width, 8, 40)
	local H = whole(height, 3, 15)
	local N = 2 * (W + H) - 4
	local n = rnd(clamp01(tonumber(progress) or 0) * N)
	local grid = {}
	for r = 0, H - 1 do grid[r] = {} end
	for i = 0, N - 1 do
		local r, c, k = edge(i, W, H)
		local tone, set = 1, LIGHT
		if i < n then
			set = HEAVY
			tone = failed and 3 or 2
		end
		grid[r][c] = { set[k], tone }
	end
	local room = W - 6
	if type(lines) ~= 'table' then lines = {} end
	local rows = {}
	for r = 0, H - 1 do
		local out = {}
		if r == 0 or r == H - 1 then
			for c = 0, W - 1 do
				local cell = grid[r][c]
				add(out, cell[1], cell[2])
			end
		else
			local text = ''
			if r >= 2 and r < H - 1 then
				local item = lines[r - 1]
				if item ~= nil then text = tostring(item) end
			end
			local len
			text, len = fit_line(text, room)
			local left, right = grid[r][0], grid[r][W - 1]
			add(out, left[1], left[2])
			add(out, '  ' .. text .. rep(' ', W - 4 - len), 0)
			add(out, right[1], right[2])
		end
		rows[#rows + 1] = out
	end
	return rows
end

local function percent(p)
	return floor(p * 100 + 1e-9) .. '%'
end

local function demo_at(T)
	if T >= SECS then return 1 end
	local u = T / SECS
	if u < 0 then u = 0 elseif u > 1 then u = 1 end
	return 0.12 + 0.88 * (u + 0.05 * sin(u * pi * 4))
end

local function green(s)
	return sc('green') .. s .. sc('default')
end

local function dim(s)
	return sc('dim') .. s .. sc('b_off')
end

local function red(s)
	return sc('red') .. s .. sc('default')
end

-- Four lines, a blank row between them, and the percent lower down.
local function spread(four, height)
	local src
	if height >= 13 then
		src = { '', four[1], '', four[2], '', four[3], '', '', '', four[4] }
	elseif height >= 7 then
		src = { four[1], four[2], four[3], four[4] }
	else
		local drop = math.max(0, 4 - math.max(0, height - 3))
		src = {}
		for i = drop + 1, 4 do src[#src + 1] = four[i] end
	end
	for i = 1, #src do
		if not src[i] then src[i] = '' end
	end
	return src
end

local function demo_lines(T, height, failed)
	local p = demo_at(T)
	local done = T >= SECS
	local f = floor(T * 30 + 1e-6)
	if f < 0 then f = 0 end
	if failed then
		return spread({
			'npm install',
			red('✖') .. ' 404 not found ' .. dim(MISSING),
			dim(floor(p * PACKAGES) .. ' of ' .. PACKAGES .. ' packages'),
			red('failed at ' .. percent(p)),
		}, height)
	end
	local count = min(PACKAGES, floor(p * PACKAGES))
	local name = NAMES[(floor(p * PACKAGES / 3) % #NAMES) + 1]
	local spin = SPIN[(floor(f / 2) % #SPIN) + 1]
	local mid, third, last
	if done then
		mid = green('✔') .. ' added ' .. PACKAGES .. ' packages'
		third = dim('in ' .. SECS .. 's')
		last = green('100%')
	else
		mid = green(spin) .. ' installing ' .. dim(name)
		third = dim(count .. ' of ' .. PACKAGES .. ' packages')
		last = percent(p)
	end
	return spread({ 'npm install', mid, third, last }, height)
end

local function demo(seconds, failed)
	local T = tonumber(seconds) or 0
	return pieces(demo_at(T), 40, 15, demo_lines(T, 15, failed), failed)
end

return {
	pieces = pieces,
	demo = demo,
}
