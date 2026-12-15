local M = {}

M.setup = function()
    vim.diagnostic.config({
        virtual_text = false,
        virtual_lines = true,
        signs = true,
        update_in_insert = false,
        underline = true,
        severity_sort = true,
        float = {
            focusable = false,
            style = "minimal",
            source = true,
            header = "",
            prefix = "",
        },
    })
end

local function lsp_highlight_document(client, bufnr)
    if not client:supports_method("textDocument/documentHighlight") then
        return
    end
    local group = vim.api.nvim_create_augroup("lsp_document_highlight_" .. bufnr, { clear = true })
    vim.api.nvim_create_autocmd("CursorHold", {
        group = group,
        buffer = bufnr,
        callback = vim.lsp.buf.document_highlight,
    })
    vim.api.nvim_create_autocmd("CursorMoved", {
        group = group,
        buffer = bufnr,
        callback = vim.lsp.buf.clear_references,
    })
end

-- clangd returns no hover for a member reached through a type that depends on a
-- template parameter, yet can often still resolve its definition. When the
-- hover is empty, show the hover of the definition instead.
local function hover_or_hover_at_definition()
    local bufnr = vim.api.nvim_get_current_buf()
    local win = vim.api.nvim_get_current_win()
    local function position_params(client)
        return vim.lsp.util.make_position_params(win, client.offset_encoding)
    end
    local function markdown_lines(hover)
        local contents = hover and hover.contents
        return contents and vim.lsp.util.convert_input_to_markdown_lines(contents) or {}
    end

    vim.lsp.buf_request_all(bufnr, "textDocument/hover", position_params, function(hovers)
        for _, response in pairs(hovers) do
            if not vim.tbl_isempty(markdown_lines(response.result)) then
                return vim.lsp.buf.hover()
            end
        end

        vim.lsp.buf_request_all(bufnr, "textDocument/definition", position_params, function(definitions)
            for client_id, response in pairs(definitions) do
                local result = response.result
                local locations = vim.islist(result) and result or { result }
                local location = locations[1]
                local client = vim.lsp.get_client_by_id(client_id)
                if location and client then
                    local uri = location.targetUri or location.uri
                    local position = (location.targetSelectionRange or location.range).start
                    -- The server only answers a hover in a document it has open.
                    local target = vim.uri_to_bufnr(uri)
                    vim.fn.bufload(target)
                    vim.lsp.buf_attach_client(target, client_id)

                    local params = { textDocument = { uri = uri }, position = position }
                    client:request("textDocument/hover", params, function(_, hover)
                        local lines = markdown_lines(hover)
                        if vim.tbl_isempty(lines) then
                            return vim.notify("No information available")
                        end
                        local where = ("%s:%d"):format(vim.fs.basename(vim.uri_to_fname(uri)), position.line + 1)
                        if #locations > 1 then
                            where = ("%s (first of %d definitions)"):format(where, #locations)
                        end
                        vim.list_extend(lines, { "", "Hover of the definition at " .. where })
                        vim.lsp.util.open_floating_preview(lines, "markdown", { focus_id = "textDocument/hover" })
                    end, target)
                    return
                end
            end
            vim.notify("No information available")
        end)
    end)
end

local function lsp_keymaps(bufnr)
    -- Core already provides grn, gra, grr, gri, gO. Only additions here, and K.
    local nmap = function(keys, func, desc)
        vim.keymap.set("n", keys, func, { buffer = bufnr, desc = "LSP: " .. desc })
    end

    nmap("K", hover_or_hover_at_definition, "Hover, or hover of the definition")
    nmap("gd", vim.lsp.buf.definition, "[G]oto [D]efinition")
    nmap("gD", vim.lsp.buf.declaration, "[G]oto [D]eclaration")
    nmap("<leader>rn", vim.lsp.buf.rename, "[R]e[n]ame")
    nmap("<leader>ca", vim.lsp.buf.code_action, "[C]ode [A]ction")
    nmap("gl", vim.diagnostic.open_float, "Show diagnostics")

    nmap("gI", function()
        require("fzf-lua").lsp_implementations()
    end, "[G]oto [I]mplementation")
    nmap("gR", function()
        require("fzf-lua").lsp_references()
    end, "[G]oto [R]eferences")

    nmap("<leader>bf", function()
        require("conform").format({ bufnr = bufnr })
    end, "Format buffer")
end

M.on_attach = function(client, bufnr)
    if client.name == "ts_ls" then
        client.server_capabilities.documentHighlightProvider = false
    end

    if client:supports_method("textDocument/inlayHint") then
        vim.lsp.inlay_hint.enable(true, { bufnr = bufnr })
    end

    lsp_keymaps(bufnr)
    lsp_highlight_document(client, bufnr)
end

-- blink.cmp registers its own capabilities via vim.lsp.config("*").
M.capabilities = vim.lsp.protocol.make_client_capabilities()

return M
