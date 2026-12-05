local component = require("component")
local computer = require("computer")
local gpu = component.gpu

local GUI = {}
GUI.__index = GUI
GUI.name = "lniGUI"

local function clamp(value, low, high)
  return math.max(low, math.min(high, value))
end

function GUI.new()
  local width, height = gpu.getResolution()
  return setmetatable({
    gpu = gpu,
    width = width,
    height = height,
    windows = {},
    active = nil,
    menu = nil,
    dialog = nil
  }, GUI)
end

function GUI:refreshResolution()
  self.width, self.height = gpu.getResolution()
end

function GUI:fill(x, y, width, height, background, character)
  x, y = math.floor(x), math.floor(y)
  local left = math.max(1, x)
  local top = math.max(1, y)
  local right = math.min(self.width, x + width - 1)
  local bottom = math.min(self.height, y + height - 1)
  if right < left or bottom < top then return end
  gpu.setBackground(background or 0x000000)
  gpu.fill(left, top, right - left + 1, bottom - top + 1, character or " ")
end

function GUI:text(x, y, value, foreground, background, maxWidth)
  if y < 1 or y > self.height or x > self.width then return end
  value = tostring(value or "")
  local available = maxWidth or (self.width - x + 1)
  if x < 1 then
    value = value:sub(2 - x)
    available = available + x - 1
    x = 1
  end
  if available <= 0 then return end
  value = value:sub(1, available)
  gpu.setForeground(foreground or 0xFFFFFF)
  if background then gpu.setBackground(background) end
  gpu.set(x, y, value)
end

function GUI:createButton(x, y, width, label, selected)
  local bg = selected and 0x0078D7 or 0x3A3A3A
  self:fill(x, y, width, 1, bg)
  self:text(x + 1, y, label, 0xFFFFFF, bg, width - 2)
end

function GUI:createMenu(x, y, width, items, selected)
  local height = #items + 2
  self:fill(x, y, width, height, 0x242424)
  self:text(x, y, string.rep("-", width), 0xAAAAAA, 0x242424, width)
  for index, item in ipairs(items) do
    self:createButton(x + 1, y + index, width - 2, item.label, index == selected)
  end
  self:text(x, y + height - 1, string.rep("-", width), 0xAAAAAA, 0x242424, width)
  return { x = x, y = y, width = width, height = height, items = items }
end

function GUI:createDialog(message, buttons)
  self.dialog = { message = message, buttons = buttons }
end

