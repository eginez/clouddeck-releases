# Provider extensions: host notes

Extensions are native libraries (`.so` on Linux, `.dylib` on macOS, `.dll` on Windows)
loaded at runtime from a folder containing an `extension.toml`. There is no sandbox: an
extension runs with the user's permissions. Capabilities in the manifest limit what the
host's helpers do, not what the library can do itself.

## Writing an extension

Extension crates depend on `clouddeck-extension-api` from git, pinned to the tag for the API version
you build against:

```toml
[dependencies]
clouddeck-extension-api = { git = "https://github.com/eginez/clouddeck", tag = "extension-api-v16" }
```

- There is one tag per API version: `extension-api-v<N>`, where `<N>` is `API_VERSION` in
  `crates/clouddeck-extension-api/src/lib.rs`. `scripts/extension-api-tag.sh` prints the expected tag,
  and given a tag it fails unless the tag matches.
- The API is not published to crates.io. Only the latest API version is supported, so an extension
  built against an older tag is refused with a rebuild message.
- Build the crate as a `cdylib` with `panic = "unwind"`. A library that reports `panic=abort` is
  refused at load.
- The host creates one `Extension` per loaded library, on its first call. It calls
  `Extension::provider(id)` on every request, and the returned provider is dropped when that request
  ends. A provider therefore starts with no state on each call. Anything that must survive between
  calls (a token cache, a client, a session, or cached dynamic `Actions::options()` results)
  belongs in the `Extension` struct, which is shared by all calls and must be `Send + Sync`.

## The Provider traits

`Provider` is split into six traits in `clouddeck-provider-api`. `Browse` (connections, dimensions,
kinds, list, describe, console_url, fields, inspector) is required and is the supertrait of `Provider`.
`Auth`, `Config`, `Actions` and `Pricing` are optional: `Provider::auth()`, `Provider::config()`,
`Provider::actions()` and `Provider::pricing()` return `None` by default, and the host then behaves as
if the provider had no sign-in, no settings, no actions and no prices. Return `Some(self)` from those accessors to opt in.

A row is identified by its provider, its connection and its resource id, so two connections may list
the same id. The host runs a row's actions on that connection, and Open in Console asks
`console_url` for it; return `None` when there is no page, and the host says so.

`Connection::account_id` is optional. Set it to the cloud's stable id of the account a connection
reaches (an account number, a project id) when you know it without a network call. The host shows a
resource that several connections with one id list only once, and names all of them. Leave it out
and every connection's rows are shown.

The host also tells a person which account each row came from: the `account` field, built from the
connection's `display_name` and `account_id` (or its `id` where those do not tell two accounts
apart). It is the table's Account column, the `account:` search term and what confirmations show,
so a provider declares nothing for it. `account` is a reserved field id: the host ignores a
declaration of it and replaces any value a row carries.

`Actions` exposes `actions`, `prefill`, `options`, `validate` and `run` using request structs
(`PrefillRequest`, `OptionsRequest`, `ValidateRequest`, `RunRequest`) and returning `RunOutcome`
(`Single(ActionOutput)` or `Batch(Vec<ActionResult>)`). Because `Extension::provider(id)` returns a
fresh provider per call, cache expensive dynamic `options()` lookups on the shared `Extension`
struct rather than on the provider value.

### Pricing

