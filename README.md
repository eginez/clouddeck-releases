# CloudDeck

**Every cloud, one window. Shaped the way you work.**

CloudDeck is a fast, native desktop app for finding and inspecting your cloud
instances. It loads several cloud providers side by side, so your AWS and
Google Cloud machines sit in one searchable table. The whole view can be
rearranged with a short Lua file that you, or your coding agent, can edit.

It runs on macOS (Apple silicon), Linux (x86_64) and, as a preview, Windows
(x86_64). It keeps no credentials of its own.

![AWS and Google Cloud instances in one CloudDeck table, grouped by provider](docs/images/multi-provider-light.png)

This repository is CloudDeck's public home: downloads, license, website and
user docs.

## Download

- **macOS:** `brew install --cask eginez/clouddeck/clouddeck`
- **Linux:** `brew install eginez/clouddeck/clouddeck`
- **Any platform:** grab a build from the [Releases](https://github.com/eginez/clouddeck-releases/releases) page.
  The app's updater checks here too.

Want to look around first? Run `clouddeck --demo` for fake data and no cloud account.

## Many providers, one table

Most consoles show you one cloud, one account and one region at a time.
CloudDeck shows them all together.

- **Providers are plugins.** AWS and Google Cloud ship as built-in extensions
  and load at the same time. An instance from either cloud lands in the same
  table, with the same columns, search and inspector.
- **One search across all of them.** `state:running`, `type:t3.*`,
  `tag:Team=payments` and plain words work the same way whatever cloud a
  machine lives in.
- **Your sign-ins, not ours.** Each provider uses the credentials you already
  have: AWS profiles and SSO from `~/.aws/config`, and your Google Cloud
  sign-in. A region or project that fails doesn't hide the others.
- **Same commands everywhere.** Copy an ID, open the console, or connect to a
  machine, all with the same shortcuts and wording for every provider.

![The same mixed fleet in the dark theme](docs/images/multi-provider-dark.png)

The provider API is documented in [docs/extensions.md](docs/extensions.md).
Installing third-party plugins is still switched off.

## A view you write in Lua

*Coming in the next release.*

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

- **Layout, columns, saved views, inspector sections, theme and key bindings**
  all live in that one file.
- **Built for coding agents.** `clouddeck docs` writes an `AGENTS.md` and a
  typed `cd.d.luau` next to your config, so an agent can read what's
  possible and edit the file for you. `clouddeck check` validates a config
  without opening the window.
- **Safe by design.** The config runs in a sandboxed Luau interpreter, capped
  at one second and 64 MB. It describes the view; it cannot touch your files, your
  network or your cloud.
- **Easy to undo.** Every working version is saved, and a reset keeps a
  timestamped copy of your file before restoring the defaults.

## License and docs

- **License:** see [LICENSE.md](LICENSE.md). For a commercial license,
  [open a request](https://github.com/eginez/clouddeck-releases/issues/new?template=commercial-license.yml).
- **Website:** the source of [clouddeck.dev](https://clouddeck.dev) lives in `website/`.
- **Docs:** [extensions](docs/extensions.md), [troubleshooting](docs/troubleshooting.md),
  [release notes](docs/release-notes/).
