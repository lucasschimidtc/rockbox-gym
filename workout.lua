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
    /workout/workout.csv     -> every set: date,time,exercise,set,weight_kg,reps
    /workout/exercises.txt   -> exercise list (one per line, editable on a PC)

  Note: Rockbox Lua only has integer numbers, so weight is stored
  internally in tenths of a kg (425 = 42.5 kg).
]]

require("actions")

---------------------------------------------------------------- settings
local DIR          = "/workout"
local CSV          = DIR .. "/workout.csv"
local EX_FILE      = DIR .. "/exercises.txt"
local HEADER       = "date,time,exercise,set,weight_kg,reps"
local WEIGHT_STEP  = 10    -- tenths of a kg per click: 10 = 1 kg, 5 = 0.5 kg, 25 = 2.5 kg
local START_WEIGHT = 200   -- starting weight for a new exercise (20.0 kg)
local DEFAULT_REPS = 10

local DEFAULT_EXERCISES = {
  "Bench press", "Incline bench press", "Chest fly", "Overhead press",
  "Lateral raise", "Lat pulldown", "Bent-over row", "Seated cable row",
  "Barbell curl", "Hammer curl", "Triceps pushdown", "Skull crusher",
  "Squat", "Leg press", "Leg extension", "Leg curl",
  "Romanian deadlift", "Calf raise", "Crunch",
}

local A   = rb.actions
local CTX = rb.contexts.CONTEXT_STD

---------------------------------------------------------------- helpers
local function trim(s) return (string.match(s or "", "^%s*(.-)%s*$")) end
local function sanitize(s) return (string.gsub(s or "", ",", ";")) end
local function pad2(n) if n < 10 then return "0" .. n end return tostring(n) end

local function fmt_kg(w)
  local i = math.floor(w / 10)
  return tostring(i) .. "." .. tostring(w - i * 10)
end

local function parse_kg(s)
  local i, d = string.match(s or "", "^%s*(%d+)[%.,]?(%d?)")
  if not i then return nil end
  return tonumber(i) * 10 + (tonumber(d) or 0)
end

