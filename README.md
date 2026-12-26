# CloudDeck

**Your AWS and Google Cloud instances in one window.**

Search, inspect, start and stop machines across both clouds, many accounts and
many regions, in a fast native desktop app. Reshape the window with a short Lua file that you,
or your coding agent, can edit.

It runs on macOS (Apple silicon), Linux (x86_64) and, as a preview, Windows
(x86_64).

![AWS and Google Cloud instances in one CloudDeck table, grouped by provider](docs/images/multi-provider-light.png)

This repository is CloudDeck's public home: downloads, license, website and
user docs.

## Download

- **macOS:** `brew install --cask eginez/clouddeck/clouddeck`
- **Linux:** `brew install eginez/clouddeck/clouddeck`
- **Windows (preview):** `scoop bucket add clouddeck https://github.com/eginez/clouddeck-releases`,
  then `scoop install clouddeck/clouddeck`
- **Any platform:** grab a build from the [Releases](https://github.com/eginez/clouddeck-releases/releases) page.
  The app's updater checks here too.

The macOS app is not notarized yet. If macOS blocks the first launch of a build you
downloaded by hand, open System Settings → Privacy & Security and choose Open Anyway.
The Homebrew cask does this for you.

Want to look around first? Run `clouddeck --demo` for fake data and no cloud account.
It uses the default window, not your `init.lua`.

## Many providers, one table

Most consoles show you one cloud, one account and one region at a time.
CloudDeck shows all the AWS accounts and Google Cloud projects you tick together,
across the regions you choose. Add or remove accounts with ⌘P (Ctrl+P on Linux and
Windows).

- **You can see whose machine it is.** Every row names its account, and so do
  confirmations. Search with `account:prod`.
- **Failures are visible.** If an account can't be listed, the status bar says so, and
  the last good rows stay, marked with their age.
- **Estimated hourly price** for AWS instances: add the `price_hour` column or search
  `price_hour:>0.5`. It is the on-demand rate, without discounts, disks or traffic.

- **Providers are plugins.** AWS and Google Cloud ship as built-in extensions
  and load at the same time. An instance from either cloud lands in the same
  table, with the same columns, search and inspector.
- **One search across all of them.** `state:running`, `type:t3.*`,
  `tag:Team=payments` and plain words work the same way whatever cloud a
  machine lives in.
- **Same inspector, any cloud.** A Compute Engine VM reads like an EC2 instance, and
  you copy an ID or open the console the same way for both.

![The same mixed fleet in the dark theme](docs/images/multi-provider-dark.png)

The provider API is documented in [docs/extensions.md](docs/extensions.md).
Installing third-party plugins is still switched off.

## A view you write in Lua

CloudDeck's window is described by an `init.lua` file in your config folder.
Save it and the window updates live. If an edit has a mistake, CloudDeck
keeps the last working version and writes the error next to the file.

| Default window | After a few lines of Lua |
| --- | --- |
| ![Default layout: sidebar, table, inspector on the right](docs/images/view-default.png) | ![Lua layout: no sidebar, rows grouped by zone, inspector docked below](docs/images/view-lua.png) |

The right-hand window comes from this `init.lua`: sidebar removed, fewer
columns, rows grouped by location and the inspector docked under the table.

```lua
-- Drop the sidebar and dock the inspector under the table
cd.layout(ui.column {
    ui.part("toolbar"),
    ui.row { ui.column { ui.part("table"), ui.part("inspector") } },
    ui.part("status_bar"),
})

cd.table({
    columns = { "name", "state", "type", "location", "private_ip" },
    sort = { column = "name", descending = false },
    group_by = "location",
})
```

More of what the file can do:

```lua
-- Or keep the inspector beside the table, as in the default window
cd.layout(ui.column {
    ui.part("toolbar"),
    ui.row { ui.part("table"), ui.part("inspector") },
    ui.part("status_bar"),
})

-- Pick the columns and default sort
cd.table({
    columns = { "name", "state", "type", "location", "private_ip" },
    sort = { column = "name", descending = false },
})

-- A saved view in the sidebar: running machines, grouped by location
cd.view("running", {
    query = "state:running",
    columns = { "name", "type", "location", "private_ip" },
    group_by = "location",
})

-- Show your own tags first in the AWS inspector
cd.inspector({
    provider = "aws",
    add = { { title = "Ownership", fields = { { "Team", "tag:Team" }, { "Owner", "tag:Owner" } } } },
    sections = { "Ownership", "Network", "Instance", "Tags" },
})

-- Your colours and your shortcuts
cd.theme({ dark = { accent = "#5b8def" } })
cd.keymap.set("secondary-c", "resource.copy_id", { context = "InstanceTable" })
```

### Your own panels

Put live counts, tables and buttons anywhere in the window. This strip above the table
counts running and stopped machines; click a count to filter the table to it.

```lua
cd.panel("summary", {
    render = function(ctx)
        local running = cd.query { where = "state:running", count = true }
        local stopped = cd.query { where = "state:stopped", count = true }
        return ui.row {
            ui.tiles {
                { label = "Running", value = running, color = "run", run = { search = "state:running" } },
                { label = "Stopped", value = stopped, run = { search = "state:stopped" } },
                grow = true,
            },
            ui.button { ui.text("Copy ID"), run = "resource.copy_id" },
            gap = 12,
            padding = 12,
        }
    end,
})

cd.layout(ui.column {
    ui.part("toolbar"),
    ui.panel("summary", { size = 100 }),
    ui.row { ui.part("sidebar"), ui.part("table"), ui.part("inspector") },
    ui.part("status_bar"),
})
```

Panels can't reach your files, the network or your credentials, and actions such as stop
and terminate still ask you to confirm. For a whole window restyled this way, see
[`examples/configs/classic-desktop`](examples/configs/classic-desktop/init.lua). `clouddeck docs`
writes the full reference next to your config.

Two more examples: [`accounts-panel`](examples/configs/accounts-panel/init.lua) lists every account
with buttons to act on it, and [`running-cost`](examples/configs/running-cost/init.lua) adds up the
estimated hourly price by team.

- **Layout, columns, saved views, inspector sections, theme and key bindings**
  all live in that one file.
- **Live.** Save the file and the window updates. A mistake keeps the last working
  version.
- **Undoable.** Every working version is saved. `clouddeck rollback` lists and restores
  them.
- **Shareable.** `clouddeck import <git url>` tries someone else's config, and keeps
  yours to go back to.

## A command line made for your agent

Say how you want the window to look. Your agent uses the `clouddeck` CLI to learn the
config, write it and check its own work, without opening the app.

| Command | What the agent gets |
| --- | --- |
| `clouddeck docs` | An `AGENTS.md` guide and typed `cd.d.luau` next to your config |
| `clouddeck fields`, `clouddeck commands` | The provider fields it can use and the commands it can bind to keys |
| `clouddeck check --json` | Each mistake with its file, line and a clear message, so it can fix it and try again |

## License and docs

- **License:** see [LICENSE.md](LICENSE.md). For a commercial license,
  [open a request](https://github.com/eginez/clouddeck-releases/issues/new?template=commercial-license.yml).
- **Website:** the source of [clouddeck.dev](https://clouddeck.dev) lives in `website/`.
- **Docs:** [extensions](docs/extensions.md), [troubleshooting](docs/troubleshooting.md),
  [release notes](docs/release-notes/).