function GUI:drawDialog()
  if not self.dialog then return end
  local message, buttons = self.dialog.message, self.dialog.buttons
  local width = math.min(math.max(24, #message + 4), self.width - 2)
  local height = #buttons + 4
  local x = math.floor((self.width - width) / 2) + 1
  local y = math.floor((self.height - height) / 2) + 1
  self:fill(x, y, width, height, 0x252526)
  self:text(x + 2, y + 1, message, 0xFFFFFF, 0x252526, width - 4)
  for i, label in ipairs(buttons) do
    self:text(x + 2, y + i + 2, "[" .. label .. "]", 0x4FC1FF, 0x252526, width - 4)
  end
end

function GUI:createWindow(title, x, y, width, height, app, state)
  width = clamp(width, 16, self.width)
  height = clamp(height, 5, self.height - 1)
  x = clamp(x, 1, self.width - width + 1)
  y = clamp(y, 1, self.height - height)
  local window = {
    title = title, x = x, y = y, width = width, height = height,
    app = app, state = state or {}, minimized = false, maximized = false
  }
  table.insert(self.windows, window)
  self.active = window
  return window
end

function GUI:bringToFront(window)
  for index, item in ipairs(self.windows) do
    if item == window then
      table.remove(self.windows, index)
      table.insert(self.windows, window)
      self.active = window
      return
    end
  end
end

function GUI:focusVisible()
  self.active = nil
  for index = #self.windows, 1, -1 do
    if not self.windows[index].minimized then
      self.active = self.windows[index]
      return
    end
  end
end

function GUI:closeWindow(window)
  for index, item in ipairs(self.windows) do
    if item == window then
      table.remove(self.windows, index)
      break
    end
  end
  self:focusVisible()
end

function GUI:drawDesktop(config)
  self:refreshResolution()
  self:fill(1, 1, self.width, self.height, config.wallpaper or 0x0078D7)
  self:text(2, 2, "Ce PC", 0xFFFFFF)
  self:text(2, 4, "Documents", 0xFFFFFF)
  self:text(2, 6, "Telechargements", 0xFFFFFF)
  self:text(2, 8, "Corbeille", 0xFFFFFF)
  self:text(2, 10, "Reseau", 0xFFFFFF)
end

function GUI:createDesktop(config)
  return self:drawDesktop(config)
end

function GUI:drawTaskbar(config)
  local y = self.height
  self:fill(1, y, self.width, 1, 0x202020)
  self:createButton(1, y, 11, "Demarrer", self.menu ~= nil)
  self:text(13, y, "Rechercher", 0xBBBBBB, 0x303030, math.min(16, self.width - 24))
  local pinned = { "explorer", "terminal", "notepad", "calculator" }
  for index, name in ipairs(pinned) do
    self:createButton(27 + (index - 1) * 3, y, 2, name:sub(1, 1), false)
  end

  function GUI:createTaskbar(config)
    return self:drawTaskbar(config)
  end
  local tabX = 40
  for _, window in ipairs(self.windows) do
    local label = "[" .. window.title .. "]"
    if tabX + #label < self.width - 13 then
      self:createButton(tabX, y, #label, label, window == self.active and not window.minimized)
      tabX = tabX + #label + 1
    end
  end
  local status = os.date("%H:%M", os.time() + (config.timezoneOffset or 0) * 3600)
  local date = os.date("%d/%m", os.time() + (config.timezoneOffset or 0) * 3600)
  local power = ""
  if computer.maxEnergy and computer.maxEnergy() > 0 then
    power = " " .. math.floor(computer.energy() / computer.maxEnergy() * 100) .. "%"
  end
  local network = component.isAvailable("modem") and " N" or " -"
  local right = network .. power .. " V" .. tostring(config.volume or 0) .. " " .. status .. " " .. date
  self:text(self.width - #right - 1, y, right, 0xFFFFFF, 0x202020)
end

function GUI:drawWindow(window)
  local x, y, w, h = window.x, window.y, window.width, window.height
  self:fill(x + 1, y + 1, w, h, 0x101010)
  self:fill(x, y, w, h, 0xE1E1E1)
  local titleBg = window == self.active and 0x0078D7 or 0x505050
  self:fill(x, y, w, 1, titleBg)
  self:text(x + 1, y, window.title, 0xFFFFFF, titleBg, math.max(1, w - 12))
  self:text(x + w - 11, y, "[-] [O] [X]", 0xFFFFFF, titleBg, 11)
  self:text(x + w - 1, y + h - 1, "/", 0x404040, 0xE1E1E1)
  if window.app and window.app.draw then window.app.draw(self, window) end
end

function GUI:draw(config)
  self:drawDesktop(config)
  for _, window in ipairs(self.windows) do
    if not window.minimized then self:drawWindow(window) end
  end
  self:drawTaskbar(config)
  if self.menu then
    local labels = {}
    for _, item in ipairs(self.menu.items) do
      table.insert(labels, { label = item.label })
    end
    self:createMenu(1, math.max(1, self.height - #labels - 2), 24, labels, nil)
  end
  self:drawDialog()
end

function GUI:hitWindow(x, y)
  for index = #self.windows, 1, -1 do
    local window = self.windows[index]
    if not window.minimized and x >= window.x and x < window.x + window.width
      and y >= window.y and y < window.y + window.height then
      return window
    end
  end
end

return GUI
