local Editor = {
  id = "editor",
  name = "Éditeur",
  shortName = "Éditeur",
  symbol = "DOC",
  version = "2.0",
  description = "Traitement de texte avec mise en forme, navigation, recherche et sauvegarde."
}

local filesystem = require("filesystem")
local unicode = require("unicode")
local computer = require("computer")

local START_DIR = "/home/LeNoobInconnu"
local AUTOSAVE_DELAY = 5 -- secondes

-- Palette
local C = {
  bg       = 0x10273C,
  bgDark   = 0x0A1A28,
  toolbar  = 0x153B5A,
  toolbar2 = 0x204D70,
  accent   = 0x9FE5FF,
  text     = 0xFFFFFF,
  muted    = 0x88AACC,
  selected = 0x1768A9,
  danger   = 0x982D42,
  success  = 0x6CE7A2,
}

local TEXT_COLORS = {
  {name = "Blanc", value = 0xFFFFFF},
  {name = "Noir",  value = 0x000000},
  {name = "Rouge", value = 0xE05555},
  {name = "Vert",  value = 0x6CE7A2},
  {name = "Bleu",  value = 0x5FA8FF},
  {name = "Jaune", value = 0xFFD34E},
  {name = "Violet",value = 0xC77DFF},
  {name = "Cyan",  value = 0x9FE5FF},
}

local TEXT_SIZES = {
  {name = "Petit",  value = 0.75},
  {name = "Normal", value = 1.0},
  {name = "Grand",  value = 1.5},
  {name = "Énorme", value = 2.0},
}

-- ===== Outils fichiers =====
local function parentPath(path)
  if not path or path == "/" then return "/" end
  local parent = path:match("^(.*)/[^/]+$")
  if not parent or parent == "" then return "/" end
  return parent
end

local function joinPath(base, name)
  if base == "/" then return "/" .. name end
  if base:sub(-1) == "/" then return base .. name end
  return base .. "/" .. name
end

local function readFile(path)
  if not path or not filesystem.exists(path) or filesystem.isDirectory(path) then
    return nil, "Fichier introuvable."
  end
  local file, err = io.open(path, "r")
  if not file then return nil, err end
  local text = file:read("*a")
  file:close()
  return text or ""
end

local function writeFile(path, text)
  local parent = parentPath(path)
  if not filesystem.exists(parent) then return nil, "Dossier parent inexistant : " .. parent end
  local file, err = io.open(path, "w")
  if not file then return nil, err end
  local ok, werr = file:write(text)
  file:close()
  if not ok then return nil, werr end
  return true
end

