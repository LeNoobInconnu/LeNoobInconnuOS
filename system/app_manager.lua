local filesystem = require("filesystem")
local shell = require("shell")

local ROOT = "/home/LeNoobInconnuOS"
local RAW_BASE = "https://raw.githubusercontent.com/LeNoobInconnu/LeNoobInconnuOS/main"
local AppManager = {}
AppManager.__index = AppManager

local function ensureDirectory(path)
  if filesystem.exists(path) then
    if not filesystem.isDirectory(path) then error("Le chemin existe mais n'est pas un dossier : " .. path) end
    return
  end
  local ok, err = filesystem.makeDirectory(path)
  if not ok then error("Impossible de créer " .. path .. " : " .. tostring(err)) end
end

local function validId(id)
  return type(id) == "string" and id:match("^[a-z0-9_-]+$") ~= nil and id ~= "store"
end

local function validateApp(app, expectedId)
  if type(app) ~= "table" then return nil, "le fichier ne retourne pas une application" end
  if not validId(app.id) then return nil, "identifiant d'application invalide" end
  if expectedId and app.id ~= expectedId then return nil, "l'identifiant ne correspond pas au nom du fichier" end
  if type(app.name) ~= "string" or type(app.version) ~= "string"
    or type(app.description) ~= "string" then
    return nil, "métadonnées d'application manquantes"
  end
  if type(app.draw) ~= "function" or type(app.onTouch) ~= "function" then
    return nil, "l'application doit fournir draw et onTouch"
  end
  return app
end

local function loadApp(path, expectedId)
  local chunk, syntaxError = loadfile(path)
  if not chunk then return nil, syntaxError end
  local ok, app = pcall(chunk)
  if not ok then return nil, app end
  return validateApp(app, expectedId)
end

local function validateCatalog(value)
  if type(value) ~= "table" then return nil, "le catalogue n'est pas une table" end
  local catalog, seen = {}, {}
  for index, entry in ipairs(value) do
    if type(entry) ~= "table" or not validId(entry.id) then
      return nil, "entrée invalide à la ligne " .. index
    end
    if seen[entry.id] then return nil, "identifiant en double : " .. entry.id end
    if type(entry.name) ~= "string" or type(entry.version) ~= "string"
      or type(entry.description) ~= "string" then
      return nil, "métadonnées manquantes pour " .. entry.id
    end
    seen[entry.id] = true
    catalog[#catalog + 1] = {
      id = entry.id,
      name = entry.name,
      version = entry.version,
      description = entry.description
    }
  end
  return catalog
end

function AppManager.new()
  local directory = ROOT .. "/apps"
  ensureDirectory(directory)
  return setmetatable({
    directory = directory,
    catalog = {},
    installed = {},
    installedErrors = {}
  }, AppManager)
end

function AppManager:refreshCatalog()
  local temporary = ROOT .. "/.app-catalog-download.lua"
  local cache = ROOT .. "/.app-catalog.lua"
  if filesystem.exists(temporary) then
    local removed, removeError = filesystem.remove(temporary)
    if not removed then return nil, "nettoyage du catalogue temporaire impossible : " .. tostring(removeError) end
  end

  local commandOk, downloaded, downloadError = pcall(shell.execute,
    'wget -f "' .. RAW_BASE .. '/apps/catalog.lua" "' .. temporary .. '"')
  local networkError
  if commandOk and downloaded then
    local catalog, catalogError = nil, nil
    local chunk, syntaxError = loadfile(temporary)
    if chunk then
      local runOk, contents = pcall(chunk)
      if runOk then
        catalog, catalogError = validateCatalog(contents)
      else
        catalogError = tostring(contents)
      end
    else
      catalogError = tostring(syntaxError)
    end
    if catalog then
      if filesystem.exists(cache) then
        local removed, removeError = filesystem.remove(cache)
        if not removed then return nil, "impossible de remplacer le catalogue en cache : " .. tostring(removeError) end
      end
      local saved, saveError = filesystem.rename(temporary, cache)
      if not saved then return nil, "impossible d'enregistrer le catalogue : " .. tostring(saveError) end
      self.catalog = catalog
      return catalog
    end
    networkError = "catalogue GitHub invalide : " .. tostring(catalogError)
  else
    local reason = commandOk and downloadError or downloaded
    networkError = "téléchargement du catalogue impossible : " .. tostring(reason or "wget a échoué")
  end

  if filesystem.exists(temporary) then
    local removed, removeError = filesystem.remove(temporary)
    if not removed then return nil, networkError .. " ; nettoyage impossible : " .. tostring(removeError) end
  end
  if filesystem.exists(cache) then
    local cached, cacheError
    local chunk, syntaxError = loadfile(cache)
    if chunk then
      local runOk, contents = pcall(chunk)
      if runOk then cached, cacheError = validateCatalog(contents) else cacheError = tostring(contents) end
    else
      cacheError = tostring(syntaxError)
    end
    if cached then
      self.catalog = cached
      return cached, networkError
    end
    return nil, networkError .. " ; cache invalide : " .. tostring(cacheError)
  end
  return nil, networkError
