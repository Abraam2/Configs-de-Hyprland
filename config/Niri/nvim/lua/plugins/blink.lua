-- ~/.config/nvim/lua/plugins/blink.lua

------------------------------------------------------------------------------
-- AJUSTES (toca solo esto)
------------------------------------------------------------------------------
local MAX_VISIBLES = 15

-- Únicas palabras clave de Java que se autocompletan (las largas).
-- Déjalo vacío ( {} ) si no quieres ninguna.
local JAVA_KEYWORDS = {}
for _, k in ipairs({
  "private",
  "protected",
  "public",
  "static",
  "return",
  "boolean",
  "double",
  "import",
  "package",
  "extends",
  "implements",
  "abstract",
  "interface",
  "continue",
}) do
  JAVA_KEYWORDS[k] = true
end

-- Paquetes cuyas clases NO quieres ver nunca (incluye sus subpaquetes)
local JAVA_PAQUETES_BASURA = {
  "jdk",
  "sun",
  "com.sun",
  "org.graalvm",
  "java.lang.classfile",
  "java.lang.constant",
  "java.lang.foreign",
  "java.lang.invoke",
  "java.lang.module",
  "java.lang.runtime",
  -- "java.awt", "javax.swing", -- descomenta si no vais a hacer ventanas
}

-- Métodos heredados de Object que solo estorban al escribir un punto
local JAVA_METODOS_BASURA = { wait = true, notify = true, notifyAll = true, finalize = true }

------------------------------------------------------------------------------
-- FILTRO (se ejecuta en cada tecla, sobre todas las fuentes juntas)
------------------------------------------------------------------------------
local function paquete_basura(item)
  local textos = {
    item.labelDetails and item.labelDetails.description,
    item.detail,
    (item.label or ""):match(" %- (.+)$"),
  }
  for _, texto in pairs(textos) do
    for _, paquete in ipairs(JAVA_PAQUETES_BASURA) do
      if texto == paquete or vim.startswith(texto, paquete .. ".") then
        return true
      end
    end
  end
  return false
end

local function sirve_en_java(item, kw)
  local K = vim.lsp.protocol.CompletionItemKind
  local label = item.label or ""
  local nombre = label:match("^[%w_$]+") or label

  -- Tiene que EMPEZAR por lo escrito, respetando mayúsculas:
  -- "for" ya no saca Format ni Form; "For" sí.
  if not vim.startswith(label, kw) then
    return false
  end

  if item.kind == K.Snippet then
    -- jdtls repite los snippets de friendly-snippets: nos quedamos con estos
    return item.source_id ~= "lsp"
  end

  if item.kind == K.Text then
    return false
  end

  if item.kind == K.Keyword then
    return JAVA_KEYWORDS[nombre] == true and nombre ~= kw
  end

  -- Completar algo que ya has escrito entero no aporta nada
  if (item.kind == K.Variable or item.kind == K.Field) and nombre == kw then
    return false
  end

  if item.kind == K.Method and JAVA_METODOS_BASURA[nombre] then
    return false
  end

  return not paquete_basura(item)
end

local function parchear_blink()
  local list = require("blink.cmp.completion.list")
  local fuzzy_original = list.fuzzy

  ---@diagnostic disable-next-line: duplicate-set-field
  list.fuzzy = function(context, items_by_source)
    local items = fuzzy_original(context, items_by_source)
    local ft = vim.bo.filetype
    local kw = context:get_keyword()

    if ft == "java" then
      items = vim.tbl_filter(function(item)
        return sirve_en_java(item, kw)
      end, items)
    elseif ft == "cs" and kw ~= "" then
      -- C#: lo escrito tiene que aparecer seguido dentro del nombre
      items = vim.tbl_filter(function(item)
        return (item.label or ""):lower():find(kw:lower(), 1, true) ~= nil
      end, items)
    end

    return vim.list_slice(items, 1, MAX_VISIBLES)
  end
end

------------------------------------------------------------------------------
-- PLUGIN
------------------------------------------------------------------------------
return {
  {
    "saghen/blink.cmp",
    init = function()
      -- Aplica el filtro justo después de que LazyVim cargue blink
      vim.api.nvim_create_autocmd("User", {
        pattern = "LazyLoad",
        callback = function(event)
          if event.data == "blink.cmp" then
            parchear_blink()
            return true -- borra el autocmd
          end
        end,
      })
    end,
    opts = {
      enabled = function()
        return not vim.g.blink_disabled
          and not vim.tbl_contains({ "markdown", "text" }, vim.bo.filetype)
          and vim.bo.buftype ~= "prompt"
          and vim.b.completion ~= false
      end,

      sources = {
        default = { "lsp", "snippets", "path", "buffer" },
        per_filetype = {
          java = { "lsp", "snippets", "path" }, -- sin palabras sueltas del archivo
        },
        providers = {
          lsp = {
            score_offset = 50,
            transform_items = function(_, items)
              if vim.bo.filetype == "cs" then
                local K = vim.lsp.protocol.CompletionItemKind
                local boost = {
                  [K.Variable] = 100,
                  [K.Field] = 80,
                  [K.Property] = 80,
                  [K.Method] = 60,
                  [K.Function] = 60,
                  [K.Keyword] = 40,
                }
                for _, item in ipairs(items) do
                  item.score_offset = (item.score_offset or 0) + (boost[item.kind] or 0)
                end
              end
              return items
            end,
          },

          snippets = {
            score_offset = 60,
            transform_items = function(_, items)
              local col = vim.fn.col(".") - 1
              local line = vim.fn.getline(".")
              local ft = vim.bo.filetype

              -- Después de un punto, cero snippets
              if line:sub(1, col):find("%.[%w_]*$") then
                return {}
              end

              -- CSS: nada de snippets en los valores
              if ft == "css" or ft == "scss" or ft == "less" then
                if line:sub(1, col):find(":%s*[%w_-]*$") then
                  return {}
                end
              end

              -- Dentro de comillas o atributos, snippets al fondo
              local ok, node = pcall(vim.treesitter.get_node)
              if ok and node then
                if
                  vim.tbl_contains(
                    { "string", "string_content", "attribute_value", "quoted_attribute_value" },
                    node:type()
                  )
                then
                  for _, item in ipairs(items) do
                    item.score_offset = (item.score_offset or 0) - 200
                  end
                end
              end

              return items
            end,
          },

          path = { score_offset = 10 },
          buffer = { score_offset = -100 },
        },
      },

      fuzzy = {
        sorts = { "exact", "score", "sort_text" },
        max_typos = 0,
        use_proximity = true,
      },

      completion = {
        -- Alto a propósito: primero se filtra y luego se recorta a MAX_VISIBLES
        list = { max_items = 200 },
        documentation = { auto_show = false },
      },

      signature = { enabled = false },

      keymap = {
        preset = "default",
        ["<C-y>"] = {},
        ["<C-ñ>"] = { "accept", "fallback" },
        ["<C-p>"] = {},
        ["<C-b>"] = { "select_prev", "fallback" },
        ["<C-d>"] = { "scroll_documentation_down", "fallback" },
        ["<C-u>"] = { "scroll_documentation_up", "fallback" },
      },
    },
  },
}
