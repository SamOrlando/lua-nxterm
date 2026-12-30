rockspec_format = "3.0"
package = "lua-nxterm"
version = "0.4.0-1"
source = {
   url = "git+https://github.com/SamOrlando/lua-nxterm.git",
   tag = "v0.4.0",
}
description = {
   summary = "Terminal escape sequences, cursor control, colours and a small UI layer in pure Lua",
   detailed = "ANSI/VT escape sequences for cursor movement, screen and line control, modes, mouse, OSC helpers (title, hyperlinks, progress) and SGR styling with 16/256/truecolor support, fluent chaining, %{} embedding and NO_COLOR handling. nxtui adds panels, box drawing, a colored table dump, cli-spinners frames, cli-kit progress bars, a cli-kit window-edge frame, cli-kit charts and cli-kit text effects.",
   homepage = "https://github.com/SamOrlando/lua-nxterm",
   license = "MIT",
   labels = { "terminal", "ansi", "color", "escape-sequences", "cli" },
}
dependencies = { "lua >= 5.1, < 5.5" }
build = {
   type = "builtin",
   modules = {
      nxterm = "nxterm.lua",
      nxtui = "nxtui.lua",
      nxtui_spinners = "nxtui_spinners.lua",
      nxtui_bars = "nxtui_bars.lua",
      nxtui_border = "nxtui_border.lua",
      nxtui_charts = "nxtui_charts.lua",
      nxtui_prints = "nxtui_prints.lua",
   },
   copy_directories = { "docs", "examples" },
}
test = { type = "command", command = "lua tests/test.lua && lua tests/test_nxtui.lua" }
