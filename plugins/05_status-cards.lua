local theme = require("lib.theme")
local ui = require("lib.ui")
local widgets = require("lib.widgets")
local session_model = require("lib.session_model")

local NAME = "status-cards"
local TREE = "sessions"
local TREE_OPEN = "sessions.open"

local GROUPS = {
  {
    title = "NEEDS YOU",
    role = "status_blocked",
    states = { blocked = true, failed = true, unreachable = true },
    wants_you = true,
  },
  {
    title = "WORKING",
    role = "status_working",
    states = { working = true, background = true, running = true },
  },
  { title = "READY FOR REVIEW", role = "status_done", states = { done = true }, wants_you = true },
  { title = "IDLE", role = "status_idle" },
}

local GAUGE_COLS = 4
local AGE_COLS = 3
local CTX_COLS = 8
local DIFF_COLS = 9
local CPU_COLS = 8
local GLYPH_GAP = 2
local FOLD_COLS = 2
local TREE_DEPTH_BASE = { flat = 1, host = 2, repo = 3 }
local MIN_TEXT_COLS = 8
local CONTEXT_WARN_RATIO = 0.7
local RIGHT_MARGIN = 1
local AGE_UNITS = {
  { below = 60, seconds = 1, suffix = "s" },
  { below = 3600, seconds = 60, suffix = "m" },
  { below = 86400, seconds = 3600, suffix = "h" },
  { below = 86400 * 100, seconds = 86400, suffix = "d" },
  { below = 86400 * 7 * 100, seconds = 86400 * 7, suffix = "w" },
  { below = 86400 * 365 * 100, seconds = 86400 * 365, suffix = "y" },
}
local COUNT_UNITS = {
  { below = 1000, scale = 1, suffix = "" },
  { below = 100000, scale = 1000, suffix = "k" },
  { below = 100000000, scale = 1000000, suffix = "m" },
}
local SLIDE_SECONDS = 0.6
local PULSE_SECONDS = 2
local PULSE_HZ = 4
local PULSE_BRIGHT = 0.35
local PULSE_DIM = 0.12
local TRACK_TINT = 0.22
local RULE_TINT = 0.35
local HINT_MARGIN = 2

local SESSION_MENU = {
  { label = "Open", action = TREE_OPEN },
  { label = "Rename", action = "sessions.rename" },
  { label = "Open in editor", action = "sessions.editor" },
  { label = "Start", action = "sessions.start" },
  { label = "Pause", action = "sessions.pause" },
  { label = "Keep alive", action = "sessions.keep_alive" },
  { label = "Restart", action = "sessions.restart" },
  { label = "Restart fresh", action = "sessions.restart_fresh" },
  "sep",
  { label = "Delete", action = "sessions.delete" },
}

local FORWARDED = {
  [NAME .. ".start"] = "sessions.start",
  [NAME .. ".pause"] = "sessions.pause",
  [NAME .. ".keep_alive"] = "sessions.keep_alive",
  [NAME .. ".restart"] = "sessions.restart",
}

local HINTS = {
  { action = NAME .. ".next_attention", label = "needs you" },
  { action = NAME .. ".density", label = "view" },
  { action = NAME .. ".tree", label = "tree" },
  { action = NAME .. ".leave", label = "back" },
}

local PAGE_CARDS_FALLBACK = 5
local page_cards = PAGE_CARDS_FALLBACK

local CURSOR_OPTS = {
  id = "id",
  steer = "selected",
  request = "focus_session",
}

local motion = { target = {}, from = {}, started = {}, status = {}, changed = {}, changed_ms = {} }

local function eased(progress)
  return 1 - (1 - progress) ^ 3
end

local function shown_y(id, now)
  local started = motion.started[id]
  if not started then
    return motion.target[id]
  end
  local progress = (now - started) / SLIDE_SECONDS
  if progress >= 1 then
    return motion.target[id]
  end
  local from, to = motion.from[id], motion.target[id]
  return math.floor(from + (to - from) * eased(progress) + 0.5)
end