`Pricing::prices(cx, &PricingRequest)` returns hourly prices for what the provider can launch, as a
map from choice id to `Price` (`amount`, `currency`, `unit`, optional `basis` such as "on-demand
Linux"). For instance types the choice id is the instance type name, which is the option value the
launch form uses. `PricingRequest` carries the connection, the kind and, when prices differ by
region, the region. Leave out choices you have no price for; a provider that quotes no prices keeps
`pricing()` as `None`, and the form then shows no price. An error means no prices, never a
placeholder. Return an error when a fetch fails, not an empty map: the host stores an empty map like
any other answer, but asks again a few minutes after an error.

The host owns the cache, so a provider keeps none. Prices are stored under the host's data directory
per provider, connection, region and kind, and are good for seven days. A fresh entry is served with
no provider call. An expired one is served at once and refreshed on a background thread, one refresh
at a time per key; a failed refresh keeps the old prices. The launch form appends the price to the
option's detail text (for example `$0.0416/hr`) for every option whose value has a price. The first
fetch for a key happens while the form loads that argument's options; if it fails the options show
without prices.

`Pricing::resource_prices(cx, &ResourcePricingRequest)` answers what listed resources cost, for the
`price_hour`, `price_currency` and `price_basis` fields the host puts on rows. The request holds the
`PricingRequest` (`scope`), the rows exactly as `list` returned them (`resources`) and what `prices`
returned for that scope from the host's cache (`prices`). Return a `Price` per resource id, stating
the running rate and, in `basis`, what it assumes. Only the provider knows how a resource is billed,
so leave out every one it would have to guess, such as a licensed platform, dedicated tenancy or
spot; keep whatever `list` must record to decide that in the row's own prefixed fields. The host
asks only when a column, search, sort or panel uses a price, after the rows are shown, once per
connection and region. The method is optional: by default it is unsupported, and the rows stay
blank.

### Declaring what is particular to your cloud

Two optional declarations tell CloudDeck about label keys and inspector sections of your own:

- `KindInfo::system_label_prefixes` lists the prefixes of the label keys your cloud sets itself.
  Those labels are shown on the resource but are not offered as search fields.
- `InspectorSectionDef::pairs` names a List field whose entries are maps with `key` and `value`
  text. The section lists those pairs under its title, with their count, instead of rows.

## Boundary format

- Requests and responses cross `clouddeck_call` as MessagePack in the map form with field names
  (`rmp_serde::to_vec_named`). Each buffer starts with one format byte (`1` for MessagePack). A
  buffer with any other first byte is refused with a "rebuild" message instead of being decoded.
- Fields are named on the wire, so unknown fields are ignored and missing fields take their serde
  default. `#[serde(skip_serializing_if)]`, `#[serde(flatten)]`, `#[serde(untagged)]` and tagged
  enums all work on types that cross the boundary.
- Host and extension are built against the same `API_VERSION`, which is 16 for this format.
  Manifests and host state files are still JSON and TOML and are unaffected.
- Rows cross the boundary as `Resource` (`id`, `name`, `state`, `region`, `location`, `created`,
  `labels` and `fields: BTreeMap<FieldId, Value>`). `Browse::describe` returns a `Resource` and
  `Browse::console_url` takes `&Resource`.
- Kind id `vm` (`CommonKind::Vm`) carries the common fields `type`, `private_ip` and `public_ip`.
  A field id is either a Resource header name, a common field of a common kind, or prefixed with
  the provider id and a dot, for example `aws.vpc`. The host refuses a provider whose kind or field
  ids break these rules, naming the id.

## Failures and account status

CloudDeck shows each account's state from two things the provider already reports:
`Auth::auth_status` and the `ErrorKind` of the failures in `ListResult`. A failure's `cell`
names the region it concerns; an empty `cell` means the whole account.

- `message` is shown as it is. Leave it as `ErrorKind::default_message` (`ProviderError::of`)
  to get CloudDeck's general wording, which names `ProviderInfo::name`.
- `missing_permission` is optional. Set it on a `Permission` failure when the cloud says which
  permission was lacking, and CloudDeck offers to show it.
- A region that is not enabled for the account is not a failure: leave it out of `failures`.

## Loading

- Discovery reads `extension.toml` and the host state file only. Host state (enabled, grants,
  crash count) lives in `~/.config/clouddeck/extension-state/<id>.json`, outside the extension
  folder; a `state.json` shipped inside an extension folder is never read. No library is loaded
  until a provider is first used.
- An extension whose `api_version` differs from CloudDeck's is refused with a "Rebuild <id> for
  CloudDeck <version>" message.
- A library that reports `panic=abort` is refused. Panics must unwind so they can be turned into
  provider errors at the boundary.
- Updates and removals take effect on restart. Libraries are never unloaded.
- Crash-loop guard: a load is recorded as a pending launch until the library answers its first
  call, which also clears the crash count. A session that ends before that answer (a crash, a
  force-quit, a kill) counts as a crash, unless the app quit cleanly through
  `ProviderRegistry::shutdown`. After two such sessions in a row the extension is disabled and
  its library is not loaded. The first-run and Plugins windows then offer "Turn back on", which
  clears the count and loads it again.

## Bundled extensions

- First-party extensions ship in `extensions-bundled` beside the executable (inside the macOS app
  at `Contents/PlugIns/extensions-bundled`). Only ids in `FIRST_PARTY_BUNDLED` are accepted there.
- They get bundled trust: the external-extensions gate and capability grants do not apply.
- On macOS and Linux, every folder from `extensions-bundled` down to the library, and the
  library itself, must be owned by the user running CloudDeck or by root and must not be
  writable by group or others. Folders above `extensions-bundled` are not checked.
- On Windows, the ZIP ships `extensions-bundled/<id>/<id>.dll` beside `clouddeck.exe`. Extract it
  into a private folder on a fixed local NTFS volume. When locating `extensions-bundled`,
  CloudDeck resolves only the running executable's path once (so starting through a directory
  junction or an executable symlink still finds the real installation folder), and then checks
  ownership and permissions along the resolved path, refuses junctions and other reparse points,
  and holds the checked files open while loading. User-installed extension folders are not resolved
  this way. If it refuses a path, reinstall into a trusted folder rather than loosening
  permissions. See [Windows extension trust](design/windows-extension-trust.md).
