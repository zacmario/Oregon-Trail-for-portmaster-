-- The Oregon Trail (Apple II) for LOVE 11.5 / PortMaster. Runs the ORIGINAL game programs from the player's own disk images.
local U = require("util")
U.clock = love.timer.getTime
local ffi = require("ffi")
local Game = require("game")
local App = require("app")
local bindings = require("bindings")
local controls = require("controls")
local audio = require("audio")
local band = U.band

local function log(...)
  local t = {}
  for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
  print(table.concat(t, " "))
  io.stdout:flush()
end
local fs = {
  read = function(p) if love.filesystem.getInfo(p) then return (love.filesystem.read(p)) end end,
  write = function(p, d) return love.filesystem.write(p, d) end,
}
local GX, GY, W, H = 20, 6, 320, 240
local app, game, fatal
local font_small, font_setup, font_hint, canvas, display_mode
local imgdata, image, ptr
local last_ver = -1
local BX, BM = {}, {}
for x = 0, 279 do BX[x] = math.floor(x / 7); BM[x] = U.lshift(1, x % 7) end
-- violet/green/blue/orange hi-res palette
local CR = { [0] = 0, 255, 255, 20, 20, 255 }
local CG = { [0] = 0, 255, 68, 245, 207, 106 }
local CB = { [0] = 0, 255, 253, 60, 253, 60 }

-- ---------------------------------------------------------------- disks
local function find_disks()
  local Disk = require("disk")
  local found = {}
  local dir = "disks"
  for _, fn in ipairs(love.filesystem.getDirectoryItems(dir)) do
    local p = dir .. "/" .. fn
    local info = love.filesystem.getInfo(p)
    if info and info.type == "file" and info.size == 143360 then
      local data = love.filesystem.read(p)
      local ok, d = pcall(Disk.new, data)
      if ok then
        if d:has("HELLO") and d:has("OREGON TRAIL") then found[1] = found[1] or data
        elseif d:has("FLOAT") or d:has("WIN") then found[2] = found[2] or data end
      end
    end
  end
  return found
end

-- ---------------------------------------------------------------- sound
local sound = { queue = {} }
function sound.prepare(samples, n)
  if n < 1 then return nil end
  local sd = love.sound.newSoundData(n, audio.RATE, 16, 1)
  for i = 1, n do sd:setSample(i - 1, samples[i] / 32768) end
  return sd
