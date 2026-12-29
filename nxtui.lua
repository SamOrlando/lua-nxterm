--- lua-nxtui: panels, box drawing, table dump, spinners and bars for nxterm.
-- https://github.com/SamOrlando/lua-nxterm  (MIT, Copyright (c) 2024-2026 Sam Orlando)
-- Spinner frames: https://github.com/sindresorhus/cli-spinners (MIT, Sindre Sorhus)
-- Bar drawings: https://github.com/benjilx/cli-kit/blob/main/bars.js (MIT, Ben Gordon)

local nxtui = {
	_VERSION     = 'lua-nxterm 0.4.0',
	_DESCRIPTION = 'Panels, box drawing, table dump, spinners and bars on top of nxterm',
	_COPYRIGHT   = 'Copyright (C) Sam Orlando 2024-2026 - MIT',
}

local byte, char, match, sub, rep, lower =
	string.byte, string.char, string.match, string.sub, string.rep, string.lower
local insert, concat, sort = table.insert, table.concat, table.sort
local tonumber, tostring, type = tonumber, tostring, type
local pairs, ipairs, next = pairs, ipairs, next
local setmetatable, getmetatable = setmetatable, getmetatable
local floor = math.floor
local open = io.open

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

-- Fit ` title ` into max_bytes without splitting a UTF-8 sequence.
local function fit_title(title, max_bytes)
	local s = ' ' .. tostring(title) .. ' '
	if #s <= max_bytes then return s end
	if max_bytes <= 0 then return '' end
	local i = max_bytes
	while i > 0 do
		local b = byte(s, i)
		if not b or b < 128 or b >= 192 then break end
		i = i - 1
	end
	if i > 0 then
		local b = byte(s, i)
		if b and b >= 192 then i = i - 1 end
	end
	if i < 1 then return '' end
	return sub(s, 1, i)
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
-- JSON (objects, arrays, strings, numbers, true/false/null). Enough for
-- spinners.json, including \\ \" and \uXXXX (BMP).
---------------------------------------------------------------------------
local json_null = {}

local function utf8_bmp(cp)
	if cp < 0x80 then return char(cp) end
	if cp < 0x800 then
		return char(0xC0 + floor(cp / 64), 0x80 + (cp % 64))
	end
	return char(
		0xE0 + floor(cp / 4096),
		0x80 + (floor(cp / 64) % 64),
		0x80 + (cp % 64))
end

