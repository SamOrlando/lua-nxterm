--- lua-nxtui: panels, box drawing, table dump, spinners, bars, charts, text effects and a window-edge frame for nxterm.
-- https://github.com/SamOrlando/lua-nxterm  (MIT, Copyright (c) 2024-2026 Sam Orlando)
-- Spinner frames: https://github.com/sindresorhus/cli-spinners (MIT, Sindre Sorhus)
-- Bar drawings: https://github.com/benjilx/cli-kit/blob/main/bars.js (MIT, Ben Gordon)
-- Chart drawings: https://github.com/benjilx/cli-kit/blob/main/charts.js (MIT, Ben Gordon)
-- Text effects: https://github.com/benjilx/cli-kit/blob/main/print.js (MIT, Ben Gordon)
-- Window edge: https://github.com/benjilx/cli-kit/blob/main/border.js (MIT, Ben Gordon)

local nxtui = {
	_VERSION     = 'lua-nxterm 0.4.0',
	_DESCRIPTION = 'Panels, box drawing, table dump, spinners, bars, charts, text effects and a window-edge frame on top of nxterm',
	_COPYRIGHT   = 'Copyright (C) Sam Orlando 2024-2026 - MIT',
}

local byte, match, sub, rep, lower =
	string.byte, string.match, string.sub, string.rep, string.lower
local insert, concat, sort = table.insert, table.concat, table.sort
local tonumber, tostring, type = tonumber, tostring, type
local pairs, ipairs, next = pairs, ipairs, next
local setmetatable = setmetatable
local floor, abs = math.floor, math.abs

local nxterm = require('nxterm')
local sc, cc = nxterm.color, nxterm.cursor

---------------------------------------------------------------------------
-- tobool
---------------------------------------------------------------------------
local bool_false = {
	['0'] = true, ['false'] = true, ['f'] = true, ['no'] = true, ['n'] = true,
	['off'] = true, ['disable'] = true, ['disabled'] = true,
}

function nxtui.tobool(b)
	if b == nil then return false end
	local tst = type(b)
	if tst == 'boolean' then return b end
	if tst == 'number' then return b ~= 0 end
	if tst == 'string' then return not bool_false[lower(b)] end
	return true
end

local function num(v, fallback)
	local n = tonumber(v)
	if n == nil then return fallback end
	return n
end

-- Defined with the border table below. Callers above it are methods that run later.
local glyph_row
local cp_width

-- `visible` is not stored on the instance. A boolean field of that name would
-- hide the :visible() method, because Lua looks up fields before __index.
local shown = setmetatable({}, { __mode = 'k' })

---------------------------------------------------------------------------
-- Shared widget fields. Setters return self. Getters omit the value.
-- Numeric 0 and boolean false are stored. A non-number falls back.
---------------------------------------------------------------------------
local shared = {}

function shared:pos(x, y)
	if y ~= nil then
		self.x = num(x, 1)
		self.y = num(y, 1)
		return self
	end
	return {self.x, self.y}
end

function shared:layer(l)
	if l ~= nil then
		self.z = num(l, 1)
		return self
	end
	return self.z
end

function shared:color(k, v)
	if k == nil then return end
	if v ~= nil then
		self.style.color[k] = v
		return self
	end
	return self.style.color[k]
end

function shared:visible(b)
	if b ~= nil then
		shown[self] = nxtui.tobool(b)
		return self
	end
	return shown[self] and true or false
end

function shared:width(w)
	if w ~= nil then
		self.w = num(w, 1)
		return self
	end
	return self.w
end

function shared:height(h)
	if h ~= nil then
		self.h = num(h, 1)
		return self
	end
	return self.h
end

function shared:size(w, h)
	if h ~= nil then
		self.w = num(w, 1)
		self.h = num(h, 1)
		return self
	end
	return {self.w, self.h}
end

function shared:border(n)
	if n ~= nil then
		if n ~= 0 then glyph_row(n, 3) end
		self.style.border = n
		return self
	end
	return self.style.border
end

function shared:bold(b)
	if b ~= nil then
		self.style.bold = nxtui.tobool(b)
		return self
	end
	return self.style.bold
end

function shared:italic(b)
	if b ~= nil then
		self.style.italic = nxtui.tobool(b)
		return self
	end
	return self.style.italic
end

local function copy_opt(opt)
	opt = opt or {}
	local style_in = type(opt.style) == 'table' and opt.style or {}
	local color_in = type(style_in.color) == 'table' and style_in.color or {}
	local color = {}
	for k, v in pairs(color_in) do color[k] = v end
	local border = 'light'
	if style_in.border ~= nil then
		border = style_in.border
		if border ~= 0 then glyph_row(border, 4) end
	end
	return {
		x = opt.x == nil and 1 or num(opt.x, 1),
		y = opt.y == nil and 1 or num(opt.y, 1),
		z = opt.z == nil and 1 or num(opt.z, 1),
		w = opt.w == nil and 24 or num(opt.w, 1),
		h = opt.h == nil and 8 or num(opt.h, 1),
		visible = opt.visible ~= nil and nxtui.tobool(opt.visible) or false,
		title = opt.title,
		style = {
			border = border,
			bold = style_in.bold ~= nil and nxtui.tobool(style_in.bold) or false,
			italic = style_in.italic ~= nil and nxtui.tobool(style_in.italic) or false,
			color = color,
		},
	}
end

