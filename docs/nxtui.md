# nxtui

`local nxtui = require('nxtui')`

Drawing helpers, spinners, bars, charts, text effects, and a window-edge progress frame built on [nxterm](reference.md). Like nxterm, the functions **return** strings. Nothing is written except `print_table`, which writes and flushes. A bad border style, an unknown spinner name, an unknown chart name, an unknown text effect, or a fill character that is not one cell raises. A box that is too small to draw returns nil.

`nxtui._VERSION` is the same string as `nxterm._VERSION`.

Setters return the widget. Getters are the same method called with no value. `false` and `0` are stored. A value that is not a number falls back as noted below. `style.border` is the exception: it is `0`, a name, or a glyph row.

## `nxtui.tobool(v)`

| Input | Result |
|-------|--------|
| `nil` | `false` |
| boolean | itself |
| number | `n ~= 0` |
| string | `false` for `0`, `false`, `f`, `no`, `n`, `off`, `disable`, `disabled` (any case) |
| anything else | `true` |

## `nxtui.panel(opt)`

Returns a panel. `opt` is copied. The table you pass is not modified.

| Field | Default |
|-------|---------|
| `x`, `y`, `z` | `1`. A non-number falls back to `1`. |
| `w`, `h` | `24` and `8`. A non-number falls back to `1`. |
| `visible` | `false` |
| `title` | `nil` |
| `style.border` | `'light'`. `0` draws no border. A name or a row from `nxtui.borders` draws that style. Anything else raises. |
| `style.bold`, `style.italic` | `false`, passed through `tobool` |
| `style.color` | `{}`. `style.color.border` is an nxterm key string used by `render` |

`visible` is not a raw field. A boolean stored under that name would hide the method. Read and write it with `:visible()`.

| Method | Set when | Get returns |
|--------|----------|-------------|
| `pos(x, y)` | `y ~= nil` | `{x, y}` |
| `size(w, h)` | `h ~= nil` | `{w, h}` |
| `width(w)`, `height(h)`, `layer(z)` | argument `~= nil` | the number |
| `border(style)` | argument `~= nil` | the style that was stored (`0`, a name, or a glyph row) |
| `bold(b)`, `italic(b)`, `visible(b)` | argument `~= nil` | the boolean |
| `color(key, value)` | `value ~= nil` | `style.color[key]` |
| `render()` | | the string to write, or `''` when hidden |

`render` draws `style.border` at `x`, `y` with size `w` by `h`. `style.color.border`, bold, and italic wrap that box in one SGR sequence, closed with a reset. A title is drawn on the top edge as ` title `, truncated to the inner width (`w - 2`) without splitting a UTF-8 sequence. `style.border == 0` draws the title at `x`, `y` and no box. `w < 2` or `h < 2` with a border draws nothing.

```lua
local p = nxtui.panel({
  x = 2, y = 2, w = 32, h = 8, visible = true, title = 'Status',
  style = { border = 'double', bold = true, color = { border = 'cyan' } },
})
p:pos(4, 3):visible(true)
io.write(p:render())
```

## `nxtui.draw`

`style` defaults to `'light'`. Pass a name from `nxtui.borders`, or the glyph row itself (`nxtui.borders.rounded`). Adding a key to `nxtui.borders` registers a style. Each row is eleven strings:

| Index | Glyph |
|-------|--------|
| 1–4 | top-left, top-right, bottom-left, bottom-right |
| 5, 6 | horizontal, vertical |
| 7–10 | left tee, right tee, bottom tee, top tee |
| 11 | cross |

`rect`, `hline`, `vline`, `circle`, and `eclipse` use indexes 1–6. `line` uses the horizontal and vertical glyphs. `fill` uses the horizontal glyph when no character is passed. The tee and the cross are there to read off the row, for example `nxtui.borders.light[11]`.

The full set:

