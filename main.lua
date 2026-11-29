if os.getenv("LOVE2D_TOOLS") then pcall(require, "_love2d_tools_bridge") end
-- MONO, o Catador de Goticas : MOBA 2D isometrico em Lua (LOVE 11.x)
-- Rodar: love .   (ou arraste a pasta / o arquivo .love para o LOVE)
local lg, lm = love.graphics, love.mouse
local floor, max, min, sqrt, sin, cos, abs, pi, random =
  math.floor, math.max, math.min, math.sqrt, math.sin, math.cos, math.abs, math.pi, math.random
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local KW = 2.75               -- unidades de mundo por pixel do mapa (maior = mapa maior em relacao as unidades)
local MW, MH = 1917, 1845     -- recalculado em love.load pelo tamanho da imagem do mapa
local MAPIM
local LANES, CAMPS, PITS = {}, {}, {}
local MAPS = 2                -- o mapa (assets/map.png) foi desenhado em 1280x1232 e renderizado em 2x
local function W2(u, v) return u * KW * MAPS, v * KW * MAPS end   -- (u,v) = coordenadas do desenho 1280x1232
local KX, KY = 0.8, 0.4
local TC = {{0.75, 0.45, 1.0}, {1.0, 0.38, 0.68}}      -- cor de cada time (o time 1 e SEMPRE o do jogador; trocam conforme o lado escolhido)
TC.PURPLE, TC.PINK = TC[1], TC[2]
local FLIP = false             -- true = jogador na base da DIREITA (lado rosa)
local function pathOf(team, lane) return ((team == 1) ~= FLIP) and lane or lane.rev end
local CD = {q = 5, w = 12, e = 8, r = 40}
local ANIM = {
  walk = {41, 42, 43, 44, 45, 46}, walk2 = {53, 54, 55, 56, 57}, throw = {33, 34},
  lament = {58, 59, 60}, bite = {72, 73, 75}, rain = {60, 64, 64},
  dog = {"p7", "p8", "p9", "p10", "p11", "p12", "p13"}, dogAtk = {"p22", "p23", "p25"},
  mage = {"p61", "p62", "p63", "p64", "p65"}, mageCast = {"p69", "p71"},
  dead = {91, 92, 93, 94}, goth = {100, 101, 102, 103, 104, 105, 135}, goth2 = {119, 120, 121, 122, 123},
}
local IM, UI, FT = {}, {}, {}
local LUM = {img = {}, ui = {}, ult = {}, sc = {ult3 = 0.8, buff1 = 0.9, buff2 = 0.9, bike1 = 1.17, bike2 = 1.10, bike3 = 1.10, bike4 = 1.05, wcast = 1.0, throw1 = 1.05, throw2 = 1.05, ult2 = 1.0}}
local CHARS = {
  {id = "mono", name = "Mono", sub = "o Catador de Goticas", col = {0.75, 0.45, 1.0}, abil = {
    {"Q", "Osso", "Arremessa um osso em linha reta", "q"},
    {"W", "Lamento", "Buff de ataque e velocidade", "w"},
    {"E", "Queixada", "Avanco que da dano e atordoa", "e"},
    {"R", "Chuva de Goticas", "Chuva em area (gasta 3 goticas)", "r"},
    {"P", "Goticas", "Gotas de minions e campeoes inimigos: alimentam o R e aumentam o alcance", "p"}}},
  {id = "luminha", name = "Luminha", sub = "A Gatinha Testinha", col = {1.0, 0.55, 0.8}, abil = {
    {"Q", "Pega pra mimmm", "Novelo que encanta: o inimigo anda ate voce sem controle", "q"},
    {"W", "Testa reluzente", "Reflete projeteis inimigos", "w"},
    {"E", "Passeio pelo valao", "Pilote a bike com o mouse ate cair (E de novo desce)", "e"},
    {"R", "Finamentos", "Leva inimigos a outra dimensao e ganha foice de longo alcance", "r"},
    {"P", "Quadrakill", "Cada campeao abatido gera um fantasminha; 4 = buff", "p"}}},
  {id = "jaj", name = "JAJ", sub = "O Mago da Cachaca", col = {0.8, 0.4, 1.0}, abil = {
    {"Q", "Fone Merda", "Agua empurra | Cachaca puxa", "q"},
    {"W", "Agua ou Cachaca", "Agua cura, cachaca da dano", "w"},
    {"E", "Tapinha / Xingar", "Agua: buff | Cachaca: silencio+slow", "e"},
    {"R", "Festa das Gatinhas", "Cura e acelera aliados em area", "r"},
    {"P", "Aventalzinho", "Escudo a cada alguns segundos", "p"}}},
}
local SEL, MENUT = 1, 0
local MN = {side = 1, scr = "title", tsel = 1, msg = -1}   -- menu: lado (1 roxo/esquerda, 2 rosa/direita), tela, botao do titulo, aviso
local GOT_RNG = 12      -- alcance extra do Mono por gotica carregada (max 9 = +108)
local CDL = {q = 6, w = 10, e = 9, r = 45}
local CDJ = {q = 7, w = 9, e = 10, r = 50}
local SHIELD_AMT, SHIELD_CD = 90, 8
local G, started = {}, false
local SW, SH, Z = 1280, 720, 1
local cam = {x = 0, y = 0}
local nextId = 0

local function I(n)
  if not IM[n] then
    IM[n] = lg.newImage(type(n) == "string" and ("assets/pets/" .. n .. ".png") or ("assets/sprites/s" .. n .. ".png"))
  end
  return IM[n]
end
local function clamp(v, a, b) return max(a, min(b, v)) end
local function dist(a, b) return sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function laneT(x, y) local t = clamp(x / MW, 0, 1); return FLIP and 1 - t or t end
local function pathLen(path)
  local t = 0
  for i = 2, #path do t = t + dist(path[i - 1], path[i]) end
  return t