- Threat model: this protects against other local users planting a library. It does not protect
  against code already running as the same user, which could equally replace the `clouddeck`
  executable. Root ownership is not required because the in-app updater runs as the user and
  replaces the app folder, including `extensions-bundled`.
- Requiring root-owned bundled files is possible only once a privileged installer exists.

## Managing extensions

`clouddeck extension <command>` manages folders under `~/.config/clouddeck/extensions/`:

- `install <id>` installs an extension listed in the signed extension index. It needs the index.
- `install <https://github.com/owner/repo> [--trust-key <base64>]` installs from a GitHub
  repository. A repository that is not in the index needs `--trust-key` with its author's public
  key. If the index cannot be fetched (for example a 404), `--trust-key` is the only way to install
  from a repository; without it the install is refused.
- `update <id>` installs a newer release from the recorded repository. Nothing updates on its own.
  If the index cannot be fetched, the update is checked against the author key pinned at install.
- `dev <path>` installs a local folder as a development extension. It is copied, not linked.
- `list`, `enable <id>`, `disable <id>`, `remove <id>`.

Install and update fetch the platform asset of the latest GitHub release, check its sha256, and
verify the ed25519 signature of `manifest.json` against the author's key before anything is
unpacked. The old folder is renamed aside before the new one is renamed into place, and restored if
that second rename fails. A `state.json` in the archive is ignored.

- Author keys are pinned per extension id on first install. A release signed by a different key
  is refused. Rerun with `--accept-new-key <base64>` only after you have checked the change; that
  disables the extension until you enable it again.
- Installed extensions start disabled. `enable` is refused in this build: enabling external
  extensions stays off until security review B closes.
- `remove` deletes the folder and keeps the author key pin, so a reinstall cannot silently change
  keys. Enable, disable, install, update and remove take effect on restart.
- To reset the pin on purpose, run `remove <id>`, then delete
  `~/.config/clouddeck/extension-state/<id>.json`. The next install pins the author key you offer
  (from the index or `--trust-key`), so check who now publishes the extension first. Deleting the
  file also clears the enabled and dev flags, granted capabilities and crash counts.
- Install, update, dev and remove hold a lock at `~/.config/clouddeck/extension-state/.install.lock`.
  A second one started while the first runs is refused. If no operation is running, a leftover
  lock file is harmless.
- Extensions are not sandboxed. Install only from authors you trust.

## Resource ids and state

`describe(connection, kind, id)` receives only the connection, the kind and a `ResourceId`. It has no
zone, region or other scope. If a cloud's names are unique only within a parent (GCP names are unique
per zone), encode the parent in the id, for example `zone/name` (`us-east1-b/web-1`).

- `Instance.id` must equal the `ResourceId` that `describe` receives for that resource. `describe`
  must accept every id that `list` returns.
- Ids must be unique within a connection. Use the parent-qualified form whenever the bare name
  is not.
- For an id it does not know, `describe` returns an error of kind `NotFound` or `Unsupported`.

`StateKind` maps a provider's states as follows:

