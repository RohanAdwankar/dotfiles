local ok, err = pcall(function()
  require("lazy").restore({ wait = true })
  local lock = vim.json.decode(table.concat(vim.fn.readfile(vim.fn.stdpath("config") .. "/lazy-lock.json"), "\n"))
  for name, entry in pairs(lock) do
    local plugin = require("lazy.core.config").plugins[name]
    assert(plugin, name .. " is missing from the configuration")
    local revision = vim.fn.system({ "git", "-C", plugin.dir, "rev-parse", "HEAD" }):gsub("%s+$", "")
    assert(vim.v.shell_error == 0 and revision == entry.commit, name .. " did not restore its saved revision")
  end
  local languages = { "lua", "python", "go", "typescript", "markdown", "markdown_inline" }
  require("nvim-treesitter").install(languages):wait(300000)
  for _, language in ipairs(languages) do
    assert(vim.treesitter.language.add(language), language .. " parser was not installed")
  end
  local registry = require("mason-registry")
  local refreshed = false
  registry.refresh(function() refreshed = true end)
  assert(vim.wait(300000, function() return refreshed end), "Mason registry refresh timed out")
  for _, name in ipairs({ "gopls", "pyright", "typescript-language-server", "rust-analyzer" }) do
    local package = registry.get_package(name)
    if not package:is_installed() then
      if not package:is_installing() then package:install() end
      assert(vim.wait(600000, function() return not package:is_installing() end), name .. " timed out")
      assert(package:is_installed(), name .. " could not be installed")
    end
  end
end)
if not ok then
  io.stderr:write(tostring(err) .. "\n")
  vim.cmd("cquit 1")
end
vim.cmd("qa!")