---------------------------------------------------------------------------
-- Box drawing. Functions return strings.
-- Order: 1 top-left, 2 top-right, 3 bottom-left, 4 bottom-right,
--        5 horizontal, 6 vertical,
--        7 left tee, 8 right tee, 9 bottom tee, 10 top tee, 11 cross.
-- rect / hline / vline draw with 1..6. The tee and cross stay on the row
-- so a style can be referenced: nxtui.borders.light[11].
-- A style is a name or one of these rows.
-- Panel border 0 draws no box and is not a row.
---------------------------------------------------------------------------
local dct = {
	-- Classic lines
	light          = {'┌','┐','└','┘','─','│','├','┤','┴','┬','┼'},
	double         = {'╔','╗','╚','╝','═','║','╠','╣','╩','╦','╬'},
	double_h       = {'╒','╕','╘','╛','═','│','╞','╡','╧','╤','╪'},
	double_v       = {'╓','╖','╙','╜','─','║','╟','╢','╨','╥','╫'},
	rounded        = {'╭','╮','╰','╯','─','│','├','┤','┴','┬','┼'},
	heavy          = {'┏','┓','┗','┛','━','┃','┣','┫','┻','┳','╋'},
	heavy_h        = {'┍','┑','┕','┙','━','│','┝','┥','┷','┯','┿'},
	heavy_v        = {'┎','┒','┖','┚','─','┃','┠','┨','┸','┰','╂'},

	-- Dashed and dotted
	dash2          = {'┌','┐','└','┘','╌','╎','├','┤','┴','┬','┼'},
	dash3          = {'┌','┐','└','┘','┄','┆','├','┤','┴','┬','┼'},
	dash4          = {'┌','┐','└','┘','┈','┊','├','┤','┴','┬','┼'},
	heavy_dash2    = {'┏','┓','┗','┛','╍','╏','┣','┫','┻','┳','╋'},
	heavy_dash3    = {'┏','┓','┗','┛','┅','┇','┣','┫','┻','┳','╋'},
	heavy_dash4    = {'┏','┓','┗','┛','┉','┋','┣','┫','┻','┳','╋'},
	rounded_dash   = {'╭','╮','╰','╯','╌','╎','├','┤','┴','┬','┼'},
	rounded_dot    = {'╭','╮','╰','╯','┈','┊','├','┤','┴','┬','┼'},

	-- Mixed corners and partial frames
	heavy_corner   = {'┏','┓','┗','┛','─','│','├','┤','┴','┬','┼'},
	double_corner  = {'╔','╗','╚','╝','─','│','├','┤','┴','┬','┼'},
	bevel          = {'╱','╲','╲','╱','─','│','├','┤','┴','┬','┼'},
	rows_only      = {'─','─','─','─','─',' ','─','─','─','─','─'},
	columns_only   = {'│','│','│','│',' ','│','│','│','│','│','│'},
	corners_only   = {'┌','┐','└','┘',' ',' ',' ',' ',' ',' ',' '},
	crop_marks     = {'⌜','⌝','⌞','⌟',' ',' ',' ',' ',' ',' ','+'},
	brackets       = {'⌈','⌉','⌊','⌋',' ','│','│','│',' ',' ','│'},
	invisible      = {' ',' ',' ',' ',' ',' ',' ',' ',' ',' ',' '},

	-- Blocks and shading
	block          = {'█','█','█','█','█','█','█','█','█','█','█'},
	shade_dark     = {'▓','▓','▓','▓','▓','▓','▓','▓','▓','▓','▓'},
	shade_medium   = {'▒','▒','▒','▒','▒','▒','▒','▒','▒','▒','▒'},
	shade_light    = {'░','░','░','░','░','░','░','░','░','░','░'},
	pillars        = {'█','█','█','█','░','▒','▓','▓','▓','▓','█'},
	glitch         = {'▛','▜','▙','▟','▚','▞','▌','▐','▄','▀','▒'},

	-- Plain ASCII, safe on any terminal
	ascii          = {'+','+','+','+','-','|','+','+','+','+','+'},
	ascii_double   = {'+','+','+','+','=','|','+','+','+','+','+'},
	ascii_round    = {'.','.',"'","'",'-','|','+','+','+','+','+'},
	ascii_bevel    = {'/','\\','\\','/','-','|','+','+','+','+','+'},
	ascii_dots     = {'.','.',"'","'",'.',':',':',':',"'",'.',':'},
	ascii_star     = {'*','*','*','*','*','*','*','*','*','*','*'},
	ascii_hash     = {'#','#','#','#','#','#','#','#','#','#','#'},
	ascii_cloud    = {'(',')','(',')','~',':','(',')','~','~','*'},

	-- Braille
	braille_line   = {'⡖','⡆','⠓','⠃','⠒','⡇','⡗','⡇','⠓','⡖','⡗'},
	braille_solid  = {'⣿','⣿','⣿','⣿','⣿','⣿','⣿','⣿','⣿','⣿','⣿'},

	-- Geometric
	diamond        = {'◆','◆','◆','◆','─','│','◇','◇','◇','◇','◈'},
	circuit        = {'●','●','●','●','─','│','○','○','○','○','◉'},
	bubble         = {'○','○','○','○','╌','╎','◌','◌','◌','◌','◎'},
	square         = {'■','■','■','■','─','│','□','□','□','□','▣'},
	wedge          = {'◤','◥','◣','◢','━','┃','▷','◁','△','▽','◇'},
	arc            = {'◜','◝','◟','◞','┄','┆','├','┤','┴','┬','┼'},

	-- Creative
	star           = {'★','★','★','★','═','║','☆','☆','☆','☆','✦'},
	sparkle        = {'✦','✦','✦','✦','┈','┊','✧','✧','✧','✧','★'},
	snow           = {'❆','❆','❆','❆','┄','┆','❅','❅','❅','❅','✻'},
	floral         = {'❖','❖','❖','❖','═','║','✥','✥','✥','✥','✤'},
	castle         = {'♜','♜','♜','♜','═','║','♞','♞','♞','♞','♛'},
	music          = {'♫','♫','♫','♫','─','│','♪','♪','♪','♪','♯'},
	stitch         = {'×','×','×','×','╌','╎','×','×','×','×','×'},
	portal         = {'◎','◎','◎','◎','═','║','⇒','⇐','⇑','⇓','◉'},

	-- Abstract
	math           = {'⊞','⊞','⊞','⊞','⋯','⋮','⊢','⊣','⊥','⊤','⊕'},
	water          = {'≋','≋','≋','≋','≈','≀','≋','≋','≋','≋','≋'},
	lattice        = {'╳','╳','╳','╳','╳','╳','╳','╳','╳','╳','╳'},
	infinity       = {'○','○','○','○','∞','8','○','○','○','○','○'},
	binary         = {'1','0','0','1','0','1','1','0','1','0','1'},
	matrix         = {'ﾊ','ﾐ','ﾋ','ｦ','ｰ','ｲ','ﾄ','ｷ','ｼ','ﾃ','ﾒ'},
	runes          = {'ᛟ','ᛟ','ᛟ','ᛟ','᛫','ᛁ','ᚦ','ᚨ','ᛉ','ᛏ','ᚷ'},
	stardust       = {'·','·','·','·','·',':','·','·','·','·','✧'},

	-- More. One cell each, so a box stays aligned.
	heavy_round    = {'╭','╮','╰','╯','━','┃','┣','┫','┻','┳','╋'},
	double_dot     = {'╔','╗','╚','╝','┈','┊','╟','╢','╨','╥','╫'},
	orbit          = {'◜','◝','◟','◞','─','│','├','┤','┴','┬','┼'},
	shade_frame    = {'▓','▓','▓','▓','▒','░','▒','▒','░','▒','▓'},
	wave           = {'∼','∼','∼','∼','≈','∣','∼','∼','∼','∼','≈'},
	target         = {'◎','◎','◎','◎','─','│','○','○','○','○','◉'},
	quadrant       = {'▛','▜','▙','▟','▀','▌','▌','▐','▄','▀','█'},
	braille_rule   = {'⢀','⡀','⠈','⠁','⣀','⡇','⡇','⢸','⣀','⠉','⣿'},
	neon           = {'●','●','●','●','━','┃','○','○','○','○','●'},
	scanline       = {'▘','▝','▖','▗','▔','▏','▏','▕','▄','▔','┼'},
	chevron        = {'‹','›','‹','›','─','│','‹','›','─','─','+'},
	dice           = {'⚀','⚁','⚂','⚃','┈','┊','⚄','⚅','⚄','⚅','⚄'},
	grid           = {'┼','┼','┼','┼','┼','┼','┼','┼','┼','┼','┼'},
	bloom          = {'✿','✿','✿','✿','─','│','❀','❀','❀','❀','❀'},
	bullet         = {'•','•','•','•','·','·','·','·','·','·','●'},
	slash          = {'╱','╲','╲','╱','╱','╲','╱','╲','╱','╲','╳'},
}

