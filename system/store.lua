local Store = {
  id = "store",
  name = "LNI Store",
  shortName = "Store",
  symbol = "ST",
  version = "1.0",
  description = "Catalogue d'applications"
}

function Store.createState()
  return {catalog = {}, installed = {}, selected = 1, message = "Chargement du catalogue..."}
end

function Store.onOpen(state, context)
  local catalog, catalogWarning = context.appManager:refreshCatalog()
  local installed, installedErrors = context.refreshInstalled()
  state.catalog = catalog or {}
  state.installed = installed or {}
  state.errors = installedErrors or {}
  state.selected = math.max(1, math.min(state.selected, #state.catalog))
  state.message = catalogWarning or (catalog and (#catalog .. " application(s) disponible(s).")
    or tostring(catalogWarning or "Catalogue indisponible."))
  if not installed then state.message = tostring(installedErrors) end
end

function Store.draw(gui, window, state)
  local x, y, width, height = window.x, window.y, window.width, window.height
  local listWidth = math.max(12, math.floor((width - 4) * 0.48))
  local capacity = math.max(1, height - 8)
  gui:text(x + 2, y + 2, "Applications disponibles", 0x9FE5FF, nil, width - 4)

  if #state.catalog == 0 then
    gui:text(x + 2, y + 4, state.message or "Aucune application.", 0xFFFFFF, nil, width - 4)
  else
    local first = math.max(1, math.min(state.selected, #state.catalog) - capacity + 1)
    for index = first, math.min(#state.catalog, first + capacity - 1) do
      local app = state.catalog[index]
      local marker = state.selected == index and "> " or "  "
      local installed = state.installed[app.id]
      local status = installed and (installed.version == app.version and " [installee]" or " [maj]")
        or " [disponible]"
      gui:text(x + 2, y + 3 + index - first, marker .. app.name .. status,
        state.selected == index and 0x9FE5FF or 0xFFFFFF, nil, listWidth)
    end

    local selected = state.catalog[state.selected]
    if selected then
      local detailX = x + 3 + listWidth
      gui:text(detailX, y + 4, selected.name, 0x9FE5FF, nil, width - listWidth - 5)
      gui:text(detailX, y + 6, "Version : " .. selected.version, 0xFFFFFF, nil, width - listWidth - 5)
      gui:text(detailX, y + 8, selected.description, 0xFFFFFF, nil, width - listWidth - 5)
    end
  end

  local buttonY = y + height - 2
  gui:createButton(x + 2, buttonY, math.min(17, width - 4), "[Rafraichir]", false)
  local selected = state.catalog[state.selected]
  local installed = selected and state.installed[selected.id]
  local action = not selected and "[Indisponible]"
    or (installed and (installed.version == selected.version and "[Ouvrir]" or "[Mettre a jour]")
      or "[Installer]")
  gui:createButton(x + math.max(20, math.floor(width / 2)), buttonY,
    math.max(3, width - math.max(20, math.floor(width / 2)) - 2), action, false)
  if state.message then gui:text(x + 2, y + height - 4, state.message, 0x9FE5FF, nil, width - 4) end
  if state.errors and #state.errors > 0 then
    gui:text(x + 2, y + height - 5, "Appli(s) ignoree(s) : " .. #state.errors, 0xFFFFFF, nil, width - 4)
  end
end

local function refresh(state, context)
  local catalog, catalogError = context.appManager:refreshCatalog()
  local installed, installedErrors = context.refreshInstalled()
  state.catalog = catalog or {}
  state.installed = installed or {}
  state.errors = installedErrors or {}
  state.selected = math.max(1, math.min(state.selected, #state.catalog))
  state.message = catalogError or (catalog and (#catalog .. " application(s) disponible(s).")
    or "Catalogue indisponible : " .. tostring(catalogError))
  if not installed then state.message = "Erreur de lecture des applications : " .. tostring(installedErrors) end
end

function Store.onTouch(window, x, y, context)
  local state = window.state
  local capacity = math.max(1, window.height - 8)
  local first = math.max(1, math.min(state.selected, #state.catalog) - capacity + 1)
  if y >= 3 and y < 3 + math.min(capacity, #state.catalog) then
    state.selected = first + y - 3
    return
  end
  if y ~= window.height - 2 then return end

  if x < math.max(20, math.floor(window.width / 2)) then
    refresh(state, context)
    return
  end

  local entry = state.catalog[state.selected]
  if not entry then return end
  local installed = state.installed[entry.id]
  if installed and installed.version == entry.version then
    context.openApp(entry.id)
    return
  end

  state.message = "Telechargement de " .. entry.name .. "..."
  local app, installError = context.appManager:install(entry)
  if not app then
    state.message = "Echec : " .. tostring(installError)
    return
  end
  local refreshed, errors = context.refreshInstalled()
  if not refreshed then
    state.message = "Installee, mais impossible de charger l'application : " .. tostring(errors)
    return
  end
  state.installed = refreshed
  state.errors = errors or {}
  state.message = entry.name .. " installee. Cliquez sur Ouvrir pour la lancer."
  if installError then state.message = state.message .. " " .. installError end
end

return Store
