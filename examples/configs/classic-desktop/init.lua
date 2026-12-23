-- Classic desktop: grey surfaces, a navy accent and dense columns, in the style
-- of a late-1990s desktop. Copy to your CloudDeck config directory as init.lua.

cd.theme({
    radius = 0,
    light = {
        page = "#808080",
        win = "#ffffff",
        chrome = "#c0c0c0",
        side = "#c0c0c0",
        panel = "#c0c0c0",
        surf = "#ffffff",
        line = "#808080",
        line2 = "#a0a0a0",
        text = "#000000",
        dim = "#262626",
        faint = "#404040",
        hover = "#dcdcdc",
        sel = "#000080",
        seltext = "#ffffff",
        selbar = "#000080",
        accent = "#000080",
        run = "#008000",
        runtext = "#005a00",
        stop = "#606060",
        warn = "#808000",
        warntext = "#4d4000",
        err = "#a00000",
        tagbg = "#d4d0c8",
        badge = "#000080",
    },
    dark = {
        page = "#000000",
        win = "#242424",
        chrome = "#3c3c3c",
        side = "#353535",
        panel = "#353535",
        surf = "#444444",
        line = "#707070",
        line2 = "#5a5a5a",
        text = "#f0f0f0",
        dim = "#d0d0d0",
        faint = "#b8b8b8",
        hover = "#404040",
        sel = "#1f2f6e",
        seltext = "#ffffff",
        selbar = "#8ea2ff",
        accent = "#8ea2ff",
        run = "#40c040",
        runtext = "#80e080",
        stop = "#a0a0a0",
        warn = "#d0c040",
        warntext = "#e8d860",
        err = "#ff8080",
        tagbg = "#444444",
        badge = "#31429a",
    },
})

cd.table({
    columns = { "name", "state", "type", "private_ip", "location", "id" },
    sort = { column = "name", descending = false },
    group_by = "none",
})

cd.view("running", {
    query = "state:running",
    columns = { "name", "type", "location", "private_ip", "public_ip" },
    sort = { column = "name", descending = false },
})

cd.view("stopped", {
    query = "state:stopped",
    columns = { "name", "id", "type", "location", "created" },
    sort = { column = "name", descending = false },
})

cd.keymap.set("f5", "fleet.refresh")
cd.keymap.set("secondary-shift-p", "palette.open")
cd.keymap.set("secondary-1", "filter.running")
cd.keymap.set("secondary-2", "filter.stopped")
cd.keymap.set("secondary-0", "filter.clear")

local function counts_by_provider(where)
    local counts = {}
    for _, group in ipairs(cd.query({ where = where, group_by = "provider", limit = 12 })) do
        counts[group.value] = group.count
    end
    return counts
end

cd.panel("totals", {
    render = function(ctx)
        local providers = cd.query({ group_by = "provider", limit = 12 })
        if #providers == 0 then
            return ui.text("No instances yet", { color = "dim", padding = 8 })
        end
        local running = counts_by_provider("state:running")
        local stopped = counts_by_provider("state:stopped")

        local tiles = { grow = true }
        local rows = { grow = true }
        local all_running, all_stopped, all = 0, 0, 0
        for i, group in ipairs(providers) do
            local name = group.value
            local up = running[name] or 0
            local down = stopped[name] or 0
            tiles[i] = { label = name, value = group.count, run = { search = "provider:" .. name } }
            rows[i] = { label = name, value = up .. " up, " .. down .. " off" }
            all_running += up
            all_stopped += down
            all += group.count
        end

        local shares = {
            grow = true,
            { value = all_running, color = "run" },
            { value = all_stopped, color = "stop" },
            { value = all - all_running - all_stopped, color = "warn" },
        }

        if ctx.size ~= "wide" then
            return ui.row { gap = 8, padding = 8, ui.tiles(tiles), ui.bar(shares) }
        end
        return ui.row {
            gap = 12,
            padding = 8,
            ui.tiles(tiles),
            ui.detail(rows),
            ui.bar(shares),
            ui.table {
                grow = true,
                where = "state:stopped",
                columns = { "name", "state" },
                sort = { field = "name" },
                limit = 3,
                on_select = true,
            },
        }
    end,
})

-- The inspector beside this column of commands shows details of the selection.
cd.panel("commands", {
    render = function()
        return ui.column {
            gap = 8,
            padding = 8,
            ui.text("Selection", { color = "dim" }),
            ui.button { "Start", border = "raised", run = "resource.start" },
            ui.button { "Stop", border = "raised", run = "resource.stop" },
            ui.button { "Restart", border = "raised", run = "resource.restart" },
            ui.button { "Terminate", border = "raised", run = "resource.terminate", color = "err" },
            ui.button { "Copy ID", border = "raised", run = "resource.copy_id" },
            ui.button { "Console", border = "raised", run = "resource.open_console" },
        }
    end,
})

cd.panel("status_bar", {
    render = function(ctx)
        local notice = ctx.load_error ~= "" and ctx.load_error or ctx.notice
        return ui.row {
            gap = 12,
            padding = 4,
            ui.button { ctx.profile, run = "connection.switch" },
            ui.button { ctx.region, run = "scope.switch" },
            ui.text(ctx.shown .. " of " .. ctx.total .. " shown", { color = "dim" }),
            ui.text(notice, { color = "warntext" }),
            ctx.failed_regions > 0
                    and ui.button { "Retry failed regions: " .. ctx.failed_regions, run = "fleet.retry_failed" }
                or ui.row {},
            ui.row { grow = true },
            ui.text(ctx.status, { color = "dim" }),
            ui.text(ctx.updated, { color = "dim" }),
            ui.button { ui.icon("refresh-cw"), "Refresh", run = "fleet.refresh" },
            ui.button { "Sidebar", run = "sidebar.toggle" },
            ui.button { "Details", run = "inspector.toggle" },
        }
    end,
})

cd.layout(ui.column {
    ui.part("toolbar"),
    ui.panel("totals", { size = 130 }),
    ui.row {
        ui.part("sidebar"),
        ui.part("table"),
        ui.part("inspector"),
        ui.panel("commands", { size = 160 }),
    },
    ui.part("status_bar"),
})
