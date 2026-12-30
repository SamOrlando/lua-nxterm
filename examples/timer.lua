-- Usage: luajit examples/timer.lua [bar name]
local socket = require('socket')
local nxterm = require('nxterm')
local nxtui = require('nxtui')

local SECONDS = 10
local FPS = 20

local name = arg[1] or 'classic'
local ok, bar = pcall(nxtui.bar, { name = name, width = 50 })
if not ok then
	io.stderr:write("Unknown bar '", name, "'. Choose one of:\n",
		table.concat(nxtui.bars(), ' '), '\n')
	os.exit(1)
end

local function run()
	local start = socket.gettime()
	while true do
		local elapsed = math.min(socket.gettime() - start, SECONDS)
		bar.progress = elapsed / SECONDS -- 0 to 1
		bar.text = string.format('%.2f  %2ds left', bar.progress, math.ceil(SECONDS - elapsed))
		io.write('\r', bar:render(math.floor(elapsed * FPS)))
		io.flush()
		if elapsed >= SECONDS then break end
		socket.sleep(1 / FPS)
	end
end

io.write(nxterm.cursor.hide())
local finished, err = pcall(run)
io.write(nxterm.cursor.show(), '\n') -- also runs after Ctrl+C

if not finished then
	if tostring(err):find('interrupted') then os.exit(130) end
	error(err, 0)
end
