local configFunctions = require("config.lsp.handlers")
local lspconfig = vim.lsp.config

configFunctions.setup()

vim.api.nvim_create_user_command("LspInfo", "checkhealth vim.lsp", { desc = "Alias to `:checkhealth vim.lsp`" })
vim.api.nvim_create_user_command("LspLog", function()
    vim.cmd.tabnew(vim.lsp.log.get_filename())
end, { desc = "Open the Nvim LSP client log" })

local defaults = {
    capabilities = configFunctions.capabilities,
    on_attach = configFunctions.on_attach,
}

local function server(name, opts)
    lspconfig(name, vim.tbl_deep_extend("force", defaults, opts or {}))
    vim.lsp.enable(name)
end

for _, name in ipairs({ "ts_ls", "cmake", "ty" }) do
    server(name)
end

server("clangd", require("config.lsp.settings.clangd"))

server("lua_ls", {
    settings = { Lua = { workspace = { checkThirdParty = false } } },
})

server("asm_lsp", {
    handlers = {
        -- Sent on every start without a project config; the defaults already
        -- follow the host architecture.
        ["window/showMessage"] = function(err, result, ctx)
            if not result.message:find("No .asm-lsp.toml", 1, true) then
                return vim.lsp.handlers["window/showMessage"](err, result, ctx)
            end
        end,
    },
})

server("jsonls", require("config.lsp.settings.jsonls"))

server("jdtls", require("config.lsp.settings.jdtls"))

server("tinymist", {
    settings = {
        formatterMode = "typstyle",
        exportPdf = "onType",
        semanticTokens = "disable",
    },
})

-- nixd over nil_ls: it completes nix-darwin/home-manager option names when
-- pointed at this flake. macOS only: darwinConfigurations is darwin-specific.
local flake = vim.env.HOME .. "/nix-darwin-config"
if vim.fn.has("mac") == 1 and vim.uv.fs_stat(flake .. "/flake.nix") then
    -- nix-darwin keys darwinConfigurations by hostname; read it at runtime
    -- rather than commit it. Strip the DNS suffix the flake attribute lacks.
    local host = vim.uv.os_gethostname():gsub("%..*$", "")
    server("nixd", {
        settings = {
            nixd = {
                nixpkgs = { expr = ("import (builtins.getFlake %q).inputs.nixpkgs { }"):format(flake) },
                options = {
                    darwin = {
                        expr = ("(builtins.getFlake %q).darwinConfigurations.%s.options"):format(flake, host),
                    },
                    home_manager = {
                        expr = ("(builtins.getFlake %q).darwinConfigurations.%s.options.home-manager.users.type.getSubOptions []"):format(
                            flake,
                            host
                        ),
                    },
                },
                formatting = { command = { "nixfmt" } },
            },
        },
    })
else
    server("nixd")
end

-- basedpyright is configured but not enabled; `ty` handles python above.
lspconfig(
    "basedpyright",
    vim.tbl_deep_extend("force", defaults, {
        before_init = function(_, config)
            config.settings.basedpyright.analysis.stubPath =
                vim.fs.joinpath(vim.fn.stdpath("data"), "lazy", "python-type-stubs")
        end,
    })
)

require("config.lsp.settings.rust")
