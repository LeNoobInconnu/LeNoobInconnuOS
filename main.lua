local ROOT = "/home/LeNoobInconnuOS"
package.path = ROOT .. "/?.lua;" .. ROOT .. "/?/init.lua;" .. package.path

local component = require("component")
local computer = require("computer")
local event = require("event")
local fs = require("filesystem")
local Config = require("system.config")
local GUI = require("system.gui")

local ok, err = Config.load()
if not ok then error(err) end
local config = Config.get()
local gui = GUI.new()
local username = config.username or "Administrateur"
local passwordInput = ""
local loginError = ""
local loggedIn = false

local menuItems = {
  { label = "Redemarrer", action = "restart" },
  { label = "Arreter", action = "shutdown" },
  { label = "Deconnexion", action = "logout" }
}

local function ensureDirectory(path)
  if fs.exists(path) then
    if not fs.isDirectory(path) then error("Le chemin existe mais n'est pas un dossier : " .. path) end
    return
  end
  local parent = path:match("^(.*)/[^/]+$")
  if parent and parent ~= "" and parent ~= path then ensureDirectory(parent) end
  local ok, err = fs.makeDirectory(path)
  if not ok then error("Impossible de creer " .. path .. ": " .. tostring(err)) end
end

local function centerText(gpu, width, y, text, fg, bg)
  gpu.setBackground(bg)
  gpu.setForeground(fg)
  gpu.set(math.max(1, math.floor((width - #text) / 2)), y, text)
end

local function drawLogin()
  local gpu = component.gpu
  local width, height = gpu.getResolution()
  gpu.setBackground(0x0078D7)
  gpu.fill(1, 1, width, height, " ")
  centerText(gpu, width, math.max(2, math.floor(height / 2) - 5), "LeNoobInconnu OS 10", 0xFFFFFF, 0x0078D7)
  centerText(gpu, width, math.floor(height / 2) - 2, "Utilisateur : " .. username, 0xFFFFFF, 0x0078D7)
  centerText(gpu, width, math.floor(height / 2), "Mot de passe : " .. string.rep("*", #passwordInput), 0xFFFFFF, 0x0078D7)
  centerText(gpu, width, math.floor(height / 2) + 2, "Entree pour ouvrir la session", 0xFFFFFF, 0x0078D7)
  centerText(gpu, width, height, os.date("%H:%M  %d/%m/%Y"), 0xFFFFFF, 0x0078D7)
  if loginError ~= "" then centerText(gpu, width, math.floor(height / 2) + 4, loginError, 0xFFCCCC, 0x0078D7) end
end

local function draw()
  gui:draw(config)
end

local function toggleMenu()
  if gui.menu then
    gui.menu = nil
  else
    gui.menu = { items = menuItems }
  end
end

local function handleMenuItem(index)
  local item = menuItems[index]
  if not item then return end
  gui.menu = nil
  if item.action == "shutdown" then
    computer.shutdown()
  elseif item.action == "restart" then
    computer.shutdown(true)
  elseif item.action == "logout" then
    loggedIn = false
    passwordInput = ""
  end
end

local function runLogin()
  drawLogin()
  local nextClock = computer.uptime() + 1
  while not loggedIn do
    local name, _, char, code = event.pull(0.2)
    if name == "key_down" then
      if char == 13 or code == 28 then
        if passwordInput == tostring(config.password or "") then
          loggedIn, loginError = true, ""
        else
          passwordInput, loginError = "", "Mot de passe incorrect"
        end
      elseif char == 8 or code == 14 then
        passwordInput = passwordInput:sub(1, -2)
        loginError = ""
      elseif char and char >= 32 and char <= 126 and #passwordInput < 32 then
        passwordInput = passwordInput .. string.char(char)
        loginError = ""
      end
      drawLogin()
    elseif computer.uptime() >= nextClock then
      nextClock = computer.uptime() + 1
      drawLogin()
    end
  end
end

local function handleTouch(x, y)
  if gui.menu then
    local menuY = math.max(1, gui.height - #menuItems - 2)
    if x >= 1 and x <= 24 and y > menuY and y <= menuY + #menuItems then
      handleMenuItem(y - menuY)
    else
      gui.menu = nil
    end
    return
  end
  if y == gui.height and x <= 11 then toggleMenu() end
end

local function handleKey(char, code)
  if not gui.menu then return end
  if char == 27 or code == 1 then
    gui.menu = nil
  elseif char and char >= 49 and char <= 51 then
    handleMenuItem(char - 48)
  end
end

local function runDesktop()
  draw()
  local nextRefresh = computer.uptime() + 1
  while loggedIn do
    local name, _, a, b = event.pull(0.15)
    if name == "touch" then
      handleTouch(a, b)
      draw()
    elseif name == "key_down" then
      handleKey(a, b)
      draw()
    elseif name == "screen_resized" then
      gui:refreshResolution()
      draw()
    elseif computer.uptime() >= nextRefresh then
      nextRefresh = computer.uptime() + 1
      draw()
    end
  end
end

ensureDirectory("/home/LeNoobInconnu/config")
while true do
  runLogin()
  runDesktop()
end
