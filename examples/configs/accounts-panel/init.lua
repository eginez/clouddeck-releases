-- Accounts panel: every account in the table with how fresh it is, and buttons to act on it.
-- Copy to your CloudDeck config directory as init.lua.
--
-- A button that cannot act, such as removing the last account, is disabled and says why.
-- Rows kept from an earlier load, after an account or region failed, are counted above the list.
-- A removed account leaves the list; add it back from the account picker.

-- A panel does not scroll, so list only as many accounts as fit.
local SHOWN = 5

local function account_buttons(account)
    local buttons = {
        ui.button({ "Only", run = "connection.only", target = account.target }),
        ui.button({ "Remove", run = "connection.toggle", target = account.target }),
        ui.button({ "Reload", run = "fleet.refresh", target = account.target }),
        gap = 4,
    }
    if account.status == "sign-in expired" then
        table.insert(buttons, ui.button({ "Sign in", run = "connection.sign_in", target = account.target }))
    end
    return buttons
end

local function account_card(account)
    local state = account.status
    if account.synced ~= "" then
        state = state .. " · " .. account.synced
    end
    if #account.regions > 0 then
        state = state .. " · " .. table.concat(account.regions, ", ")
    end
    local lines = { ui.text(account.name), ui.text(state, { color = "dim" }), gap = 2 }
    if account.message ~= "" then
        table.insert(lines, ui.text(account.message, { color = "warntext" }))
    end
    if account.target then
        table.insert(lines, ui.row(account_buttons(account)))
    end
    return ui.column(lines)
end

cd.panel("accounts", {
    render = function(ctx)
        local items = { ui.text("Accounts", { color = "dim" }), padding = 8, gap = 10 }
        local kept = cd.query({ where = "stale:true", count = true })
        if kept > 0 then
            table.insert(items, ui.text(string.format("%d rows kept from an earlier load", kept), { color = "warntext" }))
        end
        for index = 1, math.min(#ctx.accounts, SHOWN) do
            table.insert(items, account_card(ctx.accounts[index]))
        end
        if #ctx.accounts > SHOWN then
            table.insert(items, ui.text(string.format("%d more accounts", #ctx.accounts - SHOWN)))
        end
        return ui.column(items)
    end,
})

cd.layout(ui.column({
    ui.part("toolbar"),
    ui.row({ ui.panel("accounts", { size = 300 }), ui.part("sidebar"), ui.part("table"), ui.part("inspector") }),
    ui.part("status_bar"),
}))
