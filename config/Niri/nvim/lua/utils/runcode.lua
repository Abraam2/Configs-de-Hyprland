local M = {}

-- CONFIGURACIÓN DE JAVA (Ruta exacta de tu IntelliJ)
local JAVA_HOME = "/home/abraham/.jdks/temurin-25.0.5.1"
local JAVAC = JAVA_HOME .. "/bin/javac"
local JAVA = JAVA_HOME .. "/bin/java"

-- Función genérica: external = true (abre Kitty), false (terminal inferior Snacks)
local function execute(external)
  -- 1. DICCIONARIO DE LENGUAJES
  local configs = {
    python = { exe = "python3", cmd = "export PYTHON_COLORS=1; python3 -u " },
    javascript = { exe = "node", cmd = "export FORCE_COLOR=1; node " },
    typescript = { exe = "tsx", cmd = "export FORCE_COLOR=1; tsx " },
    -- c = { exe = "gcc", cmd = "gcc -fdiagnostics-color=always " }, Básico
    c = { exe = "gcc", cmd = "gcc -Wall -Wextra -Wpedantic -fdiagnostics-color=always " }, -- Con más chuchas, probar y desactivar si es una shit
    cpp = { exe = "g++", cmd = "g++ -fdiagnostics-color=always " },
    java = { exe = JAVAC, cmd = JAVAC .. " " },
    cs = { exe = "mcs", cmd = "" },
    lua = { exe = "lua", cmd = "lua " },
    bash = { exe = "bash", cmd = "bash " },
    sh = { exe = "bash", cmd = "bash " },
    go = { exe = "go", cmd = "go run " },
    rust = { exe = "rustc", cmd = "rustc --color always " },
  }

  -- 2. IDENTIFICAR EL ARCHIVO REAL
  local initial_buf = vim.api.nvim_get_current_buf()
  local target_buf = nil

  if vim.bo[initial_buf].buftype == "" and configs[vim.bo[initial_buf].filetype] then
    target_buf = initial_buf
  else
    local bufs = vim.api.nvim_list_bufs()
    for i = #bufs, 1, -1 do
      local b = bufs[i]
      if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buftype == "" and configs[vim.bo[b].filetype] then
        target_buf = b
        break
      end
    end
  end

  if not target_buf then
    vim.notify("󱐌 No se puede ejecutar. Revisa el foco.", vim.log.levels.WARN, { title = "Runner" })
    return
  end

  local file = vim.api.nvim_buf_get_name(target_buf)
  local ft = vim.bo[target_buf].filetype
  local name = vim.fn.fnamemodify(file, ":t:r")
  local cwd = vim.fn.fnamemodify(file, ":p:h")
  local config = configs[ft]

  if vim.fn.executable(config.exe) == 0 then
    vim.notify(
      "󰚌 El programa '" .. config.exe .. "' no está instalado.",
      vim.log.levels.ERROR,
      { title = "Runner" }
    )
    return
  end

  -- Guardar cambios antes de compilar
  vim.api.nvim_buf_call(target_buf, function()
    vim.cmd("silent! write")
  end)

  -- Construir el comando según lenguaje
  local final_exec_cmd = ""
  if ft == "c" or ft == "cpp" or ft == "rust" then
    final_exec_cmd = string.format("%s %q -o %q/%q && %q/%q", config.cmd, file, cwd, name, cwd, name)
  elseif ft == "java" then
    local text = table.concat(vim.api.nvim_buf_get_lines(target_buf, 0, -1, false), "\n")
    text = text:gsub("/%*.-%*/", "")
    local package
    for _, line in ipairs(vim.split(text, "\n")) do
      package = line:match("^%s*package%s+([%w_%.]+)%s*;")
      if package then
        break
      end
    end

    local root, full_class = cwd, name
    if package then
      local parts = vim.split(package, ".", { plain = true })
      for i = #parts, 1, -1 do
        if vim.fn.fnamemodify(root, ":t") ~= parts[i] then
          vim.notify("El package no coincide con las carpetas", vim.log.levels.ERROR)
          return
        end
        root = vim.fn.fnamemodify(root, ":h")
      end
      full_class = package .. "." .. name
    end

    local out = root .. "/out/neovim"
    local q = vim.fn.shellescape
    final_exec_cmd = string.format(
      "%s -g -encoding UTF-8 -d %s -sourcepath %s %s && %s -cp %s %s",
      q(JAVAC),
      q(out),
      q(root),
      q(file),
      q(JAVA),
      q(out),
      q(full_class)
    )
  elseif ft == "cs" then
    local has_proj = #vim.fn.globpath(cwd, "*.csproj") > 0
    if has_proj then
      final_exec_cmd = string.format("dotnet run --project %q -v q", cwd)
    else
      final_exec_cmd = string.format("mcs -out:%q/%q.exe %q && mono %q/%q.exe", cwd, name, file, cwd, name)
    end
  else
    final_exec_cmd = string.format("%s %q", config.cmd, file)
  end

  local bash_wrapper = string.format(
    "export TERM=xterm-256color; %s; echo; echo -e '\n\\033[1;35m--- Proceso terminado. Intro para cerrar ---\\033[0m'; read",
    final_exec_cmd
  )

  -- 3. LANZAMIENTO SEGÚN MODO
  if external then
    local kitty_cmd = {
      "kitty",
      "--directory",
      cwd,
      "--title",
      "Ejecución: " .. name,
      "bash",
      "-c",
      bash_wrapper,
    }
    vim.fn.jobstart(kitty_cmd, { detach = true })
  else
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == "terminal" then
        vim.cmd("noautocmd bdelete! " .. buf)
      end
    end

    require("snacks").terminal.open({ "bash", "-c", bash_wrapper }, {
      win = {
        position = "bottom",
        height = 12,
        wo = { winbar = "", number = false, relativenumber = false },
      },
      cwd = cwd,
    })

    vim.schedule(function()
      local buf = vim.api.nvim_get_current_buf()
      pcall(vim.api.nvim_buf_set_name, buf, "Ejecución: " .. ft)
      vim.cmd("stopinsert")
      vim.api.nvim_feedkeys("G", "n", false)
      vim.keymap.set("n", "<CR>", "i<CR>", { buffer = buf, remap = true })

      vim.api.nvim_create_autocmd("TermClose", {
        buffer = buf,
        callback = function()
          pcall(function()
            if vim.api.nvim_buf_is_valid(buf) then
              vim.cmd("bdelete!")
            end
          end)
        end,
      })
    end)
  end
end

function M.run_code()
  execute(false)
end

function M.run_kitty()
  execute(true)
end

return M