| Group | Names |
|-------|--------|
| Lines | `light` `double` `double_h` `double_v` `rounded` `heavy` `heavy_h` `heavy_v` |
| Dashed | `dash2` `dash3` `dash4` `heavy_dash2` `heavy_dash3` `heavy_dash4` `rounded_dash` `rounded_dot` |
| Partial | `heavy_corner` `double_corner` `bevel` `rows_only` `columns_only` `corners_only` `crop_marks` `brackets` `invisible` |
| Blocks | `block` `shade_dark` `shade_medium` `shade_light` `pillars` `glitch` |
| ASCII | `ascii` `ascii_double` `ascii_round` `ascii_bevel` `ascii_dots` `ascii_star` `ascii_hash` `ascii_cloud` |
| Braille | `braille_line` `braille_solid` |
| Geometric | `diamond` `circuit` `bubble` `square` `wedge` `arc` |
| Marks | `star` `sparkle` `snow` `floral` `castle` `music` `stitch` `portal` |
| Abstract | `math` `water` `lattice` `infinity` `binary` `matrix` `runes` `stardust` |
| More | `heavy_round` `double_dot` `orbit` `shade_frame` `wave` `target` `quadrant` `braille_rule` `neon` `scanline` `chevron` `dice` `grid` `bloom` `bullet` `slash` |

| Function | Returns nil when |
|----------|------------------|
| `rect(w, h, x, y, style)` | `w < 2` or `h < 2` |
| `hline(w, x, y, style)` | `w < 1` |
| `vline(h, x, y, style)` | `h < 1` |
| `line(x1, y1, x2, y2, style)` | any coordinate is not a number |
| `circle(d, x, y, style)` | `d < 2` |
| `eclipse(w, h, x, y, style)` | `w < 2` or `h < 2` |
| `fill(x, y, w, h, char, style)` | `w < 1` or `h < 1` |
| `clear(x, y, w, h)` | `w < 1` or `h < 1` |

`x` and `y` default to `1`. The string starts with a cursor move. `vline` places one vertical glyph per row. The glyphs are uncolored. Wrap them with `nxterm.color` when you want ink. `rect` is hollow. It does not clear the inside of the box.

`circle` and `eclipse` take the size first, then the origin, same as `rect`. `fill` and `clear` take the origin first, then the size. A fractional size on these four is cut toward zero.

