--[[
  workout.lua - Gym workout logger for Rockbox
  Built for the iPod Video (5G / 5.5G); runs on any target with Lua support.

  Usage
    - Copy this file to the iPod (e.g. /workout/workout.lua) and open it
      from the Rockbox file browser.
    - Wheel:  navigate / adjust values
    - Select: confirm / move to the next field
    - Menu:   go back

  Files (created automatically)
    /workout/workout.csv     -> every entry:
                                date,time,routine,exercise,set,weight_kg,reps,minutes,km
    /workout/exercises.txt   -> routines and exercises (editable on a PC)
    /workout/water.csv       -> water intake: date,time,ml

  exercises.txt format
    [Routine name]
    Exercise name        | 4x8-12    | 90      <- name | goal | rest (s)
    Cardio: Incline walk | 25-30 min           <- "Cardio:" = time/distance

  Note: Rockbox Lua only has integer numbers, so weight and distance are
  stored internally in tenths (425 = 42.5 kg, 52 = 5.2 km).
]]

require("actions")

---------------------------------------------------------------- settings
local DIR          = "/workout"
local CSV          = DIR .. "/workout.csv"
local EX_FILE      = DIR .. "/exercises.txt"
local HEADER       = "date,time,routine,exercise,set,weight_kg,reps,minutes,km"
local WEIGHT_STEP  = 10    -- tenths of a kg per click: 10 = 1 kg, 5 = 0.5 kg, 25 = 2.5 kg
local START_WEIGHT = 200   -- starting weight for a new exercise (20.0 kg)
local DEFAULT_REPS = 10
local DEFAULT_REST = 90    -- seconds, when the file doesn't say
local DEFAULT_MIN  = 30    -- starting minutes for a new cardio
local REST_BEEP    = true  -- beep when the rest time is over
local WATER_CSV    = DIR .. "/water.csv"
local WATER_GOAL   = 2500  -- daily water goal in ml
local WATER_STEP   = 50    -- ml per click
local WATER_CUP    = 250   -- starting amount per drink

local DEFAULT_FILE = {
  "[Upper A]",
  "Bench press       | 4x8-10  | 90",
  "Lat pulldown      | 4x8-12  | 90",
  "Overhead press    | 3x10-12 | 90",
  "Cardio: Incline walk | 25-30 min",
  "",
  "[Lower A]",
  "Squat             | 4x8-10  | 120",
  "Leg curl          | 4x10-12 | 90",
  "Calf raise        | 4x12-15 | 60",
  "",
  "[Run]",
  "Cardio: Easy run  | 35-45 min",
}

local A   = rb.actions
local CTX = rb.contexts.CONTEXT_STD

---------------------------------------------------------------- helpers
local function trim(s) return (string.match(s or "", "^%s*(.-)%s*$")) end
local function sanitize(s) return (string.gsub(s or "", ",", ";")) end
local function pad2(n) if n < 10 then return "0" .. n end return tostring(n) end
local function mmss(s) return math.floor(s / 60) .. ":" .. pad2(s % 60) end

-- integer tenths -> "42.5"
local function fmt10(v)
  local i = math.floor(v / 10)
  return tostring(i) .. "." .. tostring(v - i * 10)
end

-- "42.5" / "42,5" / "42" -> 425 ; "" -> nil
local function parse10(s)
  local i, d = string.match(s or "", "^%s*(%d+)[%.,]?(%d?)")
  if not i then return nil end
  return tonumber(i) * 10 + (tonumber(d) or 0)
end

