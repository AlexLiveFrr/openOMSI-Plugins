-- The monitor as triangles: x to the right, y up, z towards who looks (metres).
local S = {}

S.HALF = { 0.092, 0.064, 0.0105 }
S.PICTURE = { 0.0816, 0.0459 }
S.PICTURE_Y = 0.0085
S.BUTTON = { 0.0745, -0.0505 }
S.BUTTON_R = 0.0062

function S.new()
  return { positions = {}, normals = {}, uvs = {}, indices = {}, n = 0 }
end

local function vertex(m, x, y, z, nx, ny, nz, u, v)
  local p, n, t, k = m.positions, m.normals, m.uvs, m.n * 3
  p[k + 1], p[k + 2], p[k + 3] = x, y, z
  n[k + 1], n[k + 2], n[k + 3] = nx, ny, nz
  t[m.n * 2 + 1], t[m.n * 2 + 2] = u or 0, v or 0
  m.n = m.n + 1
  return m.n - 1
end

-- a, b, c anticlockwise for who sees it; the game wants them clockwise
local function triangle(m, a, b, c)
  local i = m.indices
  i[#i + 1], i[#i + 2], i[#i + 3] = a, c, b
end

-- a rectangle with round corners, anticlockwise: points and the ways out from them
local function outline(hx, hy, r)
  local out = {}
  for k, c in ipairs({ { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } }) do
    for s = 0, 4 do
      local a = (k - 1 + s / 4) * math.pi / 2
      local dx, dy = math.cos(a), math.sin(a)
      out[#out + 1] = { c[1] * (hx - r) + dx * r, c[2] * (hy - r) + dy * r, dx, dy }
    end
  end
  return out
end

-- a flat face, seen from z (up 1) or from behind (up -1)
function S.face(m, cx, cy, z, hx, hy, r, up)
  local ring = outline(hx, hy, r)
  local mid = vertex(m, cx, cy, z, 0, 0, up)
  for _, p in ipairs(ring) do vertex(m, cx + p[1], cy + p[2], z, 0, 0, up) end
  for i = 1, #ring do
    local a, b = mid + i, mid + i % #ring + 1
    if up > 0 then triangle(m, mid, a, b) else triangle(m, mid, b, a) end
  end
end

-- a slab round an outline: rings {drawn in, z, how much the normal leans to z}
function S.skin(m, cx, cy, hx, hy, r, rings)
  local last
  for _, ring in ipairs(rings) do
    local inset, z, lean = ring[1], ring[2], ring[3]
    local flat = math.sqrt(1 - lean * lean)
    local first = m.n
    local points = outline(hx - inset, hy - inset, math.max(r - inset, 1e-4))
    for _, p in ipairs(points) do
      vertex(m, cx + p[1], cy + p[2], z, p[3] * flat, p[4] * flat, lean)
    end
    if last then
      for i = 0, #points - 1 do
        local j = (i + 1) % #points
        triangle(m, last + i, last + j, first + j)
        triangle(m, last + i, first + j, first + i)
      end
    end
    last = first
  end
end

function S.quad(m, a, b, c, d, z)
  local uv = { { 0, 1 }, { 1, 1 }, { 1, 0 }, { 0, 0 } }
  local k = m.n
  for i, p in ipairs({ a, b, c, d }) do vertex(m, p[1], p[2], z, 0, 0, 1, uv[i][1], uv[i][2]) end
  triangle(m, k, k + 1, k + 2)
  triangle(m, k, k + 2, k + 3)
end

function S.line(m, x1, y1, x2, y2, wide, z)
  local dx, dy = x2 - x1, y2 - y1
  local l = math.sqrt(dx * dx + dy * dy)
  if l < 1e-6 then return end
  local nx, ny = -dy / l * wide / 2, dx / l * wide / 2
  S.quad(m, { x1 - nx, y1 - ny }, { x2 - nx, y2 - ny }, { x2 + nx, y2 + ny }, { x1 + nx, y1 + ny }, z)
end

function S.case()
  local m = S.new()
  local hx, hy, h, e = S.HALF[1], S.HALF[2], S.HALF[3], 0.0026
  S.skin(m, 0, 0, hx, hy, 0.009, {
    { e * 3, -h, -1 }, { e, -h + e * 0.6, -0.8 }, { 0, -h + e * 1.6, 0 },
    { 0, h - e, 0 }, { e * 0.3, h - e * 0.3, 0.7 }, { e, h, 1 },
  })
  S.face(m, 0, 0, -h, hx - e * 3, hy - e * 3, 0.0045, -1)
  S.skin(m, S.BUTTON[1], S.BUTTON[2], S.BUTTON_R, S.BUTTON_R, S.BUTTON_R - 1e-4, {
    { 0, h, 0 }, { 0, h + 0.0012, 0 }, { 0.0006, h + 0.0018, 0.7 },
  })
  return m
end

function S.glass()
  local m = S.new()
  S.face(m, 0, 0, S.HALF[3], S.HALF[1] - 0.0026, S.HALF[2] - 0.0026, 0.0064, 1)
  return m
end

-- the power sign on the button
function S.power()
  local m = S.new()
  local cx, cy, z, r = S.BUTTON[1], S.BUTTON[2], S.HALF[3] + 0.0023, S.BUTTON_R * 0.56
  S.line(m, cx, cy, cx, cy + r * 1.25, 0.0008, z)
  local x, y
  for a = 125, 415, 29 do
    local px, py = cx + r * math.cos(math.rad(a)), cy + r * math.sin(math.rad(a))
    if x then S.line(m, x, y, px, py, 0.0008, z) end
    x, y = px, py
  end
  return m
end

function S.cap()
  local m = S.new()
  local r = S.BUTTON_R - 0.0006
  S.face(m, S.BUTTON[1], S.BUTTON[2], S.HALF[3] + 0.0018, r, r, r - 1e-4, 1)
  return m
end

-- the picture, its left and right changed over as a reversing camera shows them
function S.picture(z)
  local m = S.new()
  local w, h, y = S.PICTURE[1], S.PICTURE[2], S.PICTURE_Y
  S.quad(m, { -w, y - h }, { w, y - h }, { w, y + h }, { -w, y + h }, z)
  m.uvs = { 1, 1, 0, 1, 0, 0, 1, 0 }
  return m
end

-- the round foot on z = 0, and the arm along z
function S.foot()
  local m = S.new()
  local r = 0.021
  S.skin(m, 0, 0, r, r, r - 1e-4, {
    { 0, -0.004, 0 }, { 0, 0.004, 0 }, { 0.003, 0.007, 0.7 }, { 0.011, 0.010, 0.8 },
  })
  S.face(m, 0, 0, 0.010, r - 0.011, r - 0.011, r - 0.0111, 1)
  return m
end

function S.arm(long)
  local m = S.new()
  S.skin(m, 0, 0, 0.0065, 0.0065, 0.0064, { { 0, 0, 0 }, { 0, long, 0 } })
  return m
end

-- `m` where `at` {x axis, y axis, z axis, origin} puts it, added to `into`
function S.place(m, at, into)
  into = into or S.new()
  local x, y, z, o = at[1], at[2], at[3], at[4]
  local from = into.n
  for k = 0, m.n - 1 do
    local px, py, pz = m.positions[k * 3 + 1], m.positions[k * 3 + 2], m.positions[k * 3 + 3]
    local nx, ny, nz = m.normals[k * 3 + 1], m.normals[k * 3 + 2], m.normals[k * 3 + 3]
    vertex(into,
      o[1] + x[1] * px + y[1] * py + z[1] * pz,
      o[2] + x[2] * px + y[2] * py + z[2] * pz,
      o[3] + x[3] * px + y[3] * py + z[3] * pz,
      x[1] * nx + y[1] * ny + z[1] * nz,
      x[2] * nx + y[2] * ny + z[2] * nz,
      x[3] * nx + y[3] * ny + z[3] * nz,
      m.uvs[k * 2 + 1], m.uvs[k * 2 + 2])
  end
  for _, i in ipairs(m.indices) do into.indices[#into.indices + 1] = from + i end
  return into
end

return S