- `Terminated` means gone for good: it cannot be started again.
- A state the provider calls "terminated" but that can be started again maps to `Stopped`. GCP's
  `TERMINATED` is an example: it is a stopped VM, so it maps to `Stopped`, with `raw` set to
  `TERMINATED`.
- Keep the provider's own text in `State.raw`, whichever kind it maps to.

## Selections and dimension trees

A dimension value with `parent: None` is a root. A value with `parent: Some(p)` is a child of `p`.
Values form a forest: parents must exist and there must be no cycles.

`parent` is only looked up among the values of the same dimension. A hierarchy that crosses
dimensions cannot be expressed, so a cloud whose zones sit inside regions puts both in one dimension.
GCP's zones are one dimension, `zone`, with regions as roots and zones as children:

```rust
Dimension {
    id: "zone".into(),
    label: "Zone".into(),
    multi: true,
    optional: true,
    values: vec![
        DimValue { id: "us-east1".into(), label: "us-east1".into(), parent: None, default: false },
        DimValue {
            id: "us-east1-b".into(),
            label: "us-east1-b".into(),
            parent: Some("us-east1".into()),
            default: false,
        },
    ],
    status: ListStatus::Current,
}
```

`status` says how far the list can be trusted. A provider that has to ask a service for it returns
what it has at once with `Refreshing`, and the app asks again until the answer is in; it returns
`Incomplete` with the reason when the list may be missing values. `dimensions()` should not wait for
the network. CloudDeck saves the last `Current` list for each connection and shows its values while a
later answer is `Refreshing`, `Incomplete` or an error, so a provider does not need to keep its own.

The `ArgOptions` that `Actions::options` returns for a dynamic choice carry the same `status`, with
the same meaning. `options()` should not wait for the network when it can return a list at once with
`Refreshing`; the launch form asks again while the list is `Refreshing`, keeps what the user picked,
and shows the reason when it is `Incomplete`. Leaving `status` out means `Current`. CloudDeck does
not save these lists.

The selection key is the value id of a zone or a region, so `zone = [us-east1]` lists every zone in
that region and `zone = [us-east1-b]` lists that one zone. Do not add a separate `region` dimension
next to `zone`: nothing can link the two trees.

- Selecting a parent selects all of its descendants. `region = [us]` lists everything under `us`,
  including `us-east` when that is a child of `us`.
- Selecting a child alone lists only that child's resources. Its parent is implied for identity and
  labelling, but it does not widen the listing.
- Selecting a parent together with some of its children lists the same resources as selecting the
  parent alone.
- `list()` works at the finest level. The provider expands a selection into finest-level cells
  internally, and no resource is listed under two finest-level values.
- `CellFailure.cell` names the finest-level values that failed. Every value it names must be covered
  by the selection: either selected itself or a descendant of a selected value.
- A failure that applies to the whole call, not to particular values (the API is unreachable, the
  credentials expired), is a `CellFailure` whose `cell` is an empty `Selection`. The conformance kit
  accepts it, and the kit does not check it against the selection. Name values in `cell` only when
  those values failed.

The conformance kit checks these rules for every hierarchical dimension and every kind: parents exist,
there are no cycles, finest-level leaves list disjoint resources, a parent lists exactly the union of its children,
a parent with its children equals the parent alone, and failure cells are covered by the selection and
are not parents. Which resource belongs to which value is the provider's business, so the kit cannot
check that a child's resources are the right ones, only that they are consistent with the tree.

## Secrets

Extensions keep refresh tokens and API tokens with `Host::set_secret` and read them back with
`Host::secret`. Do not write them to the data directory or to settings. Secrets are stored per
extension under a key the extension chooses:

```rust
host.set_secret("refresh-token", Some(token.as_str()))?;
let token = host.secret("refresh-token");
host.set_secret("refresh-token", None)?; // on sign-out
```

In a cdylib extension, this build has no secret store yet. `secret` always returns `None`, and
`set_secret` returns an error (or a "secrets capability is not granted" error when the capability is
not granted). An extension
must still behave correctly in that case: treat a missing token as signed out, and ask the user to
sign in again when a token cannot be stored.

## Settings

A provider declares the settings it reads in two places that must match: the `settings` method of
the `Config` trait (the source of truth) and `[[settings]]` tables in `extension.toml`:

