-- Render headings, checkboxes, tables and code blocks in markdown buffers.
-- The cursor line shows raw text, so editing still sees the real markup.
return {
  "MeanderingProgrammer/render-markdown.nvim",
  ft = { "markdown" },
  keys = {
    {
      "<leader>tm",
      function()
        require("render-markdown").toggle()
      end,
      ft = "markdown",
      desc = "Toggle Markdown rendering",
    },
  },
  dependencies = { "nvim-treesitter/nvim-treesitter", "nvim-tree/nvim-web-devicons" },
  opts = {
    -- Wrapped cells make rows run together; draw a line between body rows.
    pipe_table = { grid = true },
  },
}