nxtui.borders = dct

function glyph_row(ss, level)
	if ss == nil then ss = 'light' end
	local g
	local tst = type(ss)
	if tst == 'string' then
		g = dct[ss]
	elseif tst == 'table' then
		for _, row in pairs(dct) do
			if row == ss then g = ss break end
		end
	end
	if not g then
		error("nxtui: unknown border style '" .. tostring(ss) .. "'", level or 3)
	end
	return g
end

nxtui.draw = {}

function nxtui.draw.rect(w, h, x, y, ss)
	w, h = tonumber(w), tonumber(h)
	if not w or not h or w < 2 or h < 2 then return end
	x, y = tonumber(x) or 1, tonumber(y) or 1
	local g = glyph_row(ss, 3)
	local parts = { cc.set(x, y), g[1], rep(g[5], w - 2), g[2] }
	for i = 1, h - 2 do
		insert(parts, cc.set(x, y + i))
		insert(parts, g[6])
		insert(parts, cc.forward(w - 2))
		insert(parts, g[6])
	end
	insert(parts, cc.set(x, y + h - 1))
	insert(parts, g[3])
	insert(parts, rep(g[5], w - 2))
	insert(parts, g[4])
	return concat(parts)
end

function nxtui.draw.hline(w, x, y, ss)
	w = tonumber(w)
	if not w or w < 1 then return end
	x, y = tonumber(x) or 1, tonumber(y) or 1
	local g = glyph_row(ss, 3)
	return cc.set(x, y) .. rep(g[5], w)
end

function nxtui.draw.vline(h, x, y, ss)
	h = tonumber(h)
	if not h or h < 1 then return end
	x, y = tonumber(x) or 1, tonumber(y) or 1
	local g = glyph_row(ss, 3)
	local parts = {}
	for i = 0, h - 1 do
		insert(parts, cc.set(x, y + i))
		insert(parts, g[6])
	end
	return concat(parts)
end

-- Glyph for one step of a line. A flat step uses the horizontal bar, a
-- steep step the vertical bar. A diagonal step uses / or \ when the bars
-- are one byte, and ╱ or ╲ otherwise. One repeated bar is used for every step.
local function step_glyph(g, sx, sy)
	if sy == 0 or g[5] == g[6] then return g[5] end
	if sx == 0 then return g[6] end
	if #g[5] == 1 and #g[6] == 1 then
		return sx * sy < 0 and '/' or '\\'
	end
	return sx * sy < 0 and '╱' or '╲'
end