`line(x1, y1, x2, y2, style)` draws every cell from the first point through the second. A fractional coordinate is rounded down. On one row it matches `hline` over that span, and on one column it matches `vline`, including when the ends are reversed. A flat step uses the horizontal glyph and a steep step uses the vertical glyph. A diagonal step uses `/` and `\` when those two glyphs are one byte, and `╱` and `╲` otherwise. A style whose horizontal and vertical glyphs are the same character uses that character for every step.

`circle(d, x, y, style)` is `eclipse(d, d, x, y, style)`. `eclipse` is the outline of the ellipse inscribed in that cell box. A cell is on the stroke when its center lies inside the ellipse and it touches a cell that does not. Caps use the horizontal glyph, sides use the vertical glyph, and the shoulders use the corner for that quadrant. The inside is left as it was. The unit is the cell, so a circle is round on that grid.

`fill` repeats one cell. With no `char`, that cell is the style's horizontal glyph. `char` replaces it. It must be a single cell: a wide character, a combining mark, or more than one code point raises. `clear` writes spaces over the rectangle and stops at `w`. It does not erase the rest of the line.

```lua
io.write(nxterm.color('cyan') .. nxtui.draw.rect(20, 6, 2, 2) .. nxterm.color('reset'))
io.write(nxtui.draw.hline(20, 2, 10))
io.write(nxtui.draw.vline(6, 2, 2, 'double'))
io.write(nxtui.draw.line(2, 12, 22, 16))
io.write(nxtui.draw.rect(12, 4, 24, 2, nxtui.borders.rounded))
io.write(nxtui.draw.circle(12, 2, 2))
io.write(nxtui.draw.eclipse(24, 8, 16, 2, 'rounded'))
io.write(nxtui.draw.fill(4, 4, 6, 3, '·'))
io.write(nxtui.draw.clear(4, 4, 6, 3))
```

## `nxtui.dump(value, opts)`

Returns one colored string and ends it with a reset. `nxterm.strip` leaves the text and drops the color sequences.

| Option | Default | Meaning |
|--------|---------|---------|
| `depth` | `10` | At `0`, a table is `{...}` and is not walked. A nested table at the last level is `{...}` too. |
| `indent` | `0` | Starting indent level. Children use one level more. |
| `indent_str` | three spaces | Repeated for each level. |

Keys are sorted by `tostring`, so the text is stable. A repeated table prints its address, `c:` and a count. The count is marked `!self:origin!` when the cycle is the root. Strings, numbers, booleans, and functions use different colors (`c7`, `c2`, `c12`, `c1`).

## `nxtui.print_table(value, opts)` — *writes*

Writes `dump(value, opts)` plus a reset, a CR LF, and flushes.

## Spinners

The first 116 frames come from [cli-spinners](https://github.com/sindresorhus/cli-spinners) (Sindre Sorhus, MIT). Twenty more, from `orbit` through `slash_run`, are original. `nxtui_spinners.lua` holds the frames. `nxtui` paints them and returns the string.

| Function | Returns |
|----------|---------|
| `spinners()` | 136 names. The first 116 follow cli-spinners order and end at `done`. Then `orbit`, `meter`, `rise`, `shades`, `pies`, `square_fill`, `pips`, `notes`, `spark`, `triangles`, `cardinal`, `double_arrow`, `scan`, `pendulum`, `eq`, `comet`, `hex`, `chess`, `braille_rise`, `slash_run` |
| `spinners(name)` | `{ interval, frames }`. Unknown name raises `unknown spinner '<name>'` |
| `spinner(opt)` | a spinner object |

`spinners()` keeps that source order. `interval` is milliseconds. `frames` is the glyph list.

`spinner` takes `name` (default `dots`) or your own `frames` plus `interval` (default `80`, or the named spinner's interval). Also `text`, `color` (an nxterm key string), and optional `x`, `y`. Both coordinates are required before `render` moves the cursor. `interval` must be positive.

| Method | Result |
|--------|--------|
| `frame(i)` | glyph `i`. The index is 1-based and wraps with `((i - 1) % n) + 1`, so `0` is the last frame. |
| `at(ms)` | glyph `floor(ms / interval) % n`, so `0` is the first frame. |
| `render(i)` | string to write. `i` defaults to the current index, which starts at `1`. |
| `advance()` | moves to the next index, wrapping, and returns `render`. |

`render` is: optional `cursor.set(x, y)`, the color sequence, the glyph, a space, the text, a reset, and erase-to-end-of-line. Frames of different width replace each other because the spinner owns the rest of that line. There is no sleep in the library. Hide the cursor yourself, write the string, and wait.

With `nxterm.strip`, the color and the reset are empty. The glyph, the text, and the erase stay.

```lua
local s = nxtui.spinner({ name = 'dots', text = 'loading', color = 'cyan' })
io.write(nxterm.cursor.hide())
local t0 = os.clock()
while os.clock() - t0 < 2 do
  io.write(s:render(math.floor((os.clock() - t0) * 1000 / s.interval) + 1))
  io.flush()
  os.execute('sleep 0.08')