local function track_motion(rows, now, mode)
  if motion.mode ~= mode then
    motion = {
      mode = mode,
      target = {},
      from = {},
      started = {},
      status = motion.status,
      changed = motion.changed,
      changed_ms = motion.changed_ms,
    }
  end
  local next_motion = {
    mode = mode,
    target = {},
    from = {},
    started = {},
    status = {},
    changed = {},
    changed_ms = {},
  }
  for _, row in ipairs(rows) do
    local session = row.session
    if session then
      local id = session.id
      local previous = motion.target[id]
      if previous and previous ~= row.y then
        next_motion.from[id] = shown_y(id, now)
        next_motion.started[id] = now
      elseif previous then
        next_motion.from[id] = motion.from[id]
        next_motion.started[id] = motion.started[id]
      end
      next_motion.target[id] = row.y
      next_motion.status[id] = session.status
      if motion.status[id] and motion.status[id] ~= session.status then
        next_motion.changed[id] = now
        next_motion.changed_ms[id] = widgets.now_ms()
      else
        next_motion.changed[id] = motion.changed[id]
        next_motion.changed_ms[id] = motion.changed_ms[id]
      end
    end
  end
  motion = next_motion
end

local function group_of(status)
  for index, group in ipairs(GROUPS) do
    if group.states == nil or group.states[status] then
      return index
    end
  end
  return #GROUPS
end