function nxtui.draw.line(x1, y1, x2, y2, ss)
	x1, y1 = tonumber(x1), tonumber(y1)
	x2, y2 = tonumber(x2), tonumber(y2)
	if not x1 or not y1 or not x2 or not y2 then return end
	x1, y1, x2, y2 = floor(x1), floor(y1), floor(x2), floor(y2)
	local g = glyph_row(ss, 3)
	if y1 == y2 then
		if x2 < x1 then x1, x2 = x2, x1 end
		return cc.set(x1, y1) .. rep(g[5], x2 - x1 + 1)
	end
	if x1 == x2 then
		if y2 < y1 then y1, y2 = y2, y1 end
		local parts = {}
		for y = y1, y2 do
			insert(parts, cc.set(x1, y))
			insert(parts, g[6])
		end
		return concat(parts)
	end
	local dx = abs(x2 - x1)
	local dy = -abs(y2 - y1)
	local sx = x1 < x2 and 1 or -1
	local sy = y1 < y2 and 1 or -1
	local err = dx + dy
	local xs, ys = {}, {}
	while true do
		insert(xs, x1)
		insert(ys, y1)
		if x1 == x2 and y1 == y2 then break end
		local e2 = err * 2
		if e2 >= dy then
			err = err + dy
			x1 = x1 + sx
		end
		if e2 <= dx then
			err = err + dx
			y1 = y1 + sy
		end
	end
	local parts = {}
	local run_x, run_y, run_n, run
	local function flush()
		if not run_x then return end
		insert(parts, cc.set(run_x, run_y))
		insert(parts, concat(run))
		run_x = nil
	end
	local npts = #xs
	for i = 1, npts do
		local x, y = xs[i], ys[i]
		local gx, gy
		if i < npts then
			gx, gy = xs[i + 1] - x, ys[i + 1] - y
		else
			gx, gy = x - xs[i - 1], y - ys[i - 1]
		end
		local glyph = step_glyph(g, gx, gy)
		if run_x and y == run_y and x == run_x + run_n then
			insert(run, glyph)
			run_n = run_n + 1
		else
			flush()
			run_x, run_y, run_n = x, y, 1
			run = { glyph }
		end
	end
	flush()
	return concat(parts)
end

-- Whole cells. A fraction is cut toward zero. nil when the count is too small.
local function cells(n, least)
	n = tonumber(n)
	if not n or n < least then return end
	n = floor(n)
	if n < least then return end
	return n
end

-- One UTF-8 code point, or nil when the string is not exactly that.
local function single_cp(s)
	if type(s) ~= 'string' or s == '' then return end
	local b = byte(s, 1)
	local size = 1
	if b >= 0xF0 then size = 4
	elseif b >= 0xE0 then size = 3
	elseif b >= 0xC0 then size = 2 end
	if size ~= #s then return end
	if size > 1 then
		for j = 2, size do
			local c = byte(s, j)
			if not c or c < 0x80 or c >= 0xC0 then return end
		end
	end
	local cp = b
	if size == 2 then
		cp = (b - 0xC0) * 64 + byte(s, 2) - 0x80
	elseif size == 3 then
		cp = (b - 0xE0) * 4096 + (byte(s, 2) - 0x80) * 64 + byte(s, 3) - 0x80
	elseif size == 4 then
		cp = (b - 0xF0) * 262144
			+ (byte(s, 2) - 0x80) * 4096
			+ (byte(s, 3) - 0x80) * 64
			+ byte(s, 4) - 0x80
	end
	return cp
end

-- Outline of the ellipse inscribed in the w×h cell box. A cell is on the
-- stroke when its center lies inside and it touches a cell that does not.
-- Caps and sides use the bar glyphs. Shoulders use that quadrant's corner.
-- The split is 7/4, about 60 degrees off the axis. The inside is left alone.
local function paint_ellipse(w, h, x, y, g)
	local rx, ry = w / 2, h / 2
	local function inside(i, j)
		if i < 1 or j < 1 or i > w or j > h then return false end
		local nx = (i - 0.5 - rx) / rx
		local ny = (j - 0.5 - ry) / ry
		return nx * nx + ny * ny <= 1
	end
	local parts = {}
	for j = 1, h do
		local run_i, run
		local function flush()
			if not run_i then return end
			insert(parts, cc.set(x + run_i - 1, y + j - 1))
			insert(parts, concat(run))
			run_i, run = nil, nil
		end
		for i = 1, w do
			local glyph
			if inside(i, j) and not (inside(i - 1, j) and inside(i + 1, j)
				and inside(i, j - 1) and inside(i, j + 1)) then
				local dx = (i - 0.5 - rx) / rx
				local dy = (j - 0.5 - ry) / ry
				local ax, ay = abs(dx), abs(dy)
				if ay * 4 >= ax * 7 then glyph = g[5]
				elseif ax * 4 >= ay * 7 then glyph = g[6]
				elseif dx < 0 and dy < 0 then glyph = g[1]
				elseif dy < 0 then glyph = g[2]
				elseif dx < 0 then glyph = g[3]
				else glyph = g[4] end
			end
			if glyph then
				if not run_i then
					run_i = i
					run = {}
				end
				insert(run, glyph)
			else
				flush()
			end
		end
		flush()
	end
	return concat(parts)
end

function nxtui.draw.eclipse(w, h, x, y, ss)
	w, h = cells(w, 2), cells(h, 2)
	if not w or not h then return end
	x, y = tonumber(x) or 1, tonumber(y) or 1
	return paint_ellipse(w, h, x, y, glyph_row(ss, 3))
end

function nxtui.draw.circle(d, x, y, ss)
	d = cells(d, 2)
	if not d then return end
	x, y = tonumber(x) or 1, tonumber(y) or 1
	return paint_ellipse(d, d, x, y, glyph_row(ss, 3))
end