local function json_decode(s)
	local i, n = 1, #s
	local reason
	local function fail(msg)
		reason = 'byte ' .. i .. ': ' .. msg
		error(reason)
	end
	local function peek() return sub(s, i, i) end
	local function skip()
		while i <= n do
			local c = peek()
			if c ~= ' ' and c ~= '\t' and c ~= '\n' and c ~= '\r' then break end
			i = i + 1
		end
	end
	local parse_value

	local function parse_string()
		i = i + 1
		local out = {}
		while i <= n do
			local c = peek()
			if c == '"' then
				i = i + 1
				return concat(out)
			end
			if c == '\\' then
				local e = sub(s, i + 1, i + 1)
				if e == '"' or e == '\\' or e == '/' then
					insert(out, e)
					i = i + 2
				elseif e == 'b' then insert(out, '\8'); i = i + 2
				elseif e == 'f' then insert(out, '\12'); i = i + 2
				elseif e == 'n' then insert(out, '\n'); i = i + 2
				elseif e == 'r' then insert(out, '\r'); i = i + 2
				elseif e == 't' then insert(out, '\t'); i = i + 2
				elseif e == 'u' then
					local hex = sub(s, i + 2, i + 5)
					local cp = match(hex, '^%x%x%x%x$') and tonumber(hex, 16)
					if not cp then fail('bad unicode escape') end
					insert(out, utf8_bmp(cp))
					i = i + 6
				else
					fail('bad string escape')
				end
			else
				insert(out, c)
				i = i + 1
			end
		end
		fail('unterminated string')
	end

	local function parse_number()
		local start = i
		if peek() == '-' then i = i + 1 end
		if peek() == '0' then
			i = i + 1
		elseif match(peek(), '%d') then
			while match(peek(), '%d') do i = i + 1 end
		else
			fail('expected value')
		end
		if peek() == '.' then
			i = i + 1
			if not match(peek(), '%d') then fail('bad number') end
			while match(peek(), '%d') do i = i + 1 end
		end
		local e = peek()
		if e == 'e' or e == 'E' then
			i = i + 1
			local sign = peek()
			if sign == '+' or sign == '-' then i = i + 1 end
			if not match(peek(), '%d') then fail('bad number') end
			while match(peek(), '%d') do i = i + 1 end
		end
		local v = tonumber(sub(s, start, i - 1))
		if not v then fail('bad number') end
		return v
	end

	local function parse_lit(word, value)
		if sub(s, i, i + #word - 1) ~= word then fail('expected value') end
		i = i + #word
		return value
	end

	local array_mt = { is_json_array = true }

	local function parse_array()
		i = i + 1
		local a = setmetatable({}, array_mt)
		skip()
		if peek() == ']' then i = i + 1 return a end
		local k = 1
		while true do
			a[k] = parse_value()
			k = k + 1
			skip()
			local c = peek()
			if c == ',' then
				i = i + 1
				skip()
			elseif c == ']' then
				i = i + 1
				return a
			else
				fail('expected comma or ]')
			end
		end
	end

	local function parse_object()
		i = i + 1
		local o = {}
		skip()
		if peek() == '}' then i = i + 1 return o end
		while true do
			skip()
			if peek() ~= '"' then fail('expected object key') end
			local key = parse_string()
			skip()
			if peek() ~= ':' then fail('expected colon') end
			i = i + 1
			o[key] = parse_value()
			skip()
			local c = peek()
			if c == ',' then
				i = i + 1
			elseif c == '}' then
				i = i + 1
				return o
			else
				fail('expected comma or }')
			end
		end
	end

	function parse_value()
		skip()
		if i > n then fail('unexpected end') end
		local c = peek()
		if c == '"' then return parse_string() end
		if c == '{' then return parse_object() end
		if c == '[' then return parse_array() end
		if c == 't' then return parse_lit('true', true) end
		if c == 'f' then return parse_lit('false', false) end
		if c == 'n' then return parse_lit('null', json_null) end
		return parse_number()
	end

	local function run()
		local value = parse_value()
		skip()
		if i <= n then fail('trailing data') end
		return value
	end

	local ok, value = pcall(run)
	if not ok then return nil, reason or tostring(value) end
	return value
end

local function is_json_array(t)
	local mt = getmetatable(t)
	return type(mt) == 'table' and mt.is_json_array == true
end

local function validate_spinners(data)
	if data == json_null or type(data) ~= 'table' or is_json_array(data) then
		error('nxtui: spinners root must be an object', 2)
	end
	local out = {}
	for name, entry in pairs(data) do
		local function bad(msg)
			error("nxtui: spinner '" .. tostring(name) .. "' " .. msg, 2)
		end
		if type(entry) ~= 'table' or is_json_array(entry) or entry == json_null then
			bad('must be an object')
		end
		if type(entry.interval) ~= 'number' or entry.interval ~= entry.interval or entry.interval <= 0 then
			bad('needs a positive interval')
		end
		if type(entry.frames) ~= 'table' or not is_json_array(entry.frames) then
			bad('needs a frames array')
		end
		local frames = {}
		local count = #entry.frames
		if count < 1 then bad('needs a non-empty frames array') end
		for i = 1, count do
			if type(entry.frames[i]) ~= 'string' then
				bad('frame ' .. i .. ' must be a string')
			end
			frames[i] = entry.frames[i]
		end
		out[name] = { interval = entry.interval, frames = frames }
	end
	return out
end

local function read_all(path)
	local f, err = open(path, 'rb')
	if not f then return nil, err end
	local text = f:read('*a')
	f:close()
	return text
end

local function module_dir()
	local src = debug.getinfo(1, 'S').source
	if sub(src, 1, 1) ~= '@' then return end
	return match(src, '^@(.*)[/\\]')
end

local spinner_cache

function nxtui.load_spinners(path)
	local text, err
	if path ~= nil then
		text, err = read_all(path)
		if not text then error('nxtui: cannot read spinners: ' .. tostring(err), 2) end
	else
		local dir = module_dir()
		if dir then text = read_all(dir .. '/spinners.json') end
		if not text then
			local ok, embedded = pcall(require, 'nxterm_spinners')
			if ok and type(embedded) == 'string' then
				text = embedded
			else
				error('nxtui: spinners.json not found beside nxtui.lua and nxterm_spinners is unavailable', 2)
			end
		end
	end
	local data, jerr = json_decode(text)
	if not data then error('nxtui: spinner JSON is not valid (' .. tostring(jerr) .. ')', 2) end
	local map = validate_spinners(data)
	if path == nil then spinner_cache = map end
	return map
end

function nxtui.spinners(name)
	if not spinner_cache then spinner_cache = nxtui.load_spinners() end
	if name == nil then return spinner_cache end
	local entry = spinner_cache[name]
	if not entry then error("nxtui: unknown spinner '" .. tostring(name) .. "'", 2) end
	return entry
end

---------------------------------------------------------------------------
-- Spinner. render() returns the string to write. The line from the glyph
-- to the right edge belongs to the spinner (erase to end of line).
---------------------------------------------------------------------------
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

return nxtui
