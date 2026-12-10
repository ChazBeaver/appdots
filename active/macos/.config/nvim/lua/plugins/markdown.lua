-- Markdown editing without an LSP: list continuation, task toggles,
-- inline emphasis, heading navigation and links (treesitter-based).
return {
  "tadmccorkle/markdown.nvim",
  ft = { "markdown" },
  opts = {
    on_attach = function(bufnr)
      local list = require("markdown.list")
      local function map(mode, lhs, rhs, desc)
        vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
      end

      -- Unset means enabled; keep each buffer's choice when attaching again.
      local function lists_enabled()
        return vim.b[bufnr].markdown_list_assistance ~= false
      end
      local function toggle_lists()
        local enabled = not lists_enabled()
        vim.b[bufnr].markdown_list_assistance = enabled
        vim.notify("Markdown list assistance: " .. (enabled and "ON" or "OFF"))
      end
      map("n", "<leader>tl", toggle_lists, "Toggle Markdown list assistance")
      vim.api.nvim_buf_create_user_command(bufnr, "MDListToggle", toggle_lists, {
        desc = "Toggle Markdown list assistance",
        force = true,
      })

      -- o/O continue the list item under the cursor, including "- [ ]".
      -- Off a list item the plugin inserts nothing, so fall back to plain o/O.
      local function open_line(insert, key)
        return function()
          if not lists_enabled() or not insert() then
            vim.api.nvim_feedkeys(vim.v.count1 .. key, "ni", false)
          end
        end
      end
      map("n", "o", open_line(list.insert_list_item_below, "o"), "Open line, continuing a list")
      map("n", "O", open_line(list.insert_list_item_above, "O"), "Open line above, continuing a list")

      -- Enter continues lists at the end of a line while staying in insert mode.
      -- Elsewhere, pass Enter through for normal editing and popup completion.
      map("i", "<CR>", function()
        local at_eol = vim.api.nvim_win_get_cursor(0)[2] == #vim.api.nvim_get_current_line()
        if lists_enabled() and vim.fn.pumvisible() == 0 and at_eol and list.insert_list_item_below() then
          return
        end
        local enter = vim.api.nvim_replace_termcodes("<CR>", true, false, true)
        vim.api.nvim_feedkeys(enter, "ni", false)
      end, "New line, continuing a list")

      map("n", "<leader>x", "<Cmd>MDTaskToggle<CR>", "Toggle markdown task")
      map("x", "<leader>x", ":MDTaskToggle<CR>", "Toggle markdown tasks")
    end,
  },
}