function nxtui.draw.fill(x, y, w, h, char, ss)
	x, y = tonumber(x) or 1, tonumber(y) or 1
	w, h = cells(w, 1), cells(h, 1)
	if not w or not h then return end
	local glyph
	if char == nil then
		glyph = glyph_row(ss, 3)[5]
	else
		if ss ~= nil then glyph_row(ss, 3) end
		local cp = single_cp(char)
		if not cp or cp_width(cp) ~= 1 then
			error("nxtui: fill character must be one cell", 2)
		end
		glyph = char
	end
	local line = rep(glyph, w)
	local parts = {}
	for i = 0, h - 1 do
		insert(parts, cc.set(x, y + i))
		insert(parts, line)
	end
	return concat(parts)
end

function nxtui.draw.clear(x, y, w, h)
	return nxtui.draw.fill(x, y, w, h, ' ')
end

-- Terminal cells for one code point. Wide characters take 2. Joiners,
-- variation selectors, and combining marks take 0.
function cp_width(cp)
	if cp < 32 or (cp >= 0x7f and cp < 0xa0) then return 0 end
	if cp == 0x200b or cp == 0x200c or cp == 0x200d or cp == 0x2060 or cp == 0xfeff then
		return 0
	end
	if (cp >= 0xfe00 and cp <= 0xfe0f) or (cp >= 0xe0100 and cp <= 0xe01ef) then
		return 0
	end
	if (cp >= 0x0300 and cp <= 0x036f)
		or (cp >= 0x1ab0 and cp <= 0x1aff)
		or (cp >= 0x1dc0 and cp <= 0x1dff)
		or (cp >= 0x20d0 and cp <= 0x20ff)
		or (cp >= 0xfe20 and cp <= 0xfe2f)
	then return 0 end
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

-- Longest prefix of ` title ` that fits in max_cells. A short or broken
-- UTF-8 sequence is left off. The rest of the string stays intact.
local function fit_title(title, max_cells)
	if max_cells <= 0 then return '' end
	local s = ' ' .. tostring(title) .. ' '
	local n, i, len, last = 0, 1, #s, 0
	while i <= len do
		local b = byte(s, i)
		local size = 1
		if b >= 0xF0 then size = 4
		elseif b >= 0xE0 then size = 3
		elseif b >= 0xC0 then size = 2 end
		if size > 1 then
			if i + size - 1 > len then break end
			for j = 1, size - 1 do
				local c = byte(s, i + j)
				if c < 0x80 or c >= 0xC0 then
					size = 1
					break
				end
			end
		end
		local cp = b
		if size == 2 then
			cp = (b - 0xC0) * 64 + byte(s, i + 1) - 0x80
		elseif size == 3 then
			cp = (b - 0xE0) * 4096 + (byte(s, i + 1) - 0x80) * 64 + byte(s, i + 2) - 0x80
		elseif size == 4 then
			cp = (b - 0xF0) * 262144
				+ (byte(s, i + 1) - 0x80) * 4096
				+ (byte(s, i + 2) - 0x80) * 64
				+ byte(s, i + 3) - 0x80
		end
		local w = cp_width(cp)
		if n + w > max_cells then break end
		n = n + w
		i = i + size
		last = i - 1
	end
	if last < 1 then return '' end
	return sub(s, 1, last)
end

local function style_wrap(style)
	local keys = {}
	local border_color = style.color and style.color.border
	if type(border_color) == 'string' and border_color ~= '' then
		insert(keys, border_color)
	end
	if style.bold then insert(keys, 'bold') end
	if style.italic then insert(keys, 'italic') end
	if #keys == 0 then return '', '' end
	return sc(concat(keys, ' ')), sc('reset')
end

local function panel_render(self)
	if not shown[self] then return '' end
	local border = self.style.border or 0
	local prefix, suffix = style_wrap(self.style)
	if border == 0 then
		if self.title == nil then return '' end
		return concat{ prefix, cc.set(self.x, self.y), tostring(self.title), suffix }
	end
	local box = nxtui.draw.rect(self.w, self.h, self.x, self.y, border)
	if not box then return '' end
	local parts = { prefix, box, suffix }
	if self.title ~= nil and self.w > 2 then
		local title = fit_title(self.title, self.w - 2)
		if #title > 0 then
			insert(parts, prefix)
			insert(parts, cc.set(self.x + 1, self.y))
			insert(parts, title)
			insert(parts, suffix)
		end
	end
	return concat(parts)
end

local panel_methods = { render = panel_render }
setmetatable(panel_methods, { __index = shared })

nxtui.meta = {
	shared = shared,
	panel = { __index = panel_methods },
}

function nxtui.panel(opt)
	local obj = copy_opt(opt)
	shown[obj] = obj.visible and true or false
	obj.visible = nil
	return setmetatable(obj, nxtui.meta.panel)
end

---------------------------------------------------------------------------
-- Table dump. Keys are sorted. depth 0 prints {...} and does not walk.
---------------------------------------------------------------------------
local function addr_of(v, kind)
	return match(tostring(v), kind .. ': (0x%x+)') or tostring(v)
end

