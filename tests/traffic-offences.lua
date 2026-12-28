-- lua5.4 tests/traffic-offences.lua: drives the plugin with a game made of a few tables.
package.path = "plugins/traffic-offences/?.lua;" .. package.path
local tick, handlers, game, toasts, timers, panels

local function start()
  handlers, toasts, timers, panels = {}, {}, {}, {}
  game = { x = 0, heading = 0, speed = 0, sun = 40, lights = 0, indicator = "off", lane = nil,
    vars = { lights_sw_blinker = 0, lights_abbl = 0 } }
  omsi = {
    message = error,
    plugin = { settings = function(schema)
      local s = {}
      for _, e in ipairs(schema) do s[e.key] = e.default end
      return s
    end },
    on = function(e, fn) handlers[e] = fn end,
    every = function(_, fn) timers[#timers + 1] = fn return #timers end,
    cancel = function(id) timers[id] = false end,
    position = function() return game.x, 0, 0, game.heading end,
    var = function(n) if n == "Velocity" then return game.speed end return game.vars[n] end,
    duty = { active = function() return false end },
    game = { settings = function() return { ui_language = "en" } end },
    world = { sun_altitude = function() return game.sun end },
    bus = { lane = function() return game.lane end, track = function() end,
      indicator = function() return game.indicator end, headlights = function() return game.lights end },
    ui = { toast = function(_, o) toasts[#toasts + 1] = o.title end, set_menu_item = function() end,
      set = function(id, p) panels[id] = p end, remove = function(id) panels[id] = nil end,
      screen = function() return 1920, 1080, 1 end },
  }
  package.loaded.texts = nil
  dofile("plugins/traffic-offences/main.lua")
  tick = timers[1]
end

local function drive(metres, speed, lane)
  game.speed = speed
  local s, step = 0, speed / 36
  while s < metres do
    s, game.x = s + step, game.x + step
    if lane then lane.s = s end
    game.lane = lane
    tick()
  end
end
local function road(limit) return { speed_limit = limit or 50, junction = false } end
local function path(t) t.speed_limit, t.junction = 25, true return t end
local function stand() game.speed = 0 tick() end
local function expect(name, ...)
  local want, got = table.concat({ ... }, ", "), table.concat(toasts, ", ")
  assert(want == got, name .. ": wanted [" .. want .. "], got [" .. got .. "]")
end

start() drive(500, 54, road()) expect("inside the tolerance")
start() drive(500, 70, road()) expect("too fast", "Speeding")
start() drive(1500, 70, road()) expect("still too fast a kilometre on", "Speeding", "Speeding")
start() drive(200, 50, road()) drive(60, 50, road(30)) drive(200, 30, road(30)) expect("braking for a lower limit")
start() drive(200, 50, road()) drive(200, 50, road(30)) expect("not braking for it", "Speeding")
start() drive(100, 45, path({})) expect("a junction's limit is no sign")

start() drive(50, 30, road()) drive(20, 20, path({ stop_sign = true })) expect("rolls over a stop sign", "Stop sign")
start() drive(50, 30, road()) stand() drive(6, 10, road()) drive(20, 20, path({ stop_sign = true })) expect("halts at it")
start() drive(50, 30, road()) stand() drive(40, 30, road()) drive(20, 20, path({ stop_sign = true })) expect("halts too early", "Stop sign")
start() drive(20, 20, path({ stop_sign = true, traffic_light = true })) expect("a light goes before the sign")
start() for _ = 1, 2 do drive(20, 20, path({ stop_sign = true })) drive(50, 30, road()) end expect("two signs", "Stop sign", "Stop sign")

local function turn(side, to, blinker)
  start()
  game.heading = 10
  drive(60, 30, road())
  game.indicator = blinker or "off"
  drive(20, 20, path({ turn = side }))
  game.heading = to
  drive(5, 20, road())
end
turn("left", 290) expect("left without indicating", "No indicator")
turn("right", 90) expect("right without indicating", "No indicator")
turn("left", 290, "left") expect("left, indicated")
turn("left", 290, "right") expect("left, indicated right", "No indicator")
turn("left", 5) expect("a marked path driven straight on")
turn(nil, 90) expect("a bend the map does not mark")

start() game.sun = -10 drive(200, 40, road()) expect("no lights at night", "No headlights")
start() game.sun, game.lights = -10, 2 drive(200, 40, road()) expect("lights at night")
start() game.sun, game.vars = -10, {} drive(200, 40, road()) expect("a bus without those variables")

start() handlers.red_light(30) expect("red light", "Red light")
start() drive(100, 40, road()) game.x = game.x + 500 drive(20, 20, road()) expect("moved by the game")
assert(not panels.flash, "no flash without an offence")
start() handlers.red_light(30) assert(panels.flash.background == "#FFFFFFF0", "a camera flashes")
for _ = 1, 20 do if timers[2] then timers[2]() end end
assert(not panels.flash and timers[2] == false, "the flash goes out")
turn("left", 290) assert(not panels.flash, "no camera for the indicator")
print("traffic-offences: all right")