local function split(line)
  local t = {}
  for f in string.gmatch(line .. ",", "([^,]*),") do t[#t + 1] = f end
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
local records   = {}   -- {date, time, ex, set, w, reps}
local exercises = {}

local function rec_to_line(r)
  return table.concat({ r.date, r.time, r.ex, tostring(r.set),
                        fmt_kg(r.w), tostring(r.reps) }, ",")
end

local function load_records()
  records = {}
  local lines = read_lines(CSV)
  if not lines then return end
  for _, l in ipairs(lines) do
    if not string.find(l, "^date,") then
      local f = split(l)
      if #f >= 6 then
        local w, reps = parse_kg(f[5]), tonumber(f[6])
        if w and reps then
          records[#records + 1] = { date = f[1], time = f[2], ex = f[3],
                                    set = tonumber(f[4]) or 0, w = w, reps = reps }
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

local function load_exercises()
  exercises = {}
  local lines = read_lines(EX_FILE)
  if lines then
    for _, l in ipairs(lines) do
      l = sanitize(trim(l))
      if l ~= "" then exercises[#exercises + 1] = l end
    end
  end
  if #exercises == 0 then
    for _, e in ipairs(DEFAULT_EXERCISES) do exercises[#exercises + 1] = e end
    ensure_dir()
    write_lines(EX_FILE, exercises)
  end
end

-- today's sets for an exercise + its most recent record (any day)
local function ex_status(ex, date)
  local n, last, today = 0, nil, {}
  for _, r in ipairs(records) do
    if r.ex == ex then
      last = r
      if r.date == date then n = n + 1; today[#today + 1] = r end
    end
  end
  return n, last, today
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

---------------------------------------------------------------- screens
local function log_exercise(ex)
  local date = now_parts()
  local n, last, today = ex_status(ex, date)
  local w    = last and last.w or START_WEIGHT
  local reps = last and last.reps or DEFAULT_REPS
  local field = 1                 -- 1 weight, 2 reps, 3 save
  local rest_start = nil

  while true do
    local function mark(i) return field == i and "> " or "   " end
    local lines = {
      "Set " .. (n + 1),
      mark(1) .. "Weight: " .. fmt_kg(w) .. " kg",
      mark(2) .. "Reps:   " .. reps,
      mark(3) .. "[ Save set ]",
      "",
    }
    if rest_start then
      local s = math.floor((rb.current_tick() - rest_start) / rb.HZ)
      lines[#lines + 1] = "Rest: " .. math.floor(s / 60) .. ":" .. pad2(s % 60)
    end
    -- latest sets of this exercise today
    local first = math.max(1, #today - 2)
    for i = first, #today do
      local r = today[i]
      lines[#lines + 1] = "S" .. r.set .. ": " .. fmt_kg(r.w) .. " kg x " .. r.reps
    end
    if #today == 0 and last then
      lines[#lines + 1] = "Last time (" .. last.date .. "): " .. fmt_kg(last.w) .. " x " .. last.reps
    end

    draw_screen(ex, lines, "Wheel adjust | Select next | Menu back")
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
        local r = { date = d, time = h, ex = ex, set = n + 1, w = w, reps = reps }
        records[#records + 1] = r
        if append_record(r) then
          n = n + 1
          last = r
          if d == date then today[#today + 1] = r end
          rest_start = rb.current_tick()
          field = 1
          splash("Set " .. r.set .. " saved!", 0.6)
        else
          table.remove(records)
          splash("Error saving to " .. CSV, 2)
        end
      end
    elseif a == A.ACTION_STD_CANCEL then
      if field > 1 then field = field - 1 else return end
    end
  end
end

local function pick_and_log()
  local sel = 1
  while true do
    local e = choose("Choose exercise", exercises, sel, "Select choose | Menu back")
    if not e then return end
    sel = e
    log_exercise(exercises[e])
  end
end

local function show_today()
  local date = now_parts()
  local items, vol = {}, 0
  for _, r in ipairs(records) do
    if r.date == date then
      items[#items + 1] = r.ex .. "  S" .. r.set .. "  " .. fmt_kg(r.w) .. "x" .. r.reps
      vol = vol + r.w * r.reps
    end
  end
  if #items == 0 then splash("No sets today", 1.2) return end
  choose(#items .. " sets | volume " .. fmt_kg(vol) .. " kg", items, #items, "Menu back")
end

local function undo_last()
  if #records == 0 then splash("Nothing to undo", 1.2) return end
  local r = records[#records]
  local desc = r.ex .. " S" .. r.set .. " " .. fmt_kg(r.w) .. "x" .. r.reps
  local c = choose("Delete last set?", { "No", "Yes: " .. desc }, 1, "Select confirm | Menu back")
  if c == 2 then
    table.remove(records)
    if save_all() then splash("Deleted", 0.8)
    else
      records[#records + 1] = r
      splash("Error saving", 2)
    end
  end
end

local function add_exercise()
  local ok, name = pcall(rb.kbd_input, "")
  if not ok then
    splash("Keyboard unavailable. Edit " .. EX_FILE .. " on a PC", 2.5)
    return
  end
  name = sanitize(trim(name))
  if name == "" then return end
  exercises[#exercises + 1] = name
  ensure_dir()
  if write_lines(EX_FILE, exercises) then splash("Added: " .. name, 1)
  else splash("Error saving list", 2) end
end

---------------------------------------------------------------- main
local function main()
  ensure_dir()
  load_exercises()
  load_records()
  local items = { "Log a set", "Today's workout", "Undo last set",
                  "New exercise", "Exit" }
  local sel = 1
  while true do
    local c = choose("Workout", items, sel, "Select choose | Menu exit")
    if not c or c == 5 then break end
    sel = c
    if c == 1 then pick_and_log()
    elseif c == 2 then show_today()
    elseif c == 3 then undo_last()
    elseif c == 4 then add_exercise()
    end
  end
end

main()
