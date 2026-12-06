local fs = require("filesystem")
local serialization = require("serialization")

local Config = {}
local path = "/home/LeNoobInconnu/config/settings.cfg"

local defaults = {
  version = "1.12",
  wallpaper = 0x8CCBFA,
  accent = 0x0078D7,
  username = "Administrateur",
  password = "admin",
  timezoneOffset = 0,
  storeRepository = "LeNoobInconnu/LeNoobInconnuOS",
  desktopIcons = {}
}

local values = {}

local function copyDefaults()
  values = {}
  for key, value in pairs(defaults) do values[key] = value end
end

function Config.load()
  copyDefaults()
  if fs.exists(path) then
    local file, err = io.open(path, "r")
    if not file then return nil, err end
    local raw = file:read("*a")
    file:close()
    local ok, loaded = pcall(serialization.unserialize, raw)
    if not ok or type(loaded) ~= "table" then
      return nil, "Le fichier de configuration est illisible : " .. path
    end
    for key, value in pairs(loaded) do
      if defaults[key] ~= nil then values[key] = value end
    end
  end
  return true
end

function Config.save()
  fs.makeDirectory(fs.path(path))
  local file, err = io.open(path, "w")
  if not file then return nil, err end
  file:write(serialization.serialize(values))
  file:close()
  return true
end

function Config.get(key)
  if key then return values[key] end
  return values
end

function Config.set(key, value)
  if defaults[key] == nil then return nil, "Paramètre inconnu : " .. tostring(key) end
  values[key] = value
  return Config.save()
end

Config.load()
return Config
