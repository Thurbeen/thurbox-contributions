local panels = require("lib.panels")
local theme = require("lib.theme")
local ui = require("lib.ui")

local NAME = "contributions"
local SLOT = "contrib"
local OPEN = "contributions.toggle"
local SHOW_KEY = "contributions.show"
local FORCE_KEY = "contributions.force"
local BARS = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }
local DAYS = { "Mo", "Tu", "We", "Th", "Fr", "Sa", "Su" }
local GRID_LEAD = 3

local held = { seen = {}, errors = {} }
local memo = {}

local function view()
  local simple = held.data and held.data.view == "simple" or false
  if state.flip then
    simple = not simple
  end
  return simple and "simple" or "detailed"
end

local function quote(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

local function script()
  return "python3 -I "
    .. quote((thurbox.ui_dir or ".") .. "/thurbox-contributions/bin/contributions")
    .. " show"
end

local function glyph(lvl, levels)
  if lvl <= 0 then
    return "·"
  end
  return BARS[math.min(8, math.ceil(lvl * 8 / math.max(1, levels)))]
end

local function split(line)
  local fields = {}
  for field in (line .. "\t"):gmatch("([^\t]*)\t") do
    fields[#fields + 1] = field
  end
  return fields
end

local function parse(out)
  if not out or not out:match("^v\t3\n") then
    return nil
  end
  local d = { forges = {}, months = {}, last7 = {} }
  for line in out:gmatch("[^\n]+") do
    local f = split(line)
    local k = f[1]
    if k == "forge" then
      d.forges[#d.forges + 1] = {
        label = f[2],
        total = tonumber(f[3]) or 0,
        week = tonumber(f[4]) or 0,
        day = tonumber(f[5]) or 0,
        approx = f[8] == "1",
        spark = f[9] or "",
        error = (f[10] or "") ~= "" and f[10] or nil,
      }
    elseif k == "months" then
      for w, name in (f[2] or ""):gmatch("(%d+):(%a+)") do
        d.months[#d.months + 1] = { week = tonumber(w), name = name }
      end
    elseif k == "scale" then
      d.scale = {}
      for n in (f[2] or ""):gmatch("%d+") do
        d.scale[#d.scale + 1] = tonumber(n)
      end
    elseif k == "last7" then
      for name, n in (f[2] or ""):gmatch("([^,:]+):(%d+)") do
        d.last7[#d.last7 + 1] = { name = name, n = tonumber(n) }
      end
    elseif k == "streak" then
      d.streak, d.longest = tonumber(f[2]) or 0, tonumber(f[3]) or 0
    elseif k == "busiest" then
      d.busiest_day, d.busiest = f[2], tonumber(f[3]) or 0
    elseif k == "warn" then
      d.warn = f[2]
    else
      d[k] = f[2]
    end
  end
  for _, key in ipairs({ "total", "week", "day", "fetched", "light" }) do
    d[key] = tonumber(d[key]) or 0
  end
  d.refreshing = (d.refreshing or "") ~= "" and d.refreshing or nil
  d.cells = d.cells or ""
  d.scale = d.scale or { 1 }
  return d
end

local function grouped(n)
  local s = tostring(math.floor(n))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

local function ago(ms, now)
  if not ms or ms <= 0 or not now then
    return "never"
  end
  local m = math.floor((now - ms) / 60000)
  if m < 1 then
    return "just now"
  elseif m < 60 then
    return m .. " min ago"
  elseif m < 48 * 60 then
    return math.floor(m / 60) .. " h ago"
  end
  return math.floor(m / 1440) .. " d ago"
end

local function palette(levels)
  local accent = theme.accent
  local p = {
    muted = { fg = theme.muted },
    text = { fg = theme.text },
    label = { fg = theme.secondary },
    strong = { fg = theme.text, bold = true },
    rule = { fg = theme.border },
    today = { fg = theme.accent_bright or theme.accent, bold = true },
    bad = { fg = theme.bad },
    accent = { fg = accent },
    levels = { [0] = { fg = theme.muted } },
  }
  for i = 1, levels do
    local amount = levels == 1 and 1 or 0.35 + 0.65 * (i - 1) / (levels - 1)
    p.levels[i] = { fg = theme.tint(accent, amount) or accent, bold = i == levels or nil }
  end
  return p
end

local function failure(got)
  if got.timed_out then
    return "fetch script timed out"
  end
  if got.state == "failed" or got.ok == false or (got.status and got.status ~= 0) then
    return got.error or (got.stderr or ""):match("([^\n]+)\n*$") or "fetch script failed"
  end
  return nil
end

local function read_one(key)
  local got = (thurbox.runs or {})[key]
  if not got or got.state == "pending" then
    return
  end
  local sig = table.concat(
    { tostring(got.state), tostring(got.status), tostring(got.timed_out), got.stdout or "" },
    "|"
  )
  if sig == held.seen[key] then
    return
  end
  held.seen[key] = sig
  local err = failure(got)
  local parsed = not err and parse(got.stdout)
  if parsed then
    held.data, held.errors[key] = parsed, nil
  else
    held.errors[key] = err or "unreadable output from the fetch script"
  end
end

local function read()
  read_one(FORCE_KEY)
  read_one(SHOW_KEY)
  held.error = held.errors[SHOW_KEY] or held.errors[FORCE_KEY]
end

local function ask()
  local refreshing = held.data and held.data.refreshing
  run(SHOW_KEY, script(), { machine = "local", ttl = refreshing and 10 or 60, timeout = 20 })
  if state.force then
    state.force = nil
    run(
      FORCE_KEY,
      script() .. " --refresh",
      { machine = "local", ttl = 1, timeout = 20, refresh = true }
    )
  end
end

local function width_of(spans)
  local used = 0
  for _, s in ipairs(spans) do
    used = used + text.width(s.text)
  end
  return used
end

local function header_lines(d, width, p, year_label)
  local parts = {
    { label = "Today", value = grouped(d.day), style = p.today },
    { label = "Week", value = grouped(d.week), style = p.strong },
    { label = year_label, value = grouped(d.total), style = p.strong },
  }
  local need = 0
  for _, part in ipairs(parts) do
    need = need + text.width(part.label) + 1 + text.width(part.value)
  end
  local gaps = width - 1 - need
  if gaps >= 6 then
    local gap = math.min(7, math.floor(gaps / 2))
    local spans = { { text = " " } }
    for i, part in ipairs(parts) do
      if i > 1 then
        local left = math.floor((gap - 1) / 2)
        spans[#spans + 1] = {
          text = string.rep(" ", left) .. "·" .. string.rep(" ", gap - 1 - left),
          style = p.muted,
        }
      end
      spans[#spans + 1] = { text = part.label .. " ", style = p.muted }
      spans[#spans + 1] = { text = part.value, style = part.style }
    end
    return { spans }
  end
  local lines = {}
  for _, part in ipairs(parts) do
    local left = " " .. part.label
    lines[#lines + 1] = {
      { text = left, style = p.muted },
      { text = string.rep(" ", math.max(1, width - text.width(left) - text.width(part.value))) },
      { text = part.value, style = part.style },
    }
  end
  return lines
end

local function months_line(d, first_week, weeks, p)
  local chars = {}
  for i = 1, weeks do
    chars[i] = " "
  end
  local free = 1
  for _, m in ipairs(d.months) do
    local col = m.week - first_week + 1
    if col >= 1 and col + 2 > weeks then
      col = weeks - 2
    end
    if col >= free and col >= 1 then
      for j = 1, 3 do
        chars[col + j - 1] = m.name:sub(j, j)
      end
      free = col + 4
    end
  end
  return { { text = string.rep(" ", GRID_LEAD) .. table.concat(chars), style = p.muted } }
end

local function grid_lines(d, width, p)
  local cells = d.cells
  local levels = #d.scale
  local total_weeks = math.floor((#cells + 6) / 7)
  local weeks = math.max(0, math.min(total_weeks, width - GRID_LEAD))
  local lines = {}
  if weeks < 4 then
    return lines, 0, total_weeks
  end
  local first_week = total_weeks - weeks
  local today_idx = #cells
  lines[#lines + 1] = months_line(d, first_week, weeks, p)
  for r = 1, 7 do
    local spans = { { text = DAYS[r] .. " ", style = p.muted } }
    local run_level, run_chars = nil, {}
    local function flush()
      if run_level ~= nil and #run_chars > 0 then
        spans[#spans + 1] =
          { text = table.concat(run_chars), style = run_level >= 0 and p.levels[run_level] or nil }
      end
      run_chars = {}
    end
    for w = first_week, total_weeks - 1 do
      local idx = w * 7 + r
      local c = cells:sub(idx, idx)
      local lvl, g = -1, " "
      if c ~= "" and c ~= "-" then
        lvl = tonumber(c) or 0
        g = glyph(lvl, levels)
      end
      if idx == today_idx then
        flush()
        run_level = nil
        local base = p.levels[lvl] or p.levels[0]
        spans[#spans + 1] = { text = g, style = { fg = base.fg, bold = true, reversed = true } }
      else
        if lvl ~= run_level then
          flush()
          run_level = lvl
        end
        run_chars[#run_chars + 1] = g
      end
    end
    flush()
    lines[#lines + 1] = spans
  end
  return lines, weeks, total_weeks
end

local function legend_lines(d, width, p)
  local levels = #d.scale
  local scale = { { text = "   less ", style = p.muted } }
  for i = 0, levels do
    scale[#scale + 1] = { text = glyph(i, levels), style = p.levels[i] }
  end
  scale[#scale + 1] = { text = " more", style = p.muted }
  if width >= 30 + levels then
    scale[#scale + 1] = { text = "    " }
    scale[#scale + 1] = { text = "█", style = { fg = theme.muted, reversed = true } }
    scale[#scale + 1] = { text = " today", style = p.muted }
  end
  local lines = { scale }
  local line, used = { { text = "   " } }, 3
  for i, lo in ipairs(d.scale) do
    local hi = d.scale[i + 1] and d.scale[i + 1] - 1
    local range = not hi and (grouped(lo) .. "+")
      or hi == lo and grouped(lo)
      or (grouped(lo) .. "–" .. grouped(hi))
    local g = glyph(i, levels)
    local w = text.width(g .. " " .. range)
    if used > 3 and used + 2 + w > width then
      lines[#lines + 1] = line
      line, used = { { text = "   " } }, 3
    end
    if used > 3 then
      line[#line + 1] = { text = "  " }
      used = used + 2
    end
    line[#line + 1] = { text = g, style = p.levels[i] }
    line[#line + 1] = { text = " " .. range, style = p.muted }
    used = used + w
  end
  if #line > 1 then
    lines[#lines + 1] = line
  end
  return lines
end

local function highlight_lines(d, width, p)
  local a = {
    { text = " Streak ", style = p.muted },
    { text = d.streak == 1 and "1 day" or (d.streak .. " days"), style = p.strong },
    { text = " · best " .. d.longest, style = p.muted },
  }
  local b = {
    { text = " Busiest ", style = p.muted },
    { text = d.busiest_day or "—", style = p.text },
    { text = " · " .. grouped(d.busiest or 0), style = p.strong },
  }
  local wa, wb = width_of(a), width_of(b)
  if wa + wb + 2 <= width then
    a[#a + 1] = { text = string.rep(" ", width - wa - wb) }
    for _, s in ipairs(b) do
      a[#a + 1] = s
    end
    return { a }
  end
  return { a, b }
end

local function spark_text(digits)
  local out = {}
  for i = 1, #digits do
    local v = tonumber(digits:sub(i, i)) or 0
    out[#out + 1] = v == 0 and " " or BARS[v]
  end
  return table.concat(out)
end

local function table_lines(d, width, p)
  local cols = { 5, 6, 7 }
  local numbers = cols[1] + cols[2] + cols[3] + 2
  local show_spark = width >= 56
  local spark_w = show_spark and 14 or 0
  local label_w = math.max(6, width - 2 - numbers - spark_w)
  local function row(label, label_style, values, value_styles, spark)
    local spans = {
      {
        text = " " .. text.pad(text.truncate(label, label_w, { side = "middle" }), label_w),
        style = label_style,
      },
    }
    for i, v in ipairs(values) do
      spans[#spans + 1] = { text = " " }
      spans[#spans + 1] = { text = text.pad(v, cols[i], "right"), style = value_styles[i] }
    end
    if show_spark and spark then
      spans[#spans + 1] = { text = "  " }
      spans[#spans + 1] = spark
    end
    return spans
  end
  local lines = {}
  lines[#lines + 1] = row(
    "Forge",
    p.muted,
    { "Today", "Week", "12 mo" },
    { p.muted, p.muted, p.muted },
    { text = "12-mo trend", style = p.muted }
  )
  local approx = false
  for _, f in ipairs(d.forges) do
    local label = f.error and ("! " .. f.label) or f.label
    approx = approx or f.approx
    lines[#lines + 1] = row(
      label,
      f.error and p.bad or p.label,
      {
        f.day > 0 and grouped(f.day) or "·",
        f.week > 0 and grouped(f.week) or "·",
        grouped(f.total),
      },
      { f.day > 0 and p.today or p.muted, f.week > 0 and p.text or p.muted, p.text },
      { text = spark_text(f.spark), style = p.accent }
    )
  end
  lines[#lines + 1] =
    { { text = " " .. string.rep("─", math.max(0, width - 2)), style = p.rule } }
  lines[#lines + 1] = row(
    "All forges",
    p.strong,
    { grouped(d.day), grouped(d.week), grouped(d.total) },
    { p.today, p.strong, p.strong },
    nil
  )
  if approx then
    lines[#lines + 1] = {
      { text = " ~ estimate: opened PRs/issues only", style = { fg = theme.muted, italic = true } },
    }
  end
  return lines
end

local function last7_lines(d, width, p)
  if #d.last7 == 0 then
    return {}
  end
  local top = 0
  for _, e in ipairs(d.last7) do
    top = math.max(top, e.n)
  end
  local name_w, num_w = 11, 6
  local bar_w = math.max(4, width - 2 - name_w - num_w)
  local lines = { { { text = " Last 7 days", style = p.muted } } }
  for i, e in ipairs(d.last7) do
    local is_today = i == #d.last7
    local len = top > 0 and math.floor(e.n / top * bar_w + 0.5) or 0
    if e.n > 0 and len == 0 then
      len = 1
    end
    lines[#lines + 1] = {
      {
        text = " " .. text.pad(is_today and "Today" or e.name, name_w),
        style = is_today and p.today or p.muted,
      },
      { text = string.rep("■", len), style = is_today and p.today or p.accent },
      { text = string.rep(" ", bar_w - len) },
      { text = text.pad(grouped(e.n), num_w, "right"), style = is_today and p.today or p.text },
    }
  end
  return lines
end

local function status_line(d, ctx, now, weeks, total_weeks, width, p)
  local parts
  if d.refreshing then
    local what = d.refreshing == "light" and "today" or "the year"
    parts = {
      {
        text = " " .. theme.spinner_frame(ctx.elapsed) .. " refreshing " .. what .. "…",
        style = p.accent,
      },
    }
  else
    local s = " Updated " .. ago(math.max(d.light or 0, d.fetched or 0), now)
    if width >= 44 then
      s = s .. " · full year " .. ago(d.fetched, now)
    end
    parts = { { text = s, style = p.muted } }
  end
  if weeks > 0 and weeks < total_weeks and width_of(parts) + 8 <= width then
    parts[#parts + 1] = { text = " · " .. weeks .. " wk", style = p.muted }
  end
  return parts
end

local function clip(line, width)
  if type(line) ~= "table" then
    return line
  end
  local out, used = {}, 0
  for _, span in ipairs(line) do
    local w = text.width(span.text)
    if used + w <= width then
      out[#out + 1] = span
      used = used + w
    else
      local room = width - used
      if room > 0 then
        out[#out + 1] = { text = text.truncate(span.text, room), style = span.style }
      end
      break
    end
  end
  return out
end

local function body(ctx, now)
  local width = math.max(0, (ctx.width or 0) - 2)
  local height = math.max(0, (ctx.height or 0) - 2)
  local d = held.data
  local p = palette(d and #d.scale or 1)
  if not d then
    local msg = held.error and { { text = " ! " .. held.error, style = p.bad } }
      or { { text = " " .. theme.spinner_frame(ctx.elapsed) .. " loading…", style = p.muted } }
    return { clip(msg, width) }
  end
  local grid, weeks, total_weeks = grid_lines(d, width, p)
  local spare = width - GRID_LEAD - weeks
  local indent = spare >= 8 and string.rep(" ", math.floor(spare / 2)) or nil
  local function shift(list)
    if not indent then
      return list
    end
    local out = {}
    for _, l in ipairs(list) do
      local shifted = { { text = indent } }
      for _, span in ipairs(l) do
        shifted[#shifted + 1] = span
      end
      out[#out + 1] = shifted
    end
    return out
  end
  local errors = {}
  for _, f in ipairs(d.forges) do
    if f.error then
      errors[#errors + 1] = { { text = " ! " .. f.label .. ": " .. f.error, style = p.bad } }
    end
  end
  if d.warn then
    errors[#errors + 1] = { { text = " ! " .. d.warn, style = p.bad } }
  end
  if held.error then
    errors[#errors + 1] = { { text = " ! " .. held.error, style = p.bad } }
  end
  local legend = weeks > 0 and shift(legend_lines(d, width - (indent and #indent or 0), p)) or {}
  local sections
  if view() == "simple" then
    sections = {
      { lines = header_lines(d, width, p, "12 months"), keep = true },
      { lines = { "" }, rank = 2 },
      { lines = shift(grid), rank = 3 },
      { lines = legend, rank = 1 },
      { lines = errors, keep = true },
    }
  else
    local recent = last7_lines(d, width, p)
    if #recent > 0 then
      table.insert(recent, 1, "")
    end
    sections = {
      { lines = header_lines(d, width, p, "12 mo"), keep = true },
      { lines = { "" }, rank = 3 },
      { lines = shift(grid), rank = 5 },
      { lines = legend, rank = 2 },
      { lines = { "" }, rank = 3 },
      { lines = highlight_lines(d, width, p), rank = 4 },
      { lines = { "" }, rank = 3 },
      { lines = table_lines(d, width, p), rank = 6 },
      { lines = errors, keep = true },
      { lines = recent, rank = 1 },
    }
  end
  local function total()
    local n = 1
    for _, s in ipairs(sections) do
      if not s.dropped then
        n = n + #s.lines
      end
    end
    return n
  end
  while total() > height do
    local pick
    for _, s in ipairs(sections) do
      if not s.keep and not s.dropped and #s.lines > 0 and (not pick or s.rank <= pick.rank) then
        pick = s
      end
    end
    if not pick then
      break
    end
    pick.dropped = true
  end
  local lines = {}
  for _, s in ipairs(sections) do
    if not s.dropped then
      for _, l in ipairs(s.lines) do
        lines[#lines + 1] = clip(l, width)
      end
    end
  end
  while #lines > math.max(0, height - 1) do
    lines[#lines] = nil
  end
  while #lines < height - 1 do
    lines[#lines + 1] = ""
  end
  lines[#lines + 1] = clip(status_line(d, ctx, now, weeks, total_weeks, width, p), width)
  return lines
end

local function render(ctx)
  if run then
    ask()
    read()
  end
  local now = thurbox.taken_at_ms and math.floor(thurbox.taken_at_ms / 60000) * 60000 or nil
  local d = held.data
  local animating = (not d) or (d and d.refreshing)
  local key = table.concat({
    tostring(d),
    tostring(held.error),
    tostring(ctx.width),
    tostring(ctx.height),
    tostring(ctx.focused),
    tostring(now),
    tostring(thurbox.theme),
    tostring(animating and math.floor((ctx.elapsed or 0) * 8) or 0),
    tostring(run ~= nil),
    view(),
  }, "|")
  if memo.key == key and memo.tree then
    return memo.tree
  end
  local content
  if not run then
    content = { { text = " needs the run capability", style = { fg = theme.bad } } }
  else
    content = body(ctx, now)
  end
  ---@type thurbox.TextNode
  local node = { type = "text", text = content }
  memo.key = key
  memo.tree = ui.panel({ title = "Contributions", focused = ctx.focused, body = node })
  return memo.tree
end

local ACTIONS = {
  ["contributions.view"] = function()
    if held.data then
      state.flip = not state.flip
    end
  end,
  ["contributions.refresh"] = function()
    state.force = true
    command(
      "message",
      { text = "contributions: refreshing today's counts (at most every 2 min)", level = "info" }
    )
  end,
}

return {
  name = NAME,
  slot = SLOT,
  order = 85,
  focusable = true,
  pure = false,
  capabilities = { "run" },
  pills = { { action = OPEN, label = "Contrib", priority = 12 } },
  keys = {
    {
      key = "f7",
      action = OPEN,
      desc = "show or hide forge contributions",
      scope = "global",
      group = "Panels",
    },
    { key = "r", action = "contributions.refresh", desc = "refresh today's contributions now" },
    { key = "v", action = "contributions.view", desc = "switch the detailed and simple views" },
  },
  commands = {
    { action = OPEN, desc = "Contributions: show or hide" },
    { action = "contributions.refresh", desc = "Contributions: refresh today's counts now" },
    { action = "contributions.view", desc = "Contributions: switch the detailed and simple views" },
  },
  render = render,
  on_action = function(action)
    if action == OPEN then
      if panels.toggle(SLOT) then
        command("focus", { text = NAME })
      end
      return true
    end
    local fn = ACTIONS[action]
    if fn then
      fn()
      return true
    end
    return false
  end,
  on_key = function(key)
    if key.ctrl or key.alt or key.cmd then
      return false
    end
    local k = key.char or key.key
    if k == "r" then
      ACTIONS["contributions.refresh"]()
      return true
    end
    if k == "v" then
      ACTIONS["contributions.view"]()
      return true
    end
    return false
  end,
}