end

function AppManager:refreshInstalled()
  local iterator, listError = filesystem.list(self.directory)
  if not iterator then return nil, tostring(listError or "impossible de lire le dossier apps") end
  local installed, errors = {}, {}
  for entry in iterator do
    local filename = entry:gsub("/$", "")
    local id = filename:match("^([a-z0-9_-]+)%.lua$")
    if id and id ~= "catalog" then
      local app, loadError = loadApp(self.directory .. "/" .. filename, id)
      if app then
        installed[id] = app
      else
        errors[#errors + 1] = filename .. " : " .. tostring(loadError)
      end
    end
  end
  self.installed, self.installedErrors = installed, errors
  return installed, errors
end

function AppManager:install(entry)
  if type(entry) ~= "table" then return nil, "entrée de catalogue invalide" end
  local valid, entryError = validateCatalog({entry})
  if not valid then return nil, entryError end
  entry = valid[1]

  local path = self.directory .. "/" .. entry.id .. ".lua"
  local temporary = self.directory .. "/." .. entry.id .. ".download.lua"
  local backup = self.directory .. "/." .. entry.id .. ".backup.lua"
  if filesystem.exists(temporary) then
    local removed, removeError = filesystem.remove(temporary)
    if not removed then return nil, "nettoyage du téléchargement impossible : " .. tostring(removeError) end
  end

  local commandOk, downloaded, downloadError = pcall(shell.execute,
    'wget -f "' .. RAW_BASE .. '/apps/' .. entry.id .. '.lua" "' .. temporary .. '"')
  if not commandOk or not downloaded then
    local reason = commandOk and downloadError or downloaded
    local message = "téléchargement impossible : " .. tostring(reason or "wget a échoué")
    if filesystem.exists(temporary) then
      local removed, removeError = filesystem.remove(temporary)
      if not removed then message = message .. " ; nettoyage impossible : " .. tostring(removeError) end
    end
    return nil, message
  end

  local app, loadError = loadApp(temporary, entry.id)
  if not app then
    local removed, removeError = filesystem.remove(temporary)
    local message = "application invalide : " .. tostring(loadError)
    if not removed then message = message .. " ; nettoyage impossible : " .. tostring(removeError) end
    return nil, message
  end
  if app.version ~= entry.version then
    local removed, removeError = filesystem.remove(temporary)
    local message = "la version du fichier ne correspond pas au catalogue"
    if not removed then message = message .. " ; nettoyage impossible : " .. tostring(removeError) end
    return nil, message
  end

  if filesystem.exists(backup) then
    local removed, removeError = filesystem.remove(backup)
    if not removed then return nil, "nettoyage de la sauvegarde impossible : " .. tostring(removeError) end
  end
  local hadPrevious = filesystem.exists(path)
  if hadPrevious then
    local saved, saveError = filesystem.rename(path, backup)
    if not saved then return nil, "sauvegarde de l'application impossible : " .. tostring(saveError) end
  end

  local installed, installError = filesystem.rename(temporary, path)
  if not installed then
    local restoreError
    if hadPrevious then
      local restored
      restored, restoreError = filesystem.rename(backup, path)
      if not restored then installError = tostring(installError) .. " ; restauration impossible : " .. tostring(restoreError) end
    end
    return nil, "installation impossible : " .. tostring(installError)
  end
  if hadPrevious then
    local removed, removeError = filesystem.remove(backup)
    if not removed then return app, "application installée, mais sauvegarde à supprimer : " .. tostring(removeError) end
  end
  return app
end

return AppManager
