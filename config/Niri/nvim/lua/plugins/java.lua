local java_home = "/home/abraham/.jdks/temurin-25.0.5.1"

return {
  {
    "mfussenegger/nvim-jdtls",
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
        },
      })
    end,
  },
}