end
local function pathPos(path, want)   -- ponto a "want" unidades do inicio do caminho
  local acc = 0
  for i = 2, #path do
    local d = dist(path[i - 1], path[i])
    if acc + d >= want then
      local k = (want - acc) / d
      return {x = path[i - 1].x + (path[i].x - path[i - 1].x) * k, y = path[i - 1].y + (path[i].y - path[i - 1].y) * k}
    end
    acc = acc + d
  end
  return {x = path[#path].x, y = path[#path].y}
end
local function proj(x, y, z) return SW / 2 + ((x - y) * KX - cam.x) * Z, SH / 2 + ((x + y) * KY - cam.y - (z or 0)) * Z end
local function unproj(px, py)
  local u, v = ((px - SW / 2) / Z + cam.x) / KX, ((py - SH / 2) / Z + cam.y) / KY
  return (u + v) / 2, (v - u) / 2
end
local function isoEll(mode, x, y, r)
  local px, py = proj(x, y, 0)
  lg.ellipse(mode, px, py, r * 1.131 * Z, r * 0.566 * Z)
end
local function faceTo(u, t) return ((t.x - t.y) - (u.x - u.y)) >= 0 and 1 or -1 end
local function mouseWorld() local mx, my = lm.getPosition(); return unproj(mx, my) end
local function miniRect()      -- retangulo do minimapa na tela (canto inferior direito)
  local mw = 190; local mh = mw * MAPIM:getHeight() / MAPIM:getWidth()
  return SW - mw - 12, SH - mh - 12, mw, mh
end

-- colisao (mata/pedra) e mapa 3D --------------------------------------------------
-- A grade vem de assets/collision.png (1 pixel = 1 celula de CS pixels do mapa):
-- preto = livre | branco = mata | cinza = pedra. Pode editar a imagem para ajustar.
local CS = 16
local CELL = CS * KW                    -- unidades de mundo por celula
local GW, GH = 1, 1
local WALL, WH, NAV = {}, {}, {}        -- WALL: 0 livre/1 mata/2 pedra | WH: altura do bloco | NAV: livre com folga
local BANDS, NBANDS, T3, OPAQUE = {}, 0, nil, nil   -- malhas 3D por diagonal (x+y), para ordenar com as unidades
local TREE_H, TREE_EDGE = 92, 22        -- altura da mata: miolo / borda (pixels de tela)
local ROCK_H, ROCK_EDGE = 62, 42        -- altura das pedras: miolo / borda
local CRAD = 9                          -- raio de colisao das unidades
local DEPTHPX = 2 * CELL * KY           -- quanto uma diagonal de celula desce na tela
local PATHN = 0                         -- buscas de caminho feitas neste quadro

local function wallAt(cx, cy)
  if cx < 0 or cy < 0 or cx >= GW or cy >= GH then return 1 end
  return WALL[cy * GW + cx + 1]
end
local function blockedPt(x, y) return wallAt(floor(x / CELL), floor(y / CELL)) ~= 0 end
local function blockedCircle(x, y, r)
  if blockedPt(x, y) then return true end
  local d = r * 0.7071
  return blockedPt(x + r, y) or blockedPt(x - r, y) or blockedPt(x, y + r) or blockedPt(x, y - r)
      or blockedPt(x + d, y + d) or blockedPt(x - d, y + d) or blockedPt(x + d, y - d) or blockedPt(x - d, y - d)
end
local function tryMove(u, nx, ny)       -- anda e desliza ao longo das paredes
  if u.realm then u.x, u.y = nx, ny; return true end   -- dimensao (arena separada): sem terreno, so o limite do circulo
  if not blockedCircle(nx, ny, CRAD) then u.x, u.y = nx, ny; return true end
  if not blockedCircle(nx, u.y, CRAD) then u.x = nx; return true end
  if not blockedCircle(u.x, ny, CRAD) then u.y = ny; return true end
  return false
end
local function clearLine(x0, y0, x1, y1, r)
  local dx, dy = x1 - x0, y1 - y0
  local n = floor(sqrt(dx * dx + dy * dy) / 6) + 1
  for i = 1, n do
    local k = i / n
    if blockedCircle(x0 + dx * k, y0 + dy * k, r) then return false end
  end
  return true
end
local function walkable(cx, cy, strict)
  if cx < 0 or cy < 0 or cx >= GW or cy >= GH then return false end
  local i = cy * GW + cx + 1
  if strict then return NAV[i] == 1 end
  return WALL[i] == 0
end
local function nearestFreeCell(cx, cy, strict)
  if walkable(cx, cy, strict) then return cx, cy end
  for r = 1, 30 do
    local bd, bx, by
    for oy = -r, r do
      for ox = -r, r do
        if (abs(ox) == r or abs(oy) == r) and walkable(cx + ox, cy + oy, strict) then
          local d = ox * ox + oy * oy
          if not bd or d < bd then bd, bx, by = d, cx + ox, cy + oy end
        end
      end
    end
    if bd then return bx, by end
  end
  return cx, cy
end
local function nearestFree(x, y)        -- ponto livre mais proximo (centro de uma celula com folga)
  if not blockedCircle(x, y, CRAD) then return x, y end
  local cx, cy = nearestFreeCell(clamp(floor(x / CELL), 0, GW - 1), clamp(floor(y / CELL), 0, GH - 1), true)
  return (cx + 0.5) * CELL, (cy + 0.5) * CELL
end
local function dashPos(h, dx, dy, l)    -- avanco que para antes da parede
  if h.realm then return h.x + dx * l, h.y + dy * l end   -- dimensao: sem terreno
  local nx, ny = h.x, h.y
  local steps = max(1, floor(l / 6))
  for i = 1, steps do
    local s = l * i / steps
    local px, py = clamp(h.x + dx * s, 15, MW - 15), clamp(h.y + dy * s, 15, MH - 15)
    if blockedCircle(px, py, CRAD) then break end
    nx, ny = px, py
  end
  return nx, ny
end
local function behindWall(u)            -- true se um bloco alto esconde a unidade na tela
  local cx, cy = floor(u.x / CELL), floor(u.y / CELL)
  for k = 1, 6 do
    local need = DEPTHPX * k - DEPTHPX * 0.5
    for o = -1, 1 do
      local x, y = cx + k + o, cy + k - o
      if x >= 0 and y >= 0 and x < GW and y < GH and WH[y * GW + x + 1] > need then return true end
    end
  end
  return false
end

-- busca de caminho (A* na grade) ---------------------------------------------------
local gS, par, stamp, closed, sid = {}, {}, {}, {}, 0
local hI, hF, hN = {}, {}, 0
local function hpush(n, f)
  hN = hN + 1
  local i = hN
  while i > 1 do
    local p = floor(i / 2)
    if hF[p] <= f then break end
    hI[i], hF[i] = hI[p], hF[p]
    i = p
  end
  hI[i], hF[i] = n, f
end
local function hpop()
  local top = hI[1]
  local ln, lf = hI[hN], hF[hN]
  hN = hN - 1
  if hN > 0 then
    local i = 1
    while true do
      local c = i * 2
      if c > hN then break end
      if c < hN and hF[c + 1] < hF[c] then c = c + 1 end
      if hF[c] >= lf then break end
      hI[i], hF[i] = hI[c], hF[c]
      i = c
    end
    hI[i], hF[i] = ln, lf
  end
  return top
end
local DIRS = {{1, 0, 1}, {-1, 0, 1}, {0, 1, 1}, {0, -1, 1}, {1, 1, 1.4142}, {-1, 1, 1.4142}, {1, -1, 1.4142}, {-1, -1, 1.4142}}
local function astar(sx, sy, gx, gy, strict)
  sid = sid + 1
  hN = 0
  local sN, gN = sy * GW + sx + 1, gy * GW + gx + 1
  gS[sN] = 0; par[sN] = 0; stamp[sN] = sid
  hpush(sN, 0)
  local expanded = 0
  while hN > 0 do
    local n = hpop()
    if n == gN then
      local rev, k = {}, n
      while k ~= 0 do rev[#rev + 1] = k; k = par[k] end
      local path = {}
      for i = #rev, 1, -1 do path[#path + 1] = rev[i] end
      return path
    end
    if closed[n] ~= sid then
      closed[n] = sid
      expanded = expanded + 1
      if expanded > 12000 then return nil end
      local cx, cy = (n - 1) % GW, floor((n - 1) / GW)
      for d = 1, 8 do
        local dd = DIRS[d]
        local nx, ny = cx + dd[1], cy + dd[2]
        local ok = walkable(nx, ny, strict) or (nx == gx and ny == gy)
        if ok and dd[1] ~= 0 and dd[2] ~= 0 then
          ok = walkable(cx + dd[1], cy, strict) and walkable(cx, cy + dd[2], strict)
        end
        if ok then
          local m = ny * GW + nx + 1
          if closed[m] ~= sid then
            local ng = gS[n] + dd[3]
            if stamp[m] ~= sid or ng < gS[m] then
              stamp[m] = sid; gS[m] = ng; par[m] = n
              local hx, hy = abs(nx - gx), abs(ny - gy)
              hpush(m, ng + hx + hy - 0.5858 * min(hx, hy))
            end
          end
        end
      end
    end
  end
  return nil
end
local function findPath(x0, y0, x1, y1)  -- lista de pontos de mundo (ja suavizada) ou nil
  local sx, sy = clamp(floor(x0 / CELL), 0, GW - 1), clamp(floor(y0 / CELL), 0, GH - 1)
  local gx, gy = nearestFreeCell(clamp(floor(x1 / CELL), 0, GW - 1), clamp(floor(y1 / CELL), 0, GH - 1), true)
  local cells = astar(sx, sy, gx, gy, true) or astar(sx, sy, gx, gy, false)
  if not cells then return nil end
  local pts = {}
  for i = 1, #cells do
    local n = cells[i]
    pts[i] = {x = ((n - 1) % GW + 0.5) * CELL, y = (floor((n - 1) / GW) + 0.5) * CELL}
  end
  local out, a = {}, 1
  while a < #pts do
    local b = #pts
    while b > a + 1 and not clearLine(pts[a].x, pts[a].y, pts[b].x, pts[b].y, CRAD + 1) do b = b - 1 end
    out[#out + 1] = pts[b]; a = b
  end
  return out
end


local function spr(n, x, y, z, sc, face, col, a)
  local im = I(n); local px, py = proj(x, y, z)
  col = col or {1, 1, 1}
  lg.setColor(col[1], col[2], col[3], a or 1)
  lg.draw(im, px, py, 0, sc * Z * (face or 1), sc * Z, im:getWidth() / 2, im:getHeight())
end

function LUM.I(n)
  if not LUM.img[n] then LUM.img[n] = lg.newImage("assets/luminha/" .. n .. ".png") end
  return LUM.img[n]
end
-- frames desenhados olhando pra esquerda (o resto da folha olha pra direita): inverte pra ficarem consistentes
LUM.mir = {walk4 = true, walk5 = true, walk6 = true, walk7 = true, walk8 = true}
function LUM.spr(n, x, y, z, sc, face, col, a, rot)
  local im = LUM.I(n); local px, py = proj(x, y, z)
  if LUM.mir[n] then face = -(face or 1) end
  col = col or {1, 1, 1}
  lg.setColor(col[1], col[2], col[3], a or 1)
  lg.draw(im, px, py, rot or 0, sc * Z * (face or 1), sc * Z, im:getWidth() / 2, im:getHeight())
end
function LUM.cd(k) return (G.char == "luminha" and CDL or (G.char == "jaj" and CDJ or CD))[k] end

-- JAJ, o Mago da Cachaca ----------------------------------------------------------
local JAJ = {img = {}, ui = {}, SC = 0.78, an = {walk1={58,110},walk2={45,109},walk3={47,111},walk4={50,110},walk5={50,111},walk6={48,111},walk7={49,112},walk8={48,109},walk9={48,112},walk10={49,112},walk11={47,112},walk12={48,112},walk13={48,114},walk14={47,114},idle1={58,106},idle2={56,107},idle3={52,110},idle4={46,109},idle5={57,102},idle6={50,110},qpull1={58,100},qpull2={52,108},qpull3={59,107},qpush1={54,101},qpush2={56,103},qpush3={88,116},water1={58,98},water2={50,101},waterthrow={59,98},cach1={46,102},cach2={59,108},cachswing={77,102},cachswing2={74,97},cachthrow={54,97},dash={70,80},down={57,56},ult1={63,121},ult2={60,123},ult3={48,125},ult4={52,116},ult5={58,136},ult6={64,134},ult7={69,136},s1={58,107},s2={51,112},s3={48,111},s4={38,111},s5={42,109},s6={47,111},s7={51,114},s8={56,100},s9={57,114},s10={53,112},s13={50,116}}}
local UIS = {mono = UI, luminha = LUM.ui, jaj = JAJ.ui}
function JAJ.I(n)
  if not JAJ.img[n] then
    JAJ.img[n] = lg.newImage("assets/jaj/" .. n .. ".png"); JAJ.img[n]:setFilter("linear", "linear")
  end
  return JAJ.img[n]
end
function JAJ.spr(n, x, y, z, sc, face, col, a, rot)
  local im = JAJ.I(n); local px, py = proj(x, y, z)
  col = col or {1, 1, 1}
  local an = JAJ.an[n]
  local ox, oy = im:getWidth() / 2, im:getHeight()
  if an then ox, oy = an[1], an[2] end
  lg.setColor(col[1], col[2], col[3], a or 1)
  lg.draw(im, px, py, rot or 0, sc * Z * (face or 1), sc * Z, ox, oy)
end

local function addFloat(x, y, txt, col, life)
  G.floats[#G.floats + 1] = {x = x, y = y, txt = txt, col = col or {1, 1, 1}, t = 0, life = life or 0.9}
end
local function addFX(f) f.t = 0; G.fx[#G.fx + 1] = f end
local function newEnt(o)
  nextId = nextId + 1
  o.id = nextId; o.hp = o.hp or 100; o.max = o.hp; o.face = 1
  o.lx, o.ly = o.x, o.y
  o.cd, o.stun, o.flash, o.buffT, o.aura, o.swing = 0, 0, 0, 0, 0, 0
  o.t = random() * 5
  if o.kind == "hero" then o.k, o.d, o.a, o.cs, o.hitBy = 0, 0, 0, 0, {} end   -- placar: abates, mortes, assistencias, tropas
  G.ents[#G.ents + 1] = o
  return o
end
local function spawnDrop(x, y)
  if G.char ~= "mono" then return end   -- goticas coletaveis: so o Mono usa
  x, y = nearestFree(clamp(x, 60, MW - 60), clamp(y, 60, MH - 60))
  newEnt({kind = "drop", x = x, y = y, r = 0})
end
local function alive(e) return e.team and not e.dead and not e.down and e.hp > 0 end
-- fog of war: o time 1 so enxerga inimigos (herois/minions) dentro do raio de visao dos seus,
-- e a visao e BLOQUEADA por parede (raycast contra a grade de paredes)
local VIS_R = {hero = 430, minion = 300, tower = 480, core = 450}
local VIS_N = {hero = 64, minion = 28, tower = 72, core = 72}
local function los(x0, y0, x1, y1)
  local dx, dy = x1 - x0, y1 - y0
  local n = math.ceil(sqrt(dx * dx + dy * dy) / 20)
  for i = 1, n - 1 do
    local t = i / n
    if blockedPt(x0 + dx * t, y0 + dy * t) then return false end
  end
  return true
end
local function visRays(x, y, r, N)       -- distancia ate a parede em N direcoes (interna = r, externa = 1.25 r p/ borda suave)
  local inner, outer = {}, {}
  local rmax = r * 1.25
  for i = 0, N - 1 do
    local a = i / N * 2 * math.pi
    local cx, cy = math.cos(a), math.sin(a)
    local d = 0
    while d < rmax do
      d = d + 20
      if blockedPt(x + cx * d, y + cy * d) then d = d + 6; break end
    end
    d = min(d, rmax)
    outer[i + 1] = d; inner[i + 1] = min(d, r)
  end
  return inner, outer
end
local function visUpdate()
  local v = {}
  G.vf = (G.vf or 0) + 1
  for _, e in ipairs(G.ents) do
    if e.team == 1 and not e.dead and not e.down and VIS_R[e.kind] then
      local r, N = VIS_R[e.kind], VIS_N[e.kind]
      local sv = {x = e.x, y = e.y, r = r, N = N}
      if e.kind == "tower" or e.kind == "core" then      -- estatico: calcula uma vez so
        if not e._vi then e._vi, e._vo = visRays(e.x, e.y, r, N) end
        sv.inner, sv.outer = e._vi, e._vo
      else
        sv.inner, sv.outer = visRays(e.x, e.y, r, N)
      end
      v[#v + 1] = sv
    end
  end
  G.vis = v
end
local function seen(x, y)
  for _, sv in ipairs(G.vis or {}) do
    local dx, dy = x - sv.x, y - sv.y
    if dx * dx + dy * dy < sv.r * sv.r and los(sv.x, sv.y, x, y) then return true end
  end
  return false
end
local function shown(e)
  if e.realm then return true end
  if e.team ~= 2 or e.kind == "tower" or e.kind == "core" then return true end
  if e._vf ~= G.vf then e._vf = G.vf; e._vs = seen(e.x, e.y) end
  return e._vs
end

local kill
local function lumPassive(t)
  G.ghosts = (G.ghosts or 0) + 1
  addFX({lum = true, frames = {"ghost1"}, x = t.x, y = t.y, z = 10, vz = 70, dur = 0.9, scale = 0.7})
  if G.ghosts >= 4 then
    G.ghosts = 0
    local h = G.hero
    h.quad = 8; h.buffT = max(h.buffT, 8)
    addFloat(h.x, h.y, "QUADRAKILL!", {1, 0.6, 0.9}, 1.8)
    addFX({lum = true, add = true, frames = {"boom2"}, x = h.x, y = h.y, z = 10, dur = 0.5, scale = 0.9})
  end
end
local function hurt(t, d, src)
  if not alive(t) then return end
  if src and (src.realm or false) ~= (t.realm or false) then return end   -- outra dimensao: so quem esta dentro se acerta
  if src and src.kind == "hero" and t.kind == "hero" and src.team ~= t.team then src.aggT = 2.5; src.aggTeam = t.team end  -- bateu em heroi: as torres do time dele passam a mirar nele
  if src and src.kind == "hero" and t.kind == "hero" and src.team ~= t.team and t.hitBy then t.hitBy[src] = G.time end   -- candidato a assistencia
  if t.recall and d > 0 then t.recall = nil; addFloat(t.x, t.y, "Recall cancelado", {1, 0.7, 0.7}, 0.9) end
  if (t.shield or 0) > 0 then          -- Aventalzinho: o escudo absorve primeiro
    local ab = min(t.shield, d); t.shield = t.shield - ab; d = d - ab
    if t.shield <= 0 then t.shield = 0; t.shT = 0 end
    if d <= 0 then
      t.flash = 0.06
      addFloat(t.x, t.y, "escudo!", {0.75, 0.6, 1}, 0.6)
      return
    end
  end
  t.hp = t.hp - d; t.flash = 0.12
  addFloat(t.x, t.y, tostring(floor(d)), t.team == 2 and {1, 0.9, 0.5} or {1, 0.5, 0.5}, 0.7)
  if t.hp <= 0 then t.hp = 0; kill(t, src) end
end
local function feedPortrait(u)      -- retrato de um heroi (null se nao for heroi)
  if not u or u.kind ~= "hero" then return nil end
  if u.jaj then return JAJ.ui.portrait elseif u.lum then return LUM.ui.portrait end
  return UI.portrait
end
local function pushFeed(t, src)         -- feed de abates: quem matou -> quem morreu
  if not G.feed then return end
  local k = src and {kind = src.kind, team = src.team, ranged = src.ranged, port = feedPortrait(src), name = src.name} or nil
  G.feed[#G.feed + 1] = {killer = k, victim = {team = t.team, port = feedPortrait(t), name = t.name or "?"}, t = 0, life = 7}
  if #G.feed > 5 then table.remove(G.feed, 1) end
end
function kill(t, src)
  if t.kind == "hero" then pushFeed(t, src) end
  if t.team == 2 and src and src.team == 1 then      -- recompensa em gold (todo o time ajuda, o abate e do heroi)
    local b = (t.kind == "hero" and 250) or (t.kind == "tower" and 150) or (t.kind == "minion" and 18) or 0
    if b > 0 then
      local mine = (src == G.hero)
      local g = mine and b or floor(b * 0.4)
      G.gold = G.gold + g
      if mine then addFloat(t.x, t.y - 20, "+" .. g .. "g", {1, 0.85, 0.3}, 1.1) end
    end
  end
  if G.char == "luminha" and src and src == G.hero and t.team == 2 and t.kind == "hero" then lumPassive(t) end
  if t.kind == "hero" then     -- placar: morte, abate e assistencias (quem bateu nos ultimos 10s)
    t.d = (t.d or 0) + 1
    local ct = src and src.team
    if src and src.kind == "hero" and src.team ~= t.team then
      src.k = (src.k or 0) + 1
      if src == G.hero then addFloat(src.x, src.y - 45, "Abate!", {1, 0.85, 0.3}, 1.2) end
    end
    for _, hh in ipairs(G.ents) do
      if hh.kind == "hero" and hh.team == ct and hh ~= src and t.hitBy and t.hitBy[hh] and G.time - t.hitBy[hh] <= 10 then
        hh.a = (hh.a or 0) + 1
        if hh == G.hero then addFloat(hh.x, hh.y - 45, "Assistencia!", {0.8, 0.9, 1}, 1.2) end
      end
    end
    t.hitBy = {}
  elseif t.kind == "minion" and src and src.kind == "hero" then src.cs = (src.cs or 0) + 1 end
  if t.realm and t.rx then
    t.x, t.y = t.rx, t.ry; t.lx, t.ly = t.x, t.y; t.rx, t.ry, t.ex, t.ey = nil, nil, nil, nil; t.realm = nil
    if t.kind == "hero" then t.scythe = nil; if t.lum then t.rng = t.baseRng or t.rng end end
  end
  if t.kind == "hero" then
    t.down = true; t.respawn = 7; t.downT = 0; t.cast = nil; t.recall = nil; t.dest = nil; t.tgt = nil; t.amove = nil; t.tgtA = nil; t.ride = nil; t.fall = nil
    if t.team == 2 then spawnDrop(t.x, t.y); G.kills = G.kills + 1 end
  elseif t.kind == "core" then
    G.over = (t.team == 2) and "win" or "lose"
  else
    t.dead = true
    if t.kind == "minion" then addFX({frames = {"p91"}, x = t.x, y = t.y, dur = 0.35, scale = 0.5, col = TC[t.team]}) end
    if t.team == 2 then
      G.kills = G.kills + 1
      if t.kind == "minion" then spawnDrop(t.x, t.y) end      -- todo minion inimigo solta uma gotica (so o Mono coleta)
    end
  end
end

local function foeNear(u, range, prefer, noBuild)
  local best, bs
  for _, e in ipairs(G.ents) do
    if e.team ~= u.team and alive(e) and (e.realm or false) == (u.realm or false)
       and not (noBuild and (e.kind == "core" or e.kind == "tower")) then
      local d = dist(u, e) - e.r
      if d <= range then
        local s = d - ((prefer and prefer(e)) and 1000 or 0)
        if not bs or s < bs then best, bs = e, s end
      end
    end
  end
  return best
end

local function spdOf(u) return u.speed * (u.buffT > 0 and 1.15 or 1) * (u.aura > 0 and 1.2 or 1) * ((u.slow or 0) > 0 and 0.5 or 1) * ((u.slapT or 0) > 0 and 1.35 or 1) * ((u.partySlow or false) and 0.5 or 1) end
local function moveTo(u, tx, ty, dt)
  local dx, dy = tx - u.x, ty - u.y; local d = sqrt(dx * dx + dy * dy)
  if d < 3 then return false end
  local s = min(spdOf(u) * dt, d)
  tryMove(u, clamp(u.x + dx / d * s, 15, MW - 15), clamp(u.y + dy / d * s, 15, MH - 15))
  local sdx = (dx - dy) * KX
  if abs(sdx) > 0.5 then u.face = sdx > 0 and 1 or -1 end
  return true
end
-- anda ate (tx, ty) contornando mata e pedra (A* quando a reta esta bloqueada)
local function navMove(u, tx, ty, dt)
  if u.realm then return moveTo(u, tx, ty, dt) end     -- na arena: anda em linha reta
  if u.navTX and (abs(tx - u.navTX) > 60 or abs(ty - u.navTY) > 60) then u.navT = 0 end
  u.navT = (u.navT or random() * 0.3) - dt
  if u.navT <= 0 then
    if PATHN < 3 then
      PATHN = PATHN + 1
      u.navT = 0.35; u.navTX, u.navTY = tx, ty
      if clearLine(u.x, u.y, tx, ty, CRAD) then u.wps = nil
      else u.wps = findPath(u.x, u.y, tx, ty); u.wi = 1 end
    else
      u.navT = 0.03
    end
  end
  local gx, gy = tx, ty
  if u.wps then
    local w = u.wps[u.wi]
    while w and dist(u, w) < 14 do u.wi = u.wi + 1; w = u.wps[u.wi] end
    if w then gx, gy = w.x, w.y else u.wps = nil end
  end
  local ox, oy = u.x, u.y
  local moved = moveTo(u, gx, gy, dt)
  local mx, my = u.x - ox, u.y - oy
  local want = spdOf(u) * dt * 0.08
  if moved and mx * mx + my * my < want * want then u.stk = (u.stk or 0) + dt else u.stk = 0 end
  if u.stk > 0.8 then u.stk = 0; return false end   -- encurralado: desiste
  return moved
end

local function addProj(p) p.trav = 0; p.z = p.z or 40; if p.realm == nil and p.owner and p.owner.realm then p.realm = true end; G.proj[#G.proj + 1] = p end
local function scrAng(dx, dy) return atan2((dx + dy) * KY, (dx - dy) * KX) end
local function attack(u, t)
  if (u.silence or 0) > 0 then return end   -- xingado: sem atacar
  u.cd = u.atkcd / ((u.buffT > 0 and 1.8 or 1) * ((u.slapT or 0) > 0 and 1.4 or 1))
  local d = u.dmg * (u.aura > 0 and 1.3 or 1) * ((u.quad or 0) > 0 and 1.5 or 1)
  if u.kind == "tower" then   -- tiros seguidos no mesmo alvo ficam mais fortes (ate +125%)
    if u.lastTgt == t then u.hits = min((u.hits or 0) + 1, 5) else u.hits = 0; u.lastTgt = t end
    d = d * (1 + 0.25 * u.hits)
  end
  u.face = faceTo(u, t); u.swing = 0.25
  if u.scythe then    -- foice: onda de corte em linha, atravessa quem estiver no caminho
    local dx, dy = t.x - u.x, t.y - u.y; local n = sqrt(dx * dx + dy * dy)
    if n < 1 then dx, dy, n = 1, 0, 1 end
    dx, dy = dx / n, dy / n
    u.cd = 0.55 / (u.buffT > 0 and 1.8 or 1); u.swing = 0.3
    addProj({x = u.x, y = u.y, dx = dx, dy = dy, speed = 1000, range = u.rng + 60, dmg = 95 * ((u.quad or 0) > 0 and 1.5 or 1),
             team = u.team, owner = u, slash = true, r = 38, hit = {}, ang = scrAng(dx, dy), z = 36, realm = true})
    return
  end
  if u.ranged then
    addProj({x = u.x, y = u.y, target = t, speed = 520, dmg = d, team = u.team, owner = u,
             bone = (u.kind == "hero" and not u.jaj and not u.lum), jheart = u.jaj, yarn = u.lum, orb = (u.kind == "minion"), z = u.kind == "tower" and 90 or 40})
  else
    hurt(t, d, u)
  end
end

local function reviveHero(u)
  u.down = false; u.hp = u.max; u.x, u.y = u.home.x, u.home.y; u.dest, u.tgt = nil, nil; u.amove, u.tgtA = nil, nil
  u.lx, u.ly = u.x, u.y
end
local function regen(u, dt)   -- fonte do nucleo: cura rapido (~6s pra encher) num raio maior; fora da base regen lenta
  local inBase = dist(u, G.cores[u.team]) < 300
  u.hp = min(u.max, u.hp + (inBase and (60 + 0.075 * u.max) or 3) * dt)
end

local function isHeroFoe(e) return e.kind == "hero" end
local function heroPlayer(h, dt)
  if h.tgt and not alive(h.tgt) then h.tgt = nil; h.tgtA = nil end
  if h.tgt and h.tgtA and not shown(h.tgt) then h.tgt = nil; h.tgtA = nil end   -- alvo do A sumiu na neblina
  local moving = false
  if h.dest then
    moving = navMove(h, h.dest.x, h.dest.y, dt)
    if not moving then h.dest = nil end
  elseif h.tgt then
    if dist(h, h.tgt) - h.tgt.r <= h.rng then
      h.face = faceTo(h, h.tgt)
      if h.cd <= 0 then attack(h, h.tgt) end
    else moving = navMove(h, h.tgt.x, h.tgt.y, dt) end
  elseif h.amove then      -- attack-move: anda ate o ponto e ataca o que aparecer no caminho (campeoes primeiro)
    local t = foeNear(h, h.rng, isHeroFoe)   -- so para pra bater em quem ja esta no alcance (nao se expoe)
    if t and not shown(t) then t = nil end
    if t then
      h.tgt = t; h.tgtA = true
    else
      moving = navMove(h, h.amove.x, h.amove.y, dt)
      if not moving or dist(h, h.amove) < 20 then h.amove = nil end
    end
  else
    local t = foeNear(h, h.rng, isHeroFoe)
    if t and h.cd <= 0 then attack(h, t) end
  end
  h.moving = moving
  regen(h, dt)
  for _, e in ipairs(G.ents) do
    if e.kind == "drop" and not e.dead and dist(h, e) < 45 then
      e.dead = true
      local heal = (G.char == "luminha") and 70 or ((G.char == "jaj") and 50 or nil)
      if heal then h.hp = min(h.max, h.hp + heal) else G.stacks = min(9, G.stacks + 1) end
      addFloat(h.x, h.y, heal and "+vida" or "+1", {0.8, 0.5, 1}, 1)
      if random() < 0.3 then addFloat(h.x, h.y - 25, (heal and "Miau... <3" or "Goticas... <3"), {1, 0.6, 0.85}, 1.6) end
    end
  end
end

local aiAbilities     -- habilidades dos herois controlados pela IA (definido apos os kits do jogador)
local function heroAI(u, dt)
  if u.acd then for k, v in pairs(u.acd) do u.acd[k] = max(0, v - dt) end end
  if aiAbilities and not u.cast and (u.silence or 0) <= 0 then aiAbilities(u) end
  if u.realm then      -- dentro da dimensao: sem retirada nem lane, vai direto no inimigo (campeao primeiro)
    local t = foeNear(u, 9999, isHeroFoe)
    local mv = false
    if t then
      if dist(u, t) - t.r <= u.rng then
        u.face = faceTo(u, t)
        if u.cd <= 0 then attack(u, t) end
      else mv = navMove(u, t.x, t.y, dt) end
    end
    u.moving = mv
    return
  end
  if u.hp < u.max * 0.3 then u.retreat = true elseif u.hp > u.max * 0.85 then u.retreat = false end
  local moving = false
  if u.retreat then
    local core = G.cores[u.team]
    moving = navMove(u, core.x, core.y, dt)  -- vai pro circulo roxo do nucleo curar
  else
    local t = foeNear(u, u.sight)
    if t then
      if dist(u, t) - t.r <= u.rng then
        u.face = faceTo(u, t)
        if u.cd <= 0 then attack(u, t) end
      else moving = navMove(u, t.x, t.y, dt) end
    else
      local f, fd = nil, -1
      for _, e in ipairs(G.ents) do
        if e.kind == "minion" and e.team == u.team and not e.dead then
          local d = dist(e, G.cores[u.team])
          if u.lane and LANES[u.lane] then      -- cada heroi de IA prefere a propria lane (espalha o time)
            local want = pathOf(u.team, LANES[u.lane])
            if e.path == want then d = d + 5000 end
          end
          if d > fd then fd, f = d, e end
        end
      end
      if f then if dist(u, f) > 120 then moving = navMove(u, f.x, f.y, dt) end
      else moving = navMove(u, u.home.x, u.home.y, dt) end
    end
  end
  u.moving = moving
  regen(u, dt)
end

local function step(u, dt)
  u.t = u.t + dt
  if not u.team then return end
  u.cd = max(0, u.cd - dt); u.stun = max(0, u.stun - dt); u.flash = max(0, u.flash - dt)
  u.aggT = max(0, (u.aggT or 0) - dt)
  u.buffT = max(0, u.buffT - dt); u.aura = max(0, u.aura - dt); u.swing = max(0, u.swing - dt)
  u.slow = max(0, (u.slow or 0) - dt); u.quad = max(0, (u.quad or 0) - dt)
  u.reflect = max(0, (u.reflect or 0) - dt); u.dashT = max(0, (u.dashT or 0) - dt)
  u.charm = max(0, (u.charm or 0) - dt); u.slapT = max(0, (u.slapT or 0) - dt); u.partyT = max(0, (u.partyT or 0) - dt); u.silence = max(0, (u.silence or 0) - dt)
  if u.kind == "core" or u.dead then return end
  if u.jmove then       -- puxado/empurrado pelo Fone Merda
    local m = u.jmove
    local adv = min(dt, m.dur - m.t); m.t = m.t + adv
    local k = adv / m.dur
    local wx, wy = m.dx * k, m.dy * k       -- anda em passos curtos: nao atravessa parede fina
    local n = max(1, math.ceil(sqrt(wx * wx + wy * wy) / 5))
    for _ = 1, n do
      if not tryMove(u, clamp(u.x + wx / n, 15, MW - 15), clamp(u.y + wy / n, 15, MH - 15)) then m.t = m.dur; break end
    end
    if m.t >= m.dur then u.jmove = nil; u.wps = nil; u.navT = 0; u.lx, u.ly = u.x, u.y end
    u.moving = false
    return
  end
  if u.kind == "hero" then
    if u.cast then u.cast.t = u.cast.t + dt; if u.cast.t >= u.cast.dur then u.cast = nil end end
    if u.down then
      u.downT = u.downT + dt; u.respawn = u.respawn - dt
      if u.respawn <= 0 then reviveHero(u) end
      return
    end
  end
  if u.jaj and u.kind == "hero" then JAJ.passive(u, dt) end
  if u.kind == "hero" and u.fall then LUM.fallStep(u, dt) end
  if u.kind == "hero" and u.ride then
    if u.stun > 0 then LUM.crash(u, "Derrubada!") else LUM.rideStep(u, dt) end
    u.moving = false
    return
  end
  if u.stun > 0 then u.moving = false; return end
  if u.charm > 0 then      -- encantado: caminha em direcao a quem lancou, sem controle
    local s = u.charmSrc
    if s and alive(s) then
      if dist(u, s) > s.r + u.r + 15 then u.moving = navMove(u, s.x, s.y, dt) else u.moving = false end
    else u.charm = 0 end
    return
  end
  if u.kind == "tower" then
    -- prioridade: 1) heroi inimigo que acabou de bater em um heroi aliado, 2) tropas, 3) herois
    local best, bs
    for _, e in ipairs(G.ents) do
      if e.team ~= u.team and alive(e) and (e.realm or false) == (u.realm or false) and (e.kind == "minion" or e.kind == "hero") then
        local d = dist(u, e) - e.r
        if d <= u.rng then
          local s = d
          if e.kind == "hero" and (e.aggT or 0) > 0 and e.aggTeam == u.team then s = s - 2000
          elseif e.kind == "minion" then s = s - 1000 end
          if not bs or s < bs then best, bs = e, s end
        end
      end
    end
    if best then
      u.face = faceTo(u, best)
      if u.cd <= 0 then attack(u, best) end
    else u.lastTgt = nil; u.hits = 0 end
  elseif u.kind == "minion" then
    local t = foeNear(u, u.sight)
    if t then
      if dist(u, t) - t.r <= u.rng then if u.cd <= 0 then attack(u, t) end
      else navMove(u, t.x, t.y, dt) end
    else
      local path, wp = u.path, u.wp
      while wp <= #path and dist(u, path[wp]) < 40 do wp = wp + 1 end
      u.wp = wp
      if wp <= #path then navMove(u, path[wp].x, path[wp].y, dt)
      else local c = G.cores[3 - u.team]; navMove(u, c.x, c.y, dt) end
    end
  elseif u.kind == "hero" then
    if u.ai then heroAI(u, dt) else heroPlayer(u, dt) end
  end
end

local function spawnWave()
  for team = 1, 2 do
    for _, lane in ipairs(LANES) do
      local path = pathOf(team, lane)
      for i = 1, 3 do
        local p = pathPos(path, 60 + i * 34); local rg = (i == 3)
        local mx, my = nearestFree(p.x, p.y)
        newEnt({kind = "minion", team = team, x = mx, y = my, hp = rg and 95 or 190, r = 10,
                rng = rg and 160 or 50, dmg = rg and 15 or 12, atkcd = rg and 1.2 or 0.9, speed = rg and 85 or 105, sight = 200,
                ranged = rg, hit = 30, hz = 25, path = path, wp = 2})
      end
    end
  end
end

function newGame(char, side)
  char = char or "mono"
  FLIP = (side == 2)
  TC[1], TC[2] = (FLIP and TC.PINK or TC.PURPLE), (FLIP and TC.PURPLE or TC.PINK)
  nextId = 0
  G = {ents = {}, proj = {}, fx = {}, floats = {}, parts = {}, zones = {}, fall = {}, cores = {},
       time = 0, spawn = 2, dropT = 3, kills = 0, stacks = 0, cds = {q = 0, w = 0, e = 0, r = 0},
       gold = 100, cdr = 0, inv = {}, shop = false,
       char = char, ghosts = 0, lzones = {}, flashT = 0, jbot = {}, jz = {}, jmode = "water", allies = {}, rivals = {}, feed = {}}
  for team = 1, 2 do
    local cx, cy = W2(((team == 1) ~= FLIP) and 100 or 1180, 616)
    G.cores[team] = newEnt({kind = "core", team = team, x = cx, y = cy, hp = 1800, r = 36, hit = 70, hz = 80})
    for _, lane in ipairs(LANES) do
      local path = pathOf(team, lane)
      for _, f in ipairs({0.17, 0.33}) do
        local p = pathPos(path, pathLen(path) * f)
        local tx, ty = nearestFree(p.x, p.y)
        newEnt({kind = "tower", team = team, x = tx, y = ty, hp = 750, r = 20, rng = 280, dmg = 85,
                atkcd = 1.0, ranged = true, hit = 48, hz = 55})
      end
    end
    local hx, hy = W2(((team == 1) ~= FLIP) and 175 or 1105, 616)
    local isP = (team == 1)
    local h
    if isP then   -- o jogador (so no time 1); os herois de IA de cada time vem logo abaixo
      h = newEnt({kind = "hero", team = team, x = hx, y = hy, home = {x = hx, y = hy},
        hp = 600, r = 16, rng = 210, dmg = 45, atkcd = 0.6, speed = 280, sight = 300, ranged = true,
        ai = false, name = "Mono", hit = 42, hz = 50})
      h.baseRng = 190
      if char == "luminha" then
        h.name = "Luminha"; h.hp = 550; h.max = 550; h.rng = 240; h.baseRng = 240; h.lum = true; h.dmg = 42; h.atkcd = 0.65; h.speed = 285; h.ranged = true
      end
      if char == "jaj" then
        h.name = "JAJ"; h.jaj = true; h.hp = 480; h.max = 480; h.rng = 175; h.dmg = 30; h.atkcd = 0.75; h.speed = 275
        h.shield = SHIELD_AMT; h.shT = 0
      end
      G.hero = h
    end
    -- herois de IA: time do jogador = 2 aliados (os outros dois personagens: com o Mono, Luminha + JAJ);
    -- time inimigo = os 3 personagens (Mono, Luminha e JAJ)
    G.allies, G.rivals = G.allies or {}, G.rivals or {}
    local function mkAI(kind, tm, x, y, i)
      local o = {kind = "hero", team = tm, x = x, y = y, home = {x = x, y = y}, r = 16, sight = 300, ranged = true,
                 ai = true, hit = 42, hz = 50, lane = i, ally = (tm == 1) or nil}
      if kind == "mono" then
        o.hp, o.rng, o.dmg, o.atkcd, o.speed, o.name = 600, 210, 45, 0.6, 280, "Mono"
        o.kit = "mono"; o.acd = {q = 2 + i, w = 5 + i, e = 4 + i, r = 15 + 2 * i}
      elseif kind == "luminha" then
        o.hp, o.rng, o.baseRng, o.dmg, o.atkcd, o.speed, o.name = 550, 220, 220, 38, 0.7, 255, "Luminha"
        o.lum = true; o.kit = "luminha"; o.acd = {q = 3 + i, w = 6 + i, e = 5 + i, r = 20 + 2 * i}
      else
        o.hp, o.rng, o.dmg, o.atkcd, o.speed, o.name = 480, 175, 30, 0.75, 275, "JAJ"
        o.jaj = true; o.shield = SHIELD_AMT; o.shT = 0
        o.kit = "jaj"; o.acd = {q = 3 + i, w = 4 + i, e = 6 + i, r = 25 + 2 * i}
      end
      return newEnt(o)
    end
    local offs = {{40, 40}, {-30, 70}, {70, -20}}
    local kinds = {}
    if isP then
      for _, k in ipairs({"mono", "luminha", "jaj"}) do if k ~= char then kinds[#kinds + 1] = k end end
    else
      kinds = {"mono", "luminha", "jaj"}
    end
    for i = 1, #kinds do
      local sg = (((team == 1) ~= FLIP) and 1 or -1)
      local ox, oy = offs[i][1] * sg, offs[i][2] * sg
      local ax, ay = nearestFree(hx + ox, hy + oy)
      local a = mkAI(kinds[i], team, ax, ay, i)
      if isP then
        G.allies[#G.allies + 1] = a
        if i == 1 then G.ally = a end
      else
        G.rivals[#G.rivals + 1] = a
        if i == 1 then G.rival = a end
      end
    end
  end
  G.heroList = {G.hero}
  for _, e in ipairs(G.allies) do G.heroList[#G.heroList + 1] = e end
  for _, e in ipairs(G.rivals) do G.heroList[#G.heroList + 1] = e end
  cam.x, cam.y = (G.hero.x - G.hero.y) * KX, (G.hero.x + G.hero.y) * KY
end

-- habilidades ---------------------------------------------------------------
local function aimDir(h)
  local mx, my = mouseWorld(); local dx, dy = mx - h.x, my - h.y; local d = sqrt(dx * dx + dy * dy)
  if d < 1 then return 0.707, -0.707, 1 end
  return dx / d, dy / d, d
end
local function ready(k) return G.cds[k] <= 0 and not G.hero.down and not G.over and (G.hero.charm or 0) <= 0 end
local function castQ()
  if not ready("q") then return end
  local h = G.hero; local dx, dy = aimDir(h)
  G.cds.q = CD.q; h.cast = {t = 0, dur = 0.3, frames = ANIM.throw}
  h.face = ((dx - dy) >= 0) and 1 or -1
  addProj({x = h.x, y = h.y, dx = dx, dy = dy, speed = 720, range = 580, dmg = 85, team = 1, owner = h,
           bone = true, big = true, r = 24, hit = {}, ang = scrAng(dx, dy)})
end
local function castW()
  if not ready("w") then return end
  local h = G.hero; G.cds.w = CD.w; h.buffT = 5
  h.cast = {t = 0, dur = 0.6, frames = ANIM.lament}
  addFX({frames = {98}, x = h.x, y = h.y, dur = 0.5, scale = 0.9})
  addFloat(h.x, h.y, "Lamento!", {0.85, 0.6, 1}, 1.2)
end
local function castE()
  if not ready("e") then return end
  local h = G.hero; local dx, dy, d = aimDir(h); G.cds.e = CD.e
  local l = min(d, 120)
  h.x, h.y = dashPos(h, dx, dy, l)
  h.face = ((dx - dy) >= 0) and 1 or -1; h.dest = nil
  h.cast = {t = 0, dur = 0.45, frames = ANIM.bite}
  addFX({frames = {79}, x = h.x + dx * 50, y = h.y + dy * 50, dur = 0.4, scale = 0.9})
  for _, e in ipairs(G.ents) do
    if e.team == 2 and alive(e) and dist(h, e) < 120 + e.r then
      hurt(e, 90, h); if e.kind ~= "core" and e.kind ~= "tower" then e.stun = 1.6 end
    end
  end
end
local function castR()
  if not ready("r") or G.stacks < 3 then return end
  local h = G.hero; local mx, my = mouseWorld()
  G.stacks = G.stacks - 3; G.cds.r = CD.r
  h.cast = {t = 0, dur = 0.8, frames = ANIM.rain}
  G.zones[#G.zones + 1] = {x = clamp(mx, 20, MW - 20), y = clamp(my, 20, MH - 20), r = 230, t = 0, dur = 4.2, sp = 0}
  addFloat(h.x, h.y, "Chuva de Goticas!", {1, 0.6, 0.9}, 1.5)
end

local function lumQ()
  if not ready("q") then return end
  local h = G.hero; local dx, dy = aimDir(h)
  G.cds.q = LUM.cd("q"); h.cast = {t = 0, dur = 0.3, frames = {"throw1", "throw2"}}
  h.face = ((dx - dy) >= 0) and 1 or -1
  addProj({x = h.x, y = h.y, dx = dx, dy = dy, speed = 640, range = 560, dmg = 65, team = 1, owner = h,
           yarn = true, charm = true, r = 22, hit = {}, ang = scrAng(dx, dy)})
end
local function lumW()
  if not ready("w") then return end
  local h = G.hero; local dx, dy = aimDir(h)
  G.cds.w = LUM.cd("w"); h.reflect = 1.6
  h.face = ((dx - dy) >= 0) and 1 or -1
  h.cast = {t = 0, dur = 0.5, frames = {"wcast"}}
  addFX({lum = true, add = true, frames = {"wburst"}, x = h.x + dx * 24, y = h.y + dy * 24, z = 32, dur = 0.4, scale = 0.7, flip = h.face})
  addFloat(h.x, h.y, "Testa reluzente!", {1, 0.8, 0.95}, 1.2)
end
-- bike: voce pilota com o mouse (a bike vira em direcao ao cursor) ate cair ----------
local RIDE_MAX = 6.5
function LUM.crash(h, why)
  local r = h.ride; if not r then return end
  h.ride = nil; h.moving = false; h.dest = nil; h.tgt = nil
  h.fall = {t = 0, dur = 1.1, ang = r.ang, spd = r.spd}
  h.stun = max(h.stun, 1.1)
  G.cds.e = LUM.cd("e")
  addFloat(h.x, h.y, why or "Caiu da bike!", {1, 0.75, 0.85}, 1.5)
  addFX({lum = true, add = true, frames = {"boom2"}, x = h.x, y = h.y, z = 12, dur = 0.45, scale = 0.8})
  for i = 1, 3 do
    addFX({lum = true, flat = true, frames = {(i % 2 == 0) and "mud1" or "mud2"}, x = h.x + cos(r.ang) * i * 14, y = h.y + sin(r.ang) * i * 14,
           dur = 1.4, scale = 0.7, grow = 0})
  end
end
function LUM.fallStep(h, dt)
  local f = h.fall; f.t = f.t + dt
  local k = max(0, 1 - f.t / 0.6)
  tryMove(h, h.x + cos(f.ang) * f.spd * 0.55 * k * dt, h.y + sin(f.ang) * f.spd * 0.55 * k * dt)
  if f.t >= f.dur then h.fall = nil end
end
function LUM.rideStep(h, dt)
  local r = h.ride
  r.t = r.t + dt
  if r.t >= RIDE_MAX then LUM.crash(h, "Sem folego!"); return end
  -- direcao: gira em direcao ao cursor com velocidade de giro limitada (mais rapido = curva mais aberta)
  local mx, my = mouseWorld()
  local ddx, ddy = mx - h.x, my - h.y
  local turn = 0
  if ddx * ddx + ddy * ddy > 45 * 45 then
    local da = (atan2(ddy, ddx) - r.ang + pi) % (2 * pi) - pi
    local maxT = (3.1 - 1.5 * min(1, max(0, (r.spd - 170) / 270))) * dt
    turn = clamp(da, -maxT, maxT)
  end
  r.ang = r.ang + turn
  r.turn = r.turn + (turn / dt - r.turn) * min(1, dt * 8)
  local top = 440 * (spdOf(h) / h.speed)
  if r.spd < top then r.spd = min(top, r.spd + 280 * dt) else r.spd = max(top, r.spd - 400 * dt) end
  local dx, dy = cos(r.ang), sin(r.ang)
  local sdx = (dx - dy)
  if abs(sdx) > 0.3 then h.face = sdx > 0 and 1 or -1 end
  -- anda em passos curtos (nao atravessa parede)
  local tot = r.spd * dt; local n = max(1, math.ceil(tot / 8)); local sd = tot / n
  for _ = 1, n do
    local wx, wy = h.x + dx * sd, h.y + dy * sd
    local nx, ny = clamp(wx, 15, MW - 15), clamp(wy, 15, MH - 15)
    if nx ~= wx or ny ~= wy then LUM.crash(h, "Bateu na borda!"); return end
    if blockedCircle(nx, ny, CRAD) then
      local ox, oy = h.x, h.y
      tryMove(h, nx, ny)
      local mv = sqrt((h.x - ox) ^ 2 + (h.y - oy) ^ 2)
      if mv < sd * 0.45 then LUM.crash(h, "Bateu na parede!"); return end
      r.spd = r.spd * 0.97
    else
      h.x, h.y = nx, ny
    end
  end
  h.lx, h.ly = h.x, h.y
  -- trilha de lama
  r.mud = r.mud - dt
  if r.mud <= 0 then
    r.mud = 0.09
    addFX({lum = true, flat = true, frames = {(floor(r.t * 11) % 2 == 0) and "mud1" or "mud2"}, x = h.x - dx * 10, y = h.y - dy * 10,
           dur = 1.0, scale = 0.45, grow = 0})
  end
  -- atropela inimigos (uma vez cada); torre/nucleo derrubam
  for _, e in ipairs(G.ents) do
    if e.team == 2 and alive(e) and (e.realm or false) == (h.realm or false) then
      local d = dist(h, e)
      if e.kind == "tower" or e.kind == "core" then
        if d < e.r + 14 then LUM.crash(h, "Bateu na construcao!"); return end
      elseif not r.hit[e] and d < 28 + e.r then
        r.hit[e] = true
        hurt(e, 60, h)
        e.slow = 3; e.stun = max(e.stun, 0.5)
        tryMove(e, e.x + dx * 46, e.y + dy * 46)
        r.spd = r.spd * 0.88
        addFX({lum = true, flat = true, frames = {"mud2"}, x = e.x, y = e.y, dur = 1.6, scale = 0.7, grow = 0})
        addFX({lum = true, add = true, frames = {"spark"}, x = e.x, y = e.y, z = 30, dur = 0.3, scale = 1.1})
      end
    end
  end
end
local function lumE()
  local h = G.hero
  if h.fall or h.down or G.over then return end
  if h.ride then                       -- E de novo: freia e desce sem cair
    h.ride = nil; h.moving = false
    G.cds.e = LUM.cd("e")
    addFloat(h.x, h.y, "Desceu!", {1, 0.8, 0.95}, 0.9)
    return
  end
  if not ready("e") then return end
  local dx, dy = aimDir(h)
  h.ride = {ang = atan2(dy, dx), spd = 170, t = 0, turn = 0, mud = 0, hit = {}}
  h.dest, h.tgt, h.cast = nil, nil, nil
  h.face = ((dx - dy) >= 0) and 1 or -1
  addFloat(h.x, h.y, "Mouse guia a bike! (E desce)", {1, 0.8, 0.95}, 1.6)
end

-- R: leva o inimigo escolhido e quem estiver por perto para outra dimensao (arena) e da uma foice a Luminha.
-- Quem lanca pode ser o jogador ou uma Luminha de IA (aliada ou inimiga). Quem fica de fora ve FANTASMAS
-- (na cor do time) de quem esta la dentro, repetindo exatamente os movimentos de la, sem poder interagir.
local REALM_R, REALM_DUR = 255, 8
function LUM.openRealm(c, best)
  local foe = 3 - c.team
  local tx0, ty0 = best.x, best.y                    -- onde o alvo estava no mapa
  local cx, cy = MW * 0.5, MH * 0.5                  -- centro da arena (as coordenadas so valem dentro da dimensao)
  local z = {x = cx, y = cy, r = REALM_R, t = 0, dur = REALM_DUR, tick = 0.5, caster = c, team = c.team, ax = tx0, ay = ty0}
  for _, e in ipairs(G.ents) do
    if e.team == foe and alive(e) and (e.kind == "minion" or e.kind == "hero") and not e.realm
       and sqrt((e.x - tx0) ^ 2 + (e.y - ty0) ^ 2) < REALM_R - 40 then
      addFX({lum = true, add = true, frames = {"spark"}, x = e.x, y = e.y, z = 30, dur = 0.5, scale = 1.4})
      e.rx, e.ry = e.x, e.y                          -- lembra de onde veio para voltar la
      e.x, e.y = cx + (e.x - tx0) * 0.8, cy + (e.y - ty0) * 0.8
      e.ex, e.ey = e.x, e.y                          -- ponto de entrada na arena (base do movimento dos fantasmas)
      e.lx, e.ly = e.x, e.y; e.wps = nil; e.navT = 0; e.dest, e.tgt = nil, nil
      e.ride, e.fall, e.jmove, e.recall = nil, nil, nil, nil
      e.realm = true; e.stun = max(e.stun, 0.6)
    end
  end
  -- quem lancou entra pela borda do lado de onde veio
  local ax, ay = c.x - tx0, c.y - ty0; local an = sqrt(ax * ax + ay * ay)
  if an < 1 then ax, ay, an = 1, 0, 1 end
  addFX({lum = true, add = true, frames = {"boom2"}, x = c.x, y = c.y, z = 10, dur = 0.5, scale = 1.2})
  c.rx, c.ry = c.x, c.y
  c.x, c.y = cx + ax / an * REALM_R * 0.65, cy + ay / an * REALM_R * 0.65
  c.ex, c.ey = c.x, c.y
  c.lx, c.ly = c.x, c.y; c.dest, c.tgt = nil, nil; c.wps = nil
  c.ride, c.fall, c.recall = nil, nil, nil
  c.realm = true; c.scythe = true; c.rng = 340
  c.cast = {t = 0, dur = 0.7, frames = {"ult1", "ult2", "ult3"}}
  c.face = ((cx - c.x) - (cy - c.y)) >= 0 and 1 or -1
  G.lzones[#G.lzones + 1] = z; G.realm = z
  local H = G.hero
  if H.realm then      -- o jogador esta la dentro (lancou ou foi levado): camera pula direto para a arena
    cam.x, cam.y = (H.x - H.y) * KX, (H.x + H.y) * KY - 20
    G.flashT = 0.45
  end
  addFloat(c.x, c.y, "Finamentos!", {1, 0.6, 0.9}, 1.6)
  addFloat(c.x, c.y - 26, "Foice na mao!", {1, 0.85, 0.95}, 1.6)
  addFX({lum = true, add = true, frames = {"slash"}, x = c.x, y = c.y, z = 30, dur = 0.5, scale = 1.3, flip = c.face})
end
local function lumR()
  if not ready("r") or G.realm or G.hero.ride or G.hero.fall then return end
  local h = G.hero; local mx, my = mouseWorld()
  local best, bs
  for _, e in ipairs(G.ents) do
    if e.team == 2 and alive(e) and (e.kind == "minion" or e.kind == "hero") and not e.realm and dist(h, e) <= 760 then
      local d = sqrt((e.x - mx) ^ 2 + (e.y - my) ^ 2)
      if d <= 320 then
        local sc = d - (e.kind == "hero" and 160 or 0)
        if not bs or sc < bs then best, bs = e, sc end
      end
    end
  end
  if not best then addFloat(h.x, h.y, "Sem alvo!", {1, 0.8, 0.9}, 0.9); return end
  G.cds.r = LUM.cd("r")
  LUM.openRealm(h, best)
end
function LUM.endRealm(z)
  local c = z.caster
  local hWas = G.hero.realm
  if alive(c) then
    for _, e in ipairs(G.ents) do
      if e.realm and e.team ~= z.team and alive(e) then hurt(e, 130, c) end    -- quem sobrar toma o golpe final
    end
  end
  for _, e in ipairs(G.ents) do
    if e.realm then
      e.realm = nil
      if e.rx then e.x, e.y = e.rx, e.ry; e.lx, e.ly = e.x, e.y; e.rx, e.ry = nil, nil; e.wps = nil; e.navT = 0; e.dest, e.tgt = nil, nil end
      e.ex, e.ey = nil, nil
    end
  end
  c.scythe = nil; c.rng = c.baseRng or 75
  local H = G.hero
  if hWas then      -- o jogador estava na dimensao: camera volta para o mapa
    cam.x, cam.y = (H.x - H.y) * KX, (H.x + H.y) * KY - 20
    G.flashT = 0.45
  end
  addFX({lum = true, add = true, frames = {"boom2"}, x = c.x, y = c.y, z = 10, dur = 0.5, scale = 2.2})
  addFloat(c.x, c.y, "Voltou da dimensao", {1, 0.8, 0.95}, 1.3)
  G.realm = nil
end
-- ---- JAJ: habilidades ----
function JAJ.passive(u, dt)
  if u.down then return end
  if (u.shield or 0) > 0 then u.shT = 0; return end
  u.shT = (u.shT or 0) + dt
  if u.shT >= SHIELD_CD then
    u.shield = SHIELD_AMT; u.shT = 0
    addFloat(u.x, u.y, "Aventalzinho!", {0.75, 0.6, 1}, 1.1)
    addFX({jaj = true, add = true, frames = {"shield"}, x = u.x, y = u.y, z = 60, dur = 0.5, scale = 0.7})
  end
end
local function jajMode() return G.jmode or "water" end
local function jajQ()
  if not ready("q") then return end
  local h = G.hero; local dx, dy = aimDir(h)
  local push = (jajMode() == "water")   -- garrafa de agua (onda azul) empurra; cachaca (onda roxa) puxa
  G.cds.q = LUM.cd("q")
  h.cast = {t = 0, dur = 0.4, frames = push and {"qpush1", "qpush2", "qpush3"} or {"qpull1", "qpull2", "qpull3"}}
  h.face = ((dx - dy) >= 0) and 1 or -1
  h.dest = nil
  addProj({x = h.x, y = h.y, dx = dx, dy = dy, speed = 760, range = 540, dmg = 45, team = 1, owner = h,
           jfone = push and "push" or "pull", r = 26, hit = {}, ang = scrAng(dx, dy)})
  addFloat(h.x, h.y, push and "Fone Merda! (empurra)" or "Fone Merda! (puxa)", {0.85, 0.6, 1}, 1.0)
end
function JAJ.fone(p, e)
  if e.kind == "tower" or e.kind == "core" then return end
  local h = p.owner or G.hero
  local vx, vy = h.x - e.x, h.y - e.y; local d = sqrt(vx * vx + vy * vy)
  if d < 1 then return end
  vx, vy = vx / d, vy / d
  local L = (p.jfone == "pull") and max(0, min(d - 55, 340)) or -260
  e.jmove = {dx = vx * L, dy = vy * L, t = 0, dur = 0.22}
  e.stun = max(e.stun, 0.7); e.wps = nil
  addFX({jaj = true, add = true, frames = {"qpullfx"}, x = e.x, y = e.y, z = 40, dur = 0.35, scale = 0.7})
end
local function jajW()
  if not ready("w") then return end
  local h = G.hero; local mx, my = mouseWorld()
  local dx, dy = mx - h.x, my - h.y; local d = sqrt(dx * dx + dy * dy)
  if d > 430 then dx, dy = dx / d * 430, dy / d * 430 end
  local tx, ty = nearestFree(clamp(h.x + dx, 20, MW - 20), clamp(h.y + dy, 20, MH - 20))
  local water = (jajMode() == "water")
  G.cds.w = LUM.cd("w")
  h.face = ((dx - dy) >= 0) and 1 or -1; h.dest = nil
  h.cast = {t = 0, dur = 0.45, frames = water and {"water1", "water2", "waterthrow"} or {"cach1", "cach2", "cachthrow"}}
  G.jbot[#G.jbot + 1] = {x0 = h.x, y0 = h.y, x1 = tx, y1 = ty, t = 0, dur = 0.5, water = water}
  G.jmode = water and "cach" or "water"
  addFloat(h.x, h.y, water and "Agua! (cura)" or "Cachaca! (dano)", water and {0.6, 0.85, 1} or {1, 0.6, 0.35}, 1.1)
end
function JAJ.land(b)
  local tm = (b.owner and b.owner.team) or 1
  if b.water then
    addFX({jaj = true, flat = true, frames = {"waterring"}, x = b.x1, y = b.y1, dur = 0.5, scale = 2.9})
    G.jz[#G.jz + 1] = {kind = "heal", x = b.x1, y = b.y1, r = 150, t = 0, dur = 3.2, rate = 34, team = tm}
    for _, e in ipairs(G.ents) do
      if e.team == tm and (e.kind == "minion" or e.kind == "hero") and alive(e) and dist(e, {x = b.x1, y = b.y1}) < 150 + e.r then
        e.hp = min(e.max, e.hp + 70); addFloat(e.x, e.y, "+70", {0.5, 1, 0.7}, 0.8)
      end
    end
  else
    addFX({jaj = true, flat = true, frames = {"cachring"}, x = b.x1, y = b.y1, dur = 0.5, scale = 2.6})
    G.jz[#G.jz + 1] = {kind = "fire", x = b.x1, y = b.y1, r = 150, t = 0, dur = 3, tick = 0.5, dmg = 18, owner = b.owner, team = tm}
    for _, e in ipairs(G.ents) do
      if e.team == 3 - tm and alive(e) and dist(e, {x = b.x1, y = b.y1}) < 150 + e.r then hurt(e, 85, b.owner or G.hero) end
    end
  end
end
local function jajE()
  if not ready("e") then return end
  local h = G.hero; local mx, my = mouseWorld()
  if jajMode() == "water" then          -- Tapinha na Bunda: buff de velocidade de movimento e de ataque
    local best, bd
    for _, e in ipairs(G.ents) do
      if e.team == 1 and e ~= h and (e.kind == "minion" or e.kind == "hero") and alive(e) and dist(h, e) <= 380 then
        local d = sqrt((e.x - mx) ^ 2 + (e.y - my) ^ 2)
        if d <= 260 and (not bd or d < bd) then best, bd = e, d end
      end
    end
    local tgt = best or h
    G.cds.e = LUM.cd("e")
    tgt.slapT = best and 7 or 4
    if best then h.face = faceTo(h, best) end
    h.dest = nil
    h.cast = {t = 0, dur = 0.5, frames = {"s1", "s2", "s3", "s4"}}
    addFloat(tgt.x, tgt.y, best and "Tapinha!" or "Tapinha em mim mesma!", {0.7, 1, 0.7}, 1.2)
  else                                   -- E (versao Cachaca): xinga o inimigo, silencio + lentidao
    local best, bd
    for _, e in ipairs(G.ents) do
      if e.team == 2 and (e.kind == "minion" or e.kind == "hero") and alive(e) and dist(h, e) <= 460 then
        local d = sqrt((e.x - mx) ^ 2 + (e.y - my) ^ 2)
        if d <= 300 and (not bd or d < bd) then best, bd = e, d end
      end
    end
    if not best then addFloat(h.x, h.y, "Sem alvo!", {1, 0.8, 0.9}, 0.9); return end
    G.cds.e = LUM.cd("e")
    best.silence = 3; best.slow = max(best.slow or 0, 3)
    h.face = faceTo(h, best); h.dest = nil
    h.cast = {t = 0, dur = 0.5, frames = {"s8", "s9", "s10"}}
    hurt(best, 30, h)
    addFloat(best.x, best.y, "#@!", {1, 0.6, 1}, 1.2)
    addFX({jaj = true, frames = {"s12"}, x = best.x, y = best.y, z = 30, vz = 40, dur = 0.7, scale = 0.6})
  end
end
local function jajR()
  if not ready("r") then return end
  local h = G.hero
  G.cds.r = LUM.cd("r")
  h.dest, h.tgt = nil, nil
  h.cast = {t = 0, dur = 1.1, frames = {"ult1", "ult2", "ult3", "ult4", "ult5", "ult6", "ult7"}}
  G.jz[#G.jz + 1] = {kind = "party", x = h.x, y = h.y, r = 190, t = 0, dur = 6.5, rate = 60, follow = h}
  h.shield = min(200, (h.shield or 0) + 110)
  h.partyT = 6.5
  h.partySlow = true
  addFloat(h.x, h.y, "Miau... <3", {1, 0.6, 0.95}, 1.6)
  addFloat(h.x, h.y - 26, "Festa das Gatinhas!", {0.85, 0.7, 1}, 1.6)
end
local CAST = {mono = {q = castQ, w = castW, e = castE, r = castR}, luminha = {q = lumQ, w = lumW, e = lumE, r = lumR}, jaj = {q = jajQ, w = jajW, e = jajE, r = jajR}}

-- habilidades da IA: Mono aliado e Luminha inimiga usam Q/W/E/R com recarga propria ------------
aiAbilities = function(u)
  if not u.kit or not u.acd or u.down then return end
  local A = u.acd
  local tgt = foeNear(u, 560, function(e) return e.kind == "hero" end, true)
  if not tgt then return end
  local dx, dy = tgt.x - u.x, tgt.y - u.y
  local d = sqrt(dx * dx + dy * dy); if d < 1 then return end
  dx, dy = dx / d, dy / d
  local face = ((dx - dy) >= 0) and 1 or -1
  local isHero = (tgt.kind == "hero")
  local function burst(rad, dmg, stun)
    for _, e in ipairs(G.ents) do
      if e.team ~= u.team and alive(e) and dist(u, e) < rad + e.r then
        hurt(e, dmg, u)
        if stun and e.kind ~= "core" and e.kind ~= "tower" then e.stun = max(e.stun, stun) end
      end
    end
  end
  if u.kit == "mono" then
    if A.w <= 0 and isHero and d <= 420 and u.buffT <= 0 then          -- Lamento
      A.w = 14; u.buffT = 5; u.face = face; u.cast = {t = 0, dur = 0.6, frames = ANIM.lament}
      addFX({frames = {98}, x = u.x, y = u.y, dur = 0.5, scale = 0.9}); addFloat(u.x, u.y, "Lamento!", {0.85, 0.6, 1}, 1.2); return
    end
    if A.e <= 0 and d <= 230 then                                        -- Queixada
      A.e = 9; u.x, u.y = dashPos(u, dx, dy, min(d, 120)); u.face = face; u.dest = nil
      u.cast = {t = 0, dur = 0.45, frames = ANIM.bite}
      addFX({frames = {79}, x = u.x + dx * 50, y = u.y + dy * 50, dur = 0.4, scale = 0.9})
      burst(120, 90, 1.0); return
    end
    if A.q <= 0 and d <= 540 then                                        -- Osso
      A.q = 6; u.face = face; u.cast = {t = 0, dur = 0.3, frames = ANIM.throw}
      addProj({x = u.x, y = u.y, dx = dx, dy = dy, speed = 720, range = 580, dmg = 70, team = u.team, owner = u,
               bone = true, big = true, r = 24, hit = {}, ang = scrAng(dx, dy)}); return
    end
    if A.r <= 0 and isHero and d <= 520 then                             -- Chuva de Goticas
      A.r = 40; u.face = face; u.cast = {t = 0, dur = 0.8, frames = ANIM.rain}
      G.zones[#G.zones + 1] = {x = tgt.x, y = tgt.y, r = 230, t = 0, dur = 4.2, sp = 0, team = u.team, owner = u}
      addFloat(u.x, u.y, "Chuva de Goticas!", {1, 0.6, 0.9}, 1.5); return
    end
  elseif u.kit == "jaj" then
    local function allyHeroes()
      local best, bd
      for _, e in ipairs(G.ents) do
        if e.team == u.team and e.kind == "hero" and e ~= u and alive(e) and dist(u, e) <= 380 then
          if not bd or dist(u, e) < bd then best, bd = e, dist(u, e) end
        end
      end
      return best
    end
    local ally = allyHeroes()
    if A.r <= 0 and isHero and d <= 520 and (ally or u.hp < u.max * 0.6) then   -- Festa das Gatinhas
      A.r = 40; u.face = face; u.dest = nil
      u.cast = {t = 0, dur = 1.1, frames = {"ult1", "ult2", "ult3", "ult4", "ult5", "ult6", "ult7"}}
      G.jz[#G.jz + 1] = {kind = "party", x = u.x, y = u.y, r = 190, t = 0, dur = 6.5, rate = 60, team = u.team, follow = u}
      u.shield = min(200, (u.shield or 0) + 110); u.partyT = 6.5; u.partySlow = true
      addFloat(u.x, u.y, "Festa das Gatinhas!", {0.85, 0.7, 1}, 1.6); return
    end
    if A.w <= 0 and d <= 430 then                                        -- garrafa: agua cura aliados, cachaca queima
      local hurtAlly
      for _, e in ipairs(G.ents) do
        if e.team == u.team and e.kind == "hero" and alive(e) and e.hp < e.max * 0.65 and dist(u, e) <= 400 then hurtAlly = e; break end
      end
      local water = hurtAlly ~= nil
      local tx, ty
      if water then tx, ty = hurtAlly.x, hurtAlly.y else tx, ty = tgt.x, tgt.y end
      if not u.realm then tx, ty = nearestFree(clamp(tx, 20, MW - 20), clamp(ty, 20, MH - 20)) end
      A.w = water and 9 or 8; u.face = face; u.dest = nil
      u.cast = {t = 0, dur = 0.45, frames = water and {"water1", "water2", "waterthrow"} or {"cach1", "cach2", "cachthrow"}}
      G.jbot[#G.jbot + 1] = {x0 = u.x, y0 = u.y, x1 = tx, y1 = ty, t = 0, dur = 0.5, water = water, owner = u}
      addFloat(u.x, u.y, water and "Agua! (cura)" or "Cachaca! (dano)", water and {0.6, 0.85, 1} or {1, 0.6, 0.35}, 1.1); return
    end
    if A.e <= 0 and isHero and d <= 460 then                             -- Tapinha (aliado) / xingar (inimigo)
      if ally then
        A.e = 12; ally.slapT = 7; u.face = faceTo(u, ally); u.dest = nil
        u.cast = {t = 0, dur = 0.5, frames = {"s1", "s2", "s3", "s4"}}
        addFloat(ally.x, ally.y, "Tapinha!", {0.7, 1, 0.7}, 1.2); return
      else
        A.e = 12; tgt.silence = 3; tgt.slow = max(tgt.slow or 0, 3); hurt(tgt, 30, u)
        u.face = face; u.dest = nil; u.cast = {t = 0, dur = 0.5, frames = {"s8", "s9", "s10"}}
        addFloat(tgt.x, tgt.y, "#@!", {1, 0.6, 1}, 1.2); return
      end
    end
    if A.q <= 0 and d <= 540 then                                        -- Fone Merda (puxa de longe, empurra de perto)
      local pull = d > 300
      A.q = 9; u.face = face; u.dest = nil
      u.cast = {t = 0, dur = 0.4, frames = pull and {"qpull1", "qpull2", "qpull3"} or {"qpush1", "qpush2", "qpush3"}}
      addProj({x = u.x, y = u.y, dx = dx, dy = dy, speed = 760, range = 540, dmg = 45, team = u.team, owner = u,
               jfone = pull and "pull" or "push", r = 26, hit = {}, ang = scrAng(dx, dy)}); return
    end
  elseif u.kit == "luminha" then
    if A.w <= 0 and (u.reflect or 0) <= 0 and isHero and d <= 400 then   -- Testa reluzente (reflete ataques)
      A.w = 12; u.reflect = 1.6; u.face = face; u.cast = {t = 0, dur = 0.5, frames = {"wcast"}}
      addFX({lum = true, add = true, frames = {"wburst"}, x = u.x + dx * 24, y = u.y + dy * 24, z = 32, dur = 0.4, scale = 0.7, flip = face})
      addFloat(u.x, u.y, "Testa reluzente!", {1, 0.8, 0.95}, 1.2); return
    end
    if A.r <= 0 and isHero and d <= 420 and not G.realm and not u.realm and not tgt.realm then   -- Finamentos: leva todo mundo pra dimensao
      A.r = 45; u.dest = nil
      LUM.openRealm(u, tgt); return
    end
    if A.e <= 0 and isHero and d > 90 and d <= 260 then                  -- Passeio (investida)
      A.e = 9; u.x, u.y = dashPos(u, dx, dy, min(d - 60, 170)); u.face = face; u.dest = nil
      u.cast = {t = 0, dur = 0.4, frames = {"throw2"}}
      addFloat(u.x, u.y, "Passeio!", {1, 0.8, 0.95}, 1.0); burst(110, 50, 0.8); return
    end
    if A.q <= 0 and d <= 540 then                                        -- Pega pra mimmm (charm)
      A.q = 8; u.face = face; u.cast = {t = 0, dur = 0.3, frames = {"throw1", "throw2"}}
      addProj({x = u.x, y = u.y, dx = dx, dy = dy, speed = 640, range = 560, dmg = 55, team = u.team, owner = u,
               yarn = true, charm = true, r = 22, hit = {}, ang = scrAng(dx, dy)}); return
    end
  end
end

-- update ----------------------------------------------------------------------
-- carrega a grade de colisao e monta os blocos 3D (mata e pedra) -----------------
local function buildWorld()
  local id = love.image.newImageData("assets/collision.png")
  GW, GH = id:getWidth(), id:getHeight()
  for cy = 0, GH - 1 do
    for cx = 0, GW - 1 do
      local v = id:getPixel(cx, cy)
      WALL[cy * GW + cx + 1] = (v > 0.8) and 1 or ((v > 0.3) and 2 or ((v > 0.1) and 3 or 0))   -- 3 = agua (bloqueia, sem altura)
    end
  end
  for cy = 0, GH - 1 do
    for cx = 0, GW - 1 do
      local ok = 1
      for oy = -1, 1 do
        for ox = -1, 1 do
          if wallAt(cx + ox, cy + oy) ~= 0 then ok = 0 end
        end
      end
      NAV[cy * GW + cx + 1] = ok
    end
  end
  -- distancia (em celulas) ate o chao livre: arredonda a copa da mata
  local D, q, qn, qh = {}, {}, 0, 1
  for i = 1, GW * GH do
    if WALL[i] == 0 then D[i] = 0; qn = qn + 1; q[qn] = i else D[i] = 99 end
  end
  while qh <= qn do
    local i = q[qh]; qh = qh + 1
    local cx, cy = (i - 1) % GW, floor((i - 1) / GW)
    local nd = D[i] + 1
    if nd <= 6 then
      if cx > 0 and D[i - 1] > nd then D[i - 1] = nd; qn = qn + 1; q[qn] = i - 1 end
      if cx < GW - 1 and D[i + 1] > nd then D[i + 1] = nd; qn = qn + 1; q[qn] = i + 1 end
      if cy > 0 and D[i - GW] > nd then D[i - GW] = nd; qn = qn + 1; q[qn] = i - GW end
      if cy < GH - 1 and D[i + GW] > nd then D[i + GW] = nd; qn = qn + 1; q[qn] = i + GW end
    end
  end
  local function nz(cx, cy) return love.math.noise(cx * 0.19 + 3.1, cy * 0.19 + 7.7) end
  for cy = 0, GH - 1 do
    for cx = 0, GW - 1 do
      local i = cy * GW + cx + 1
      local w, h = WALL[i], 0
      if w == 1 or w == 2 then
        local t = (min(D[i], 5) - 1) / 4
        if w == 2 then h = (ROCK_EDGE + (ROCK_H - ROCK_EDGE) * t) * (0.92 + 0.16 * nz(cx + 40, cy + 17))
        else h = (TREE_EDGE + (TREE_H - TREE_EDGE) * t) * (0.85 + 0.3 * nz(cx, cy)) end
      end
      WH[i] = h
    end
  end
  local function hAt(cx, cy)
    if cx < 0 or cy < 0 or cx >= GW or cy >= GH then return 0 end
    return WH[cy * GW + cx + 1]
  end
  -- malhas: uma por diagonal (cx+cy). Cada bloco = topo + faces leste/sul visiveis + sombra no chao
  local IW, IH = MAPIM:getWidth(), MAPIM:getHeight()
  local DEP0, DEP1 = CELL * 0.25, CELL            -- faixa da textura (mundo) usada nas laterais
  local function tu(x) return x / KW / IW end
  local function tv(y) return y / KW / IH end
  NBANDS = GW + GH - 2
  for n = 0, NBANDS do
    local V, nv = {}, 0
    local function emit(t, k)
      local o = (k - 1) * 6
      local x, y, s = t[o + 1], t[o + 2], t[o + 6]
      nv = nv + 1
      V[nv] = {(x - y) * KX, (x + y) * KY - t[o + 3], t[o + 4], t[o + 5], s, s, s, 1}
    end
    local function quad(t) emit(t, 1); emit(t, 2); emit(t, 3); emit(t, 1); emit(t, 3); emit(t, 4) end
    local function emitS(t, k)
      local o = (k - 1) * 3
      local x, y = t[o + 1], t[o + 2]
      nv = nv + 1
      V[nv] = {(x - y) * KX, (x + y) * KY, 0, 0, 0, 0, 0, t[o + 3]}
    end
    local function shadowQuad(t) emitS(t, 1); emitS(t, 2); emitS(t, 3); emitS(t, 1); emitS(t, 3); emitS(t, 4) end
    for cx = max(0, n - GH + 1), min(GW - 1, n) do
      local cy = n - cx
      local i = cy * GW + cx + 1
      local w = WALL[i]
      if w == 1 or w == 2 then
        local h = WH[i]
        local rock = (w == 2)
        local sE, sS = rock and 0.62 or 0.50, rock and 0.82 or 0.68
        local x0, y0 = cx * CELL, cy * CELL
        local x1, y1 = x0 + CELL, y0 + CELL
        -- face leste
        local he = hAt(cx + 1, cy)
        if h > he then
          local ua, ub = tu(x1 - DEP0), tu(x1 - DEP1)
          local st, sb = sE * (0.55 + 0.45 * h / TREE_H), sE * (0.30 + 0.70 * he / TREE_H)
          quad({x1, y0, h, ua, tv(y0), st,  x1, y1, h, ua, tv(y1), st,  x1, y1, he, ub, tv(y1), sb,  x1, y0, he, ub, tv(y0), sb})
        end
        -- face sul
        local hs = hAt(cx, cy + 1)
        if h > hs then
          local va, vb = tv(y1 - DEP0), tv(y1 - DEP1)
          local st, sb = sS * (0.55 + 0.45 * h / TREE_H), sS * (0.30 + 0.70 * hs / TREE_H)
          quad({x0, y1, h, tu(x0), va, st,  x1, y1, h, tu(x1), va, st,  x1, y1, hs, tu(x1), vb, sb,  x0, y1, hs, tu(x0), vb, sb})
        end
        -- topo
        quad({x0, y0, h, tu(x0), tv(y0), 1,  x1, y0, h, tu(x1), tv(y0), 1,  x1, y1, h, tu(x1), tv(y1), 1,  x0, y1, h, tu(x0), tv(y1), 1})
        -- sombra projetada no chao (luz vindo de cima/esquerda)
        if he == 0 and wallAt(cx + 1, cy) == 0 then
          shadowQuad({x1, y0, 0.36,  x1 + CELL * 1.3, y0, 0,  x1 + CELL * 1.3, y1, 0,  x1, y1, 0.36})
        end
        if hs == 0 and wallAt(cx, cy + 1) == 0 then
          shadowQuad({x0, y1, 0.36,  x1, y1, 0.36,  x1, y1 + CELL * 1.3, 0,  x0, y1 + CELL * 1.3, 0})
        end
      end
    end
    if nv > 0 then
      local m = lg.newMesh(V, "triangles", "static")
      m:setTexture(MAPIM)
      BANDS[n] = m
    end
  end
  T3 = love.math.newTransform()
  -- o mapa tem alpha < 1: este shader deixa os blocos opacos (e preserva a sombra translucida)
  OPAQUE = lg.newShader([[
    vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
      vec4 t = Texel(tex, uv);
      return vec4(t.rgb * color.rgb, color.a);
    }
  ]])
end

function love.load()
  lg.setDefaultFilter("nearest", "nearest")
  math.randomseed(os.time())
  FT.s, FT.m, FT.l, FT.xl = lg.newFont(13), lg.newFont(18), lg.newFont(42), lg.newFont(96)
  for _, k in ipairs({"q", "w", "e", "p", "r", "portrait"}) do
    UI[k] = lg.newImage("assets/ui/" .. (k == "portrait" and "portrait" or "icon_" .. k) .. ".png")
  end
  for _, f in ipairs(love.filesystem.getDirectoryItems("assets/luminha")) do
    if f:match("%.png$") and not f:match("^ult_") then LUM.I(f:sub(1, -5)) end
  end
  for _, k in ipairs({"q", "w", "e", "r", "p"}) do LUM.ui[k] = LUM.I("icon_" .. k) end
  LUM.ui.portrait = LUM.I("portrait")
  for i = 1, 16 do
    LUM.ult[i] = lg.newImage(string.format("assets/luminha/ult_%02d.png", i)); LUM.ult[i]:setFilter("linear", "linear")
  end
  for _, f in ipairs(love.filesystem.getDirectoryItems("assets/jaj")) do
    if f:match("%.png$") then JAJ.I(f:sub(1, -5)) end
  end
  for _, k in ipairs({"q", "w", "e", "e2", "r", "p"}) do JAJ.ui[k] = JAJ.I("icon_" .. k) end
  JAJ.ui.portrait = JAJ.I("portrait")
  for _, im in ipairs({UI.portrait, LUM.ui.portrait, JAJ.ui.portrait}) do im:setFilter("linear", "linear") end
  MAPIM = lg.newImage("assets/map.png"); MAPIM:setFilter("linear", "linear")
  MW, MH = MAPIM:getWidth() * KW, MAPIM:getHeight() * KW
  buildWorld()
  local function mk(pts)
    local l, r = {}, {}
    for i, p in ipairs(pts) do local x, y = W2(p[1], p[2]); l[i] = {x = x, y = y} end
    for i = #l, 1, -1 do r[#r + 1] = l[i] end
    l.rev = r; return l
  end
  LANES = {   -- lanes do novo mapa (coordenadas do desenho 1280x1232)
    mk({{120, 616}, {260, 616}, {260, 130}, {1020, 130}, {1020, 616}, {1160, 616}}),
    mk({{120, 616}, {260, 616}, {640, 616}, {1020, 616}, {1160, 616}}),
    mk({{120, 616}, {260, 616}, {260, 1102}, {1020, 1102}, {1020, 616}, {1160, 616}}),
  }
  for _, c in ipairs({{445, 330}, {835, 330}, {445, 902}, {835, 902}, {400, 520}, {880, 520}, {400, 712}, {880, 712}}) do
    local x, y = W2(c[1], c[2]); CAMPS[#CAMPS + 1] = {x = x, y = y}      -- clareiras da selva
  end
  for _, c in ipairs({{640, 285}, {640, 947}}) do                       -- fossos dos dragoes (area de objetivo)
    local x, y = W2(c[1], c[2]); PITS[#PITS + 1] = {x = x, y = y}
  end
  newGame()
end

local function landFall(f)
  addFX({frames = {98}, x = f.x, y = f.y, dur = 0.4, scale = 0.7, col = {1, 0.6, 0.9}})
  for _, e in ipairs(G.ents) do
    if e.team == 3 - (f.team or 1) and alive(e) and dist(f, e) < 95 + e.r then hurt(e, 55, f.owner or G.hero) end
  end
end

function love.update(dt)
  dt = min(dt, 1 / 20)
  MENUT = MENUT + dt
  SW, SH = lg.getDimensions(); Z = max(0.6, min(SW / 1280, SH / 720))
  PATHN = 0
  local h = G.hero
  if started and not G.over then
    G.time = G.time + dt
    G.gold = G.gold + 2 * dt            -- renda passiva
    for k, v in pairs(G.cds) do G.cds[k] = max(0, v - dt * (1 + G.cdr)) end
    G.spawn = G.spawn - dt
    if G.spawn <= 0 then G.spawn = 22; spawnWave() end
    if G.char == "mono" and not h.ai then     -- alcance do Mono cresce com as goticas que ele carrega
      h.rng = (h.baseRng or 190) + G.stacks * GOT_RNG
    end
    for _, u in ipairs(G.ents) do step(u, dt) end
    local mob = {}
    for _, u in ipairs(G.ents) do
      if (u.kind == "minion" or u.kind == "hero") and alive(u) then mob[#mob + 1] = u end
    end
    for i = 1, #mob do
      for j = i + 1, #mob do
        local a, b = mob[i], mob[j]
        local dx, dy = b.x - a.x, b.y - a.y; local d2 = dx * dx + dy * dy; local m = (a.r + b.r) * 0.9
        if d2 < m * m and d2 > 0.01 and (a.realm or false) == (b.realm or false) then
          local d = sqrt(d2); local ov = m - d; local wa = a.kind == "hero" and 0.2 or 1; local wb = b.kind == "hero" and 0.2 or 1
          local nx, ny = dx / d, dy / d
          a.x, a.y = a.x - nx * ov * wa / (wa + wb), a.y - ny * ov * wa / (wa + wb)
          b.x, b.y = b.x + nx * ov * wb / (wa + wb), b.y + ny * ov * wb / (wa + wb)
        end
      end
    end
    if G.realm then
      local z = G.realm
      for i = 1, #mob do
        local u = mob[i]
        if u.realm then
          local dx, dy = u.x - z.x, u.y - z.y; local d = sqrt(dx * dx + dy * dy); local lim = z.r - 30
          if d > lim then u.x, u.y = z.x + dx / d * lim, z.y + dy / d * lim end
        end
      end
    end
    for i = 1, #mob do      -- empurroes entre unidades nunca jogam ninguem para dentro da mata/pedra
      local u = mob[i]
      if not u.realm and blockedCircle(u.x, u.y, CRAD) then u.x, u.y = u.lx, u.ly else u.lx, u.ly = u.x, u.y end
    end
    for i = #G.proj, 1, -1 do
      local p = G.proj[i]; local rem = false
      local rf
      for _, hh in ipairs(G.heroList) do
        if hh and (hh.reflect or 0) > 0 and p.team ~= hh.team and p.target and not p.refl and dist(p, hh) < 85 then rf = hh; break end
      end
      if rf then
        local src = p.owner
        if src and alive(src) then
          p.refl = true; p.team = rf.team; p.target = src; p.owner = rf; p.dmg = p.dmg * 1.6; p.speed = p.speed * 1.4
          p.orb = false; p.bone = false
          addFX({lum = true, add = true, frames = {"spark"}, x = p.x, y = p.y, z = p.z or 40, dur = 0.3, scale = 1.2})
          addFloat(rf.x, rf.y, "Refletiu!", {1, 0.8, 0.95}, 0.8)
        else rem = true end
      end
      if p.target then
        local t = p.target
        if not alive(t) then rem = true
        else
          local dx, dy = t.x - p.x, t.y - p.y; local d = sqrt(dx * dx + dy * dy); local s = p.speed * dt
          p.ang = scrAng(dx, dy)
          if d <= s + t.r * 0.5 then hurt(t, p.dmg, p.owner); rem = true
          else p.x, p.y = p.x + dx / d * s, p.y + dy / d * s end
        end
      else
        local s = p.speed * dt
        p.x, p.y, p.trav = p.x + p.dx * s, p.y + p.dy * s, p.trav + s
        for _, e in ipairs(G.ents) do
          if e.team ~= p.team and alive(e) and not p.hit[e] and (e.realm or false) == (p.realm or false) and dist(p, e) < p.r + e.r then
            p.hit[e] = true; hurt(e, p.dmg, p.owner)
            if p.slash then addFX({lum = true, add = true, frames = {"spark"}, x = e.x, y = e.y, z = 34, dur = 0.3, scale = 1.0}) end
            if p.charm then
              if e.kind ~= "core" and e.kind ~= "tower" then   -- charme: anda sozinho ate a Luminha, sem atacar nem usar habilidade
                e.charm = 1.4; e.charmSrc = p.owner
                e.dest, e.tgt, e.amove, e.tgtA, e.wps, e.navT, e.cast = nil, nil, nil, nil, nil, 0, nil
                addFloat(e.x, e.y - 30, "Encantado!", {1, 0.6, 0.9}, 1.0)
              end
              addFX({lum = true, frames = {"heart1"}, x = e.x, y = e.y, z = 60, vz = 40, dur = 0.8, scale = 1.2})
              p.trav = p.range
            end
            if p.jfone then JAJ.fone(p, e); p.trav = p.range end
            addFX({frames = {98}, x = e.x, y = e.y, dur = 0.3, scale = 0.45})
          end
        end
        if p.trav >= p.range then rem = true end
        if blockedPt(p.x, p.y) and not p.slash and not p.realm then
          rem = true; addFX({frames = {98}, x = p.x, y = p.y, dur = 0.25, scale = 0.35})
        end
      end
      if rem then table.remove(G.proj, i) end
    end
    for i = #G.zones, 1, -1 do
      local z = G.zones[i]; z.t = z.t + dt; z.sp = z.sp - dt
      while z.sp <= 0 do
        z.sp = z.sp + 0.12
        local a, r = random() * 2 * pi, sqrt(random()) * z.r * 0.9
        G.fall[#G.fall + 1] = {x = z.x + cos(a) * r, y = z.y + sin(a) * r, z = 520, rot = random() * 6,
                               spin = (random() - 0.5) * 8, fr = ANIM.goth[random(1, #ANIM.goth)], team = z.team or 1, owner = z.owner}
      end
      for _ = 1, floor(dt * 300 + random()) do
        local a, r = random() * 2 * pi, sqrt(random()) * z.r
        G.parts[#G.parts + 1] = {x = z.x + cos(a) * r, y = z.y + sin(a) * r, z = 420, t = 0, life = 0.5}
      end
      for _, e in ipairs(G.ents) do
        if e.team == (z.team or 1) and alive(e) and dist(e, z) < z.r then e.aura = 0.3 end
      end
      if z.t >= z.dur then table.remove(G.zones, i) end
    end
    for i = #G.jbot, 1, -1 do
      local b = G.jbot[i]; b.t = b.t + dt
      if b.t >= b.dur then JAJ.land(b); table.remove(G.jbot, i) end
    end
    for i = #G.jz, 1, -1 do
      local z = G.jz[i]; z.t = z.t + dt
      -- party zone follows the caster (JAJ)
      if z.kind == "party" and z.follow and alive(z.follow) then
        z.x, z.y = z.follow.x, z.follow.y
        z.follow.partySlow = true
      end
      if z.kind == "heal" or z.kind == "party" then
        for _, e in ipairs(G.ents) do
          if e.team == (z.team or 1) and (e.kind == "minion" or e.kind == "hero") and alive(e) and dist(e, z) < z.r + e.r then
            e.hp = min(e.max, e.hp + z.rate * dt)
            if z.kind == "party" then e.aura = 0.3 end
          end
        end
      elseif z.kind == "fire" then
        z.tick = z.tick - dt
        if z.tick <= 0 then
          z.tick = 0.5
          for _, e in ipairs(G.ents) do
            if e.team == 3 - (z.team or 1) and (e.kind == "minion" or e.kind == "hero") and alive(e) and dist(e, z) < z.r + e.r then hurt(e, z.dmg, z.owner or G.hero) end
          end
        end
      end
      if z.t >= z.dur then
        if z.kind == "party" and z.follow then z.follow.partySlow = false end
        table.remove(G.jz, i)
      end
    end
    for i = #G.lzones, 1, -1 do
      local z = G.lzones[i]; z.t = z.t + dt; z.tick = z.tick - dt
      local left = 0
      for _, e in ipairs(G.ents) do if e.realm and e.team ~= z.team and alive(e) then left = left + 1 end end
      if z.tick <= 0 then
        z.tick = 0.6
        local a, r = random() * 2 * pi, sqrt(random()) * z.r * 0.8
        addFX({lum = true, frames = {random() < 0.5 and "ghost1" or "ghost2"}, x = z.x + cos(a) * r, y = z.y + sin(a) * r,
               z = 5, vz = 70, dur = 1.0, scale = 0.8})
      end
      if z.t >= z.dur or not alive(z.caster) or (z.t > 1.2 and left == 0) then
        LUM.endRealm(z); table.remove(G.lzones, i)
      end
    end
    for i = #G.fall, 1, -1 do
      local f = G.fall[i]; f.z = f.z - 1150 * dt; f.rot = f.rot + f.spin * dt
      if f.z <= 0 then landFall(f); table.remove(G.fall, i) end
    end
    for i = #G.ents, 1, -1 do
      local e = G.ents[i]; if e.dead then table.remove(G.ents, i) end
    end
  end
  G.flashT = max(0, G.flashT - dt)
  for i = #G.fx, 1, -1 do local f = G.fx[i]; f.t = f.t + dt; if f.t >= f.dur then table.remove(G.fx, i) end end
  for i = #G.floats, 1, -1 do local f = G.floats[i]; f.t = f.t + dt; if f.t >= f.life then table.remove(G.floats, i) end end
  for i = #G.feed, 1, -1 do local f = G.feed[i]; f.t = f.t + dt; if f.t >= f.life then table.remove(G.feed, i) end end
  for i = #G.parts, 1, -1 do
    local p = G.parts[i]; p.t = p.t + dt; p.z = p.z - 850 * dt
    if p.t >= p.life or p.z <= 0 then table.remove(G.parts, i) end
  end
  visUpdate()
  if started and h.recall then
    local r = h.recall
    if G.over or h.down or h.moving or h.dest or h.tgt or h.amove or h.swing > 0 or h.cast or h.stun > 0 or (h.charm or 0) > 0 or h.ride or h.fall or h.realm then
      h.recall = nil; addFloat(h.x, h.y, "Recall cancelado", {1, 0.7, 0.7}, 0.9)
    else
      r.t = r.t + dt
      if r.t >= r.dur then
        h.recall = nil
        G.fx[#G.fx + 1] = {ring = true, x = h.x, y = h.y, t = 0, dur = 0.5, rad = 40, col = {0.8, 0.5, 1}}
        h.x, h.y = h.home.x, h.home.y; h.lx, h.ly = h.x, h.y
        h.wps, h.navT, h.dest, h.tgt = nil, 0, nil, nil
        G.fx[#G.fx + 1] = {ring = true, x = h.x, y = h.y, t = 0, dur = 0.6, rad = 50, col = {0.8, 0.5, 1}}
        G.flashT = 0.35
        cam.x, cam.y = (h.x - h.y) * KX, (h.x + h.y) * KY - 20
        addFloat(h.x, h.y, "De volta a base!", {0.85, 0.7, 1}, 1.2)
      end
    end
  end
  local tx, ty = (h.x - h.y) * KX, (h.x + h.y) * KY - 20
  local cs = 6
  if G.looking then      -- segurando o clique no minimapa: a camera acompanha o ponto; ao soltar volta pro heroi
    if lm.isDown(1) then
      local mx, my = lm.getPosition(); local rx, ry, rw, rh = miniRect()
      local lx, ly = clamp((mx - rx) / rw * MW, 0, MW), clamp((my - ry) / rh * MH, 0, MH)
      tx, ty = (lx - ly) * KX, (lx + ly) * KY
      cs = 16
    else G.looking = false end
  end
  cam.x, cam.y = cam.x + (tx - cam.x) * min(1, dt * cs), cam.y + (ty - cam.y) * min(1, dt * cs)
end

-- menu de personagens -----------------------------------------------------------
function MN.inBox(mx, my, x, y, w, h) return mx >= x and mx <= x + w and my >= y and my <= y + h end
function MN.menuLayout()
  local k = min(SW / 1280, SH / 720)
  local cw, ch, gap = 360 * k, 520 * k, 50 * k
  local oy = (SH - 720 * k) / 2
  return k, cw, ch, gap, (SW - (#CHARS * cw + (#CHARS - 1) * gap)) / 2, oy + 128 * k, oy
end
function MN.menuCardAt(mx, my)
  local _, cw, ch, gap, x0, y0 = MN.menuLayout()
  for i = 1, #CHARS do
    local x = x0 + (i - 1) * (cw + gap)
    if mx >= x and mx <= x + cw and my >= y0 - 12 and my <= y0 + ch then return i end
  end
end
function MN.sideRect(i)          -- botoes de escolha de lado (1 roxo / 2 rosa)
  local k, _, _, _, _, _, oy = MN.menuLayout()
  local w, h, g = 330 * k, 54 * k, 28 * k
  return SW / 2 - w - g / 2 + (i - 1) * (w + g), oy + 62 * k, w, h
end
function MN.selBtn(which)        -- VOLTAR / JOGAR da tela de selecao
  local k, cw, ch, gap, x0, y0, oy = MN.menuLayout()
  local totw = #CHARS * cw + (#CHARS - 1) * gap
  local w, h = 210 * k, 44 * k
  if which == "back" then return x0, oy + 662 * k, w, h end
  return x0 + totw - w, oy + 662 * k, w, h
end
MN.TITLE_BTNS = {{"JOGAR", true}, {"ONLINE  (em breve)", false}, {"SAIR", true}}
function MN.titleBtn(i)
  local k = min(SW / 1280, SH / 720)
  local w, h = 380 * k, 56 * k
  return SW / 2 - w / 2, SH * 0.5 + (i - 1) * 70 * k, w, h
end
function MN.startGame() newGame(CHARS[SEL].id, MN.side); started = true end
function MN.titleActivate(i)
  if i == 1 then MN.scr = "select"
  elseif i == 2 then MN.msg = MENUT + 2.2
  elseif i == 3 then love.event.quit() end
end
function MN.menuBG()
  lg.setColor(0.03, 0.02, 0.07, 1); lg.rectangle("fill", 0, 0, SW, SH)
  local sc = max(SW / MAPIM:getWidth(), SH / MAPIM:getHeight())
  lg.setColor(1, 1, 1, 0.16); lg.draw(MAPIM, SW / 2, SH / 2, 0, sc, sc, MAPIM:getWidth() / 2, MAPIM:getHeight() / 2)
  lg.setColor(0.04, 0.02, 0.1, 0.8); lg.rectangle("fill", 0, 0, SW, SH)
end
function MN.drawBtn(x, y, w, h, label, col, hot, on, sub)
  local k = min(SW / 1280, SH / 720); local pu = 0.5 + 0.5 * sin(MENUT * 4)
  lg.setColor(0.09, 0.05, 0.16, on and 0.96 or 0.6); lg.rectangle("fill", x, y, w, h, 10 * k, 10 * k)
  if hot and on then
    lg.setColor(col[1], col[2], col[3], 0.18 + 0.15 * pu); lg.setLineWidth(10 * k); lg.rectangle("line", x, y, w, h, 10 * k, 10 * k)
  end
  lg.setColor(col[1], col[2], col[3], on and (hot and 1 or 0.65) or 0.28); lg.setLineWidth(3); lg.rectangle("line", x, y, w, h, 10 * k, 10 * k)
  lg.setFont(FT.m); lg.setColor(1, 1, 1, on and 1 or 0.4)
  if sub then
    lg.printf(label, x, y + 6 * k, w, "center")
    lg.setFont(FT.s); lg.setColor(0.85, 0.75, 0.95, on and 0.85 or 0.4); lg.printf(sub, x, y + 30 * k, w, "center")
  else
    lg.printf(label, x, y + (h - FT.m:getHeight()) / 2, w, "center")
  end
end

function LUM.drawTitle()
  local k = min(SW / 1280, SH / 720); local pu = 0.5 + 0.5 * sin(MENUT * 3)
  MN.menuBG()
  lg.setFont(FT.xl)
  local ty = SH * 0.12
  lg.setColor(0.5, 0.1, 0.7, 0.55); lg.printf("LIGA DOS BABACAS", 3 * k, ty + 5 * k, SW, "center")
  lg.setColor(1, 0.72 + 0.1 * pu, 0.95, 1); lg.printf("LIGA DOS BABACAS", 0, ty, SW, "center")
  lg.setFont(FT.m); lg.setColor(0.85, 0.75, 0.95, 0.9)
  lg.printf("MOBA 2D isometrico  -  Mono, Luminha e JAJ", 0, ty + 112 * k, SW, "center")
  for i, bt in ipairs(MN.TITLE_BTNS) do
    local x, y, w, h = MN.titleBtn(i)
    MN.drawBtn(x, y, w, h, bt[1], i == 2 and {0.6, 0.6, 0.7} or {0.8, 0.5, 1}, i == MN.tsel, bt[2])
  end
  -- os tres no rodape, andando no lugar
  local ims = {I(ANIM.walk[floor(MENUT * 8) % #ANIM.walk + 1]), LUM.I("walk" .. (floor(MENUT * 8) % 8 + 1)), JAJ.I("walk" .. (floor(MENUT * 12) % 14 + 1))}
  for i, im in ipairs(ims) do
    local s = 84 * k / im:getHeight()
    lg.setColor(1, 1, 1, 0.9)
    lg.draw(im, SW / 2 + (i - 2) * 240 * k, SH - 10 * k, 0, s, s, im:getWidth() / 2, im:getHeight())
  end
  if MENUT < MN.msg then
    lg.setFont(FT.m); lg.setColor(1, 0.85, 0.4, min(1, (MN.msg - MENUT) * 2))
    lg.printf("Modo online ainda nao disponivel - por enquanto so contra a IA", 0, SH * 0.5 + 3 * 70 * k + 8 * k, SW, "center")
  end
  lg.setFont(FT.s); lg.setColor(1, 1, 1, 0.45)
  lg.printf("Setas/W S: escolher  |  Enter ou clique: confirmar  |  Esc: sair", 0, SH - 108 * k - 14, SW, "center")
end

function LUM.drawMenu()
  if MN.scr == "title" then LUM.drawTitle(); return end
  local k, cw, ch, gap, x0, y0, oy = MN.menuLayout()
  MN.menuBG()
  lg.setFont(FT.l); lg.setColor(1, 0.72, 0.95, 1); lg.printf("LIGA DOS BABACAS", 0, oy + 4 * k - 2, SW, "center")
  -- escolha de lado
  local sides = {{"LADO ROXO", "base a esquerda", TC.PURPLE}, {"LADO ROSA", "base a direita", TC.PINK}}
  for i, sd in ipairs(sides) do
    local x, y, w, h = MN.sideRect(i)
    MN.drawBtn(x, y, w, h, sd[1], sd[3], MN.side == i, true, sd[2])
    if MN.side == i then lg.setColor(sd[3][1], sd[3][2], sd[3][3], 1); lg.circle("fill", x + 18 * k, y + h / 2, 6 * k) end
  end
  local pu = 0.5 + 0.5 * sin(MENUT * 4)
  for i, c in ipairs(CHARS) do
    local x = x0 + (i - 1) * (cw + gap); local sel = (i == SEL)
    local y = y0 + (sel and -10 * k or 0)
    local U = UIS[c.id]
    lg.setColor(0.09, 0.05, 0.16, 0.96); lg.rectangle("fill", x, y, cw, ch, 14 * k, 14 * k)
    if sel then
      lg.setColor(c.col[1], c.col[2], c.col[3], 0.2 + 0.2 * pu); lg.setLineWidth(12 * k); lg.rectangle("line", x, y, cw, ch, 14 * k, 14 * k)
    end
    lg.setColor(c.col[1], c.col[2], c.col[3], sel and 1 or 0.45); lg.setLineWidth(3); lg.rectangle("line", x, y, cw, ch, 14 * k, 14 * k)
    local bx, by, bw, bh = x + 16 * k, y + 14 * k, cw - 32 * k, 160 * k
    lg.setColor(0.15, 0.08, 0.24, 1); lg.rectangle("fill", bx, by, bw, bh, 8 * k, 8 * k)
    local im
    if c.id == "luminha" then im = LUM.I("walk" .. (floor(MENUT * 8) % 8 + 1))
    elseif c.id == "jaj" then im = JAJ.I("walk" .. (floor(MENUT * 12) % 14 + 1))
    else im = I(ANIM.walk[floor(MENUT * 8) % #ANIM.walk + 1]) end
    local s = min(bw / im:getWidth(), bh / im:getHeight()) * 0.92
    lg.setColor(1, 1, 1, sel and 1 or 0.6)
    lg.draw(im, bx + bw / 2, by + bh - 4 * k, 0, s, s, im:getWidth() / 2, im:getHeight())
    lg.setFont(FT.l); lg.setColor(c.col[1], c.col[2], c.col[3], sel and 1 or 0.7)
    lg.printf(c.name, x, y + 180 * k, cw, "center")
    lg.setFont(FT.s); lg.setColor(1, 1, 1, sel and 0.85 or 0.5)
    lg.printf(c.sub, x, y + 230 * k, cw, "center")
    for j, a in ipairs(c.abil) do
      local ry = y + 256 * k + (j - 1) * 52 * k
      local ic = U[a[4]]
      lg.setColor(1, 1, 1, sel and 1 or 0.55)
      lg.draw(ic, x + 18 * k, ry, 0, 40 * k / ic:getWidth(), 40 * k / ic:getHeight())
      lg.setFont(FT.m); lg.setColor(1, 0.9, 1, sel and 1 or 0.6)
      lg.print(a[1] .. " - " .. a[2], x + 66 * k, ry - 2 * k)
      lg.setFont(FT.s); lg.setColor(0.85, 0.75, 0.95, sel and 0.9 or 0.5)
      lg.print(a[3], x + 66 * k, ry + 21 * k)
    end
  end
  local bx, by, bw, bh = MN.selBtn("back"); MN.drawBtn(bx, by, bw, bh, "VOLTAR", {0.7, 0.6, 0.9}, false, true)
  bx, by, bw, bh = MN.selBtn("play"); MN.drawBtn(bx, by, bw, bh, "JOGAR", sides[MN.side][3], true, true)
  lg.setFont(FT.s); lg.setColor(1, 1, 1, 0.5 + 0.2 * pu)
  lg.printf("A/D: personagem  |  W/S: lado  |  Enter: jogar  |  Esc: voltar", 0, by + 14 * k, SW, "center")
end

-- input -----------------------------------------------------------------------
-- loja + inventario (comprar e vender) ---------------------------------------------
local INV_MAX, SELL_RATE = 6, 0.6
local SHOP = {
  {name = "Osso Afiado", tag = "O", col = {0.9, 0.85, 0.7}, desc = "+12 de dano", cost = 300,
   fn = function(h) h.dmg = h.dmg + 12 end, undo = function(h) h.dmg = h.dmg - 12 end},
  {name = "Colar Gotico", tag = "C", col = {0.75, 0.4, 1}, desc = "+150 de vida maxima", cost = 300,
   fn = function(h) h.max = h.max + 150; h.hp = h.hp + 150 end, undo = function(h) h.max = h.max - 150; h.hp = min(h.hp, h.max) end},
  {name = "Botas Roxas", tag = "B", col = {0.5, 0.6, 1}, desc = "+25 de velocidade", cost = 250,
   fn = function(h) h.speed = h.speed + 25 end, undo = function(h) h.speed = h.speed - 25 end},
  {name = "Elixir Roxo", tag = "E", col = {1, 0.5, 0.85}, desc = "+15% de recarga rapida", cost = 400,
   fn = function() G.cdr = G.cdr + 0.15 end, undo = function() G.cdr = max(0, G.cdr - 0.15) end},
}
local function shopRect() local w, hh = 700, 300; return (SW - w) / 2, (SH - hh) / 2 - 40, w, hh end
local function shopBuyRect(i) local x, y = shopRect(); return x + 14, y + 46 + (i - 1) * 46 - 4, 340, 42 end
local function shopSlotRect(i) local x, y = shopRect(); return x + 390 + ((i - 1) % 2) * 150, y + 74 + floor((i - 1) / 2) * 72, 140, 64 end
local function inRect(mx, my, rx, ry, rw, rh) return mx >= rx and mx <= rx + rw and my >= ry and my <= ry + rh end
local function nearBase() return dist(G.hero, G.cores[1]) <= 260 end
local function buyItem(i)
  local it, h = SHOP[i], G.hero
  if not it or h.down then return end
  if not nearBase() then addFloat(h.x, h.y, "Compre na base (perto do nucleo)!", {1, 0.8, 0.5}, 1.3); return end
  if #G.inv >= INV_MAX then addFloat(h.x, h.y, "Inventario cheio! (venda algo)", {1, 0.6, 0.6}, 1.2); return end
  if G.gold < it.cost then addFloat(h.x, h.y, "Gold insuficiente", {1, 0.6, 0.6}, 1.0); return end
  G.gold = G.gold - it.cost; it.fn(h); G.inv[#G.inv + 1] = i
  addFloat(h.x, h.y, "Comprou " .. it.name .. "!", {1, 0.9, 0.4}, 1.4)
end
local function sellItem(slot)
  local i, h = G.inv[slot], G.hero
  if not i or h.down then return end
  if not nearBase() then addFloat(h.x, h.y, "Venda na base (perto do nucleo)!", {1, 0.8, 0.5}, 1.3); return end
  local it = SHOP[i]
  table.remove(G.inv, slot); it.undo(h)
  local g = floor(it.cost * SELL_RATE); G.gold = G.gold + g
  addFloat(h.x, h.y, "Vendeu " .. it.name .. " +" .. g .. "g", {1, 0.85, 0.3}, 1.4)
end

function love.mousemoved(mx, my)
  if not started then
    if MN.scr == "title" then
      for i = 1, #MN.TITLE_BTNS do if MN.inBox(mx, my, MN.titleBtn(i)) then MN.tsel = i end end
    end      -- na selecao de personagem so o CLIQUE escolhe (passar o mouse nao muda mais)
  end
end
-- A: ataca o inimigo mais proximo do mouse (campeao > tropa > torre). Se estiver longe, anda ate ele.
-- Sem ninguem perto do mouse: attack-move ate o ponto (ataca o que aparecer no caminho).
local AM_PICK = 220
local function aMoveKey()
  local h = G.hero
  local wx, wy = mouseWorld()
  local best, bp, bd
  for _, e in ipairs(G.ents) do
    if e.team and e.team ~= h.team and alive(e) and shown(e) and (e.realm or false) == (h.realm or false) then
      local d = sqrt((e.x - wx) ^ 2 + (e.y - wy) ^ 2)
      if d - e.r <= AM_PICK then
        local p = e.kind == "hero" and 3 or (e.kind == "minion" and 2 or 1)
        if not best or p > bp or (p == bp and d < bd) then best, bp, bd = e, p, d end
      end
    end
  end
  if best and dist(h, best) - best.r > h.rng then   -- alvo longe: se ja tem alguem no alcance, bate nele sem andar (evita sair de posicao em TF)
    local alt, ap, ad
    for _, e in ipairs(G.ents) do
      if e.team and e.team ~= h.team and alive(e) and shown(e) and (e.realm or false) == (h.realm or false) and dist(h, e) - e.r <= h.rng then
        local p = e.kind == "hero" and 3 or (e.kind == "minion" and 2 or 1)
        local d = sqrt((e.x - wx) ^ 2 + (e.y - wy) ^ 2)
        if not alt or p > ap or (p == ap and d < ad) then alt, ap, ad = e, p, d end
      end
    end
    if alt then best = alt end
  end
  h.navT = 0; h.dest = nil
  if best then
    h.tgt = best; h.tgtA = true; h.amove = nil
    G.fx[#G.fx + 1] = {ring = true, x = best.x, y = best.y, t = 0, dur = 0.4, rad = 34, col = {1, 0.3, 0.3}}
  else
    local dx, dy = nearestFree(clamp(wx, 20, MW - 20), clamp(wy, 20, MH - 20))
    h.amove = {x = dx, y = dy}; h.tgt = nil; h.tgtA = nil
    G.fx[#G.fx + 1] = {ring = true, x = dx, y = dy, t = 0, dur = 0.4, rad = 30, col = {1, 0.3, 0.3}}
  end
end
function love.mousepressed(mx, my, b)
  if not started then
    if b ~= 1 then return end
    if MN.scr == "title" then
      for i = 1, #MN.TITLE_BTNS do if MN.inBox(mx, my, MN.titleBtn(i)) then MN.tsel = i; MN.titleActivate(i); return end end
    else
      local i = MN.menuCardAt(mx, my)
      if i then SEL = i; return end
      for sd = 1, 2 do if MN.inBox(mx, my, MN.sideRect(sd)) then MN.side = sd; return end end
      if MN.inBox(mx, my, MN.selBtn("back")) then MN.scr = "title"
      elseif MN.inBox(mx, my, MN.selBtn("play")) then MN.startGame() end
    end
    return
  end
  if G.shop and not G.over and b == 1 then      -- clique na loja: item = compra | slot do inventario = venda
    for i = 1, #SHOP do if inRect(mx, my, shopBuyRect(i)) then buyItem(i); return end end
    for i = 1, #G.inv do if inRect(mx, my, shopSlotRect(i)) then sellItem(i); return end end
    if inRect(mx, my, shopRect()) then return end
  end
  do    -- minimapa: botao esquerdo = olhar (segura), direito = mandar o heroi andar pra la
    local rx, ry, rw, rh = miniRect()
    if inRect(mx, my, rx, ry, rw, rh) then
      if b == 1 then G.looking = true
      elseif b == 2 and not (G.over or G.hero.down or G.hero.ride or G.hero.fall or (G.hero.charm or 0) > 0) then
        local dx, dy = nearestFree(clamp((mx - rx) / rw * MW, 20, MW - 20), clamp((my - ry) / rh * MH, 20, MH - 20))
        local h = G.hero
        h.navT = 0; h.amove = nil; h.tgtA = nil; h.tgt = nil; h.dest = {x = dx, y = dy}
      end
      return
    end
  end
  if G.over or G.hero.down or G.hero.ride or G.hero.fall or (G.hero.charm or 0) > 0 or (b ~= 1 and b ~= 2) then return end
  local best, bd
  for _, e in ipairs(G.ents) do
    if e.team == 2 and alive(e) and shown(e) and (e.realm or false) == (G.hero.realm or false) then
      local px, py = proj(e.x, e.y, e.hz)
      local d = sqrt((px - mx) ^ 2 + (py - my) ^ 2)
      if d < e.hit * Z and (not bd or d < bd) then best, bd = e, d end
    end
  end
  local h = G.hero
  h.navT = 0; h.amove = nil; h.tgtA = nil
  if best then h.tgt = best; h.dest = nil
  else
    local wx, wy = unproj(mx, my)
    local dx, dy = nearestFree(clamp(wx, 20, MW - 20), clamp(wy, 20, MH - 20))
    h.dest = {x = dx, y = dy}; h.tgt = nil
    G.fx[#G.fx + 1] = {ring = true, x = h.dest.x, y = h.dest.y, t = 0, dur = 0.35, rad = 30}
  end
end
function love.keypressed(k)
  if not started then
    if MN.scr == "title" then
      if k == "up" or k == "w" then MN.tsel = MN.tsel - 1; if MN.tsel < 1 then MN.tsel = #MN.TITLE_BTNS end
      elseif k == "down" or k == "s" then MN.tsel = MN.tsel + 1; if MN.tsel > #MN.TITLE_BTNS then MN.tsel = 1 end
      elseif k == "return" or k == "kpenter" or k == "space" then MN.titleActivate(MN.tsel)
      elseif k == "escape" then love.event.quit() end
    else
      if k == "left" or k == "a" then SEL = SEL - 1; if SEL < 1 then SEL = #CHARS end
      elseif k == "right" or k == "d" then SEL = SEL + 1; if SEL > #CHARS then SEL = 1 end
      elseif k == "up" or k == "w" or k == "down" or k == "s" then MN.side = 3 - MN.side
      elseif k == "1" then SEL = 1 elseif k == "2" then SEL = 2 elseif k == "3" then SEL = 3
      elseif k == "return" or k == "kpenter" or k == "space" then MN.startGame()
      elseif k == "escape" then MN.scr = "title" end
    end
    return
  end
  if G.over then if k == "return" or k == "kpenter" then started = false; MN.scr = "title" end return end
  if k == "b" then      -- recall: canaliza 8s parado e volta pra base (qualquer acao ou dano cancela)
    local h = G.hero
    if h.down or h.ride or h.fall or h.realm or h.stun > 0 or (h.charm or 0) > 0 or h.recall then return end
    if nearBase() then addFloat(h.x, h.y, "Voce ja esta na base", {1, 0.8, 0.5}, 1.0); return end
    h.recall = {t = 0, dur = 8}; h.dest, h.tgt, h.amove, h.tgtA = nil, nil, nil, nil
    return
  end
  if k == "p" then G.shop = not G.shop; return end
  if G.shop then
    if k == "escape" then G.shop = false; return end
    local n = tonumber(k)
    if n then
      if love.keyboard.isDown("lshift", "rshift") then sellItem(n) elseif SHOP[n] then buyItem(n) end
      return
    end
  end
  if k == "escape" then started = false; MN.scr = "title"; return end
  if G.hero.ride and k ~= "e" then return end
  if k == "f" and G.char == "jaj" and not G.hero.down then
    G.jmode = (jajMode() == "water") and "cach" or "water"
    addFloat(G.hero.x, G.hero.y, G.jmode == "water" and "Garrafa: Agua" or "Garrafa: Cachaca", {0.9, 0.8, 1}, 0.9)
    return
  end
  if k == "a" then
    if not (G.hero.down or G.hero.fall or G.hero.stun > 0 or (G.hero.charm or 0) > 0) then aMoveKey() end
    return
  end
  local c = CAST[G.char]
  if c and c[k] then c[k]() end
end

-- desenho ---------------------------------------------------------------------
local function shadow(u, r) lg.setColor(0, 0, 0, 0.35); isoEll("fill", u.x, u.y, r) end
local function hpBar(u, z, w, label)
  local px, py = proj(u.x, u.y, z); w = w * Z
  lg.setColor(0, 0, 0, 0.7); lg.rectangle("fill", px - w / 2 - 1, py - 1, w + 2, 7 * Z + 2)
  local c = TC[u.team]; lg.setColor(c[1], c[2], c[3], 1)
  lg.rectangle("fill", px - w / 2, py, w * max(0, u.hp) / u.max, 7 * Z)
  if label then lg.setFont(FT.s); lg.setColor(1, 1, 1, 0.9); lg.printf(label, px - 80, py - 18 * Z, 160, "center") end
end
local function hearts(u, z)
  if u.stun <= 0 and (u.charm or 0) <= 0 then return end
  local im = I(107)
  for i = 1, 2 do
    local a = u.t * 4 + i * pi; local px, py = proj(u.x, u.y, z)
    lg.setColor(1, 1, 1, 1)
    lg.draw(im, px + cos(a) * 16 * Z, py + sin(a) * 5 * Z, 0, 0.3 * Z, 0.3 * Z, im:getWidth() / 2, im:getHeight() / 2)
  end
end
local function slapArrows(u, z)
  if (u.slapT or 0) <= 0 then return end
  for i = 0, 1 do
    local px, py = proj(u.x + (i == 0 and -6 or 6), u.y + (i == 0 and 6 or -6), z + sin(u.t * 6 + i * 2) * 4)
    lg.setColor(0.4, 1, 0.5, 0.9)
    lg.polygon("fill", px, py - 9 * Z, px - 7 * Z, py + 1 * Z, px - 2.5 * Z, py + 1 * Z, px - 2.5 * Z, py + 8 * Z, px + 2.5 * Z, py + 8 * Z, px + 2.5 * Z, py + 1 * Z, px + 7 * Z, py + 1 * Z)
  end
end
local function silenceBubble(u, z)
  if (u.silence or 0) <= 0 then return end
  local im = JAJ.I("s11"); local px, py = proj(u.x, u.y, z)
  lg.setColor(1, 1, 1, 1); lg.draw(im, px, py + sin(u.t * 5) * 2 * Z, 0, 0.42 * Z, 0.42 * Z, im:getWidth() / 2, im:getHeight())
end
local function monoFrame(u)
  local fr, z = ANIM.walk[1], 0
  if u.down then fr = ANIM.dead[min(#ANIM.dead, floor(u.downT * 6) + 1)]
  elseif u.cast then local c = u.cast; fr = c.frames[min(#c.frames, floor(c.t / c.dur * #c.frames) + 1)]
  elseif u.swing > 0 then fr = ANIM.throw[u.swing > 0.12 and 1 or 2]
  elseif u.moving then fr = ANIM.walk[floor(u.t * 10) % #ANIM.walk + 1]; z = abs(sin(u.t * 10)) * 4
  else z = sin(u.t * 3) * 1.5 end
  return fr, z
end
local function drawMono(u)
  shadow(u, 18)
  local col = u.flash > 0 and {1, 0.6, 0.6} or {1, 1, 1}
  local fr, z = monoFrame(u)
  if u.buffT > 0 then lg.setColor(0.8, 0.4, 1, 0.3 + 0.15 * sin(u.t * 10)); isoEll("fill", u.x, u.y, 34) end
  if u.aura > 0 then lg.setColor(1, 0.5, 0.85, 0.3); isoEll("fill", u.x, u.y, 42) end
  spr(fr, u.x, u.y, z, 0.9, u.face, col, 1)
  if not u.down then hpBar(u, 112, 74, u.ally and "Mono (aliado)" or "Mono"); hearts(u, 125) end
end
local function drawGothHero(u)
  shadow(u, 18)
  local col = u.flash > 0 and {1, 0.6, 0.6} or {1, 1, 1}
  if u.down then
    spr(134, u.x, u.y, 0, 0.8, 1, col, 1); return
  end
  local fr = u.moving and ANIM.goth[floor(u.t * 8) % #ANIM.goth + 1] or ANIM.goth[1]
  spr(fr, u.x, u.y, abs(sin(u.t * 3)) * 2, 0.85, u.face, col, 1)
  hpBar(u, 118, 74, "Gotica Rainha"); hearts(u, 125); silenceBubble(u, 138)
end
local function drawMinion(u)
  local c = TC[u.team]
  lg.setColor(0, 0, 0, 0.35); isoEll("fill", u.x, u.y, 13)
  lg.setColor(c[1], c[2], c[3], 0.4); isoEll("fill", u.x, u.y, 15)
  local col = u.flash > 0 and {1, 0.6, 0.6} or (u.team == 1 and {0.9, 0.85, 1} or {1, 0.8, 0.95})
  local ph = u.t + u.id * 0.13
  if u.ranged then
    local fr = u.swing > 0 and ANIM.mageCast[u.swing > 0.12 and 1 or 2] or ANIM.mage[floor(ph * 8) % #ANIM.mage + 1]
    spr(fr, u.x, u.y, abs(sin(ph * 8)) * 3, 0.5, u.face, col, 1)
  else
    local fr = u.swing > 0 and ANIM.dogAtk[min(#ANIM.dogAtk, floor((0.25 - u.swing) / 0.25 * #ANIM.dogAtk) + 1)]
      or ANIM.dog[floor(ph * 12) % #ANIM.dog + 1]
    spr(fr, u.x, u.y, 0, 0.5, u.face, col, 1)
  end
  if u.hp < u.max then hpBar(u, 56, 34) end
  hearts(u, 66)
  slapArrows(u, 50); silenceBubble(u, 70)
end
local function drawTower(u)
  local px, py = proj(u.x, u.y, 0); local w, h = 16 * Z, 84 * Z; local c = TC[u.team]
  shadow(u, 24)
  local function face(col, pts) lg.setColor(col[1], col[2], col[3], 1); lg.polygon("fill", pts) end
  local l, b, r, tp = {px - w, py}, {px, py + w / 2}, {px + w, py}, {px, py - w / 2}
  face({0.30, 0.24, 0.40}, {l[1], l[2], b[1], b[2], b[1], b[2] - h, l[1], l[2] - h})
  face({0.42, 0.34, 0.55}, {b[1], b[2], r[1], r[2], r[1], r[2] - h, b[1], b[2] - h})
  face({0.58, 0.48, 0.74}, {l[1], l[2] - h, b[1], b[2] - h, r[1], r[2] - h, tp[1], tp[2] - h})
  local pu = 0.5 + 0.5 * sin(u.t * 3)
  lg.setBlendMode("add"); lg.setColor(c[1], c[2], c[3], 0.25 + 0.2 * pu); lg.circle("fill", px, py - h - 12 * Z, 16 * Z); lg.setBlendMode("alpha")
  lg.setColor(c[1], c[2], c[3], 1); lg.circle("fill", px, py - h - 12 * Z, 7 * Z)
  hpBar(u, 118, 54)
end
local function drawCore(u)
  local c = TC[u.team]; local pu = 1 + 0.04 * sin(u.t * 3)
  lg.setColor(c[1], c[2], c[3], 0.25); isoEll("fill", u.x, u.y, 60)
  lg.setColor(c[1], c[2], c[3], 0.9); lg.setLineWidth(3); isoEll("line", u.x, u.y, 60)
  spr(79, u.x, u.y, 0, 1.9 * pu, 1, u.team == 1 and {1, 1, 1} or {1, 0.5, 0.8}, 1)
  hpBar(u, 190, 90, u.team == 1 and "Seu nucleo" or "Nucleo rival")
end
local function drawDrop(u)   -- gotica coletavel (mesmo sprite da Gotica Rainha)
  local px, py = proj(u.x, u.y, 0); local bob = sin(u.t * 3) * 3
  lg.setColor(0, 0, 0, 0.3); lg.ellipse("fill", px, py, 8 * Z, 4 * Z)
  lg.setBlendMode("add"); lg.setColor(0.7, 0.3, 1, 0.28); lg.circle("fill", px, py - 24 * Z + bob * Z, 24 * Z); lg.setBlendMode("alpha")
  local fr = ANIM.goth[floor(u.t * 6) % #ANIM.goth + 1]
  spr(fr, u.x, u.y, 4 + bob, 0.5, (floor(u.t * 0.7) % 2 == 0) and 1 or -1, nil, 1)
end
local function drawDeco(u)
  local px, py = proj(u.x, u.y, 0); local s = Z
  lg.setColor(0, 0, 0, 0.3); lg.ellipse("fill", px, py, 14 * s, 6 * s)
  if u.v == 1 then
    lg.setColor(0.34, 0.29, 0.44, 1); lg.rectangle("fill", px - 10 * s, py - 28 * s, 20 * s, 28 * s); lg.circle("fill", px, py - 28 * s, 10 * s)
    lg.setColor(0.46, 0.4, 0.58, 1); lg.rectangle("fill", px, py - 28 * s, 10 * s, 28 * s)
  else
    lg.setColor(0.4, 0.34, 0.5, 1); lg.rectangle("fill", px - 3 * s, py - 38 * s, 6 * s, 38 * s); lg.rectangle("fill", px - 12 * s, py - 28 * s, 24 * s, 6 * s)
  end
end
function LUM.frame(u)
  local fr, z = "idle1", 0
  if u.cast then local c = u.cast; fr = c.frames[min(#c.frames, floor(c.t / c.dur * #c.frames) + 1)]
  elseif u.fall then fr = "bike1"
  elseif u.ride then
    local sp = u.ride.spd
    fr = sp < 120 and "bike1" or ("bike" .. (floor(u.ride.t * 8) % 3 + 2)); z = abs(sin(u.ride.t * 13)) * 1.5
  elseif u.scythe then fr = "ult3"; z = 6 + sin(u.t * 4) * 3
  elseif (u.quad or 0) > 0 then fr = (floor(u.t * 6) % 2 == 0) and "buff1" or "buff2"; z = sin(u.t * 6) * 3
  elseif u.swing > 0 then fr = u.swing > 0.12 and "throw1" or "throw2"
  elseif u.moving then fr = "walk" .. (floor(u.t * 10) % 8 + 1); z = abs(sin(u.t * 10)) * 4
  else fr = "idle" .. (floor(u.t * 4) % 4 + 1); z = sin(u.t * 3) * 1.5 end
  return fr, z
end
function JAJ.frame(u)
  local fr, z = "idle1", 0
  if u.cast then local c = u.cast; fr = c.frames[min(#c.frames, floor(c.t / c.dur * #c.frames) + 1)]
  elseif (u.partyT or 0) > 0 then fr = (floor(u.t * 3) % 2 == 0) and "ult6" or "ult7"; z = sin(u.t * 5) * 1.5   -- peito de fora ate o fim do R
  elseif u.swing > 0 then fr = u.swing > 0.12 and "s13" or "idle1"
  elseif u.moving then fr = "walk" .. (floor(u.t * 16) % 14 + 1); z = abs(sin(u.t * 11)) * 2
  else fr = "idle" .. (floor(u.t * 3) % 6 + 1); z = sin(u.t * 3) * 1.2 end
  return fr, z
end
function JAJ.draw(u)
  shadow(u, 18)
  if u.down then
    lg.setColor(1, 1, 1, 0.55 + 0.2 * sin(u.downT * 4))
    local im = JAJ.I("down"); local px, py = proj(u.x, u.y, 0)
    lg.draw(im, px, py, 0, JAJ.SC * Z, JAJ.SC * Z, im:getWidth() / 2, im:getHeight())
    lg.setFont(FT.m); lg.setColor(0.85, 0.7, 1, 0.9); lg.printf("z Z z", px - 40, py - 70 * Z - u.downT * 6, 80, "center")
    return
  end
  local col = u.flash > 0 and {1, 0.6, 0.6} or {1, 1, 1}
  if (u.slapT or 0) > 0 then lg.setColor(0.4, 1, 0.5, 0.2 + 0.1 * sin(u.t * 10)); isoEll("fill", u.x, u.y, 34) end
  if u.aura > 0 then lg.setColor(1, 0.5, 0.85, 0.3); isoEll("fill", u.x, u.y, 42) end
  local fr, z = JAJ.frame(u)
  JAJ.spr(fr, u.x, u.y, z, JAJ.SC, u.face, col, 1)
  if (u.shield or 0) > 0 then
    lg.setBlendMode("add"); lg.setColor(0.6, 0.4, 1, 0.16 + 0.07 * sin(u.t * 5)); isoEll("fill", u.x, u.y, 30)
    lg.setColor(0.75, 0.55, 1, 0.55); lg.setLineWidth(2); isoEll("line", u.x, u.y, 30); lg.setBlendMode("alpha")
  end
  slapArrows(u, 100)
  hpBar(u, 108, 74, "JAJ"); hearts(u, 121)
end
function LUM.drawFoe(u)   -- Luminha inimiga (IA)
  shadow(u, 18)
  if u.down then
    LUM.spr("tomb", u.x, u.y, 0, 0.9, 1, nil, 1)
    LUM.spr("ghost1", u.x, u.y, 36 + u.downT * 8 + sin(u.downT * 3) * 5, 0.9, 1, nil, max(0, 0.9 - u.downT * 0.1))
    return
  end
  local col = u.flash > 0 and {1, 0.6, 0.6} or {1, 0.85, 0.92}
  if (u.reflect or 0) > 0 then
    lg.setBlendMode("add"); LUM.spr("ring", u.x, u.y, 0, 0.8 * (0.9 + 0.1 * sin(u.t * 14)), 1, nil, 0.9); lg.setBlendMode("alpha")
  end
  local fr, z = LUM.frame(u)
  LUM.spr(fr, u.x, u.y, z, LUM.sc[fr] or 1.1, u.face, col, 1)
  hpBar(u, 112, 74, "Luminha"); hearts(u, 125); silenceBubble(u, 138)
end
function LUM.draw(u)
  shadow(u, 18)
  if u.down then
    LUM.spr("tomb", u.x, u.y, 0, 0.9, 1, nil, 1)
    LUM.spr("ghost1", u.x, u.y, 36 + u.downT * 8 + sin(u.downT * 3) * 5, 0.9, 1, nil, max(0, 0.9 - u.downT * 0.1))
    return
  end
  local col = u.flash > 0 and {1, 0.6, 0.6} or {1, 1, 1}
  if (u.quad or 0) > 0 then
    lg.setBlendMode("add"); lg.setColor(1, 0.4, 0.85, 0.25 + 0.12 * sin(u.t * 10)); isoEll("fill", u.x, u.y, 40); lg.setBlendMode("alpha")
  end
  if (u.reflect or 0) > 0 then
    lg.setBlendMode("add"); LUM.spr("ring", u.x, u.y, 0, 0.8 * (0.9 + 0.1 * sin(u.t * 14)), 1, nil, 0.9); lg.setBlendMode("alpha")
  end
  local fr, z = LUM.frame(u)
  local rot = 0
  if u.ride then
    rot = clamp(u.ride.turn * 0.07, -0.25, 0.25)
  elseif u.fall then
    local f = u.fall
    local k = f.t < 0.12 and f.t / 0.12 or (f.t < 0.8 and 1 or max(0, (f.dur - f.t) / (f.dur - 0.8)))
    rot = 1.5 * k * u.face
    z = abs(sin(f.t * 9)) * 8 * max(0, 1 - f.t / 0.7)
    for i = 1, 3 do
      local a = f.t * 7 + i * 2.1
      LUM.spr("spark", u.x + cos(a) * 14, u.y + sin(a) * 14, 78 + sin(a) * 4, 0.7, 1, nil, 0.9)
    end
  end
  if u.scythe then
    lg.setBlendMode("add"); lg.setColor(1, 0.45, 0.85, 0.22 + 0.1 * sin(u.t * 6)); isoEll("fill", u.x, u.y, 34); lg.setBlendMode("alpha")
  end
  LUM.spr(fr, u.x, u.y, z, LUM.sc[fr] or 1.1, u.face, col, 1, rot)
  if u.ride then   -- barra de folego da pedalada
    local px, py = proj(u.x, u.y, 124); local w = 54 * Z; local k = max(0, 1 - u.ride.t / RIDE_MAX)
    lg.setColor(0, 0, 0, 0.7); lg.rectangle("fill", px - w / 2 - 1, py - 1, w + 2, 6 * Z + 2)
    lg.setColor(1, 0.7 * k + 0.2, 0.85, 1); lg.rectangle("fill", px - w / 2, py, w * k, 6 * Z)
  end
  for i = 1, (G.ghosts or 0) do
    local a = u.t * 2.2 + i * (2 * pi / 4)
    LUM.spr("ghost2", u.x + cos(a) * 34, u.y + sin(a) * 34, 48 + sin(u.t * 4 + i) * 4, 0.55, 1, nil, 0.9)
  end
  hpBar(u, 112, 74, "Luminha")
end
-- FANTASMAS da dimensao (visao de quem esta FORA da ult): cada um aparece no mapa real, na cor do seu time,
-- na posicao de onde sumiu + o deslocamento feito la dentro (mesmo movimento e mesma animacao). Nao sao
-- entidades: nao entram em colisao, mira, clique nem dano.
local function arenaPt(x, y)
  local z = G.realm
  return z and ((x - z.x) ^ 2 + (y - z.y) ^ 2 < (z.r * 1.3) ^ 2) or false
end
local function ghostOf(e)
  local gx = clamp(e.rx + (e.x - e.ex), 15, MW - 15)
  local gy = clamp(e.ry + (e.y - e.ey), 15, MH - 15)
  return setmetatable({x = gx, y = gy, ghostOf = e, id = e.id + 0.5}, {__index = e})
end
local function drawGhost(u)
  local e = u.ghostOf; local c = TC[e.team]
  local pu = 0.5 + 0.5 * sin(G.time * 3 + e.id)
  local open = G.realm and min(1, G.realm.t / 0.45) or 1
  lg.setBlendMode("add"); lg.setColor(c[1], c[2], c[3], (0.22 + 0.10 * pu) * open); isoEll("fill", u.x, u.y, e.kind == "hero" and 24 or 14)
  lg.setBlendMode("alpha"); lg.setColor(c[1], c[2], c[3], 0.75 * open); lg.setLineWidth(2); isoEll("line", u.x, u.y, e.kind == "hero" and 24 or 14)
  local bob = 6 + sin(G.time * 2.5 + e.id) * 3
  if e.kind ~= "hero" then      -- tropa: so uma almazinha na cor do time
    local px, py = proj(u.x, u.y, 16 + bob)
    lg.setBlendMode("add"); lg.setColor(c[1], c[2], c[3], 0.55 * open); lg.circle("fill", px, py, 8 * Z)
    lg.setColor(1, 1, 1, 0.5 * open); lg.circle("fill", px, py, 3.5 * Z); lg.setBlendMode("alpha")
    return
  end
  if e.down then return end
  local col = {c[1], c[2], c[3]}
  local al = (0.50 + 0.10 * pu) * open
  local k = (e == G.hero) and G.char or (e.jaj and "jaj" or (e.lum and "luminha" or "mono"))
  local fr, z
  if k == "luminha" then fr, z = LUM.frame(u); LUM.spr(fr, u.x, u.y, z + bob, LUM.sc[fr] or 1.1, u.face, col, al)
  elseif k == "jaj" then fr, z = JAJ.frame(u); JAJ.spr(fr, u.x, u.y, z + bob, JAJ.SC, u.face, col, al)
  else fr, z = monoFrame(u); spr(fr, u.x, u.y, z + bob, 0.9, u.face, col, al) end
  lg.setBlendMode("add")        -- brilho extra por cima, so pra reforcar a cor do time
  if k == "luminha" then LUM.spr(fr, u.x, u.y, z + bob, LUM.sc[fr] or 1.1, u.face, col, 0.16 * open)
  elseif k == "jaj" then JAJ.spr(fr, u.x, u.y, z + bob, JAJ.SC, u.face, col, 0.16 * open)
  else spr(fr, u.x, u.y, z + bob, 0.9, u.face, col, 0.16 * open) end
  lg.setBlendMode("alpha")
  local px, py = proj(u.x, u.y, 118 + bob)
  lg.setFont(FT.s); lg.setColor(c[1], c[2], c[3], 0.9 * open); lg.printf(e.name or "?", px - 80, py, 160, "center")
end
local function drawEnt(u)
  if u.ghostOf then drawGhost(u); return end
  if (u.slow or 0) > 0 and u.team then lg.setColor(0.32, 0.2, 0.12, 0.6); isoEll("fill", u.x, u.y, (u.r or 12) + 8) end
  if u.kind == "hero" then
    if u == G.hero then
      if G.char == "luminha" then LUM.draw(u) elseif G.char == "jaj" then JAJ.draw(u) else drawMono(u) end
    elseif u.jaj then JAJ.draw(u)
    elseif u.lum then LUM.drawFoe(u) else drawMono(u) end
  elseif u.kind == "minion" then drawMinion(u) elseif u.kind == "tower" then drawTower(u)
  elseif u.kind == "core" then drawCore(u) elseif u.kind == "drop" then drawDrop(u) else drawDeco(u) end
end

local function drawHUD()
  local h = G.hero; local bw, gap = 64, 12; local x0 = (SW - (4 * bw + 3 * gap)) / 2; local y0 = SH - bw - 22
  local U = UIS[G.char]
  local ee = (G.char == "jaj" and G.jmode == "cach") and U.e2 or U.e
  local keys, icons, ids = {"Q", "W", "E", "R"}, {U.q, U.w, ee, U.r}, {"q", "w", "e", "r"}
  for i = 1, 4 do
    local x = x0 + (i - 1) * (bw + gap); local im = icons[i]; local cd = G.cds[ids[i]]
    lg.setColor(1, 1, 1, 1); lg.draw(im, x, y0, 0, bw / im:getWidth(), bw / im:getHeight())
    if cd > 0 then
      lg.setColor(0, 0, 0, 0.7); lg.rectangle("fill", x, y0, bw, bw * cd / LUM.cd(ids[i]))
      lg.setFont(FT.m); lg.setColor(1, 1, 1, 1); lg.printf(tostring(math.ceil(cd)), x, y0 + 20, bw, "center")
    elseif i == 4 and G.char == "mono" and G.stacks < 3 then lg.setColor(0, 0, 0, 0.55); lg.rectangle("fill", x, y0, bw, bw) end
    lg.setFont(FT.s); lg.setColor(1, 1, 1, 1); lg.print(keys[i], x + 4, y0 + 2)
    if i == 2 and G.char == "jaj" then      -- garrafa na mao: agua ou cachaca
      local bt = JAJ.I(G.jmode == "cach" and "bottle_c" or "bottle_w")
      local bs = 30 / bt:getHeight()
      lg.setColor(0, 0, 0, 0.55); lg.rectangle("fill", x + bw - 22, y0 + bw - 36, 22, 36)
      lg.setColor(1, 1, 1, 1); lg.draw(bt, x + bw - 11, y0 + bw - 3, 0, bs, bs, bt:getWidth() / 2, bt:getHeight())
    end
  end
  for slot = 1, INV_MAX do      -- inventario ao lado das habilidades
    local sx, sy = x0 + 4 * (bw + gap) + 8 + (slot - 1) * 40, y0 + 22; local i = G.inv[slot]
    lg.setColor(0, 0, 0, 0.55); lg.rectangle("fill", sx, sy, 36, 36, 5, 5)
    lg.setColor(0.6, 0.4, 0.9, 0.7); lg.setLineWidth(1); lg.rectangle("line", sx, sy, 36, 36, 5, 5)
    if i then
      local it = SHOP[i]
      lg.setColor(it.col[1], it.col[2], it.col[3], 1); lg.rectangle("fill", sx + 3, sy + 3, 30, 30, 4, 4)
      lg.setFont(FT.m); lg.setColor(0, 0, 0, 1); lg.printf(it.tag, sx, sy + 7, 36, "center")
    end
  end
  local px = x0 - 100
  lg.setColor(1, 1, 1, 1); lg.draw(U.p, px, y0 + 4, 0, 56 / U.p:getWidth(), 56 / U.p:getHeight())
  lg.setFont(FT.m); lg.print(G.char == "luminha" and ("x" .. G.ghosts .. "/4") or (G.char == "jaj" and (((h.shield or 0) > 0) and ("+" .. floor(h.shield)) or (math.ceil(SHIELD_CD - (h.shT or 0)) .. "s")) or ("x" .. G.stacks)), px + 62, y0 + 20)
  local pw = 110
  lg.draw(U.portrait, 16, SH - pw - 16, 0, pw / U.portrait:getWidth(), pw / U.portrait:getHeight())
  lg.setFont(FT.m); lg.setColor(1, 0.85, 0.3, 1); lg.circle("fill", 26, SH - pw - 38, 8); lg.setColor(1, 1, 1, 1)
  lg.print(floor(G.gold) .. "   [P] loja", 40, SH - pw - 48)
  lg.setFont(FT.s); lg.print(string.format("K/D/A  %d / %d / %d    CS %d   [segure Tab] placar", h.k or 0, h.d or 0, h.a or 0, h.cs or 0), 16, SH - pw - 70)
  lg.setColor(0, 0, 0, 0.7); lg.rectangle("fill", 16, SH - 12, pw, 8)
  lg.setColor(TC[1][1], TC[1][2], TC[1][3], 1); lg.rectangle("fill", 16, SH - 12, pw * h.hp / h.max, 8)
  lg.setFont(FT.s); lg.setColor(1, 1, 1, 1); lg.printf(floor(h.hp) .. " / " .. floor(h.max), 16, SH - 12, pw, "center")
  if h.down then lg.setFont(FT.m); lg.setColor(1, 1, 1, 1); lg.printf("Renascendo em " .. math.ceil(h.respawn) .. "s", 0, SH / 2 - 120, SW, "center") end
  local bwid = 360; local bx = (SW - bwid) / 2
  lg.setColor(0, 0, 0, 0.6); lg.rectangle("fill", bx - 6, 10, bwid + 12, 22); lg.setColor(0.5, 0.5, 0.6, 1); lg.rectangle("fill", bx, 20, bwid, 3)
  for _, e in ipairs(G.ents) do
    if e.team and not e.dead and not e.down and not e.realm and shown(e) then
      local c = TC[e.team]; lg.setColor(c[1], c[2], c[3], 1)
      lg.circle("fill", bx + laneT(e.x, e.y) * bwid, 21.5, e.kind == "core" and 6 or (e.kind == "minion" and 2 or 4))
    end
  end
  if not h.realm then lg.setColor(1, 1, 1, 1); lg.circle("line", bx + laneT(h.x, h.y) * bwid, 21.5, 6) end
  local tk1, tk2 = 0, 0
  for _, e in ipairs(G.ents) do if e.kind == "hero" then if e.team == 1 then tk1 = tk1 + (e.k or 0) else tk2 = tk2 + (e.k or 0) end end end
  lg.setFont(FT.s); lg.printf(string.format("%d:%02d   %d x %d   abates: %d", floor(G.time / 60), floor(G.time % 60), tk1, tk2, G.kills), 0, 36, SW, "center")
  local mx0, my0, mw, mh = miniRect()
  lg.setColor(1, 1, 1, 0.9); lg.draw(MAPIM, mx0, my0, 0, mw / MAPIM:getWidth(), mh / MAPIM:getHeight())
  lg.setColor(0, 0, 0, 1); lg.setLineWidth(2); lg.rectangle("line", mx0, my0, mw, mh)
  for _, e in ipairs(G.ents) do
    if e.team and not e.dead and not e.down and not e.realm and shown(e) then
      local c = TC[e.team]; lg.setColor(c[1], c[2], c[3], 1)
      lg.circle("fill", mx0 + e.x / MW * mw, my0 + e.y / MH * mh, e.kind == "core" and 5 or (e.kind == "tower" and 3.5 or (e.kind == "hero" and 4 or 1.8)))
    end
  end
  for _, p in ipairs(PITS) do      -- marcador dos fossos de dragao no minimapa
    lg.setColor(1, 0.6, 0.25, 0.95); lg.setLineWidth(2); lg.circle("line", mx0 + p.x / MW * mw, my0 + p.y / MH * mh, 6)
    lg.setColor(1, 0.8, 0.45, 0.9); lg.circle("fill", mx0 + p.x / MW * mw, my0 + p.y / MH * mh, 2)
  end
  lg.setColor(1, 1, 1, 1); lg.circle("line", mx0 + h.x / MW * mw, my0 + h.y / MH * mh, 5)
  do   -- area visivel pela camera (quadrado centrado no que a tela enxerga)
    local x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
    for _, c in ipairs({{0, 0}, {SW, 0}, {SW, SH}, {0, SH}}) do
      local wx, wy = unproj(c[1], c[2])
      local qx, qy = mx0 + wx / MW * mw, my0 + wy / MH * mh
      x0, y0, x1, y1 = min(x0, qx), min(y0, qy), max(x1, qx), max(y1, qy)
    end
    local half = ((x1 - x0) + (y1 - y0)) / 4
    local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    lg.setScissor(mx0, my0, mw, mh)
    lg.setColor(1, 1, 1, 0.9); lg.setLineWidth(1.5); lg.rectangle("line", cx - half, cy - half, half * 2, half * 2)
    lg.setScissor()
  end
  lg.setColor(1, 1, 1, 0.6); lg.print(G.char == "jaj" and "Clique: mover/atacar | A: ataca o mais perto do mouse | Minimapa: clique segurado olha, direito anda | Tab: placar | B: recall | P: loja | Q fone (agua empurra, cachaca puxa) | W agua/cachaca (alterna) | F troca a garrafa | E tapinha (agua) / xingar (cachaca) | R gatinhas | Esc: menu"
    or G.char == "luminha" and "Clique: mover/atacar | A: ataca o mais perto do mouse | Minimapa: clique segurado olha, direito anda | Tab: placar | B: recall | P: loja | Q coracao de la | W testa (reflete) | E bike (mouse guia, E desce) | R finamentos (dimensao + foice) | Esc: menu"
    or "Clique: mover/atacar | A: ataca o mais perto do mouse | Minimapa: clique segurado olha, direito anda | Tab: placar | B: recall | P: loja | Q ossos | W lamento | E queixada | R chuva (3 goticas) | Esc: menu", 12, 8)
end

local function feedIcon(k, x, y, sz)     -- icone de quem matou/morreu: retrato do heroi, ou tropa/torre
  local c = TC[k.team or 1]
  if k.port then
    lg.setColor(1, 1, 1, 1); lg.draw(k.port, x, y, 0, sz / k.port:getWidth(), sz / k.port:getHeight())
  elseif k.kind == "minion" then
    local im = I(k.ranged and "p61" or "p7"); local sc = sz / max(im:getWidth(), im:getHeight())
    lg.setColor(1, 1, 1, 1); lg.draw(im, x + sz / 2, y + sz, 0, sc, sc, im:getWidth() / 2, im:getHeight())
  elseif k.kind == "tower" then
    lg.setColor(0.42, 0.34, 0.55, 1); lg.rectangle("fill", x + sz * 0.3, y + sz * 0.25, sz * 0.4, sz * 0.7)
    lg.setColor(c[1], c[2], c[3], 1); lg.circle("fill", x + sz / 2, y + sz * 0.2, sz * 0.18)
  else
    lg.setColor(0.8, 0.8, 0.85, 1); lg.setFont(FT.m); lg.printf("?", x, y + sz * 0.1, sz, "center")
  end
  lg.setColor(c[1], c[2], c[3], 1); lg.setLineWidth(2); lg.rectangle("line", x, y, sz, sz, 3, 3)
end
local function drawFeed()
  local w, rh, sz = 262, 42, 32
  for i, f in ipairs(G.feed) do
    local al = min(1, f.t / 0.2, (f.life - f.t) / 0.6)
    local x, y = SW - w - 12, 12 + (i - 1) * (rh + 4) + (1 - min(1, f.t / 0.2)) * -10
    local allyDied = (f.victim.team == 1)
    if allyDied then lg.setColor(0.38, 0.05, 0.1, 0.82 * al) else lg.setColor(0.05, 0.28, 0.14, 0.82 * al) end
    lg.rectangle("fill", x, y, w, rh, 6, 6)
    local c = allyDied and {1, 0.4, 0.45} or {0.45, 1, 0.6}
    lg.setColor(c[1], c[2], c[3], 0.9 * al); lg.setLineWidth(2); lg.rectangle("line", x, y, w, rh, 6, 6)
    local ix, iy = x + 8, y + (rh - sz) / 2
    lg.push("all")
    if f.killer then
      love.graphics.setColor(1, 1, 1, al); feedIcon(f.killer, ix, iy, sz)
    end
    -- seta de quem matou -> quem morreu
    local ax = ix + sz + 6
    lg.setColor(1, 1, 1, 0.9 * al); lg.setLineWidth(3)
    lg.line(ax, y + rh / 2, ax + 16, y + rh / 2)
    lg.polygon("fill", ax + 22, y + rh / 2, ax + 14, y + rh / 2 - 6, ax + 14, y + rh / 2 + 6)
    local vx = ax + 30
    feedIcon(f.victim, vx, iy, sz)
    lg.setColor(1, 0.15, 0.2, 0.9 * al); lg.setLineWidth(3)      -- X vermelho em cima de quem morreu
    lg.line(vx + 4, iy + 4, vx + sz - 4, iy + sz - 4); lg.line(vx + sz - 4, iy + 4, vx + 4, iy + sz - 4)
    lg.pop()
    lg.setFont(FT.s)
    local kn = f.killer and (f.killer.name or (f.killer.kind == "tower" and "Torre" or (f.killer.kind == "minion" and "Tropa" or "?"))) or "?"
    local tx = vx + sz + 10
    lg.setColor(1, 1, 1, al); lg.printf(kn, tx, y + 4, x + w - tx - 6, "left")
    lg.setColor(1, 0.8, 0.8, 0.85 * al); lg.printf(f.victim.name, tx, y + 22, x + w - tx - 6, "left")
  end
end
local function drawScore()      -- segure Tab: K/D/A de todos os herois (aliados e inimigos)
  if not love.keyboard.isDown("tab") then return end
  local hs = {}
  for _, e in ipairs(G.ents) do if e.kind == "hero" then hs[#hs + 1] = e end end
  table.sort(hs, function(a, b) if a.team ~= b.team then return a.team < b.team end return a.id < b.id end)
  local w = 560; local ph = 40 + 22 + 2 * 24 + #hs * 24 + 14
  local x, y = (SW - w) / 2, SH * 0.16
  lg.setColor(0.05, 0.02, 0.1, 0.92); lg.rectangle("fill", x, y, w, ph, 10, 10)
  lg.setColor(0.8, 0.5, 1, 1); lg.setLineWidth(2); lg.rectangle("line", x, y, w, ph, 10, 10)
  lg.setFont(FT.m); lg.setColor(1, 1, 1, 1); lg.printf("PLACAR", x, y + 8, w, "center")
  local cn, ck, cd, ca, cc = x + 16, x + 330, x + 385, x + 440, x + 495
  local cy = y + 40
  lg.setFont(FT.s); lg.setColor(0.75, 0.7, 0.85, 1)
  lg.printf("K", ck - 20, cy, 40, "center"); lg.printf("D", cd - 20, cy, 40, "center")
  lg.printf("A", ca - 20, cy, 40, "center"); lg.printf("CS", cc - 20, cy, 40, "center")
  cy = cy + 22
  for team = 1, 2 do
    local c = TC[team]; lg.setColor(c[1], c[2], c[3], 1)
    local tk = 0; for _, u in ipairs(hs) do if u.team == team then tk = tk + (u.k or 0) end end
    lg.print(team == 1 and "ALIADOS" or "INIMIGOS", cn, cy); lg.printf(tostring(tk), ck - 20, cy, 40, "center")
    cy = cy + 24
    for _, u in ipairs(hs) do
      if u.team == team then
        local nm = (u.name or "?") .. (u == G.hero and " (voce)" or (u.ally and " (IA)" or ""))
        if u.down then nm = nm .. "  - renasce em " .. math.ceil(u.respawn or 0) .. "s" end
        lg.setColor(1, 1, 1, u.down and 0.5 or 1)
        lg.print(nm, cn + 8, cy)
        lg.printf(tostring(u.k or 0), ck - 20, cy, 40, "center"); lg.printf(tostring(u.d or 0), cd - 20, cy, 40, "center")
        lg.printf(tostring(u.a or 0), ca - 20, cy, 40, "center"); lg.printf(tostring(u.cs or 0), cc - 20, cy, 40, "center")
        cy = cy + 24
      end
    end
  end
end

-- fog of war com blur: a mascara e desenhada em meia resolucao, desfocada (gaussiana separavel) e aplicada por cima
local FOG = {w = 0, h = 0, OUT = 0.58, MID = 0.30, SP = 1.8}
local function fogInit()
  local fw, fh = max(2, floor(SW * 0.5)), max(2, floor(SH * 0.5))
  if FOG.cA and FOG.w == fw and FOG.h == fh then return end
  FOG.w, FOG.h = fw, fh
  FOG.cA, FOG.cB = lg.newCanvas(fw, fh), lg.newCanvas(fw, fh)
  FOG.cA:setFilter("linear", "linear"); FOG.cB:setFilter("linear", "linear")
  if not FOG.blur then
    FOG.blur = lg.newShader([[
      extern vec2 dir;
      vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
        vec4 s = Texel(tex, uv) * 0.2270270270;
        s += Texel(tex, uv + dir * 1.3846153846) * 0.3162162162;
        s += Texel(tex, uv - dir * 1.3846153846) * 0.3162162162;
        s += Texel(tex, uv + dir * 3.2307692308) * 0.0702702703;
        s += Texel(tex, uv - dir * 3.2307692308) * 0.0702702703;
        return vec4(s.rgb, 1.0);
      }]])
    FOG.comp = lg.newShader([[
      vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
        float m = Texel(tex, uv).r;
        return vec4(0.02, 0.0, 0.07, m);
      }]])
  end
end
local function drawFog(vis)
  fogInit()
  local fw, fh = FOG.w, FOG.h
  lg.setCanvas(FOG.cA)
  lg.clear(FOG.OUT, FOG.OUT, FOG.OUT, 1)
  lg.push(); lg.origin(); lg.scale(fw / SW, fh / SH)
  for pass = 1, 2 do                 -- 1: borda (area externa da visao) | 2: miolo totalmente visivel
    local v = pass == 1 and FOG.MID or 0
    lg.setColor(v, v, v, 1)
    for _, sv in ipairs(vis) do
      local ray = (pass == 1) and sv.outer or sv.inner
      local N = sv.N
      local cx, cy = proj(sv.x, sv.y, 0)
      local px, py
      for i = 1, N + 1 do
        local k = (i - 1) % N + 1
        local a = (k - 1) / N * 2 * math.pi
        local qx, qy = proj(sv.x + math.cos(a) * ray[k], sv.y + math.sin(a) * ray[k], 0)
        if i > 1 then lg.polygon("fill", cx, cy, px, py, qx, qy) end
        px, py = qx, qy
      end
    end
  end
  lg.pop()
  lg.setShader(FOG.blur); lg.setColor(1, 1, 1, 1)
  for _ = 1, 2 do
    FOG.blur:send("dir", {FOG.SP / fw, 0}); lg.setCanvas(FOG.cB); lg.draw(FOG.cA)
    FOG.blur:send("dir", {0, FOG.SP / fh}); lg.setCanvas(FOG.cA); lg.draw(FOG.cB)
  end
  lg.setCanvas()
  lg.setShader(FOG.comp); lg.setColor(1, 1, 1, 1)
  lg.draw(FOG.cA, 0, 0, 0, SW / fw, SH / fh)
  lg.setShader()
end

function love.draw()
  lg.clear(0.03, 0.02, 0.07)
  if not started then LUM.drawMenu(); return end
  local hr = (G.hero.realm and G.realm) and true or false     -- heroi dentro da dimensao: desenha so a arena
  local T = love.math.newTransform()
  local ox, oy = proj(0, 0)
  T:setMatrix("row", KX * Z * KW, -KX * Z * KW, 0, ox, KY * Z * KW, KY * Z * KW, 0, oy, 0, 0, 1, 0, 0, 0, 0, 1)
  if hr then   -- vazio da dimensao no lugar do mapa
    lg.setColor(0.02, 0.0, 0.06, 1); lg.rectangle("fill", 0, 0, SW, SH)
    local z = G.realm; local pu = 0.5 + 0.5 * sin(G.time * 2)
    lg.setColor(0.55, 0.15, 0.85, 0.10 + 0.05 * pu); isoEll("fill", z.x, z.y, z.r * 1.35)
    lg.setColor(0.16, 0.04, 0.28, 0.95); isoEll("fill", z.x, z.y, z.r)
  else
    lg.push(); lg.applyTransform(T); lg.setColor(1, 1, 1, 1); lg.draw(MAPIM, 0, 0); lg.pop()
  end
  for _, z in ipairs(hr and {} or G.zones) do
    local pu = 0.5 + 0.5 * sin(z.t * 8)
    lg.setColor(0.8, 0.3, 1, 0.12 + 0.06 * pu); isoEll("fill", z.x, z.y, z.r)
    lg.setColor(1, 0.5, 0.9, 0.7); lg.setLineWidth(3); isoEll("line", z.x, z.y, z.r)
  end
  if not hr and G.realm then   -- de fora: uma fenda no chao onde o grupo sumiu
    local z = G.realm; local pu = 0.5 + 0.5 * sin(G.time * 3)
    local open = min(1, z.t / 0.45) * min(1, (z.dur - z.t) / 0.5)
    local rr = z.r - 40
    lg.setColor(0.22, 0.0, 0.42, 0.34 * open); isoEll("fill", z.ax, z.ay, rr)
    lg.setBlendMode("add"); lg.setColor(0.8, 0.3, 1, (0.10 + 0.06 * pu) * open); isoEll("fill", z.ax, z.ay, rr * 0.8)
    lg.setBlendMode("alpha")
    lg.setColor(1, 0.55, 0.95, (0.45 + 0.25 * pu) * open); lg.setLineWidth(3); isoEll("line", z.ax, z.ay, rr)
  end
  for _, z in ipairs(hr and G.lzones or {}) do
    local open = min(1, z.t / 0.45); local fade = min(1, (z.dur - z.t) / 0.5)
    local im = LUM.ult[floor(z.t / 0.14) % 16 + 1]
    local px, py = proj(z.x, z.y, 0)
    local s = (z.r * 2.262 / 384) * Z * (0.55 + 0.45 * open) * 1.04
    lg.setColor(1, 1, 1, 0.96 * min(open, fade)); lg.draw(im, px, py, 0, s, s, 192, 95)
  end
  for _, z in ipairs(G.jz) do
    local open = min(1, z.t / 0.3); local fade = min(1, (z.dur - z.t) / 0.5); local al = min(open, fade)
    local px, py = proj(z.x, z.y, 0)
    if z.kind == "party" then
      local im = JAJ.I("heal" .. (floor(z.t / 0.3) % 3 + 1))
      local s = (z.r * 2.262 / (im:getWidth() * 0.93)) * Z
      lg.setColor(0.8, 0.4, 1, 0.12 * al); isoEll("fill", z.x, z.y, z.r)
      lg.setColor(1, 1, 1, 0.95 * al); lg.draw(im, px, py, 0, s, s, im:getWidth() / 2, im:getHeight() * 0.74)
    else
      local heal = (z.kind == "heal")
      local im = JAJ.I(heal and "waterring" or "cachring")
      local s = (z.r * 2.262 / (im:getWidth() * 0.95)) * Z * (0.97 + 0.03 * sin(z.t * 8))
      if heal then lg.setColor(0.4, 0.8, 1, 0.14 * al) else lg.setColor(1, 0.45, 0.15, 0.16 * al) end
      isoEll("fill", z.x, z.y, z.r)
      lg.setBlendMode("add"); lg.setColor(1, 1, 1, 0.9 * al)
      lg.draw(im, px, py, 0, s, s * 0.56, im:getWidth() / 2, im:getHeight() / 2); lg.setBlendMode("alpha")
    end
  end
  if love.keyboard.isDown("a") and not G.over and not G.hero.down then   -- A segurado: mostra o alcance do ataque
    local h = G.hero
    lg.setColor(1, 0.35, 0.35, 0.10); isoEll("fill", h.x, h.y, h.rng)
    lg.setColor(1, 0.45, 0.45, 0.85); lg.setLineWidth(2); isoEll("line", h.x, h.y, h.rng)
  end
  local list = {}
  for _, e in ipairs(G.ents) do if not e.dead and shown(e) and ((e.realm and true or false) == hr) then list[#list + 1] = e end end
  if not hr and G.realm then
    for _, e in ipairs(G.ents) do
      if e.realm and e.rx and not e.dead and (e.kind == "hero" or e.kind == "minion") then list[#list + 1] = ghostOf(e) end
    end
  end
  table.sort(list, function(a, c)
    local da, dc = a.x + a.y, c.x + c.y
    if da == dc then return a.id < c.id end
    return da < dc
  end)
  T3:setTransformation(SW / 2 - cam.x * Z, SH / 2 - cam.y * Z, 0, Z, Z)
  local j, nl = 1, #list
  for n = 0, NBANDS do
    local lim = (n + 1) * CELL
    while j <= nl and list[j].x + list[j].y < lim do drawEnt(list[j]); j = j + 1 end
    local m = BANDS[n]
    if m and not hr then lg.setColor(1, 1, 1, 1); lg.setShader(OPAQUE); lg.draw(m, T3); lg.setShader() end
  end
  while j <= nl do drawEnt(list[j]); j = j + 1 end
  local hero = G.hero      -- silhueta do heroi quando a mata/pedra esconde ele
  if not hr and not hero.down and behindWall(hero) then
    if G.char == "luminha" then
      local gf, gz = LUM.frame(hero)
      LUM.spr(gf, hero.x, hero.y, gz, LUM.sc[gf] or 1.1, hero.face, {0.85, 0.75, 1}, 0.4)
    elseif G.char == "jaj" then
      local gf, gz = JAJ.frame(hero)
      JAJ.spr(gf, hero.x, hero.y, gz, JAJ.SC, hero.face, {0.85, 0.75, 1}, 0.4)
    else
      local gf, gz = monoFrame(hero)
      spr(gf, hero.x, hero.y, gz, 0.9, hero.face, {0.85, 0.75, 1}, 0.4)
    end
  end
  for _, p in ipairs(G.proj) do
    local px, py = proj(p.x, p.y, p.z); local c = TC[p.team]
    if (p.realm and true or false) ~= hr then
    elseif p.team == 2 and not seen(p.x, p.y) and not p.realm then
    elseif p.orb then
      local im = I("p72")
      lg.setBlendMode("add"); lg.setColor(c[1], c[2], c[3], 0.45); lg.circle("fill", px, py, 12 * Z); lg.setBlendMode("alpha")
      lg.setColor(1, 1, 1, 1); lg.draw(im, px, py, 0, 0.8 * Z, 0.8 * Z, im:getWidth() / 2, im:getHeight() / 2)
    elseif p.slash then
      local ca, sa = cos(p.ang or 0), sin(p.ang or 0); local R = 46 * Z
      local pts = {}
      for k = -6, 6 do
        local th = k / 6 * 1.05
        local lx, ly = R * cos(th) - R * 0.55, R * sin(th) * 1.25
        pts[#pts + 1] = px + lx * ca - ly * sa; pts[#pts + 1] = py + lx * sa + ly * ca
      end
      lg.setBlendMode("add")
      lg.setLineWidth(16 * Z); lg.setColor(1, 0.35, 0.8, 0.22); lg.line(pts)
      lg.setLineWidth(8 * Z); lg.setColor(1, 0.6, 0.9, 0.6); lg.line(pts)
      lg.setLineWidth(3 * Z); lg.setColor(1, 1, 1, 0.95); lg.line(pts)
      lg.setBlendMode("alpha"); lg.setLineWidth(1)
    elseif p.jheart then
      local im = JAJ.I("heart")
      lg.setBlendMode("add"); lg.setColor(0.8, 0.4, 1, 0.45); lg.circle("fill", px, py, 13 * Z); lg.setBlendMode("alpha")
      lg.setColor(1, 1, 1, 1); lg.draw(im, px, py, 0, 0.5 * Z, 0.5 * Z, im:getWidth() / 2, im:getHeight() / 2)
    elseif p.jfone then
      local im = JAJ.I("qpullfx")
      local c1 = (p.jfone == "push") and {0.55, 0.8, 1} or {1, 1, 1}
      lg.setBlendMode("add"); lg.setColor(c1[1], c1[2], c1[3], 0.5); lg.circle("fill", px, py, 14 * Z); lg.setBlendMode("alpha")
      lg.setColor(c1[1], c1[2], c1[3], 1); lg.draw(im, px, py, p.ang or 0, 0.6 * Z, 0.6 * Z, im:getWidth() / 2, im:getHeight() / 2)
    elseif p.yarn then
      local im = LUM.I("yarn")
      lg.setColor(1, 1, 1, 1); lg.draw(im, px, py, p.target and G.time * 12 or (p.trav or 0) * 0.03, (p.target and 0.6 or 0.8) * Z, (p.target and 0.6 or 0.8) * Z, im:getWidth() / 2, im:getHeight() / 2)
    elseif p.bone then
      local im = I(47); local s = (p.big and 0.6 or 0.35) * Z
      lg.setColor(1, 1, 1, 1); lg.draw(im, px, py, p.ang or 0, s, s, im:getWidth() / 2, im:getHeight() / 2)
    else
      lg.setBlendMode("add"); lg.setColor(c[1], c[2], c[3], 0.5); lg.circle("fill", px, py, 11 * Z)
      lg.setColor(1, 1, 1, 0.9); lg.circle("fill", px, py, 4 * Z); lg.setBlendMode("alpha")
    end
  end
  for _, b in ipairs(G.jbot) do
    local k = b.t / b.dur
    local bx, by = b.x0 + (b.x1 - b.x0) * k, b.y0 + (b.y1 - b.y0) * k
    local im = JAJ.I(b.water and "bottle_w" or "bottle_c")
    local px, py = proj(bx, by, 24 + 100 * sin(pi * k))
    lg.setColor(0, 0, 0, 0.25); isoEll("fill", bx, by, 8)
    lg.setColor(1, 1, 1, 1); lg.draw(im, px, py, b.t * 14, 0.6 * Z, 0.6 * Z, im:getWidth() / 2, im:getHeight() / 2)
  end
  for _, f in ipairs(G.fx) do
    if (not hr) and arenaPt(f.x, f.y) then
    elseif f.ring then
      local k = f.t / f.dur; local rc = f.col or {1, 1, 1}; lg.setColor(rc[1], rc[2], rc[3], 1 - k); lg.setLineWidth(2); isoEll("line", f.x, f.y, f.rad * (0.4 + k))
    else
      local k = f.t / f.dur; local fr = f.frames[min(#f.frames, floor(k * #f.frames) + 1)]
      if f.lum or f.jaj then
        local S = f.jaj and JAJ or LUM
        if f.flat then
          local im = S.I(fr); local px, py = proj(f.x, f.y, 0)
          lg.setColor(1, 1, 1, 0.9 * (1 - k * k)); lg.draw(im, px, py, 0, f.scale * Z, f.scale * Z * 0.55, im:getWidth() / 2, im:getHeight() / 2)
        else
          if f.add then lg.setBlendMode("add") end
          S.spr(fr, f.x, f.y, (f.z or 0) + (f.vz or 0) * f.t, f.scale * (1 + (f.grow or 0.25) * k), f.flip or 1, f.col, 1 - k)
          lg.setBlendMode("alpha")
        end
      else
        spr(fr, f.x, f.y, 0, f.scale * (1 + 0.25 * k), 1, f.col, 1 - k)
      end
    end
  end
  for _, f in ipairs(G.fall) do
    if hr or not arenaPt(f.x, f.y) then
    lg.setColor(0, 0, 0, 0.25); isoEll("fill", f.x, f.y, 20 * (1 - f.z / 600))
    local im = I(f.fr); local px, py = proj(f.x, f.y, f.z)
    lg.setColor(1, 1, 1, 1); lg.draw(im, px, py, f.rot, 0.55 * Z, 0.55 * Z, im:getWidth() / 2, im:getHeight() / 2)
    end
  end
  lg.setColor(0.9, 0.5, 1, 0.7); lg.setLineWidth(2)
  for _, p in ipairs(G.parts) do local px, py = proj(p.x, p.y, p.z); lg.line(px, py, px, py - 14 * Z) end
  for _, z in ipairs(hr and G.lzones or {}) do
    local open = min(1, z.t / 0.45); local fade = min(1, (z.dur - z.t) / 0.5)
    local px, py = proj(z.x, z.y, 0)
    lg.stencil(function() lg.ellipse("fill", px, py, z.r * 1.131 * Z * 0.97, z.r * 0.566 * Z * 0.97) end, "replace", 1)
    lg.setStencilTest("notequal", 1)
    lg.setColor(0.07, 0.0, 0.16, 0.66 * min(open, fade)); lg.rectangle("fill", 0, 0, SW, SH)
    lg.setStencilTest()
    lg.setColor(1, 0.55, 0.95, 0.8 * min(open, fade)); lg.setLineWidth(3); isoEll("line", z.x, z.y, z.r * 0.97)
  end
  do   -- fog of war: escurece (com blur) o que nenhuma unidade sua enxerga; visao cortada pelas paredes
    local vis = G.vis
    if vis and #vis > 0 and not hr then drawFog(vis) end
  end
  if G.hero.recall and not G.hero.down then
    local hh = G.hero; local k = hh.recall.t / hh.recall.dur
    lg.setBlendMode("add"); lg.setLineWidth(2)
    for i = 1, 3 do
      lg.setColor(0.7, 0.45, 1, 0.35 + 0.2 * k); isoEll("line", hh.x, hh.y, 22 + 9 * i + 5 * sin(G.time * 6 + i))
    end
    lg.setBlendMode("alpha")
    local px, py = proj(hh.x, hh.y, 138); local w = 60 * Z
    lg.setColor(0, 0, 0, 0.7); lg.rectangle("fill", px - w / 2 - 1, py - 1, w + 2, 6 * Z + 2)
    lg.setColor(0.7, 0.45, 1, 1); lg.rectangle("fill", px - w / 2, py, w * k, 6 * Z)
    lg.setFont(FT.s); lg.setColor(1, 1, 1, 0.9); lg.printf("Recall", px - 60, py - 18 * Z, 120, "center")
  end
  lg.setFont(FT.m)
  for _, f in ipairs(G.floats) do
    if hr or not arenaPt(f.x, f.y) then
      local px, py = proj(f.x, f.y, 70 + f.t * 40)
      lg.setColor(f.col[1], f.col[2], f.col[3], min(1, (f.life - f.t) * 2)); lg.printf(f.txt, px - 100, py, 200, "center")
    end
  end
  if G.flashT > 0 then lg.setColor(1, 0.7, 0.95, G.flashT / 0.35 * 0.45); lg.rectangle("fill", 0, 0, SW, SH) end
  drawHUD()
  drawFeed()
  drawScore()
  if G.shop then
    local x, y, w, hh = shopRect()
    lg.setColor(0.06, 0.03, 0.12, 0.96); lg.rectangle("fill", x, y, w, hh, 10, 10)
    lg.setColor(0.8, 0.5, 1, 1); lg.setLineWidth(2); lg.rectangle("line", x, y, w, hh, 10, 10)
    lg.setFont(FT.m); lg.setColor(1, 0.85, 0.3, 1); lg.printf("LOJA  -  gold: " .. floor(G.gold), x, y + 10, w, "center")
    for i, it in ipairs(SHOP) do
      local rx, ry, rw, rh = shopBuyRect(i); local ok = G.gold >= it.cost
      lg.setColor(0.14, 0.08, 0.24, 0.9); lg.rectangle("fill", rx, ry, rw, rh, 6, 6)
      lg.setFont(FT.m); lg.setColor(1, 1, 1, ok and 1 or 0.45); lg.print(i .. "  " .. it.name, rx + 8, ry + 2)
      lg.setFont(FT.s); lg.setColor(0.85, 0.75, 0.95, ok and 0.9 or 0.45); lg.print(it.desc, rx + 28, ry + 24)
      lg.setFont(FT.m); lg.setColor(1, 0.85, 0.3, ok and 1 or 0.45); lg.printf(it.cost .. "g", rx, ry + 2, rw - 8, "right")
    end
    lg.setFont(FT.m); lg.setColor(1, 1, 1, 0.9); lg.print("INVENTARIO  " .. #G.inv .. "/" .. INV_MAX, x + 390, y + 44)
    for slot = 1, INV_MAX do
      local rx, ry, rw, rh = shopSlotRect(slot); local i = G.inv[slot]
      lg.setColor(0.14, 0.08, 0.24, 0.9); lg.rectangle("fill", rx, ry, rw, rh, 6, 6)
      lg.setColor(0.5, 0.3, 0.8, 0.8); lg.setLineWidth(1); lg.rectangle("line", rx, ry, rw, rh, 6, 6)
      if i then
        local it = SHOP[i]
        lg.setColor(it.col[1], it.col[2], it.col[3], 1); lg.rectangle("fill", rx + 6, ry + 8, 36, 36, 6, 6)
        lg.setFont(FT.m); lg.setColor(0, 0, 0, 1); lg.printf(it.tag, rx + 6, ry + 14, 36, "center")
        lg.setFont(FT.s); lg.setColor(1, 1, 1, 1); lg.print(it.name, rx + 46, ry + 8)
        lg.setColor(1, 0.85, 0.3, 1); lg.print("vender " .. floor(it.cost * SELL_RATE) .. "g", rx + 46, ry + 28)
      else
        lg.setFont(FT.s); lg.setColor(1, 1, 1, 0.25); lg.printf("vazio", rx, ry + 24, rw, "center")
      end
    end
    lg.setFont(FT.s); lg.setColor(1, 1, 1, 0.65)
    lg.printf(nearBase() and "Compra: clique ou 1-4  |  Venda: clique no slot ou Shift+1-6 (60%)  |  P fecha"
      or "Volte para perto do seu nucleo para comprar/vender  |  P fecha", x, y + hh - 22, w, "center")
  end
  if G.over then
    lg.setColor(0, 0, 0, 0.65); lg.rectangle("fill", 0, 0, SW, SH)
    lg.setColor(1, 1, 1, 1); lg.setFont(FT.l)
    do
      lg.setColor(G.over == "win" and 0.8 or 1, G.over == "win" and 0.6 or 0.4, 1, 1)
      lg.printf(G.over == "win" and "VITORIA!" or "DERROTA", 0, SH / 2 - 60, SW, "center")
      lg.setFont(FT.m); lg.setColor(1, 1, 1, 1); lg.printf("Enter para voltar ao menu", 0, SH / 2 + 10, SW, "center")
    end
  end
end
/ /   t e s t e   p r o t e c a o  
 