return {
  {
    "nvim-neo-tree/neo-tree.nvim",
    opts = {
      window = {
        mappings = {
          ["d"] = "trash",
          ["D"] = "delete",
          ["A"] = "easy", -- Nueva tecla para crear con easy-dotnet
        },
      },

      filesystem = {
        follow_current_file = { enabled = true, leave_dirs_open = false },
        follow_symlinks = true,
        use_libuv_file_watcher = true,

        filtered_items = {
          hide_dotfiles = false,
          hide_gitignored = false,
          hide_hidden = false,
        },

        -- Integración con easy-dotnet
        commands = {
          ["easy"] = function(state)
            local node = state.tree:get_node()
            local path = node.type == "directory" and node.path or vim.fs.dirname(node.path)
            require("easy-dotnet").create_new_item(path, function()
              require("neo-tree.sources.manager").refresh(state.name)
            end)
          end,
        },
      },
    },
  },
}
