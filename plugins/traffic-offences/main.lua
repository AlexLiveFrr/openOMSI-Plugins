-- Traffic offences: speeding, red lights, stop signs, turns without the indicator and
-- driving at night without headlights, each with a fine (the amounts of the French code).
if not (omsi.bus and omsi.bus.lane) then
  omsi.message("Traffic offences needs openOMSI 0.3.67 or later")
  return
end

local tr = require("texts")

local KINDS = {
  { key = "speeding", icon = "speed", camera = true },
  { key = "red_light", icon = "traffic", fine = 135, camera = true },
  { key = "stop_sign", icon = "stop_circle", fine = 135 },
  { key = "indicator", icon = "turn_right", fine = 35 },
  { key = "headlights", icon = "wb_twilight", fine = 135 },
}

local schema = {
  { key = "tolerance", type = "number", label = tr.tolerance, default = 5, min = 0, max = 30, step = 1 },
  { key = "only_on_duty", type = "bool", label = tr.only_on_duty, default = false },
  { key = "flash", type = "bool", label = tr.flash, default = true },
}
for _, k in ipairs(KINDS) do
  schema[#schema + 1] = { key = k.key, type = "bool", label = tr[k.key], default = true }
end
local settings = omsi.plugin.settings(schema, tr.title)
omsi.on("setting", function(key, value) settings[key] = value end)

local record, total = {}, 0

local function show_record()
  local rows = {}
  for _, k in ipairs(KINDS) do
    local r = record[k.key]
    if r then rows[#rows + 1] = { tr[k.key], tostring(r.count), r.fines .. " €" } end
  end
  omsi.ui.set("record", {
    anchor = "top_left", x = 16, y = 60, width = 340, accent = "#FF5F57", clickable = true, grab = true,
    children = {
      { type = "text", text = tr.title, weight = "bold" },
      #rows > 0 and { type = "table", columns = { tr.offence, tr.count, tr.fines }, rows = rows,
        widths = { 3, 1, 1 }, aligns = { "left", "right", "right" } }
        or { type = "text", text = tr.none },
      { type = "text", text = tr.total:format(total), weight = "bold", align = "right" },
    },
  })
end

local open = false
local function show(on)
  open = on
  if on then show_record() else omsi.ui.remove("record") end
end
omsi.ui.set_menu_item("record", tr.title, "receipt_long")
omsi.on("menu_item", function(id) if id == "record" then show(not open) end end)
omsi.on("ui_click", function(panel) if panel == "record" then show(false) end end)

local flash
local function camera_flash()
  if flash then omsi.cancel(flash) end
  local width, height = omsi.ui.screen()
  if not width then return end
  local rows = {}
  for top = 0, height, 1000 do rows[#rows + 1] = { type = "space", size = math.min(1000, height - top) } end
  local light = 1
  local function draw()
    omsi.ui.set("flash", {
      anchor = "top_left", x = 0, y = 0, width = width, padding = 0, gap = 0, radius = 0,
      background = ("#FFFFFF%02X"):format(math.floor(light * 240)), children = rows,
    })
  end
  draw()
  flash = omsi.every(0.03, function()
    light = light - 0.08
    if light > 0 then return draw() end
    omsi.cancel(flash)
    flash = nil
    omsi.ui.remove("flash")
  end)
end

local function offence(kind, text, fine)
  if not settings[kind.key] or (settings.only_on_duty and not omsi.duty.active()) then return end
  fine = fine or kind.fine
  local r = record[kind.key] or { count = 0, fines = 0 }
  record[kind.key] = r
  r.count, r.fines, total = r.count + 1, r.fines + fine, total + fine
  omsi.ui.toast(text .. "\n" .. tr.fine:format(fine), { title = tr[kind.key], icon = kind.icon, color = "#FF5F57", seconds = 7 })
  if kind.camera and settings.flash then camera_flash() end
  if open then show_record() end
end
local SPEEDING, RED_LIGHT, STOP_SIGN, INDICATOR, HEADLIGHTS = table.unpack(KINDS)

local odometer, last         -- metres driven, and where the bus was
local halted                 -- the odometer where it last stood still
local lit                    -- the same where each indicator was last on
local over, limit, limit_at, caught
local stop, way, dark

local function reset()
  odometer, last, halted, lit = 0, nil, nil, {}
  over, limit, limit_at, caught = 0, nil, 0, nil
  stop, way, dark = nil, nil, 0
end
reset()

local function has(...)
  for _, name in ipairs({ ... }) do
    if omsi.var(name) then return true end
  end
end

local function speeding(lane, speed, dt)
  -- (a limit on a junction's paths is how fast the AI takes the bend, not a sign)
  if not lane or lane.junction then return end
  if lane.speed_limit ~= limit then
    limit_at = limit and lane.speed_limit < limit and 0 or limit_at
    limit = lane.speed_limit
  end
  limit_at = limit_at + dt
  if speed <= limit then caught = nil end
  over = speed > limit + settings.tolerance and over + dt or 0
  if over < 3 or limit_at < 6 or (caught and odometer - caught < 1000) then return end
  caught = odometer
  local by = speed - limit
  offence(SPEEDING, tr.speeding_text:format(speed, limit), by >= 50 and 1500 or by < 20 and limit > 50 and 68 or 135)
end

-- The bus's position is its middle: it stands at the line some metres before the lane begins.
local function stop_sign(lane)
  local signed = lane and lane.stop_sign and not lane.traffic_light
  if signed and lane.s < 8 and not stop then stop = { at = odometer } end
  if not stop then return end
  if not stop.judged and odometer - stop.at >= 8 then
    stop.judged = true
    if not halted or halted < stop.at - 20 then offence(STOP_SIGN, tr.stop_sign_text) end
  elseif stop.judged and lane and not signed then
    stop = nil
  end
end

local function turning(lane, heading, moved)
  if not lane then return end
  if lane.junction then
    way = way or { at = odometer, heading = heading, left = 0, right = 0 }
    if lane.turn then way[lane.turn] = way[lane.turn] + moved end
    return
  end
  if way then
    local turned = (heading - way.heading + 540) % 360 - 180
    local side = turned < 0 and "left" or "right"
    -- (the map marks the paths where drivers indicate; the bus also swings over the others)
    if math.abs(turned) > 35 and way[side] * 3 > odometer - way.at
      and (lit[side] or -math.huge) < way.at - 60
      and has("lights_sw_blinker", "lights_blinker_l", "lights_blinker_r") then
      offence(INDICATOR, tr["indicator_" .. side])
    end
    way = nil
  end
end

local function headlights(speed, dt)
  local sun = omsi.world.sun_altitude()
  if not sun or sun > -3 or (omsi.bus.headlights() or 2) >= 2 or not has("lights_abbl", "lights_main", "lights_fern") then
    dark = 0
  elseif speed > 10 then
    local before = dark
    dark = dark + dt
    if before < 10 and dark >= 10 then offence(HEADLIGHTS, tr.headlights_text) end
  end
end

local STEP = 0.1
omsi.every(STEP, function()
  local x, y, _, heading = omsi.position()
  local velocity = omsi.var("Velocity") or 0
  if not x or velocity < -1 or omsi.bus.track() then return reset() end
  local moved = last and math.sqrt((x - last[1]) ^ 2 + (y - last[2]) ^ 2) or 0
  if moved > 30 then return reset() end
  last = { x, y }
  odometer = odometer + moved
  if velocity < 1 then halted = odometer end
  local indicator = omsi.bus.indicator()
  if indicator == "left" or indicator == "right" then lit[indicator] = odometer end

  local lane = omsi.bus.lane()
  speeding(lane, velocity, STEP)
  stop_sign(lane)
  turning(lane, heading, moved)
  headlights(velocity, STEP)
end)

omsi.on("red_light", function()
  if not omsi.bus.track() then offence(RED_LIGHT, tr.red_light_text) end
end)
omsi.on("vehicle", reset)

omsi.on("duty_start", function()
  record, total = {}, 0
  if open then show_record() end
end)
omsi.on("duty_end", function()
  omsi.ui.toast(total > 0 and tr.total:format(total) or tr.none, { title = tr.title, icon = "receipt_long", seconds = 8 })
end)
