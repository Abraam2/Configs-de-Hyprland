return {
  {
    "GustavEikaas/easy-dotnet.nvim",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "folke/snacks.nvim",
    },
    ft = { "cs", "csproj", "sln" },
    config = function()
      local dotnet = require("easy-dotnet")
      dotnet.setup({
        diagnostics = {
          default_severity = "warning", -- "error" or "warning" (default: "error")
          setqflist = false, -- Populate quickfix list automatically (default: false)
        },
        picker = "snacks",
        server = {
          log_level = "Verbose", -- Obliga al servidor a cantar todo
        },
        lsp = {
          enabled = true,
          roslynator_enabled = false,
          auto_refresh_codelens = false, -- deja de refrescar las lentes solo
          config = {
            settings = {
              ["csharp|code_lens"] = {
                dotnet_enable_references_code_lens = true, -- quita "0 referencias"
                dotnet_enable_tests_code_lens = false,
              },
            },
          },
        },
        auto_bootstrap_namespace = {
          enabled = true,
          type = "block_scoped", -- o "file_scoped" si lo prefieres
        },
      })
    end,
  },
}