local function split_on(line, sep)
  local t = {}
  for f in string.gmatch(line .. sep, "([^" .. sep .. "]*)" .. sep) do t[#t + 1] = f end
  return t
end

local function now_parts()
  local ok1, d = pcall(os.date, "%Y-%m-%d")
  local ok2, h = pcall(os.date, "%H:%M")
  if ok1 and ok2 and type(d) == "string" and type(h) == "string" then
    return d, h
  end
  return "no-date", "00:00"
end

local function splash(msg, secs)
  rb.splash(math.floor(rb.HZ * (secs or 1)), msg)
end

local function beep()
  if REST_BEEP then pcall(rb.beep_play, 1000, 200, 1500) end
end

---------------------------------------------------------------- files
local function ensure_dir() pcall(rb.mkdir, DIR) end

local function read_lines(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local lines = {}
  while true do
    local l = f:read("*l")
    if not l then break end
    l = string.gsub(l, "\r$", "")
    lines[#lines + 1] = l
  end
  f:close()
  return lines
end

local function write_lines(path, lines)
  local f = io.open(path, "w")
  if not f then return false end
  for _, l in ipairs(lines) do f:write(l .. "\n") end
  f:close()
  return true
end

---------------------------------------------------------------- data
-- record: {date, time, routine, ex, set, cardio, w, reps, min, km}
local records  = {}
local routines = {}   -- { {name=, items={ {name, goal, rest, sets, cardio} } } }

local function rec_to_line(r)
  local w, reps, min, km = "", "", "", ""
  if r.cardio then
    min = tostring(r.min)
    if r.km and r.km > 0 then km = fmt10(r.km) end
  else
    w, reps = fmt10(r.w), tostring(r.reps)
  end
  return table.concat({ r.date, r.time, r.routine, r.ex, tostring(r.set),
                        w, reps, min, km }, ",")
end

local function load_records()
  records = {}
  local lines = read_lines(CSV)
  if not lines then return end
  for _, l in ipairs(lines) do
    if not string.find(l, "^date,") then
      local f = split_on(l, ",")
      if #f >= 9 then
        local r = { date = f[1], time = f[2], routine = f[3], ex = f[4],
                    set = tonumber(f[5]) or 1 }
        if f[8] ~= "" then
          r.cardio = true
          r.min = tonumber(f[8])
          r.km = parse10(f[9]) or 0
          if r.min then records[#records + 1] = r end
        else
          r.w, r.reps = parse10(f[6]), tonumber(f[7])
          if r.w and r.reps then records[#records + 1] = r end
        end
      end
    end
  end
end

local function save_all()
  ensure_dir()
  local lines = { HEADER }
  for _, r in ipairs(records) do lines[#lines + 1] = rec_to_line(r) end
  return write_lines(CSV, lines)
end

local function append_record(r)
  ensure_dir()
  local existing = io.open(CSV, "r")
  if existing then existing:close() end
  local f = io.open(CSV, "a")
  if not f then return save_all() end          -- records already contains r
  if not existing then f:write(HEADER .. "\n") end
  f:write(rec_to_line(r) .. "\n")
  f:close()
  return true
end

local function parse_routines(lines)
  routines = {}
  local cur = nil
  for _, raw in ipairs(lines) do
    local l = trim(raw)
    if l ~= "" and string.sub(l, 1, 1) ~= "#" then
      local hdr = string.match(l, "^%[(.-)%]$")
      if hdr then
        cur = { name = sanitize(trim(hdr)), items = {} }
        routines[#routines + 1] = cur
      else
        if not cur then
          cur = { name = "All exercises", items = {} }
          routines[#routines + 1] = cur
        end
        local p = split_on(l, "|")
        local name = trim(p[1])
        local cardio = false
        local stripped = string.match(name, "^[Cc][Aa][Rr][Dd][Ii][Oo]:%s*(.+)$")
        if stripped then cardio, name = true, trim(stripped) end
        local goal = trim(p[2] or "")
        cur.items[#cur.items + 1] = {
          name   = sanitize(name),
          goal   = goal,
          rest   = tonumber(trim(p[3] or "")) or DEFAULT_REST,
          sets   = (not cardio) and tonumber(string.match(goal, "^(%d+)%s*[xX]")) or nil,
          cardio = cardio,
        }
      end
    end
  end
  -- drop empty routines
  local kept = {}
  for _, r in ipairs(routines) do if #r.items > 0 then kept[#kept + 1] = r end end
  routines = kept
end

local function load_routines()
  local lines = read_lines(EX_FILE)
  if lines then parse_routines(lines) end
  if not lines or #routines == 0 then
    ensure_dir()
    write_lines(EX_FILE, DEFAULT_FILE)
    parse_routines(DEFAULT_FILE)
  end
end

-- entries for an exercise today + its most recent entry (any day)
local function ex_status(name, date)
  local n, last, today = 0, nil, {}
  for _, r in ipairs(records) do
    if r.ex == name then
      last = r
      if r.date == date then n = n + 1; today[#today + 1] = r end
    end
  end
  return n, last, today
end

local function describe(r)
  if r.cardio then
    local s = r.ex .. " " .. r.min .. " min"
    if r.km and r.km > 0 then s = s .. " " .. fmt10(r.km) .. " km" end
    return s
  end
  return r.ex .. " S" .. r.set .. " " .. fmt10(r.w) .. "x" .. r.reps
end

---------------------------------------------------------------- drawing
local W = rb.LCD_WIDTH or 320
local H = rb.LCD_HEIGHT or 240
local _, FH = rb.lcd_getstringsize("Ag")
if not FH or FH <= 0 then FH = 12 end
local LINE = FH + 2
local BODY_Y = LINE + 8

local function draw_screen(title, lines, footer)
  rb.lcd_clear_display()
  rb.lcd_putsxy(4, 3, title)
  pcall(rb.lcd_hline, 0, W - 1, LINE + 4)
  local y = BODY_Y
  for _, l in ipairs(lines) do
    rb.lcd_putsxy(4, y, l)
    y = y + LINE
  end
  if footer then rb.lcd_putsxy(4, H - LINE, footer) end
  rb.lcd_update()
end

local function visible_rows()
  return math.floor((H - BODY_Y - LINE - 4) / LINE)
end

local function is_next(a) return a == A.ACTION_STD_NEXT or a == A.ACTION_STD_NEXTREPEAT end
local function is_prev(a) return a == A.ACTION_STD_PREV or a == A.ACTION_STD_PREVREPEAT end

-- scrollable list; returns the chosen index or nil (Menu)
local function choose(title, items, sel, footer)
  if #items == 0 then return nil end
  sel = math.max(1, math.min(sel or 1, #items))
  local top, rows = 1, visible_rows()
  while true do
    if sel < top then top = sel end
    if sel > top + rows - 1 then top = sel - rows + 1 end
    local lines = {}
    for i = top, math.min(#items, top + rows - 1) do
      lines[#lines + 1] = (i == sel and "> " or "   ") .. items[i]
    end
    draw_screen(title, lines, footer)
    local a = rb.get_action(CTX, -1)
    if is_next(a) then
      if sel < #items then sel = sel + 1 end
    elseif is_prev(a) then
      if sel > 1 then sel = sel - 1 end
    elseif a == A.ACTION_STD_OK then
      return sel
    elseif a == A.ACTION_STD_CANCEL then
      return nil
    end
  end
end

---------------------------------------------------------------- logging
local function save_entry(r)
  records[#records + 1] = r
  if append_record(r) then return true end
  table.remove(records)
  splash("Error saving to " .. CSV, 2)
  return false
end

local function log_strength(it, routine)
  local date = now_parts()
  local n, last, today = ex_status(it.name, date)
  local goal_reps = string.match(it.goal, "[xX]%s*(.+)$") or it.goal
  local w    = last and last.w or START_WEIGHT
  local reps = last and last.reps
               or tonumber(string.match(goal_reps, "^(%d+)")) or DEFAULT_REPS
  local field = 1                 -- 1 weight, 2 reps, 3 save
  local rest_start, beeped = nil, false

  while true do
    local function mark(i) return field == i and "> " or "   " end
    local head = "Set " .. (n + 1) .. (it.sets and ("/" .. it.sets) or "")
    if goal_reps ~= "" then head = head .. "   goal: " .. goal_reps end
    local lines = {
      head,
      mark(1) .. "Weight: " .. fmt10(w) .. " kg",
      mark(2) .. "Reps:   " .. reps,
      mark(3) .. "[ Save set ]",
      "",
    }
    if rest_start then
      local s = math.floor((rb.current_tick() - rest_start) / rb.HZ)
      local txt = "Rest: " .. mmss(s)
      if it.rest > 0 then
        if s >= it.rest then
          txt = txt .. "  - GO!"
          if not beeped then beep(); beeped = true end
        else
          txt = txt .. " / " .. mmss(it.rest)
        end
      end
      lines[#lines + 1] = txt
    end
    local first = math.max(1, #today - 2)
    for i = first, #today do
      local r = today[i]
      lines[#lines + 1] = "S" .. r.set .. ": " .. fmt10(r.w) .. " kg x " .. r.reps
    end
    if #today == 0 and last then
      lines[#lines + 1] = "Last (" .. last.date .. "): " .. fmt10(last.w) .. " x " .. last.reps
    end

    draw_screen(it.name, lines, "Wheel adjust | Select next | Menu back")
    local a = rb.get_action(CTX, rest_start and rb.HZ or -1)

    if is_next(a) then
      if field == 1 then w = w + WEIGHT_STEP
      elseif field == 2 then reps = reps + 1 end
    elseif is_prev(a) then
      if field == 1 then w = math.max(0, w - WEIGHT_STEP)
      elseif field == 2 then reps = math.max(1, reps - 1) end
    elseif a == A.ACTION_STD_OK then
      if field < 3 then
        field = field + 1
      else
        local d, h = now_parts()
        local r = { date = d, time = h, routine = routine, ex = it.name,
                    set = n + 1, w = w, reps = reps }
        if save_entry(r) then
          n = n + 1
          last = r
          if d == date then today[#today + 1] = r end
          rest_start, beeped = rb.current_tick(), false
          field = 1
          if it.sets and n >= it.sets then
            splash("Set " .. r.set .. " saved - exercise done!", 1)
          else
            splash("Set " .. r.set .. " saved!", 0.6)
          end
        end
      end
    elseif a == A.ACTION_STD_CANCEL then
      if field > 1 then field = field - 1 else return end
    end
  end
end

local function log_cardio(it, routine)
  local date = now_parts()
  local n, last = ex_status(it.name, date)
  local min = last and last.min or tonumber(string.match(it.goal, "^(%d+)")) or DEFAULT_MIN
  local km  = last and last.km or 0
  local field = 1                 -- 1 minutes, 2 km, 3 save

  while true do
    local function mark(i) return field == i and "> " or "   " end
    local lines = {}
    if it.goal ~= "" then lines[#lines + 1] = "Goal: " .. it.goal end
    lines[#lines + 1] = mark(1) .. "Time:     " .. min .. " min"
    lines[#lines + 1] = mark(2) .. "Distance: " .. (km > 0 and (fmt10(km) .. " km") or "-")
    lines[#lines + 1] = mark(3) .. "[ Save ]"
    lines[#lines + 1] = ""
    if n > 0 then lines[#lines + 1] = "Already logged today (" .. n .. "x)" end
    if last then
      lines[#lines + 1] = "Last (" .. last.date .. "): " .. last.min .. " min"
                          .. (last.km and last.km > 0 and (", " .. fmt10(last.km) .. " km") or "")
    end
    lines[#lines + 1] = "Distance is optional (0.1 km/click)"

    draw_screen(it.name, lines, "Wheel adjust | Select next | Menu back")
    local a = rb.get_action(CTX, -1)

    if is_next(a) then
      if field == 1 then min = min + 1
      elseif field == 2 then km = km + 1 end
    elseif is_prev(a) then
      if field == 1 then min = math.max(1, min - 1)
      elseif field == 2 then km = math.max(0, km - 1) end
    elseif a == A.ACTION_STD_OK then
      if field < 3 then
        field = field + 1
      else
        local d, h = now_parts()
        local r = { date = d, time = h, routine = routine, ex = it.name,
                    set = n + 1, cardio = true, min = min, km = km }
        if save_entry(r) then
          splash("Cardio saved!", 0.8)
          return
        end
      end
    elseif a == A.ACTION_STD_CANCEL then
      if field > 1 then field = field - 1 else return end
    end
  end
end

---------------------------------------------------------------- screens
local function item_done(it, date)
  local n = ex_status(it.name, date)
  if it.cardio then return n > 0, n end
  return it.sets ~= nil and n >= it.sets, n
end

local function first_undone(rt, date, from)
  for i = from or 1, #rt.items do
    if not item_done(rt.items[i], date) then return i end
  end
  return from or 1
end

local function run_routine(rt)
  local date = now_parts()
  local sel = first_undone(rt, date)
  while true do
    local labels = {}
    for _, it in ipairs(rt.items) do
      local done, n = item_done(it, date)
      local tag
      if it.cardio then
        tag = done and "ok" or (it.goal ~= "" and it.goal or "cardio")
      else
        tag = n .. "/" .. (it.sets or "?") .. (done and " ok" or "")
      end
      labels[#labels + 1] = it.name .. "  " .. tag
    end
    local c = choose(rt.name, labels, sel, "Select choose | Menu back")
    if not c then return end
    local it = rt.items[c]
    if it.cardio then log_cardio(it, rt.name) else log_strength(it, rt.name) end
    sel = item_done(it, date) and first_undone(rt, date, c) or c
  end
end

local function pick_routine()
  local names = {}
  for _, r in ipairs(routines) do names[#names + 1] = r.name end
  local sel = 1
  while true do
    local c = choose("Choose workout", names, sel, "Select choose | Menu back")
    if not c then return end
    sel = c
    run_routine(routines[c])
  end
end

local function show_today()
  local date = now_parts()
  local items, vol, sets, mins = {}, 0, 0, 0
  for _, r in ipairs(records) do
    if r.date == date then
      items[#items + 1] = describe(r)
      if r.cardio then mins = mins + r.min
      else sets = sets + 1; vol = vol + r.w * r.reps end
    end
  end
  if #items == 0 then splash("Nothing logged today", 1.2) return end
  local title = sets .. " sets, " .. fmt10(vol) .. " kg"
  if mins > 0 then title = title .. ", " .. mins .. " min" end
  choose(title, items, #items, "Menu back")
end

local function undo_last()
  if #records == 0 then splash("Nothing to undo", 1.2) return end
  local r = records[#records]
  local c = choose("Delete last entry?", { "No", "Yes: " .. describe(r) }, 1,
                   "Select confirm | Menu back")
  if c == 2 then
    table.remove(records)
    if save_all() then splash("Deleted", 0.8)
    else
      records[#records + 1] = r
      splash("Error saving", 2)
    end
  end
end

---------------------------------------------------------------- water
-- drink: {date, time, ml}
local drinks = {}

local function water_line(r) return r.date .. "," .. r.time .. "," .. r.ml end

local function load_water()
  drinks = {}
  for _, l in ipairs(read_lines(WATER_CSV) or {}) do
    local d, h, ml = string.match(l, "^([^,]*),([^,]*),(%d+)")
    if d then drinks[#drinks + 1] = { date = d, time = h, ml = tonumber(ml) } end
  end
end

local function save_water()
  ensure_dir()
  local lines = { "date,time,ml" }
  for _, r in ipairs(drinks) do lines[#lines + 1] = water_line(r) end
  return write_lines(WATER_CSV, lines)
end

local function add_drink(ml)
  local d, h = now_parts()
  local r = { date = d, time = h, ml = ml }
  ensure_dir()
  local existing = io.open(WATER_CSV, "r")
  if existing then existing:close() end
  local f = io.open(WATER_CSV, "a")
  if not f then
    splash("Error saving to " .. WATER_CSV, 2)
    return false
  end
  if not existing then f:write("date,time,ml\n") end
  f:write(water_line(r) .. "\n")
  f:close()
  drinks[#drinks + 1] = r
  return true
end

local function undo_drink()
  local r = drinks[#drinks]
  if not r then splash("Nothing to undo", 1.2) return end
  local c = choose("Delete last drink?",
                   { "No", "Yes: " .. r.date .. " " .. r.time .. " " .. r.ml .. " ml" }, 1,
                   "Select confirm | Menu back")
  if c == 2 then
    table.remove(drinks)
    if save_water() then splash("Deleted", 0.8)
    else
      drinks[#drinks + 1] = r
      splash("Error saving", 2)
    end
  end
end

local function log_water()
  local ml = #drinks > 0 and drinks[#drinks].ml or WATER_CUP
  while true do
    local date = now_parts()
    local total, today = 0, {}
    for _, r in ipairs(drinks) do
      if r.date == date then total = total + r.ml; today[#today + 1] = r end
    end
    local pct = math.floor(total * 100 / WATER_GOAL)
    local bar = math.min(20, math.floor(pct / 5))
    local lines = {
      "Today: " .. total .. " / " .. WATER_GOAL .. " ml (" .. pct .. "%)",
      "[" .. string.rep("#", bar) .. string.rep("-", 20 - bar) .. "]",
      "",
      "> Add: " .. ml .. " ml",
      "",
    }
    for i = math.max(1, #today - 3), #today do
      lines[#lines + 1] = today[i].time .. "   " .. today[i].ml .. " ml"
    end

    draw_screen("Water", lines, "Wheel amount | Select add | Hold undo")
    local a = rb.get_action(CTX, -1)

    if is_next(a) then
      ml = ml + WATER_STEP
    elseif is_prev(a) then
      ml = math.max(WATER_STEP, ml - WATER_STEP)
    elseif a == A.ACTION_STD_OK then
      if add_drink(ml) then
        if total < WATER_GOAL and total + ml >= WATER_GOAL then
          splash("Daily goal reached!", 1.2)
        else
          splash("+" .. ml .. " ml", 0.5)
        end
      end
    elseif a == A.ACTION_STD_CONTEXT then
      undo_drink()
    elseif a == A.ACTION_STD_CANCEL then
      return
    end
  end
end

---------------------------------------------------------------- main
local function main()
  ensure_dir()
  load_routines()
  load_records()
  load_water()
  local items = { "Start workout", "Water", "Today's summary", "Undo last entry", "Exit" }
  local sel = 1
  while true do
    local c = choose("Workout", items, sel, "Select choose | Menu exit")
    if not c or c == 5 then break end
    sel = c
    if c == 1 then pick_routine()
    elseif c == 2 then log_water()
    elseif c == 3 then show_today()
    elseif c == 4 then undo_last()
    end
  end
end

main()