end
io.write(nxterm.cursor.show() .. '\n')
```

`os.clock` does not move during `sleep` on every host. A frame counter times the demo in `examples/demo.lua`.

## Bars

The scene, tqdm, zoo, and blood drawings are ported from [cli-kit `bars.js`](https://github.com/benjilx/cli-kit/blob/main/bars.js) (Ben Gordon, MIT). The ink group is original. `nxtui_bars.lua` holds the formulas. `nxtui` paints them and returns the string.

| Function | Returns |
|----------|---------|
| `bars()` | the 64 names, sorted |
| `bars(name)` | `{ group, seconds, offset }`. Unknown name raises `unknown bar '<name>'` |
| `bar(opt)` | a bar object |

`group` is `bars` (24 scenes), `tqdm` (12 character sets), `zoo` (10), `blood` (6), or `ink` (12). The ink drawers are `heavy`, `squares`, `checks`, `diamonds`, `hash`, `equals`, `braille_h`, `quarters`, `comet`, `pendulum`, `scan`, and `ladder`. `seconds` and `offset` are the timing pair: one loop takes `seconds`, and it starts `offset` of the way through.

`bar` takes `name` (default `classic`), `width` (default 26, code points), `progress` (default 0), `text`, and optional `x`, `y`. Both coordinates are required before `render` moves the cursor. A non-number width falls back to 26. `progress` is stored as given, including 0, and clamped to 0..1 when drawing. `width < 1` makes `render` return `''`.

| Method | Result |
|--------|--------|
| `render(frame, hold)` | string to write. `frame` is the tick (default 0). `hold` is 0..1 after the bar has filled (default 0). |
| `cycle(t)` | `progress, hold` for that name's timing pair. It does not draw. `u = (t / seconds + offset) % 1`, then `progress = min(1, u / 0.86)` and `hold = max(0, (u - 0.86) / 0.14)`. |

`render` is: optional `cursor.set(x, y)`, the bar, a space, the text, a reset, and erase-to-end-of-line. Piece tones use `nxterm.color`: plain text, `dim`, or `red` / `green` / `yellow` / `blue`. With `nxterm.strip`, those sequences are empty and the glyphs stay. There is no sleep in the library.

```lua
local b = nxtui.bar({ name = 'hearts', width = 26, text = 'loading' })
b.progress = done / total
io.write(b:render(frame))
```

## Window edge

The frame is ported from [cli-kit `border.js`](https://github.com/benjilx/cli-kit/blob/main/border.js) (Ben Gordon, MIT). `nxtui_border.lua` holds the geometry. `nxtui` paints it and returns the string. `nxtui.borders` is still the glyph table. This frame is `nxtui.border`.

| Function | Returns |
|----------|---------|
| `border(opt)` | a frame object |
| `border_demo(seconds, failed)` | the install picture at that time, lines joined by `\n` |

The finished part of the edge is the heavy box `┏┓┛┗━┃`. The part still to go is the rounded box `╭╮╯╰─│`. The walk starts at the top left and runs clockwise. Text sits one row down and two columns in. A line is measured in code points after SGR sequences are ignored. A line longer than the inner width is cut and ends with `…`.

`border` takes `progress` (default 0, clamped to 0..1 when drawing), `width` (default 40), `height` (default 15), `lines` (default `{}`), `failed` (default false, read with `tobool`), and optional `x`, `y`. A non-number width or height falls back to the default. At draw time both are floored. Width is at least 8 and height is at least 3. Below that minimum the picture is the minimum, so a short frame does not show the first line of text. `0` is a stored progress.

| Method | Result |
|--------|--------|
| `render()` | string to write |

`render` joins the rows with `\n` and does not add a trailing newline. With both `x` and `y` set, each row is `cursor.set(x, y + i)`, the line, and erase-to-end-of-line. One of the two leaves the string unpositioned. Tone 2 is green (`CSI 32m`, closed by `CSI 39m`). Tone 3, used when `failed` is true, is red (`CSI 31m`, closed the same way) and only the finished steps turn red. Tone 1 is dim (`CSI 2m`, closed by `CSI 22m`). Tone 0, the text, is not wrapped. `nxterm.strip` drops those sequences and keeps the glyphs.

`border_demo` is the install from the cli-kit video: 212 packages over 8 seconds. The edge eases from 12% and is full at 8 seconds. `failed` draws the stopped install at that same time, on the missing package `lodahs`. The window title and the alternate screen stay with the caller. `nxterm.title` sets the title. There is no sleep in the library.

```lua
local edge = nxtui.border({
  progress = done / total, width = 40, height = 12,
  lines = { 'npm install', 'react' },
})
io.write(edge:render() .. '\n')
io.write(nxtui.border_demo(t))
io.write(nxterm.title('npm install — 56%'))
```

## Charts

The drawings are ported from [cli-kit `charts.js`](https://github.com/benjilx/cli-kit/blob/main/charts.js) (Ben Gordon, MIT). `nxtui_charts.lua` holds the formulas. `nxtui` paints them and returns the string.

| Function | Returns |
|----------|---------|
| `charts()` | `line`, `columns`, `candles`, `heat`, `bars`, `ring`, in that order |
| `chart(opt)` | a chart object |
| `chart_demo(seconds)` | the six-up picture at that time, lines joined by `\n` |

`charts()` keeps that source order. `bars` in the list is the labeled horizontal chart. Progress bars are `nxtui.bar`.

`chart` takes `name` (default `line`), `data`, `width` (default 40), `height` (default 5), `low`, `high`, and optional `x`, `y`. A non-number width or height falls back to the default. At draw time both are floored, and a result below 1 draws at 1. `low` and `high` are the bottom and the top. Leave one out and it comes from the numbers. `0` is a stored bound. When the top is not above the bottom, the top becomes the bottom plus 1.

| `name` | `data` |
|--------|--------|
| `line`, `columns` | a list of numbers |
| `candles` | a list of `{ open, high, low, close }` |
| `heat` | a list of rows, each a list of numbers. The row count is the list, and `height` is unused |
| `bars` | a list of `{ name, number }`, one line each. `height` is unused. A missing `low` is 0 |
| `ring` | one number from 0 to 1. The picture is `height` rows. `width` is unused |

`columns` takes a missing `low` as the smaller of 0 and the smallest sample, so a positive series still has a zero baseline. An empty list renders as `''`. A ring with no number draws the track.

`render` joins the rows with `\n` and does not add a trailing newline. With both `x` and `y` set, each row is `cursor.set(x, y + i)`, the line, and erase-to-end-of-line. Trailing spaces are removed from each line. A piece with tone 1 is wrapped in `dim` when it contains a character other than space. Tone 0 stays plain. `nxterm.strip` drops the dim sequences and keeps the glyphs.

```lua
local c = nxtui.chart({ name = 'line', data = { 3, 9, 4, 7 }, width = 40, height = 5 })
io.write(c:render() .. '\n')

