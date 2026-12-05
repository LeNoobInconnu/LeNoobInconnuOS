local component = require("component")
local computer = require("computer")
local gpu = component.gpu

local GUI = {}
GUI.__index = GUI
GUI.name = "lniGUI"

function GUI.new()
  local width, height = gpu.getResolution()
  return setmetatable({
    gpu = gpu,
    width = width,
    height = height,
    menu = nil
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
  available = math.min(available, self.width - x + 1)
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

function GUI:createMenu(x, y, width, items)
  local height = #items + 2
  self:fill(x, y, width, height, 0x242424)
  for index, item in ipairs(items) do
    self:createButton(x + 1, y + index, width - 2, item.label, false)
  end
  return { x = x, y = y, width = width, height = height, items = items }
end

function GUI:drawDesktop(config)
  self:refreshResolution()
  self:fill(1, 1, self.width, self.height, config.wallpaper or 0x0078D7)
  self:text(2, 2, "LeNoobInconnu OS 10", 0xFFFFFF)
end

function GUI:createDesktop(config)
  return self:drawDesktop(config)
end

function GUI:drawTaskbar(config)
  local y = self.height
  self:fill(1, y, self.width, 1, 0x202020)
  self:createButton(1, y, 11, "Demarrer", self.menu ~= nil)

  local status = os.date("%H:%M", os.time() + (config.timezoneOffset or 0) * 3600)
    .. " " .. os.date("%d/%m", os.time() + (config.timezoneOffset or 0) * 3600)
  if computer.maxEnergy and computer.maxEnergy() > 0 then
    status = status .. " " .. math.floor(computer.energy() / computer.maxEnergy() * 100) .. "%"
  end
  status = status .. (component.isAvailable("modem") and " N" or " -")
  local statusWidth = math.min(#status, math.max(0, self.width - 12))
  self:text(self.width - statusWidth + 1, y, status, 0xFFFFFF, 0x202020, statusWidth)
end

function GUI:createTaskbar(config)
  return self:drawTaskbar(config)
end

function GUI:draw(config)
  self:drawDesktop(config)
  self:drawTaskbar(config)
  if self.menu then
    self:createMenu(1, math.max(1, self.height - #self.menu.items - 2), 24, self.menu.items)
  end
end

return GUI