end
function sound.play(sd, sustain)
  if sustain then sound.stop() end
  if sound.cur and sound.cur:isPlaying() then sound.queue[#sound.queue + 1] = sd
  else sound.cur = love.audio.newSource(sd); sound.cur:play() end
end
function sound.busy() return (sound.cur ~= nil and sound.cur:isPlaying()) or #sound.queue > 0 end
function sound.stop() if sound.cur then sound.cur:stop() end; sound.cur = nil; sound.queue = {} end
function sound.update()
  if #sound.queue > 0 and not (sound.cur and sound.cur:isPlaying()) then
    sound.cur = love.audio.newSource(table.remove(sound.queue, 1)); sound.cur:play()
  end
end

-- ---------------------------------------------------------------- start up
function love.load()
  love.graphics.setDefaultFilter("nearest", "nearest")
  love.mouse.setVisible(false)
  font_small = love.graphics.newFont(10); font_setup = love.graphics.newFont(11)
  imgdata = love.image.newImageData(280, 192)
  image = love.graphics.newImage(imgdata)
  canvas = love.graphics.newCanvas(280 * 3, 192 * 3)                -- game drawn 3x with nearest, then scaled smoothly to the screen
  canvas:setFilter("linear", "linear")
  local dm = fs.read("display.txt")
  display_mode = (os.getenv("OREGON_DISPLAY") or (dm and dm:match("%a+")) or "fill"):lower()
  local _, wh = love.graphics.getDimensions()
  font_hint = love.graphics.newFont(math.max(10, math.floor(wh * 0.03)))
  local okp, p = pcall(function() return imgdata:getFFIPointer() end)
  if okp and p then ptr = ffi.cast("uint8_t*", p) end
  local d = find_disks()
  if not (d[1] and d[2]) then
    fatal = "Need TWO Oregon Trail Apple II disk images (140 KB .dsk files)\nin the 'disks' folder next to this game.\nRecognised: side 1 " ..
      (d[1] and "yes" or "NO") .. ", side 2 " .. (d[2] and "yes" or "NO") .. "\n\nPress any key to quit."
    log(fatal)
    return
  end
  game = Game.new(d[1], d[2], { fs = fs, audio_backend = sound })
  local sp = tonumber(os.getenv("OREGON_SPEED") or "")
  if not sp then local s = fs.read("speed.txt"); sp = s and tonumber(s:match("%S+")) end
  sp = sp or 1.0
  game.speed = (sp > 0) and sp or 1.0
  game.it.rate = (sp > 0) and (1200.0 * sp) or nil                 -- ~Applesoft speed
  game:load_settings()
  local bind = bindings.Bindings.new(fs, "controls.cfg"); bind:load()
  app = App.new(game, bind, log, false)
  app:start_game("MENU")
  log("LOVE port started; pads:", love.joystick.getJoystickCount())
end

-- ---------------------------------------------------------------- input
local KEYS = { up = "UP", down = "DOWN", left = "LEFT", right = "RIGHT" }
local KEYBTN = { escape = "SELECT", f1 = "START", f2 = "B", f3 = "X", f4 = "Y" }
local KEYNAME = { ["return"] = "RETURN", kpenter = "RETURN", backspace = "BACKSPACE", space = "SPACE", tab = "TAB" }
local CBTN = { a = "A", b = "B", x = "X", y = "Y", start = "START", back = "SELECT", dpup = "UP", dpdown = "DOWN", dpleft = "LEFT", dpright = "RIGHT" }
local JBTN = { [0] = "A", "B", "X", "Y", [6] = "SELECT", [7] = "START" }
local stick, axseen = {}, {}
local function ev(...) if app then app:handle({ ... }) end end
local function dir(nm, on)
  if on and not stick[nm] then stick[nm] = true; ev("down", nm)
  elseif not on and stick[nm] then stick[nm] = false; ev("up", nm) end
end
function love.keypressed(key, sc, isrepeat)
  if fatal then love.event.quit(); return end
  if isrepeat then return end
  ev("raw", "key:" .. key, true)
  if KEYS[key] then ev("down", KEYS[key]) elseif KEYBTN[key] then ev("down", KEYBTN[key]) elseif KEYNAME[key] then ev("key", KEYNAME[key]) end
end
function love.keyreleased(key)
  ev("raw", "key:" .. key, false)
  if KEYS[key] then ev("up", KEYS[key]) elseif KEYBTN[key] then ev("up", KEYBTN[key]) end
end
function love.textinput(t) ev("text", t) end
function love.gamepadpressed(j, b)
  if fatal then love.event.quit(); return end
  ev("raw", "cbtn:" .. b, true); if CBTN[b] then ev("down", CBTN[b]) end
end
function love.gamepadreleased(j, b) ev("raw", "cbtn:" .. b, false); if CBTN[b] then ev("up", CBTN[b]) end end
function love.gamepadaxis(j, axis, v)
  if axis == "leftx" then dir("LEFT", v < -0.49); dir("RIGHT", v > 0.49)
  elseif axis == "lefty" then dir("UP", v < -0.49); dir("DOWN", v > 0.49) end
end
function love.joystickpressed(j, b)
  if fatal then love.event.quit(); return end
  ev("raw", "jbtn:" .. (b - 1), true)
  if not j:isGamepad() and JBTN[b - 1] then ev("down", JBTN[b - 1]) end
end
function love.joystickreleased(j, b)
  ev("raw", "jbtn:" .. (b - 1), false)
  if not j:isGamepad() and JBTN[b - 1] then ev("up", JBTN[b - 1]) end
end
function love.joystickhat(j, hat, d)
  local on = { UP = d:find("u") ~= nil, DOWN = d:find("d") ~= nil, LEFT = d:find("l") ~= nil, RIGHT = d:find("r") ~= nil }
  for nm, v in pairs(on) do
    local k = "hat" .. hat .. nm
    if v ~= (stick[k] or false) then
      stick[k] = v; ev("raw", string.format("hat:%d:%s", hat - 1, nm), v)
      if not j:isGamepad() then dir(nm, v) end
    end
  end
end
function love.joystickaxis(j, axis, v)
  local first = not axseen[axis]; axseen[axis] = true
  for _, sg in ipairs({ { "-", v < -0.49 }, { "+", v > 0.49 } }) do
    local k = "axis" .. axis .. sg[1]
    if sg[2] ~= (stick[k] or false) then
      stick[k] = sg[2]
      if not (first and sg[2]) then ev("raw", string.format("axis:%d:%s", axis - 1, sg[1]), sg[2]) end
    end
  end
  if not j:isGamepad() then
    if axis == 1 or axis == 7 then dir("LEFT", v < -0.49); dir("RIGHT", v > 0.49)
    elseif axis == 2 or axis == 8 then dir("UP", v < -0.49); dir("DOWN", v > 0.49) end
  end
end

-- ---------------------------------------------------------------- frame
function love.update(dt)
  if fatal or not app then return end
  app:update()
  sound.update()
  if app.done then if game then game.quit = true end; love.event.quit() end
end
function love.quit() if game then game.quit = true end end

local function render()
  local t = game.scr.scr
  if ptr then
    for y = 0, 191 do
      local row = y * 280
      for x = 0, 278, 2 do
        local b0, b1 = t[BX[x] * 192 + y], t[BX[x + 1] * 192 + y]
        local e, o = band(b0, BM[x]) ~= 0, band(b1, BM[x + 1]) ~= 0
        local c
        if e and o then c = 1 elseif o then c = (b0 >= 128) and 5 or 3 elseif e then c = (b0 >= 128) and 4 or 2 else c = 0 end
        local r, g, b = CR[c], CG[c], CB[c]
        local i = (row + x) * 4
        ptr[i] = r; ptr[i + 1] = g; ptr[i + 2] = b; ptr[i + 3] = 255
        ptr[i + 4] = r; ptr[i + 5] = g; ptr[i + 6] = b; ptr[i + 7] = 255
      end
    end
  else
    for y = 0, 191 do
      for x = 0, 278, 2 do
        local b0, b1 = t[BX[x] * 192 + y], t[BX[x + 1] * 192 + y]
        local e, o = band(b0, BM[x]) ~= 0, band(b1, BM[x + 1]) ~= 0
        local c
        if e and o then c = 1 elseif o then c = (b0 >= 128) and 5 or 3 elseif e then c = (b0 >= 128) and 4 or 2 else c = 0 end
        local r, g, b = CR[c] / 255, CG[c] / 255, CB[c] / 255
        imgdata:setPixel(x, y, r, g, b, 1); imgdata:setPixel(x + 1, y, r, g, b, 1)
      end
    end
  end
  image:replacePixels(imgdata)
end

function love.draw()
  love.graphics.clear(0, 0, 0)
  local w, h = love.graphics.getDimensions()
  local s = math.min(w / W, h / H)
  love.graphics.push()
  love.graphics.translate(math.floor((w - W * s) / 2), math.floor((h - H * s) / 2))
  love.graphics.scale(s)
  if fatal then
    love.graphics.setFont(font_setup); love.graphics.setColor(1, 1, 1); love.graphics.print(fatal, 8, 8)
  elseif app.setup then
    love.graphics.setFont(font_setup)
    local y = 4
    for _, ln in ipairs(app.setup:lines()) do
      local c = ln[2]; love.graphics.setColor(c[1] / 255, c[2] / 255, c[3] / 255)
      love.graphics.print(ln[1], 8, y); y = y + 13
    end
  else
    love.graphics.pop(); love.graphics.push()
    if game.scr.ver ~= last_ver then
      render(); last_ver = game.scr.ver
      love.graphics.setCanvas(canvas); love.graphics.clear(0, 0, 0); love.graphics.setColor(1, 1, 1)
      love.graphics.draw(image, 0, 0, 0, 3, 3); love.graphics.setCanvas()
    end
    local bar = math.floor(h * 0.075)                                  -- help strip under the game
    local gx, gy, gw, gh = 0, 0, w, h - bar
    if display_mode == "43" then                                       -- true Apple II 4:3 pixel shape
      gw = math.min(w, gh * 4 / 3); gx = (w - gw) / 2
    elseif display_mode == "square" then                               -- square pixels, centred
      local sc = math.min(w / 280, gh / 192); gw, gh = 280 * sc, 192 * sc; gx = (w - gw) / 2
    end                                                                -- "fill" (default): stretch to the whole width
    love.graphics.setColor(1, 1, 1)
    love.graphics.draw(canvas, gx, gy, 0, gw / (280 * 3), gh / (192 * 3))
    local l1, l2 = controls.hint(game)
    love.graphics.setFont(font_hint); love.graphics.setColor(0.8, 0.8, 0.8)
    local fh = font_hint:getHeight()
    love.graphics.print(l1, 8, h - bar + math.floor((bar - 2 * fh) / 3))
    love.graphics.print(l2, 8, h - fh - math.floor((bar - 2 * fh) / 3))
    if app.error then love.graphics.setColor(1, 0.4, 0.4); love.graphics.printf(app.error, 6, 100, w - 12) end
  end
  love.graphics.pop()
end