io.write(nxtui.chart({ name = 'ring', data = 0.65, height = 5 }):render())
io.write(nxtui.chart_demo(t))
```

`chart_demo` is the six charts from the cli-kit video. Every wave repeats inside 8 seconds. Pass the frame time in seconds.

## Print

The first twelve drawings are ported from [cli-kit `print.js`](https://github.com/benjilx/cli-kit/blob/main/print.js) (Ben Gordon, MIT). `redact`, `spark`, `mirror`, `ticker`, `spell`, `ghost`, `beacon`, and `cascade` are original. `nxtui_prints.lua` holds the formulas. `nxtui` paints them and returns the string.

| Function | Returns |
|----------|---------|
| `prints()` | `typewriter`, `flip`, `decode`, `slide`, `unfold`, `squeeze`, `wave`, `fade`, `highlight`, `shuffle`, `glitch`, `rain`, then `redact`, `spark`, `mirror`, `ticker`, `spell`, `ghost`, `beacon`, `cascade` |
| `print(opt)` | a print object |
| `print_demo(frame, text)` | one row per effect, lines joined by `\n` |

`prints()` keeps that source order.

`print` takes `name` (default `typewriter`), `text` (default `hello, world`), and optional `x`, `y`. An empty string stays empty. The length of `text` is its Unicode code points, so `hello, world` is 12 and a newline counts as one character.

`render(at, tick)` returns one line. `at` is seconds into the effect and defaults to 0. `tick` is the frame at 30 Hz. Leave it out and it is `floor(at * 30 + 1e-6)`. Passing `0` keeps that frame. `:seconds()` is how long the current text takes to finish. Once `at` has reached that, the line is the original text, trailing spaces included. Before then the cells are painted. Trailing spaces come off the painted line. With `nxterm.strip`, trailing whitespace comes off.

Tone 1 is plain text. Inverse is `CSI 7m` closed by `CSI 27m`. Red is color 203, cyan is color 80, and a gray is color `232` plus the tone rounded to an integer. Each of those runs ends with `CSI 39m` (`nxterm.color` `default`). `nxterm.strip` drops the sequences and keeps the glyphs.

With both `x` and `y` set, the line is `cursor.set(x, y)`, the text, and erase-to-end-of-line. One of the two leaves the string unpositioned. There is no sleep in the library.

```lua
local p = nxtui.print({ name = 'decode', text = 'deploying to production' })
io.write(p:render(at))
local total = p:seconds()

io.write(nxtui.print_demo(frame))
```

`print_demo` takes the 30 Hz frame. The rows loop on their own clocks. `text` defaults to `hello, world`. Each row is the name padded to 13 columns, then the effect. The label is color 244 when color is on. The whole row loses trailing whitespace.

## Demos

```sh
lua examples/nxtui.lua            # every nxtui function; a key between screens
lua examples/nxtui.lua spinner    # spinner wall; a key between pages
lua examples/nxtui.lua bar        # bar gallery; a key between pages
lua examples/nxtui.lua border     # the window edge, looping
lua examples/nxtui.lua chart      # the six charts, looping
lua examples/nxtui.lua print      # the text effects, looping
lua examples/demo.lua             # colors, a few bars, the window edge, six charts, the text effects, then every spinner
```

Both restore the cursor and leave the alternate screen on exit and on error.