```toml
[[settings]]
key = "display_name"
label = "Display name"
kind = "text"
default = "Default"

[[settings]]
key = "timeout_secs"
label = "Request timeout"
kind = "duration_secs"
default = 30
min = 5
max = 120
```

Kinds are `text`, `path`, `folder`, `bool`, `number` (with optional `min`/`max`), `duration_secs` (whole
seconds, optional `min`/`max`), `choice` (with `options = [{ value = "...", label = "..." }]`), and
`secret`. A `folder` is a directory: empty means unset, and otherwise it is an absolute path or starts
with `~/`. The host expands `~/` before the extension reads it. A typed or pasted path may be
quoted or start with `~\`, and the host stores it unquoted with `~/`. A missing directory is flagged
without refusing the value. To offer the folder on the welcome window too, set
`onboarding.folder_setting` to its key; `onboarding.folder_files` lists file names of which a usable
folder has at least one, and a typed path to one of them stands for its folder. A `secret` is declared only so the host can refuse it: it has no default, and this build
has no secret store to save it in.

Keys use lowercase letters, digits, `_`, `.` and `-`; the `clouddeck.` prefix is reserved for the host.
Each extension sees only its own declared keys through `Host::setting(key)`;
a key it did not declare, or another extension's key, returns `None`. Values are stored in the host
settings file under `providers.<extension id>.<key>`, and a missing value falls back to the default.

The host checks the manifest against `settings()` when the library loads. It refuses an extension
whose settings cannot be read or do not match. Extension authors can use
`conformance::check_manifest_settings` with the definitions from `Config::settings()` and the manifest.
When the user changes a setting, the host calls `settings_changed` with the changed keys, so the
provider can drop caches built from them.

## Onboarding

A sign-in method's form is the list of its settings. `AuthMethod.settings` names the keys of
declared settings the method's connect form shows, and `AuthMethod.description` is an optional line
shown above them:

```rust
AuthMethod {
    id: "profile".into(),
    label: "Profile in a folder".into(),
    description: Some("Pick a config folder and a profile in it".into()),
    settings: vec!["config_dir".into()],
}
```

The core draws those settings with the same rows as the Settings window and saves them through the
provider settings store, which fires `settings_changed`. Then it calls `begin_auth`. A failure comes
back as a `ProviderError` with its message and advice. `AuthStep::Prompt`, `OpenUrl` and `DeviceCode`
stay for one-off steps such as a code to type or a browser to open. Conformance checks that auth
method ids are unique and that every key in `settings` is declared by `settings()`.

The app draws one Connect window for every provider with `auth()`, from its `auth_methods()` and
these settings. The workspace's current connection for that provider, if any, is passed as
`AuthInput.connection`.

## Deadlines

Each provider call runs on its own thread. When the deadline passes the call returns a timeout
and the extension's `cancelled()` answers true; the library itself cannot be interrupted.

Check for cancellation and deadline before each network request, and pass the time left as the
request timeout. `Call::remaining()` returns `None` when the call has no deadline and zero once
the deadline has passed. The helper below returns a timeout error when the host has cancelled the
call or the deadline has passed:

```rust
use std::time::Duration;

use clouddeck_provider_api::{Call, ErrorKind, ProviderError};

const MAX_REQUEST: Duration = Duration::from_secs(30);

fn request_timeout(cx: &Call<'_>) -> Result<Duration, ProviderError> {
    if cx.host.cancelled() {
        return Err(ProviderError::of(ErrorKind::Timeout));
    }
    match cx.remaining() {
        Some(left) if left.is_zero() => Err(ProviderError::of(ErrorKind::Timeout)),
        Some(left) => Ok(left.min(MAX_REQUEST)),
        None => Ok(MAX_REQUEST),
    }
}
```

Call `request_timeout` before each request and pass the result as the HTTP client's timeout.

## macOS

- Libraries that CloudDeck's own downloader fetches must not carry the quarantine attribute,
  or Gatekeeper blocks them when loaded.
- Apple silicon requires at least an ad-hoc code signature on the library.
- If CloudDeck is notarized with the hardened runtime, it needs the
  `com.apple.security.cs.disable-library-validation` entitlement to load third-party libraries.
- The loader has been checked on Linux only. Verify on macOS arm64 before relying on it. Run the
  extension-host-macos workflow (workflow_dispatch) to check.