local function listDirectory(path)
  local entries = {}
  local iterator, listError = filesystem.list(path)
  if not iterator then return entries, tostring(listError or "Lecture impossible.") end
  for entry in iterator do
    local name = entry:gsub("/$", "")
    local full = joinPath(path, name)
    local isDir = filesystem.isDirectory(full)
    if isDir then
      entries[#entries + 1] = {name = name, path = full, directory = true}
    elseif name:match("%.txt$") then
      entries[#entries + 1] = {name = name, path = full, directory = false}
    end
  end
  table.sort(entries, function(a, b)
    if a.directory ~= b.directory then return a.directory end
    return a.name:lower() < b.name:lower()
  end)
  return entries
end

-- ===== Formatage balisé =====
-- On stocke le texte formaté avec des balises auto-fermantes ou par paires.
-- Ex: <b>gras</b> <i>italique</i> <u>souligné</u> <c=FF0000>rouge</c>
--     <title1>Titre</title1> <bullet>élément</bullet> <num>1. élément</num>
local function stripTags(text)
  return (text:gsub("<[^>]+>", ""))
end

-- Extrait la 1ère couleur rencontrée pour un rendu grossier
local function findColor(text)
  local hex = text:match("<c=(%x%x%x%x%x%x)>")
  if hex then return tonumber(hex, 16) end
  return nil
end

-- Convertit une ligne balisée en segments {text, style}
local function parseLine(line)
  local segments = {}
  local i = 1
  local style = {bold = false, italic = false, underline = false, color = nil, size = 1}
  while i <= #line do
    local tagStart = line:find("<", i, true)
    if not tagStart then
      segments[#segments + 1] = {text = line:sub(i), style = {table.unpack and table.unpack(style) or
        {bold=style.bold, italic=style.italic, underline=style.underline, color=style.color, size=style.size}}}
      break
    end
    if tagStart > i then
      segments[#segments + 1] = {text = line:sub(i, tagStart - 1),
        style = {bold=style.bold, italic=style.italic, underline=style.underline, color=style.color, size=style.size}}
    end
    local tagEnd = line:find(">", tagStart, true)
    if not tagEnd then
      segments[#segments + 1] = {text = line:sub(tagStart),
        style = {bold=style.bold, italic=style.italic, underline=style.underline, color=style.color, size=style.size}}
      break
    end
    local tag = line:sub(tagStart + 1, tagEnd - 1)
    if tag == "b" then style.bold = true
    elseif tag == "/b" then style.bold = false
    elseif tag == "i" then style.italic = true
    elseif tag == "/i" then style.italic = false
    elseif tag == "u" then style.underline = true
    elseif tag == "/u" then style.underline = false
    elseif tag:match("^c=(%x+)$") then style.color = tonumber(tag:match("^c=(%x+)$"), 16)
    elseif tag == "/c" then style.color = nil
    elseif tag:match("^s=([%d%.]+)$") then style.size = tonumber(tag:match("^s=([%d%.]+)$"))
    elseif tag == "/s" then style.size = 1
    end
    i = tagEnd + 1
  end
  return segments
end

-- ===== Historique undo/redo =====
local function pushHistory(state)
  state.undo[#state.undo + 1] = {text = state.text, cursor = state.cursor}
  if #state.undo > 50 then table.remove(state.undo, 1) end
  state.redo = {}
end

-- ===== Actions de mise en forme =====
local function wrapSelection(state, open, close)
  pushHistory(state)
  local s, e = state.selStart, state.selEnd
  if s == e then
    -- Pas de sélection : insère les balises au curseur
    local before = state.text:sub(1, state.cursor - 1)
    local after = state.text:sub(state.cursor)
    state.text = before .. open .. close .. after
    state.cursor = state.cursor + #open
  else
    local before = state.text:sub(1, s - 1)
    local mid = state.text:sub(s, e - 1)
    local after = state.text:sub(e)
    state.text = before .. open .. mid .. close .. after
    state.cursor = state.cursor + #open
  end
  state.dirty = true
end

local function applyColor(state, color)
  wrapSelection(state, string.format("<c=%06X>", color), "</c>")
end

local function applySize(state, size)
  wrapSelection(state, string.format("<s=%.2f>", size), "</s>")
end

local function insertAtCursor(state, str)
  pushHistory(state)
  local before = state.text:sub(1, state.cursor - 1)
  local after = state.text:sub(state.cursor)
  state.text = before .. str .. after
  state.cursor = state.cursor + #str
  state.dirty = true
end

-- ===== Recherche/Remplacer =====
local function findNext(state)
  if not state.search or state.search == "" then return end
  local start = state.cursor
  if state.lastFound then start = state.lastFound + 1 end
  local s, e = state.text:find(state.search, start, true)
  if not s then
    s, e = state.text:find(state.search, 1, true)
    if not s then state.message = "Aucune occurrence."; return end
  end
  state.lastFound = s
  state.cursor = s
  state.selStart, state.selEnd = s, e + 1
  state.message = "Trouvé à la position " .. s
end

local function replaceOne(state)
  if not state.search or not state.replace then return end
  local s, e = state.text:find(state.search, state.cursor, true)
  if not s then state.message = "Rien à remplacer."; return end
  pushHistory(state)
  state.text = state.text:sub(1, s - 1) .. state.replace .. state.text:sub(e + 1)
  state.cursor = s + #state.replace
  state.dirty = true
  state.message = "Remplacé."
end

local function replaceAll(state)
  if not state.search or not state.replace then return end
  pushHistory(state)
  local count = 0
  local result = state.text:gsub(state.search:gsub("%p", "%%%0"), function()
    count = count + 1
    return state.replace
  end)
  state.text = result
  state.dirty = true
  state.message = count .. " remplacement(s)."
end

-- ===== Statistiques =====
local function countWords(text)
  local stripped = stripTags(text)
  local count = 0
  for _ in stripped:gmatch("%S+") do count = count + 1 end
  return count
end

local function countChars(text)
  return unicode.len(stripTags(text))
end

-- ===== Autosave =====
local function autosave(state)
  if not state.dirty or not state.filename then return end
  local ok = writeFile(state.filename, state.text)
  if ok then
    state.dirty = false
    state.message = "Sauvegarde auto (" .. os.date("%H:%M:%S") .. ")"
  end
end

-- ===== Rendu =====
local function drawToolbar(gui, x, y, width, state)
  gui:fill(x, y, width, 2, C.toolbar)
  -- Ligne 1 : fichier + style
  gui:text(x + 1, y, "[Fichiers]", C.accent, C.toolbar, 11)
  gui:text(x + 13, y, "[Save]", C.accent, C.toolbar, 7)
  gui:text(x + 21, y, "[Annuler]", C.accent, C.toolbar, 10)
  gui:text(x + 32, y, "[Rétablir]", C.accent, C.toolbar, 10)
  gui:text(x + 43, y, "[Rechercher]", C.accent, C.toolbar, 13)
  gui:text(x + 57, y, "[Remplacer]", C.accent, C.toolbar, 12)
  gui:text(x + 70, y, "[Date]", C.accent, C.toolbar, 7)
  gui:text(x + 78, y, state.darkMode and "[Clair]" or "[Sombre]", C.accent, C.toolbar, 9)

  -- Ligne 2 : styles (B I U, couleur, taille, alignements, listes, titres)
  local bx = x + 1
  local function btn(label, w)
    gui:text(bx, y + 1, label, C.accent, C.toolbar2, w)
    bx = bx + w + 1
  end
  btn("[B]", 4)
  btn("[I]", 4)
  btn("[U]", 4)
  btn("[Couleur]", 10)
  btn("[Taille]", 9)
  btn("[G]", 4)
  btn("[C]", 4)
  btn("[D]", 4)
  btn("[•]", 4)
  btn("[1.]", 5)
  btn("[T1]", 5)
  btn("[T2]", 5)
  btn("[T3]", 5)
end

local function drawStatusBar(gui, x, y, width, state)
  gui:fill(x, y, width, 1, C.toolbar2)
  local stats = string.format("Mots: %d | Car: %d", countWords(state.text), countChars(state.text))
  gui:text(x + 1, y, stats, C.muted, C.toolbar2, math.floor(width / 2))
  local right = state.filename and ("Fichier: " .. (state.filename:match("([^/]+)$") or ""))
    or "Nouveau document"
  if state.dirty then right = right .. " *" end
  gui:text(x + math.floor(width / 2) + 1, y, right, C.muted, C.toolbar2,
    math.floor(width / 2))
end

local function drawEditorArea(gui, x, y, width, height, state)
  if state.showSource then
    -- Mode source : on affiche le texte brut avec balises
    local lines = {}
    for line in (state.text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
    local line, col = state.cursorLine, state.cursorCol
    local maxLines = height
    local firstLine = math.max(1, line - maxLines + 1)
    if #lines <= maxLines then firstLine = 1 end
    for i = firstLine, math.min(#lines, firstLine + maxLines - 1) do
      gui:text(x, y + i - firstLine, lines[i] or "", C.text, C.bg, width)
    end
    local cy = y + (line - firstLine)
    if cy >= y and cy < y + maxLines then
      local cx = x + (col - 1)
      gui:fill(cx, cy, 1, 1, C.text)
      local ch = (lines[line] or ""):sub(col, col)
      if ch ~= "" then gui:text(cx, cy, ch, C.bg, C.text, 1) end
    end
    return
  end

  -- Mode rendu : on applique la mise en forme (couleur + attributs simulés)
  local lines = {}
  for line in (state.text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
  local line, col = state.cursorLine, state.cursorCol
  local maxLines = height
  local firstLine = math.max(1, line - maxLines + 1)
  if #lines <= maxLines then firstLine = 1 end
  for i = firstLine, math.min(#lines, firstLine + maxLines - 1) do
    local segments = parseLine(lines[i] or "")
    local cx = x
    for _, seg in ipairs(segments) do
      if cx >= x + width then break end
      local fg = seg.style.color or C.text
      local label = seg.text
      if seg.style.bold then label = label:upper() end
      if seg.style.italic then label = label:gsub("(%a)", function(c) return c:lower() end) end
      if seg.style.underline then
        -- Pas de soulignement natif : on remplace les espaces par _ à la fin ? Non : on affiche tel quel
        -- On peut utiliser une astuce : afficher un trait sous la ligne. Ici on laisse tel quel.
      end
      gui:text(cx, y + i - firstLine, label, fg, C.bg, x + width - cx)
      cx = cx + unicode.len(label)
    end
  end

  -- Curseur
  local cy = y + (line - firstLine)
  if cy >= y and cy < y + maxLines then
    local cx = x + (col - 1)
    gui:fill(cx, cy, 1, 1, C.text)
    local ch = (lines[line] or ""):sub(col, col)
    if ch ~= "" then gui:text(cx, cy, ch, C.bg, C.text, 1) end
  end
end

local function drawBrowser(gui, x, y, width, height, state)
  local b = state.browser
  gui:fill(x, y, width, height, C.bg)
  local path = b.path
  if unicode.len(path) > width - 2 then
    path = "..." .. unicode.sub(path, unicode.len(path) - width + 5)
  end
  gui:text(x, y, "[..] " .. path, C.accent, C.bg, width)
  local maxItems = height - 3
  local first = math.max(1, math.min(b.selected, #b.entries) - maxItems + 1)
  for i = first, math.min(#b.entries, first + maxItems - 1) do
    local e = b.entries[i]
    local marker = (b.selected == i) and "> " or "  "
    local prefix = e.directory and "[D] " or "[F] "
    gui:text(x, y + 1 + i - first, marker .. prefix .. e.name,
      b.selected == i and C.accent or C.text, C.bg, width)
  end
  if #b.entries == 0 then gui:text(x, y + 1, "(dossier vide)", C.text, C.bg, width) end
  if b.message then gui:text(x, y + height - 2, b.message, C.accent, C.bg, width) end
  gui:text(x, y + height - 1, "[Ouvrir] [Annuler]  Entrée=ouvrir  Échap=annuler",
    C.accent, C.bg, width)
end

local function drawFilenamePrompt(gui, x, y, width, height, state)
  gui:fill(x, y, width, height, C.bg)
  local p = state.prompt
  gui:text(x, y, p.title, C.accent, C.bg, width)
  gui:text(x, y + 2, "Nom : " .. p.value .. "_", C.text, C.bg, width)
  gui:text(x, y + height - 1, "Entrée : valider | Échap : annuler", C.accent, C.bg, width)
end

local function drawSearchPanel(gui, x, y, width, height, state)
  gui:fill(x, y, width, height, C.bg)
  gui:text(x, y, "Rechercher :", C.accent, C.bg, width)
  gui:text(x, y + 1, state.search .. "_", C.text, C.bg, width)
  gui:text(x, y + 3, "Remplacer par :", C.accent, C.bg, width)
  gui:text(x, y + 4, state.replace .. "_", C.text, C.bg, width)
  gui:text(x, y + 6, "[Suivant] [Remplacer] [Tout remplacer]", C.accent, C.bg, width)
  gui:text(x, y + height - 1, "Entrée: suivant | Tab: remplacer | Échap: fermer",
    C.muted, C.bg, width)
end

local function drawColorPicker(gui, x, y, width, height, state)
  gui:fill(x, y, width, height, C.bg)
  gui:text(x, y, "Couleur du texte :", C.accent, C.bg, width)
  for i, c in ipairs(TEXT_COLORS) do
    local row = y + i
    if row < y + height - 1 then
      gui:fill(x, row, 2, 1, c.value)
      gui:text(x + 3, row, c.name, state.colorSelected == i and C.accent or C.text, C.bg, width - 3)
    end
  end
  gui:text(x, y + height - 1, "Échap pour annuler", C.muted, C.bg, width)
end

local function drawSizePicker(gui, x, y, width, height, state)
  gui:fill(x, y, width, height, C.bg)
  gui:text(x, y, "Taille du texte :", C.accent, C.bg, width)
  for i, s in ipairs(TEXT_SIZES) do
    gui:text(x, y + i, (state.sizeSelected == i and "> " or "  ") .. s.name,
      state.sizeSelected == i and C.accent or C.text, C.bg, width)
  end
  gui:text(x, y + height - 1, "Échap pour annuler", C.muted, C.bg, width)
end

function Editor.draw(gui, window, state)
  local x, y, width, height = window.x, window.y, window.width, window.height
  local bg = state.darkMode and C.bg or 0xFFFFFF
  local fg = state.darkMode and C.text or 0x111111
  gui:fill(x + 1, y + 2, width - 2, height - 3, bg)
  drawToolbar(gui, x + 1, y + 2, width - 2, state)

  local contentY = y + 5
  local contentH = height - 7
  if state.mode == "open" then
    drawBrowser(gui, x + 1, contentY, width - 2, contentH, state)
  elseif state.mode == "save" then
    drawFilenamePrompt(gui, x + 1, contentY, width - 2, contentH, state)
  elseif state.mode == "search" then
    drawSearchPanel(gui, x + 1, contentY, width - 2, contentH, state)
  elseif state.mode == "color" then
    drawColorPicker(gui, x + 1, contentY, width - 2, contentH, state)
  elseif state.mode == "size" then
    drawSizePicker(gui, x + 1, contentY, width - 2, contentH, state)
  else
    drawEditorArea(gui, x + 1, contentY, width - 2, contentH, state)
  end
  drawStatusBar(gui, x + 1, y + height - 2, width - 2, state)
end

-- ===== Clavier =====
local function recomputeCursorLineCol(state)
  local before = state.text:sub(1, state.cursor - 1)
  local line, col = 1, 1
  for i = 1, #before do
    if before:sub(i, i) == "\n" then line = line + 1; col = 1
    else col = col + 1 end
  end
  state.cursorLine, state.cursorCol = line, col
end

local function handleEditorKey(state, char, code)
  if code == 28 then insertAtCursor(state, "\n")
  elseif code == 14 then
    if state.cursor > 1 then
      pushHistory(state)
      state.text = state.text:sub(1, state.cursor - 2) .. state.text:sub(state.cursor)
      state.cursor = state.cursor - 1
      state.dirty = true
    end
  elseif code == 211 then
    if state.cursor <= #state.text then
      pushHistory(state)
      state.text = state.text:sub(1, state.cursor - 1) .. state.text:sub(state.cursor + 1)
      state.dirty = true
    end
  elseif code == 203 then state.cursor = math.max(1, state.cursor - 1)
  elseif code == 205 then state.cursor = math.min(#state.text + 1, state.cursor + 1)
  elseif code == 200 then
    local line = state.cursorLine
    if line > 1 then
      local lines = {}
      for l in (state.text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
      local target = 1
      for i = 1, line - 2 do target = target + #lines[i] + 1 end
      target = target + math.min(state.cursorCol - 1, #lines[line - 1])
      state.cursor = target
    end
  elseif code == 208 then
    local lines = {}
    for l in (state.text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
    if state.cursorLine < #lines then
      local target = 1
      for i = 1, state.cursorLine do target = target + #lines[i] + 1 end
      target = target + math.min(state.cursorCol - 1, #lines[state.cursorLine + 1])
      state.cursor = target
    end
  elseif char == 19 then
    -- Ctrl+S : sauvegarde directe ou prompt si nouveau
    if state.filename then
      local ok = writeFile(state.filename, state.text)
      if ok then state.dirty = false; state.message = "Enregistré." end
    else
      state.mode = "save"
      state.prompt = {title = "Enregistrer sous :", value = "document", action = "save"}
    end
  elseif char == 26 then -- Ctrl+Z
    if #state.undo > 0 then
      state.redo[#state.redo + 1] = {text = state.text, cursor = state.cursor}
      local prev = table.remove(state.undo)
      state.text, state.cursor = prev.text, prev.cursor
      state.dirty = true
    end
  elseif char == 25 then -- Ctrl+Y
    if #state.redo > 0 then
      state.undo[#state.undo + 1] = {text = state.text, cursor = state.cursor}
      local nxt = table.remove(state.redo)
      state.text, state.cursor = nxt.text, nxt.cursor
      state.dirty = true
    end
  elseif char == 6 then -- Ctrl+F
    state.mode = "search"
  elseif char and char >= 32 and char <= 126 then
    insertAtCursor(state, string.char(char))
  end
  recomputeCursorLineCol(state)
end

local function handleBrowserKey(state, char, code)
  local b = state.browser
  if code == 1 then state.mode = "edit"
  elseif code == 28 then
    local e = b.entries[b.selected]
    if e then
      if e.directory then
        b.path = e.path; b.selected = 1
        local entries, err = listDirectory(b.path)
        b.entries = entries; b.message = err
      else
        local text, err = readFile(e.path)
        if text then
          state.text = text
          state.cursor = #text + 1
          state.filename = e.path
          state.lastDir = parentPath(e.path)
          state.dirty = false
          state.mode = "edit"
          state.message = "Ouvert : " .. e.path
        else
          b.message = tostring(err)
        end
      end
    end
  elseif code == 200 then b.selected = math.max(1, b.selected - 1)
  elseif code == 208 then b.selected = math.min(math.max(1, #b.entries), b.selected + 1)
  elseif code == 14 and b.path ~= "/" then
    b.path = parentPath(b.path)
    local entries, err = listDirectory(b.path)
    b.entries = entries; b.message = err; b.selected = 1
  end
end

local function handlePromptKey(state, char, code)
  local p = state.prompt
  if code == 1 then state.mode = "edit"
  elseif code == 28 then
    local name = p.value:match("^%s*(.-)%s*$")
    if name ~= "" then
      if not name:match("%.txt$") then name = name .. ".txt" end
      local dir = state.lastDir or START_DIR
      local path = joinPath(dir, name)
      local ok, err = writeFile(path, state.text)
      if ok then
        state.filename = path
        state.dirty = false
        state.message = "Enregistré : " .. path
      else
        state.message = "Erreur : " .. tostring(err)
      end
    end
    state.mode = "edit"
  elseif code == 14 then p.value = p.value:sub(1, -2)
  elseif char and char >= 32 and char <= 126 then p.value = p.value .. string.char(char) end
end

local function handleSearchKey(state, char, code)
  if code == 1 then state.mode = "edit"
  elseif code == 28 then findNext(state)
  elseif code == 15 then replaceOne(state) -- Tab
  elseif code == 14 then state.search = state.search:sub(1, -2)
  elseif char and char >= 32 and char <= 126 then state.search = state.search .. string.char(char) end
end

local function handleColorKey(state, char, code)
  if code == 1 then state.mode = "edit"
  elseif code == 28 then
    local c = TEXT_COLORS[state.colorSelected]
    if c then applyColor(state, c.value) end
    state.mode = "edit"
  elseif code == 200 then state.colorSelected = math.max(1, state.colorSelected - 1)
  elseif code == 208 then state.colorSelected = math.min(#TEXT_COLORS, state.colorSelected + 1)
  end
end

local function handleSizeKey(state, char, code)
  if code == 1 then state.mode = "edit"
  elseif code == 28 then
    local s = TEXT_SIZES[state.sizeSelected]
    if s then applySize(state, s.value) end
    state.mode = "edit"
  elseif code == 200 then state.sizeSelected = math.max(1, state.sizeSelected - 1)
  elseif code == 208 then state.sizeSelected = math.min(#TEXT_SIZES, state.sizeSelected + 1)
  end
end

function Editor.onKey(window, char, code)
  local state = window.state
  if state.mode == "open" then handleBrowserKey(state, char, code)
  elseif state.mode == "save" then handlePromptKey(state, char, code)
  elseif state.mode == "search" then handleSearchKey(state, char, code)
  elseif state.mode == "color" then handleColorKey(state, char, code)
  elseif state.mode == "size" then handleSizeKey(state, char, code)
  else handleEditorKey(state, char, code) end
  recomputeCursorLineCol(state)
end

-- ===== Souris =====
function Editor.onTouch(window, x, y)
  local state = window.state
  if y == 2 then
    if x <= 11 then
      state.browser = {path = state.filename and parentPath(state.filename) or state.lastDir or START_DIR,
        entries = {}, selected = 1, message = nil}
      local entries, err = listDirectory(state.browser.path)
      state.browser.entries = entries
      state.browser.message = err
      state.mode = "open"
    elseif x >= 13 and x <= 19 then
      if state.filename then
        local ok, err = writeFile(state.filename, state.text)
        state.message = ok and "Enregistré." or ("Erreur : " .. tostring(err))
        if ok then state.dirty = false end
      else
        state.mode = "save"
        state.prompt = {title = "Enregistrer sous :", value = "document", action = "save"}
      end
    elseif x >= 21 and x <= 30 then
      if #state.undo > 0 then
        state.redo[#state.redo + 1] = {text = state.text, cursor = state.cursor}
        local prev = table.remove(state.undo)
        state.text, state.cursor = prev.text, prev.cursor
        state.dirty = true
      end
    elseif x >= 32 and x <= 41 then
      if #state.redo > 0 then
        state.undo[#state.undo + 1] = {text = state.text, cursor = state.cursor}
        local nxt = table.remove(state.redo)
        state.text, state.cursor = nxt.text, nxt.cursor
        state.dirty = true
      end
    elseif x >= 43 and x <= 55 then
      state.mode = "search"
      state.search = state.search or ""
      state.replace = state.replace or ""
    elseif x >= 57 and x <= 68 then
      state.mode = "search"
      state.search = state.search or ""
      state.replace = state.replace or ""
      state.message = "Mode remplacer : tapez le mot à rechercher, Tab, puis le remplacement."
    elseif x >= 70 and x <= 76 then
      insertAtCursor(state, os.date("%Y-%m-%d %H:%M:%S"))
    elseif x >= 78 and x <= 86 then
      state.darkMode = not state.darkMode
    end
    return
  end
  if y == 3 then
    if x <= 4 then wrapSelection(state, "<b>
