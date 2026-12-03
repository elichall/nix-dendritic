-- lua/lean/plugins/lsp.lua
-- Dictionary extension: ltex-ls-plus (ltex-ls was removed from nixpkgs) is a grammar + spelling LSP for md/tex. Its
-- en-US dictionary is seeded from the same declarative wordlist as the vim
-- spellfile (config/spell/en.utf-8.add) so both engines share one source of
-- truth. See _assets/plans/dictionary-expansion.md.
local function load_scientific_dictionary()
  local dir = vim.fn.stdpath("config") .. "/spell/"
  local path = dir .. "en.utf-8.expanded"
  local f = io.open(path, "r")
  if not f then
    path = dir .. "en.utf-8.add"
    f = io.open(path, "r")
  end
  if not f then
    return {}
  end
  local words = {}
  for line in f:lines() do
    local w = line:match("^([%a%d%-]+)%/?.*$") or line:match("^_([%a%d%-]+)%/?.*$")
    if w then
      words[#words + 1] = w
    end
  end
  f:close()
  return words
end

return {
  -- NVIM LSPCONFIG LAYER (default configs for server names)
  {
    "neovim/nvim-lspconfig",
    event = { "BufReadPre", "BufNewFile" },
    config = function()
      -- ==============================================================================
      -- GLOBAL EVENT BOUNDARY: DECOUPLED BUFFER KEYMAPS
      -- ==============================================================================
      vim.api.nvim_create_autocmd("LspAttach", {
        desc = "Initialize universal telemetry binds when server links to buffer",
        callback = function(args)
          local bufnr = args.buf
          local opts = { buffer = bufnr, silent = true }

          opts.desc = "Go to Definition"
          vim.keymap.set("n", "gd", vim.lsp.buf.definition, opts)

          opts.desc = "Go to Implementation"
          vim.keymap.set("n", "gi", vim.lsp.buf.implementation, opts)

          opts.desc = "LSP Hover Information"
          vim.keymap.set("n", "K", vim.lsp.buf.hover, opts)

          opts.desc = "List Code Actions"
          vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action, opts)

          opts.desc = "Rename Symbol"
          vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, opts)

          opts.desc = "Go to References"
          vim.keymap.set("n", "gr", vim.lsp.buf.references, opts)

          opts.desc = "Show Line Diagnostics"
          vim.keymap.set("n", "<leader>d", vim.diagnostic.open_float, opts)
        end,
      })

      -- ==============================================================================
      -- LSP SERVER REGISTRY
      -- Global LSPs (nil, marksman, lua_ls, texlab, bashls) provided by nixpkgs home.packages
      -- Project LSPs (clangd, basedpyright) provided by devShells via flake.nix
      -- ==============================================================================
      local target_servers = {
        "lua_ls",
        "clangd",
        "basedpyright",
        "marksman",
        "texlab",
        "bashls",
        "nil_ls",
        "ltex_plus",
      }

      -- Custom Configuration Tables for Native Injection
      local custom_configs = {
        ["lua_ls"] = {
          settings = {
            Lua = {
              diagnostics = { globals = { "vim" } },
              workspace = {
                library = vim.api.nvim_get_runtime_file("", true),
                checkThirdParty = false,
              },
              telemetry = { enable = false },
            },
          },
        },
        ["clangd"] = {
          cmd = {
            "clangd",
            "--query-driver=/nix/store/*/bin/*g++",
            "--background-index",
          },
        },
        ["texlab"] = {
          settings = {
            texlab = {
              build = {
                executable = "latexmk",
                -- No -pdf here: it forces pdflatex on the command line,
                -- overriding a project's .latexmkrc $pdf_mode (e.g. xelatex).
                -- Let each project's .latexmkrc pick the engine.
                args = { "-interaction=nonstopmode", "-synctex=1", "%f" },
                -- Off: an onSave build here races with any project-level
                -- watcher (e.g. scripts/watch-preview.sh) building the same
                -- output directory, corrupting latexmk's cached state.
                -- Build on demand via :LspTexlabBuild instead.
                onSave = false,
              },
              forwardSearch = {
                executable = vim.fn.executable("zathura") == 1 and "zathura" or "evince",
                args = { "--synctex-forward", "%l:1:%f", "%p" },
              },
            },
          },
        },
        ["ltex_plus"] = {
          settings = {
            ltex = {
              language = "en-US",
              dictionary = {
                ["en-US"] = load_scientific_dictionary(),
              },
            },
          },
        },
      }

      -- ==============================================================================
      -- NATIVE EXECUTION INITIALIZATION LOOP
      -- ==============================================================================
      local has_blink, blink = pcall(require, "blink.cmp")
      local capabilities = has_blink and blink.get_lsp_capabilities() or vim.lsp.protocol.make_client_capabilities()

      for _, server_name in ipairs(target_servers) do
        local config = custom_configs[server_name] or {}
        config.capabilities = vim.tbl_deep_extend("force", config.capabilities or {}, capabilities)

        vim.lsp.config(server_name, config)
        vim.lsp.enable(server_name)
      end

      -- ==============================================================================
      -- FEATURE-CONTRIBUTED LSP SERVERS
      -- ==============================================================================
      -- Optional feature modules (e.g. lean.research) can register additional
      -- LSP servers. Each feature returns { servers = {...}, configs = {...} }.
      local ok, research_feature = pcall(require, "lean.research")
      if ok and research_feature and research_feature.lsp then
        for _, server_name in ipairs(research_feature.lsp.servers or {}) do
          local config = research_feature.lsp.configs[server_name] or {}
          config.capabilities = vim.tbl_deep_extend("force", config.capabilities or {}, capabilities)
          vim.lsp.config(server_name, config)
          vim.lsp.enable(server_name)
        end
      end
    end,
  },
}
