# nxtui

`local nxtui = require('nxtui')`

Drawing helpers, spinners, and bars built on [nxterm](reference.md). Like nxterm, the functions **return** strings. Nothing is written except `print_table`, which writes and flushes. A bad border style or an unknown spinner name raises. A box that is too small to draw returns nil.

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

`rect`, `hline`, and `vline` use indexes 1–6. The tee and the cross are there to read off the row, for example `nxtui.borders.light[11]`.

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

| Function | Returns nil when |
|----------|------------------|
| `rect(w, h, x, y, style)` | `w < 2` or `h < 2` |
| `hline(w, x, y, style)` | `w < 1` |
| `vline(h, x, y, style)` | `h < 1` |

`x` and `y` default to `1`. The string starts with a cursor move. `vline` places one vertical glyph per row. The glyphs are uncolored. Wrap them with `nxterm.color` when you want ink. `rect` is hollow. It does not clear the inside of the box.

```lua
io.write(nxterm.color('cyan') .. nxtui.draw.rect(20, 6, 2, 2) .. nxterm.color('reset'))
io.write(nxtui.draw.hline(20, 2, 10))
io.write(nxtui.draw.vline(6, 2, 2, 'double'))
io.write(nxtui.draw.rect(12, 4, 24, 2, nxtui.borders.rounded))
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

The frames come from [cli-spinners](https://github.com/sindresorhus/cli-spinners) (Sindre Sorhus, MIT). `spinners.json` in the repository is the source. `nxtui.load_spinners(path)` parses that file. With no `path`, the loader reads `spinners.json` beside `nxtui.lua`, then the raw JSON shipped in `nxterm_spinners.lua` so an installed rock still works.

The parser accepts JSON objects, arrays, strings, numbers, and `true` / `false` / `null`, including the usual string escapes and BMP `\uXXXX`. Each entry must be an object with a positive `interval` (milliseconds) and a non-empty array of strings. Anything else raises, and the message names the spinner.

| Function | Returns |
|----------|---------|
| `load_spinners(path)` | `{ [name] = { interval = n, frames = { ... } } }` |
| `spinners()` | the cached map |
| `spinners(name)` | one entry, or an error `unknown spinner '<name>'` |
| `spinner(opt)` | a spinner object |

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

The drawings are ported from [cli-kit `bars.js`](https://github.com/benjilx/cli-kit/blob/main/bars.js) (Ben Gordon, MIT). `nxtui_bars.lua` holds the formulas. `nxtui` paints them and returns the string.

| Function | Returns |
|----------|---------|
| `bars()` | the 52 names, sorted |
| `bars(name)` | `{ group, seconds, offset }`. Unknown name raises `unknown bar '<name>'` |
| `bar(opt)` | a bar object |

`group` is `bars` (24 scenes), `tqdm` (12 character sets), `zoo` (10), or `blood` (6). `seconds` and `offset` are the timing pair from cli-kit: one loop takes `seconds`, and it starts `offset` of the way through.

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

## Demos

```sh
lua examples/nxtui.lua            # every nxtui function; a key between screens
lua examples/nxtui.lua spinner    # spinner wall; a key between pages
lua examples/nxtui.lua bar        # bar gallery; a key between pages
lua examples/demo.lua             # colors, a few bars, then every spinner
```

Both restore the cursor and leave the alternate screen on exit and on error.
