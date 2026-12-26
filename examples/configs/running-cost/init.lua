-- Running cost by team: what the running instances of each Team tag cost per hour at their
-- estimated on-demand rates. Copy to your CloudDeck config directory as init.lua.
--
-- The rate leaves out discounts, disks and traffic. Instances without a known price are counted
-- next to each total, and currencies are never added together.

local function total(group)
    local parts = {}
    for _, sum in ipairs(group.sums) do
        table.insert(parts, string.format("%.2f %s/h", sum.total, sum.currency))
    end
    if group.missing > 0 then
        table.insert(parts, string.format("%d without a price", group.missing))
    end
    return table.concat(parts, ", ")
end

cd.panel("running_cost", {
    render = function()
        local teams = cd.query({ where = "state:running", group_by = "tag:Team", sum = "price_hour" })
        local items = {}
        -- ui.detail holds 20 rows, so a longer list gives its last one to what was left out.
        local shown = if #teams > 20 or teams.truncated then 19 else #teams
        for index = 1, shown do
            local team = teams[index]
            local name = if team.value == "" then "No team" else team.value
            table.insert(items, { label = name, value = total(team) })
        end
        if shown < #teams or teams.truncated then
            table.insert(items, { label = "More teams", value = "not shown here" })
        end
        if #items == 0 then
            return ui.text("No running instances", { color = "dim" })
        end
        return ui.column({
            ui.text("Running cost by team", { color = "dim" }),
            ui.detail(items),
            padding = 8,
            gap = 4,
        })
    end,
})

cd.layout(ui.column({
    ui.part("toolbar"),
    ui.panel("running_cost", { size = 200 }),
    ui.row({ ui.part("sidebar"), ui.part("table"), ui.part("inspector") }),
    ui.part("status_bar"),
}))

cd.table({
    columns = { "name", "state", "type", "tag:Team", "price_hour" },
    sort = { column = "price_hour", descending = true },
})
