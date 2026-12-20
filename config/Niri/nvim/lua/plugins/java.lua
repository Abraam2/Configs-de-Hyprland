local java_home = "/home/abraham/.jdks/temurin-25.0.5.1"

return {
  {
    "mfussenegger/nvim-jdtls",
    ft = "java", -- Solo carga en archivos Java

    init = function()
      local function insert_java_package()
        if vim.fn.expand("%:e") ~= "java" then
          return
        end

        local current_file_path = vim.fn.expand("%:p")

        -- 1. Comprobar si ya tiene package
        local lines = vim.api.nvim_buf_get_lines(0, 0, 10, false)
        for _, line in ipairs(lines) do
          if string.match(line, "^%s*package%s+") then
            vim.notify("El archivo ya tiene un package definido.", vim.log.levels.INFO)
            return
          end
        end

        -- 2. Detectar carpeta 'src' y calcular el paquete
        local src_index = string.find(current_file_path, "/src/")
        local package_name = ""

        if src_index then
          local relative_path = string.sub(current_file_path, src_index + 5)

          -- Separamos el directorio del archivo de forma segura
          local dir_path = vim.fs.dirname(relative_path)

          -- Si dir_path existe y no es "." (raíz de src)
          if dir_path and dir_path ~= "." then
            package_name = string.gsub(dir_path, "/", ".")
          end
        else
          -- Fallback: si no hay 'src', usamos la carpeta padre
          local parent_dir = vim.fn.expand("%:p:h:t")
          if parent_dir ~= "src" and parent_dir ~= vim.fn.getcwd() then
            package_name = parent_dir
          end
        end

        if package_name == "" then
          vim.notify("No se detectó paquete (estás en la raíz).", vim.log.levels.INFO)
          return
        end

        -- 3. Insertar el package (Línea del package y una línea en blanco)
        vim.api.nvim_buf_set_lines(0, 0, 0, false, {
          "package " .. package_name .. ";",
          "",
        })

        -- 4. Mover cursor para abajo (línea 3)
        vim.api.nvim_win_set_cursor(0, { 3, 0 })

        vim.notify("Package insertado: " .. package_name, vim.log.levels.INFO)
      end

      -- Atajo <leader>cO (O mayúscula)
      vim.keymap.set("n", "<leader>cO", insert_java_package, { desc = "Insertar Package Java" })
    end,

    opts = function(_, opts)
      table.insert(opts.cmd, "--java-executable=" .. java_home .. "/bin/java")
      opts.dap_main = false

      -- La raíz es la carpeta que tiene .idea
      local default_root = opts.root_dir
      opts.root_dir = function(path)
        return vim.fs.root(path, { ".idea" }) or default_root(path)
      end

      opts.settings = vim.tbl_deep_extend("force", opts.settings or {}, {
        java = {
          project = { sourcePaths = { "src" } },
          configuration = {
            runtimes = { { name = "JavaSE-25", path = java_home, default = true } },
          },
          completion = {
            -- El servidor de Java ni siquiera ofrece estas clases
            filteredTypes = {
              "jdk.*",
              "sun.*",
              "com.sun.*",
              "org.graalvm.*",
              "java.lang.classfile.*",
              "java.lang.constant.*",
              "java.lang.foreign.*",
              "java.lang.invoke.*",
              -- "java.awt.*", "javax.swing.*", -- si no vais a hacer ventanas
            },
          },
        },
      })
    end,
  },
}