local function grouped()
  local members = {}
  for index = 1, #GROUPS do
    members[index] = {}
  end
  for _, session in ipairs(thurbox.sessions or {}) do
    local list = members[group_of(session.status)]
    list[#list + 1] = session
  end
  local cards = {}
  for _, list in ipairs(members) do
    for _, session in ipairs(list) do
      cards[#cards + 1] = session
    end
  end
  return cards, members
end

local function compact()
  return state.compact == true
end

local function age(session)
  local since = session.status_since_ms or motion.changed_ms[session.id]
  if not since then
    return ""
  end
  local seconds = math.floor(math.max(0, widgets.now_ms() - since) / 1000)
  for _, unit in ipairs(AGE_UNITS) do
    if seconds < unit.below then
      return math.floor(seconds / unit.seconds) .. unit.suffix
    end
  end
  return "99y"
end

local function measured(session_id)
  local per_session = thurbox.metrics and thurbox.metrics.sessions
  return per_session and per_session[session_id] or {}
end

local function context_ratio(session_id)
  local agent = measured(session_id).agent
  local percent = agent and agent.context_used_percent
  return percent and math.max(0, math.min(percent / 100, 1)) or nil
end

local function context_colour(ratio)
  return ratio < CONTEXT_WARN_RATIO and theme.info or theme.warn
end

local function labelled(label, value, colour)
  return {
    { text = label .. " ", style = { fg = theme.muted } },
    { text = value, style = { fg = colour } },
  }
end

local function padded_left(text, columns)
  return string.rep(" ", math.max(0, columns - widgets.len(text))) .. text
end

local function percent(value)
  return padded_left(math.floor(math.min(value, 999) + 0.5) .. "%", 4)
end

local function count(value)
  for _, unit in ipairs(COUNT_UNITS) do
    if value < unit.below then
      return math.floor(value / unit.scale) .. unit.suffix
    end
  end
  return "99m"
end

local function gauge_spans(ratio)
  local halves = math.floor(ratio * GAUGE_COLS * 2 + 0.5)
  local whole = math.floor(halves / 2)
  local half = halves % 2 == 1 and "╸" or ""
  local track_cols = GAUGE_COLS - whole - widgets.len(half)
  local colour = context_colour(ratio)
  return {
    { text = string.rep("━", whole) .. half, style = { fg = colour } },
    { text = string.rep("━", track_cols), style = { fg = theme.tint(colour, TRACK_TINT) } },
  }
end

local function place(session)
  local parts = {}
  if session.host and session.host ~= "" then
    parts[#parts + 1] = session.host
  end
  parts[#parts + 1] = session.repo or session.cwd or ""
  if session.branch and session.branch ~= "" then
    parts[#parts + 1] = session.branch
  end
  return table.concat(parts, " · ")
end

local function doing(session)
  if session.status == "blocked" and session.notification then
    return session.notification
  end
  return session.activity or session.state_why or session.status
end

local function marker(selected)
  if selected then
    return { text = "▌", style = { fg = theme.accent } }
  end
  return { text = " " }
end

local function cols(spans)
  local total = 0
  for _, span in ipairs(spans) do
    total = total + widgets.len(span.text)
  end
  return total
end

local function line(selected, lead, text, text_style, right, width)
  local gap = cols(right) > 0 and 1 or 0
  local fixed = cols({ marker(selected), lead }) + cols(right) + RIGHT_MARGIN
  local shown = widgets.truncate(text, math.max(1, width - fixed - gap))
  local spans = {
    marker(selected),
    lead,
    { text = shown, style = text_style },
    { text = string.rep(" ", math.max(0, width - fixed - widgets.len(shown))) },
  }
  for _, span in ipairs(right) do
    spans[#spans + 1] = span
  end
  spans[#spans + 1] = { text = string.rep(" ", RIGHT_MARGIN) }
  return spans
end

local function indent(columns)
  return { text = string.rep(" ", columns.lead) }
end

local function blank(columns)
  return { { text = string.rep(" ", columns) } }
end

local function joined(...)
  local spans = {}
  for _, part in ipairs({ ... }) do
    if #part > 0 then
      if #spans > 0 then
        spans[#spans + 1] = { text = " " }
      end
      for _, span in ipairs(part) do
        spans[#spans + 1] = span
      end
    end
  end
  return spans
end

local function any_session(test)
  for _, session in ipairs(thurbox.sessions or {}) do
    if test(session) then
      return true
    end
  end
  return false
end

local function has_diff(session)
  local git = session.git
  return git ~= nil and (git.insertions > 0 or git.deletions > 0)
end

local function tree_shape()
  local kinds = {}
  for _, item in ipairs(session_model.build(thurbox.sessions or {}, nil, false, true)) do
    kinds[item.kind] = true
  end
  if kinds.repo then
    return TREE_DEPTH_BASE.repo, (kinds.host and 2 or 1) + FOLD_COLS
  elseif kinds.host then
    return TREE_DEPTH_BASE.host, 1 + FOLD_COLS
  end
  return TREE_DEPTH_BASE.flat, 1
end

local function columns_for(width)
  local base, heading = tree_shape()
  local lead = base + GLYPH_GAP + 1
  local room = width - 1 - lead - RIGHT_MARGIN - 1 - MIN_TEXT_COLS
  local ctx = room >= CTX_COLS
    and any_session(function(session)
      return context_ratio(session.id) ~= nil
    end)
  local diff = room >= DIFF_COLS and any_session(has_diff)
  local cpu_room = room - (diff and DIFF_COLS + 1 or 0)
  return {
    heading = heading,
    lead = lead,
    ctx = ctx,
    gauge = ctx and room >= CTX_COLS + 1 + GAUGE_COLS,
    diff = diff,
    cpu = cpu_room >= CPU_COLS and any_session(function(session)
      return measured(session.id).cpu_percent ~= nil
    end),
    compact_ctx = ctx and room >= CTX_COLS + 1 + AGE_COLS,
  }
end

local function ctx_slot(session_id)
  local ratio = context_ratio(session_id)
  if not ratio then
    return blank(CTX_COLS)
  end
  return labelled("ctx", percent(ratio * 100), context_colour(ratio))
end

local function gauge_slot(session_id)
  local ratio = context_ratio(session_id)
  return ratio and gauge_spans(ratio) or blank(GAUGE_COLS)
end

local function cpu_slot(session_id)
  local cpu = measured(session_id).cpu_percent
  if not cpu then
    return blank(CPU_COLS)
  end
  return labelled("cpu", percent(cpu), theme.secondary)
end

local function diff_slot(git)
  if not has_diff({ git = git }) then
    return blank(DIFF_COLS)
  end
  local added = "+" .. count(git.insertions)
  local removed = " -" .. count(git.deletions)
  return {
    {
      text = padded_left(added .. removed, DIFF_COLS):sub(1, -#removed - 1),
      style = { fg = theme.role("diff_added") },
    },
    { text = removed, style = { fg = theme.role("diff_removed") } },
  }
end

local function age_slot(session)
  return { { text = padded_left(age(session), AGE_COLS), style = { fg = theme.muted } } }
end

local function headline(session, ctx, width, selected, right, columns)
  local status =
    ui.status(session.status, ctx.elapsed, ui.printing(session.id), session.status_source)
  local lead = string.rep(" ", columns.lead - GLYPH_GAP) .. status.glyph
  lead = lead .. string.rep(" ", math.max(0, columns.lead - widgets.len(lead)))
  local glyph = { text = lead, style = { fg = status.color } }
  return line(selected, glyph, session.name, { fg = theme.text, bold = true }, right, width)
end

local function title_line(session, ctx, width, selected, columns)
  return headline(session, ctx, width, selected, age_slot(session), columns)
end

local function compact_line(session, ctx, width, selected, columns)
  local right = columns.compact_ctx and joined(ctx_slot(session.id), age_slot(session))
    or age_slot(session)
  return headline(session, ctx, width, selected, right, columns)
end

local function place_line(session, width, selected, columns)
  local right = {}
  if columns.ctx then
    right = columns.gauge and joined(ctx_slot(session.id), gauge_slot(session.id))
      or ctx_slot(session.id)
  end
  return line(selected, indent(columns), place(session), { fg = theme.muted }, right, width)
end

local function activity_line(session, group, width, selected, columns)
  local tone = session.status == "blocked" and theme.role(group.role) or theme.secondary
  local right = joined(
    columns.diff and diff_slot(session.git) or {},
    columns.cpu and cpu_slot(session.id) or {}
  )
  return line(selected, indent(columns), doing(session), { fg = tone }, right, width)
end

local function header_line(group, count, width, columns)
  local colour = theme.role(group.role)
  local label = string.rep(" ", columns.heading) .. group.title .. " · " .. count .. " "
  local rule = string.rep("─", math.max(0, width - widgets.len(label) - 1))
  return {
    { text = label, style = { fg = colour, bold = true } },
    { text = rule, style = { fg = theme.tint(colour, RULE_TINT) } },
  }
end

local function card_lines(session, group, ctx, width, selected, columns)
  if compact() then
    return { compact_line(session, ctx, width, selected, columns) }
  end
  return {
    title_line(session, ctx, width, selected, columns),
    place_line(session, width, selected, columns),
    activity_line(session, group, width, selected, columns),
  }
end

local function layout(members, ctx, width, selected_id)
  local rows = {}
  local y = 0
  local spaced = not compact()
  local columns = columns_for(width)
  for index, group in ipairs(GROUPS) do
    local sessions = members[index]
    if #sessions > 0 then
      if y > 0 then
        y = y + 1
      end
      rows[#rows + 1] = { y = y, lines = { header_line(group, #sessions, width, columns) } }
      y = y + 1
      for nth, session in ipairs(sessions) do
        local selected = session.id == selected_id
        local lines = card_lines(session, group, ctx, width, selected, columns)
        rows[#rows + 1] =
          { y = y, lines = lines, session = session, group = group, selected = selected }
        y = y + #lines
        if spaced and nth < #sessions then
          y = y + 1
        end
      end
    end
  end
  return rows, y
end

local function pulse_bg(row, now)
  local changed = motion.changed[row.session.id]
  if not changed or now - changed >= PULSE_SECONDS then
    return nil
  end
  local bright = math.floor((now - changed) * PULSE_HZ) % 2 == 0
  return theme.tint(theme.role(row.group.role), bright and PULSE_BRIGHT or PULSE_DIM)
end

local function card_spans(row, spans, now)
  local bg = row.selected and theme.role("selection_bg") or pulse_bg(row, now)
  local decorated = {}
  for index, span in ipairs(spans) do
    local style = {}
    for key, value in pairs(span.style or {}) do
      style[key] = value
    end
    style.bg = bg
    if row.selected and style.fg == theme.muted then
      style.fg = theme.role("selection_fg")
    end
    decorated[index] = { text = span.text, style = style, id = row.session.id, role = "row" }
  end
  return decorated
end

local function scrolled(rows, total, height)
  local offset = state.offset or 0
  for _, row in ipairs(rows) do
    if row.selected then
      local bottom = row.y + #row.lines
      if row.y - 1 < offset then
        offset = math.max(0, row.y - 1)
      elseif bottom > offset + height then
        offset = bottom - height
      end
    end
  end
  offset = math.max(0, math.min(offset, math.max(0, total - height)))
  state.offset = offset
  return offset
end

local function paint(rows, total, height, now)
  local offset = scrolled(rows, total, height)
  local canvas = {}
  for index = 1, height do
    canvas[index] = {}
  end
  local function draw(row, y)
    for k, spans in ipairs(row.lines) do
      local at = y + k - offset
      if at >= 1 and at <= height then
        canvas[at] = row.session and card_spans(row, spans, now) or spans
      end
    end
  end
  local moving = {}
  for _, row in ipairs(rows) do
    local y = row.session and shown_y(row.session.id, now) or row.y
    if y == row.y and not row.selected then
      draw(row, y)
    else
      moving[#moving + 1] = { row = row, y = y }
    end
  end
  table.sort(moving, function(a, b)
    return not a.row.selected and b.row.selected
  end)
  for _, entry in ipairs(moving) do
    draw(entry.row, entry.y)
  end
  return { type = "text", text = canvas }
end

local function hints(width)
  local spans = {}
  for _, entry in ipairs(HINTS) do
    local chord = ui.chord(entry.action)
    if chord then
      local hint = {
        { text = " " .. ui.short_chord(chord), style = { fg = theme.hint } },
        { text = " " .. entry.label, style = { fg = theme.muted } },
      }
      if cols(spans) + cols(hint) + 1 > width - HINT_MARGIN then
        break
      end
      spans[#spans + 1] = hint[1]
      spans[#spans + 1] = hint[2]
    end
  end
  if #spans == 0 then
    return nil
  end
  spans[#spans + 1] = { text = " " }
  return spans
end

local function cursor(cards)
  return ui.cursor("cards", cards, CURSOR_OPTS)
end

local function select_card(id)
  return id ~= nil and cursor(grouped()):select_by_id(id) ~= nil
end

local function select_next_needing_you(cards, from)
  for offset = 1, #cards do
    local index = (from - 1 + offset) % #cards + 1
    if GROUPS[group_of(cards[index].status)].wants_you then
      return index
    end
  end
  return nil
end

local function declared(action)
  local registry = thurbox.registry
  for _, list in ipairs({ registry and registry.keys, registry and registry.commands }) do
    for _, row in ipairs(list or {}) do
      if row.action == action then
        return true
      end
    end
  end
  return false
end

local function tree_missing()
  if declared(TREE_OPEN) then
    return false
  end
  command("message", { text = "the session tree is not loaded", level = "error" })
  return true
end

local function contributed_entries()
  local extra = store["sessions.menu_extra"]
  if type(extra) ~= "table" then
    return {}
  end
  local owners = {}
  for owner, entries in pairs(extra) do
    if type(owner) == "string" and type(entries) == "table" then
      owners[#owners + 1] = owner
    end
  end
  table.sort(owners)
  local items = {}
  for _, owner in ipairs(owners) do
    local rule = true
    for _, entry in ipairs(extra[owner]) do
      if entry == "sep" then
        rule = true
      elseif
        type(entry) == "table"
        and type(entry.action) == "string"
        and declared(entry.action)
      then
        if rule then
          items[#items + 1] = "sep"
          rule = false
        end
        local label = type(entry.label) == "string" and entry.label or nil
        items[#items + 1] = { label = label, action = entry.action }
      end
    end
  end
  return items
end

local function open_menu_for(session, hit)
  local items = {}
  for _, entry in ipairs(SESSION_MENU) do
    if type(entry) == "table" and entry.action == "sessions.keep_alive" and session.keep_alive then
      entry = { label = "Stop keeping alive", action = entry.action }
    end
    items[#items + 1] = entry
  end
  for _, entry in ipairs(contributed_entries()) do
    items[#items + 1] = entry
  end
  store.menu = {
    at = { x = hit.screen_x, y = hit.screen_y },
    items = items,
    target = session.id,
    target_argument = "session_id",
  }
end

local function leave()
  command("focus", { text = NAME, toggle = true })
end

local function enter()
  command("focus", { text = NAME })
end

local function show_tree()
  if tree_missing() then
    return
  end
  command("focus", { text = TREE })
end

local function open_pane_menu(hit)
  store.menu = {
    at = { x = hit.screen_x, y = hit.screen_y },
    items = {
      { label = "New session", action = "new_session.open" },
      { label = "Show the tree", action = NAME .. ".tree" },
    },
  }
end

return {
  name = NAME,
  slot = "sessions",
  slot_mode = "switch",
  order = 5,
  focusable = true,
  pure = true,

  keys = {
    { key = "j", action = NAME .. ".next", desc = "next card", group = "Cards" },
    { key = "k", action = NAME .. ".previous", desc = "previous card", group = "Cards" },
    { key = "down", action = NAME .. ".next", desc = "next card", group = "Cards" },
    { key = "up", action = NAME .. ".previous", desc = "previous card", group = "Cards" },
    { key = "g", action = NAME .. ".first", desc = "first card", group = "Cards" },
    { key = "G", action = NAME .. ".last", desc = "last card", group = "Cards" },
    { key = "pageup", action = NAME .. ".page_up", desc = "a page of cards up", group = "Cards" },
    {
      key = "pagedown",
      action = NAME .. ".page_down",
      desc = "a page of cards down",
      group = "Cards",
    },
    {
      key = "enter",
      action = NAME .. ".open",
      desc = "open the session in the agent pane",
      group = "Cards",
    },
    { key = "v", action = NAME .. ".density", desc = "cards or compact rows", group = "Cards" },
    {
      key = "n",
      action = NAME .. ".next_attention",
      desc = "next session that needs you",
      group = "Cards",
    },
    { key = "s", action = NAME .. ".start", desc = "start a stopped session", group = "Cards" },
    { key = "p", action = NAME .. ".pause", desc = "pause a running session", group = "Cards" },
    {
      key = "a",
      action = NAME .. ".keep_alive",
      desc = "keep a session from pausing when idle",
      group = "Cards",
    },
    { key = "R", action = NAME .. ".restart", desc = "restart a session", group = "Cards" },
    { key = "t", action = NAME .. ".tree", desc = "show the session tree", group = "Cards" },
    {
      key = "esc",
      action = NAME .. ".leave",
      desc = "back to the pane you came from",
      group = "Cards",
    },
    {
      key = "alt+v",
      action = NAME .. ".switch",
      desc = "open the status cards; in the cards, back to where you were",
      scope = "global",
      group = "Panels",
    },
  },

  commands = {
    { action = NAME .. ".switch", desc = "open the status cards, or leave them" },
    { action = NAME .. ".next", desc = "next card" },
    { action = NAME .. ".previous", desc = "previous card" },
    { action = NAME .. ".first", desc = "first card" },
    { action = NAME .. ".last", desc = "last card" },
    { action = NAME .. ".page_up", desc = "a page of cards up" },
    { action = NAME .. ".page_down", desc = "a page of cards down" },
    { action = NAME .. ".open", desc = "open the selected session in the agent pane" },
    { action = NAME .. ".density", desc = "switch the cards between full and compact rows" },
    { action = NAME .. ".next_attention", desc = "select the next session that needs you" },
    { action = NAME .. ".start", desc = "start the selected stopped session" },
    { action = NAME .. ".pause", desc = "pause the selected running session" },
    { action = NAME .. ".keep_alive", desc = "keep the selected session from pausing when idle" },
    { action = NAME .. ".restart", desc = "restart the selected session" },
    { action = NAME .. ".tree", desc = "show the session tree in the session column" },
    { action = NAME .. ".leave", desc = "leave the status cards" },
  },

  actions = {
    {
      name = NAME .. ".select",
      desc = "select a session's card",
      effect = "ui-write",
      args = { { name = "session_id", kind = "string", required = true } },
    },
  },

  pills = { { action = NAME .. ".switch", label = "Cards", priority = 5 } },

  render = function(ctx)
    local width = math.max(0, ctx.width or 0)
    local height = math.max(0, ctx.height or 0)
    if width < 2 or height < 2 then
      return { type = "text", text = "" }
    end
    local inner_width = width - 2
    local cards, members = grouped()
    local chosen = cursor(cards)

    local content
    if #cards == 0 then
      content = {
        type = "text",
        text = ui.empty({
          title = "No sessions yet",
          width = inner_width,
          hint = "%s new session",
          hint_action = "new_session.open",
        }),
      }
    else
      local rows, total = layout(members, ctx, inner_width, chosen:id())
      page_cards = math.max(1, math.floor((height - 2) / (compact() and 1 or 4)))
      local now = ctx.elapsed or 0
      track_motion(rows, now, compact() and "compact" or "cards")
      content = paint(rows, total, height - 2, now)
    end

    local panel = ui.panel({
      title = "Sessions",
      focused = ctx.focused,
      overlay_right = {
        { text = compact() and " compact " or " cards ", style = { fg = theme.muted } },
      },
      body = content,
    })
    panel.frame.overlay.bottom_left = hints(width)
    return panel
  end,

  on_click = function(hit)
    if not hit.id or not select_card(hit.id) then
      return false
    end
    if hit.clicks == 2 then
      command("focus", { text = "agent" })
    end
    return true
  end,

  on_context = function(hit)
    if not hit.id then
      open_pane_menu(hit)
      return true
    end
    local cards = grouped()
    local at = cursor(cards):select_by_id(hit.id)
    if at == nil then
      return false
    end
    open_menu_for(cards[at], hit)
    return true
  end,

  on_action = function(action, args)
    if action == NAME .. ".select" then
      if not select_card(args and args.session_id) then
        command("message", { text = "that session is gone", level = "error" })
      end
      return true
    end
    if action == NAME .. ".switch" then
      if thurbox.focus == NAME then
        leave()
      else
        enter()
      end
      return true
    end
    if action == NAME .. ".leave" then
      leave()
      return true
    end
    if action == NAME .. ".tree" then
      show_tree()
      return true
    end
    if action == NAME .. ".density" then
      state.compact = not compact()
      return true
    end
    local cards = grouped()
    if #cards == 0 then
      return false
    end
    local chosen = cursor(cards)
    if action == NAME .. ".next" then
      chosen:move(1)
    elseif action == NAME .. ".previous" then
      chosen:move(-1)
    elseif action == NAME .. ".first" then
      chosen:select(1)
    elseif action == NAME .. ".last" then
      chosen:select(#cards)
    elseif action == NAME .. ".page_up" then
      chosen:select(math.max(1, chosen.index - page_cards))
    elseif action == NAME .. ".page_down" then
      chosen:select(math.min(#cards, chosen.index + page_cards))
    elseif action == NAME .. ".open" then
      command("focus", { text = "agent" })
    elseif action == NAME .. ".next_attention" then
      local found = select_next_needing_you(cards, chosen.index)
      if found then
        chosen:select(found)
      else
        command("message", { text = "no sessions need you" })
      end
    elseif FORWARDED[action] then
      if tree_missing() then
        return true
      end
      command("action", { text = FORWARDED[action], session = chosen:id() })
    else
      return false
    end
    return true
  end,
}