local function sorted_keys(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	return keys
end

local function dump_table(t, indent, depth, indent_str, seen, cycles, origin, lines, is_root)
	local address = addr_of(t, 'table')
	if is_root then
		seen[address] = true
		origin = address
		if depth == 0 then
			insert(lines, sc('bold ul c14') .. tostring(t) .. sc('b_off ul_off c8') .. ' = ' .. sc('c6') .. '{...}')
			return
		end
		insert(lines, sc('bold ul c14') .. tostring(t) .. sc('b_off ul_off c8') .. ' = ' .. sc('c6') .. '{')
	end
	local ind = rep(indent_str, indent + 1)
	for _, k in ipairs(sorted_keys(t)) do
		local v = t[k]
		local tt = type(v)
		local ks = tostring(k)
		if tt == 'table' then
			local va = addr_of(v, 'table')
			if seen[va] then
				cycles[va] = (cycles[va] or 0) + 1
				local line = ind .. sc('c14') .. ks .. sc('c8') .. ' = ' .. sc('c6') .. va
					.. '{...} ' .. sc('c8') .. 'c:' .. sc('c7') .. tostring(cycles[va])
				if va == origin then line = line .. ' ' .. sc('c11') .. '!self:origin!' end
				insert(lines, line)
			elseif depth <= 1 then
				insert(lines, ind .. sc('c14') .. ks .. sc('c8') .. ' = ' .. sc('c6') .. '{...}')
			elseif next(v) == nil then
				seen[va] = true
				insert(lines, ind .. sc('c14') .. ks .. sc('c8') .. ' = ' .. sc('c6') .. '{}')
			else
				seen[va] = true
				insert(lines, ind .. sc('c14') .. ks .. sc('c8') .. ' = ' .. sc('c6') .. va .. '{')
				dump_table(v, indent + 1, depth - 1, indent_str, seen, cycles, origin, lines, false)
				insert(lines, ind .. sc('c6') .. '}')
			end
		elseif tt == 'function' then
			insert(lines, ind .. sc('c15') .. ks .. sc('c8') .. ' = ' .. sc('c1') .. addr_of(v, 'function') .. '()')
		elseif tt == 'number' then
			insert(lines, ind .. sc('c15') .. ks .. sc('c8') .. ' = ' .. sc('c2') .. tostring(v))
		elseif tt == 'boolean' then
			insert(lines, ind .. sc('c15') .. ks .. sc('c8') .. ' = ' .. sc('c12') .. tostring(v))
		elseif tt == 'string' then
			insert(lines, ind .. sc('c15') .. ks .. sc('c8') .. " = '" .. sc('c7') .. v .. sc('c8') .. "'")
		else
			insert(lines, ind .. sc('c15') .. ks .. sc('c8') .. ' = ' .. sc('c7') .. tostring(v))
		end
	end
	if is_root then insert(lines, sc('c6') .. '}') end
end

local function scalar_line(value)
	local tt = type(value)
	local text = tostring(value)
	if tt == 'string' then return sc('c7') .. text end
	if tt == 'number' then return sc('c2') .. text end
	if tt == 'boolean' then return sc('c12') .. text end
	if tt == 'function' then return sc('c1') .. addr_of(value, 'function') .. '()' end
	return sc('c7') .. text
end

function nxtui.dump(value, opts)
	opts = opts or {}
	local indent = opts.indent or 0
	local depth = opts.depth
	if depth == nil then depth = 10 end
	depth = num(depth, 10)
	local indent_str = opts.indent_str or '   '
	local lines = {}
	if type(value) ~= 'table' then
		insert(lines, scalar_line(value))
	else
		dump_table(value, indent, depth, indent_str, {}, {}, nil, lines, true)
	end
	return concat(lines, '\r\n') .. sc('reset')
end

function nxtui.print_table(value, opts)
	io.write(nxtui.dump(value, opts) .. sc('reset') .. '\r\n')
	io.flush()
end

---------------------------------------------------------------------------
-- Spinners. render() returns the string to write. The frames live in
-- nxtui_spinners.lua. The line from the glyph to the right edge belongs
-- to the spinner (erase to end of line).
---------------------------------------------------------------------------
local spinner_data = require('nxtui_spinners')

function nxtui.spinners(name)
	if name == nil then
		local src = spinner_data.names
		local copy = {}
		for i = 1, #src do copy[i] = src[i] end
		return copy
	end
	local entry = spinner_data.frames[name]
	if not entry then
		error("nxtui: unknown spinner '" .. tostring(name) .. "'", 2)
	end
	return entry
end

local spinner_methods = {}

local function wrap_index(i, n)
	return ((i - 1) % n) + 1
end

function spinner_methods:frame(i)
	local n = #self.frames
	i = floor(num(i, 1))
	return self.frames[wrap_index(i, n)]
end

function spinner_methods:at(ms)
	local n = #self.frames
	local step = floor(num(ms, 0) / self.interval)
	return self.frames[(step % n) + 1]
end

function spinner_methods:render(i)
	if i == nil then i = self._i end
	local glyph = self:frame(i)
	local parts = {}
	if self.x ~= nil and self.y ~= nil then
		insert(parts, cc.set(self.x, self.y))
	end
	if type(self.color) == 'string' and self.color ~= '' then
		insert(parts, sc(self.color))
	end
	insert(parts, glyph)
	insert(parts, ' ')
	insert(parts, self.text or '')
	insert(parts, sc('reset'))
	insert(parts, nxterm.line.erase(0))
	return concat(parts)
end

function spinner_methods:advance()
	local n = #self.frames
	self._i = (self._i % n) + 1
	return self:render(self._i)
end

function nxtui.spinner(opt)
	opt = opt or {}
	local frames, interval
	if opt.frames ~= nil then
		if type(opt.frames) ~= 'table' or #opt.frames < 1 then
			error('nxtui: spinner needs frames', 2)
		end
		frames = opt.frames
		interval = num(opt.interval, 80)
	else
		local entry = nxtui.spinners(opt.name or 'dots')
		frames = entry.frames
		interval = opt.interval == nil and entry.interval or num(opt.interval, entry.interval)
	end
	if interval <= 0 then error('nxtui: spinner interval must be positive', 2) end
	return setmetatable({
		frames = frames,
		interval = interval,
		text = opt.text or '',
		color = opt.color,
		x = opt.x,
		y = opt.y,
		_i = 1,
	}, { __index = spinner_methods })
end

---------------------------------------------------------------------------
-- Bars. render() returns the string to write. The line from the bar to
-- the right edge belongs to the bar (erase to end of line). Drawings live
-- in nxtui_bars.lua.
---------------------------------------------------------------------------
local bar_data = require('nxtui_bars')
local min, max = math.min, math.max

local bar_names

local function bar_name_list()
	if bar_names then return bar_names end
	bar_names = {}
	for name in pairs(bar_data.draw) do bar_names[#bar_names + 1] = name end
	sort(bar_names)
	return bar_names
end

function nxtui.bars(name)
	if name == nil then
		local list = bar_name_list()
		local copy = {}
		for i = 1, #list do copy[i] = list[i] end
		return copy
	end
	if not bar_data.draw[name] then
		error("nxtui: unknown bar '" .. tostring(name) .. "'", 2)
	end
	local run = bar_data.run[name]
	return { group = bar_data.group[name], seconds = run[1], offset = run[2] }
end

local function paint_pieces(pieces)
	local parts = {}
	for i = 1, #pieces do
		local s, tone = pieces[i][1], pieces[i][2]
		if s ~= nil and s ~= '' then
			if tone == 0 then
				insert(parts, sc('dim'))
				insert(parts, s)
				insert(parts, sc('reset'))
			elseif type(tone) == 'string' then
				insert(parts, sc(tone))
				insert(parts, s)
				insert(parts, sc('reset'))
			else
				insert(parts, s)
			end
		end
	end
	return concat(parts)
end

local bar_methods = {}

function bar_methods:cycle(seconds)
	local run = bar_data.run[self.name]
	local t = num(seconds, 0)
	local u = (t / run[1] + run[2]) % 1
	return min(1, u / 0.86), max(0, (u - 0.86) / 0.14)
end

function bar_methods:render(frame, hold)
	local w = floor(num(self.width, 26))
	if w < 1 then return '' end
	local p = num(self.progress, 0)
	if p < 0 then p = 0 elseif p > 1 then p = 1 end
	local f = num(frame, 0)
	if f < 0 then f = 0 end
	local h = num(hold, 0)
	local pieces = bar_data.draw[self.name](p, w, f, h)
	local parts = {}
	if self.x ~= nil and self.y ~= nil then
		insert(parts, cc.set(self.x, self.y))
	end
	insert(parts, paint_pieces(pieces))
	insert(parts, ' ')
	insert(parts, self.text or '')
	insert(parts, sc('reset'))
	insert(parts, nxterm.line.erase(0))
	return concat(parts)
end

function nxtui.bar(opt)
	opt = opt or {}
	local name = opt.name or 'classic'
	if not bar_data.draw[name] then
		error("nxtui: unknown bar '" .. tostring(name) .. "'", 2)
	end
	return setmetatable({
		name = name,
		width = num(opt.width, 26),
		progress = num(opt.progress, 0),
		text = opt.text or '',
		x = opt.x,
		y = opt.y,
	}, { __index = bar_methods })
end

---------------------------------------------------------------------------
-- Charts. render() returns the lines to write. Drawings live in
-- nxtui_charts.lua. Tone 1 is dim, and only on a piece that contains a
-- non-space. Tone 0 is plain. There is no sleep in the library.
---------------------------------------------------------------------------
local chart_data = require('nxtui_charts')

local function paint_chart_rows(rows, x, y)
	local lines = {}
	for i = 1, #rows do
		local parts = {}
		local row = rows[i]
		for j = 1, #row do
			local s, tone = row[j][1], row[j][2]
			if s == nil then s = '' end
			if tone and tone ~= 0 and s:find('%S') then
				insert(parts, sc('dim'))
				insert(parts, s)
				insert(parts, sc('reset'))
			else
				insert(parts, s)
			end
		end
		lines[i] = concat(parts):gsub('%s+$', '')
	end
	if x ~= nil and y ~= nil then
		local parts = {}
		for i = 1, #lines do
			insert(parts, cc.set(x, y + i - 1))
			insert(parts, lines[i])
			insert(parts, nxterm.line.erase(0))
		end
		return concat(parts)
	end
	return concat(lines, '\n')
end

function nxtui.charts()
	local src = chart_data.names
	local copy = {}
	for i = 1, #src do copy[i] = src[i] end
	return copy
end

local chart_methods = {}

function chart_methods:render()
	local data = self.data
	if self.name ~= 'ring' then
		if type(data) ~= 'table' or #data == 0 then return '' end
	end
	local w = floor(num(self.width, 40))
	if w < 1 then w = 1 end
	local h = floor(num(self.height, 5))
	if h < 1 then h = 1 end
	local low, high = self.low, self.high
	if type(low) ~= 'number' then low = nil end
	if type(high) ~= 'number' then high = nil end
	local rows = chart_data.draw[self.name](data, w, h, low, high)
	return paint_chart_rows(rows, self.x, self.y)
end

function nxtui.chart(opt)
	opt = opt or {}
	local name = opt.name or 'line'
	if not chart_data.draw[name] then
		error("nxtui: unknown chart '" .. tostring(name) .. "'", 2)
	end
	local low, high = opt.low, opt.high
	if type(low) ~= 'number' then low = tonumber(low) end
	if type(high) ~= 'number' then high = tonumber(high) end
	return setmetatable({
		name = name,
		data = opt.data,
		width = num(opt.width, 40),
		height = num(opt.height, 5),
		low = low,
		high = high,
		x = opt.x,
		y = opt.y,
	}, { __index = chart_methods })
end

function nxtui.chart_demo(seconds)
	return paint_chart_rows(chart_data.demo(num(seconds, 0)))
end

---------------------------------------------------------------------------
-- Text effects. render() returns one line. The cells live in
-- nxtui_prints.lua. Tone 1 is plain. A number is a gray from the 256-color
-- ramp, 'inv' is inverse, and 'red' / 'cyan' are those palette colors.
-- There is no sleep in the library.
---------------------------------------------------------------------------
local print_data = require('nxtui_prints')
local print_known = {}
for i = 1, #print_data.names do print_known[print_data.names[i]] = true end

local function rnd_tone(x)
	return floor(x + 0.5)
end

local function paint_cells(cells)
	local parts = {}
	local i = 1
	local n = #cells
	while i <= n do
		local tone = cells[i][2]
		local j = i
		local buf = {}
		while j <= n and cells[j][2] == tone do
			buf[#buf + 1] = cells[j][1]
			j = j + 1
		end
		local s = concat(buf)
		if nxterm.strip or tone == 1 then
			insert(parts, s)
		elseif tone == 'inv' then
			insert(parts, sc('inverse'))
			insert(parts, s)
			insert(parts, sc('inverse_off'))
		else
			local idx
			if tone == 'red' then idx = 203
			elseif tone == 'cyan' then idx = 80
			else idx = 232 + rnd_tone(tone * 21) end
			insert(parts, sc('c' .. idx))
			insert(parts, s)
			insert(parts, sc('default'))
		end
		i = j
	end
	local line = concat(parts)
	if nxterm.strip then return (line:gsub('%s+$', '')) end
	return (line:gsub(' +$', ''))
end

local function paint_effect(name, text, at, tick)
	if at >= print_data.seconds(name, text) then return text end
	return paint_cells(print_data.cells(name, text, at, tick))
end

function nxtui.prints()
	local src = print_data.names
	local copy = {}
	for i = 1, #src do copy[i] = src[i] end
	return copy
end

local print_methods = {}

function print_methods:seconds()
	return print_data.seconds(self.name, self.text)
end

function print_methods:render(at, tick)
	local text = self.text
	if text == nil then text = '' end
	text = tostring(text)
	at = num(at, 0)
	if tick == nil then
		tick = floor(at * 30 + 1e-6)
	else
		tick = floor(num(tick, 0))
	end
	local line = paint_effect(self.name, text, at, tick)
	if self.x ~= nil and self.y ~= nil then
		return cc.set(self.x, self.y) .. line .. nxterm.line.erase(0)
	end
	return line
end

function nxtui.print(opt)
	opt = opt or {}
	local name = opt.name or 'typewriter'
	if not print_known[name] then
		error("nxtui: unknown print '" .. tostring(name) .. "'", 2)
	end
	local text = opt.text
	if text == nil then text = 'hello, world' end
	return setmetatable({
		name = name,
		text = text,
		x = opt.x,
		y = opt.y,
	}, { __index = print_methods })
end

function nxtui.print_demo(frame, text)
	if text == nil then text = 'hello, world' end
	text = tostring(text)
	local f = floor(num(frame, 0))
	local rows = print_data.demo(f, text)
	local lines = {}
	for i = 1, #rows do
		local name = rows[i][1]
		local label = name .. rep(' ', 13 - #name)
		local body = paint_cells(rows[i][2])
		local line
		if nxterm.strip then
			line = label .. body
		else
			line = sc('c244') .. label .. sc('default') .. body
		end
		lines[i] = (line:gsub('%s+$', ''))
	end
	return concat(lines, '\n')
end

---------------------------------------------------------------------------
-- Window edge. render() returns the lines to write. The geometry lives in
-- nxtui_border.lua. Tone 2 is the finished edge, green, and tone 3 is that
-- same edge in red when the frame failed. Tone 1 is the edge still to go,
-- dim. Tone 0 is the text inside. There is no sleep in the library.
-- nxtui.borders stays the glyph table. This frame is nxtui.border.
---------------------------------------------------------------------------
local border_data = require('nxtui_border')

local function paint_border_rows(rows, x, y)
	local lines = {}
	for i = 1, #rows do
		local parts = {}
		local row = rows[i]
		for j = 1, #row do
			local s, tone = row[j][1], row[j][2]
			if s ~= nil and s ~= '' then
				if nxterm.strip or tone == nil or tone == 0 then
					insert(parts, s)
				elseif tone == 2 then
					insert(parts, sc('green'))
					insert(parts, s)
					insert(parts, sc('default'))
				elseif tone == 3 then
					insert(parts, sc('red'))
					insert(parts, s)
					insert(parts, sc('default'))
				else
					insert(parts, sc('dim'))
					insert(parts, s)
					insert(parts, sc('b_off'))
				end
			end
		end
		lines[i] = concat(parts)
	end
	if x ~= nil and y ~= nil then
		local parts = {}
		for i = 1, #lines do
			insert(parts, cc.set(x, y + i - 1))
			insert(parts, lines[i])
			insert(parts, nxterm.line.erase(0))
		end
		return concat(parts)
	end
	return concat(lines, '\n')
end

local border_methods = {}

function border_methods:render()
	local lines = self.lines
	if type(lines) ~= 'table' then lines = {} end
	local rows = border_data.pieces(
		num(self.progress, 0),
		num(self.width, 40),
		num(self.height, 15),
		lines,
		nxtui.tobool(self.failed)
	)
	return paint_border_rows(rows, self.x, self.y)
end

function nxtui.border(opt)
	opt = opt or {}
	local lines = opt.lines
	if type(lines) ~= 'table' then lines = {} end
	return setmetatable({
		progress = num(opt.progress, 0),
		width = num(opt.width, 40),
		height = num(opt.height, 15),
		lines = lines,
		failed = nxtui.tobool(opt.failed),
		x = opt.x,
		y = opt.y,
	}, { __index = border_methods })
end

function nxtui.border_demo(seconds, failed)
	return paint_border_rows(border_data.demo(num(seconds, 0), nxtui.tobool(failed)))
end

return nxtui
