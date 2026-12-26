# Troubleshooting

CloudDeck reads profiles from `~/.aws/config` and loads EC2 through the AWS
SDK, using the standard AWS sign-in cache. CloudDeck never stores credentials.
Most fixes happen in your AWS configuration or on the Connect screen. The
messages below are shown as written in the app.

Shortcuts use ⌘ on macOS and Ctrl on Linux.

## Expired SSO sign-in

Shown in the fleet failure popover:

> Your AWS sign-in has expired or is no longer valid. Sign in again, then retry.

On the Connect screen:

> The selected profile's browser session has expired. Sign in again and retry.

Sign in from CloudDeck:

1. Open `Switch Profile…` (⌘P) and choose `Connect an account…`.
2. Select the profile and choose `Sign in with browser`.
3. Retry the load.

If a profile that worked earlier fails with a generic `EC2 DescribeInstances
failed.` message, sign in from the Connect screen first.

## AccessDenied or permission errors

Shown in the fleet failure popover:

> The selected profile or role is not allowed to make this request. Check the IAM permissions for that profile or role, then retry.

On the Connect screen, the title is `AWS access is restricted`, with:

> AWS confirmed your identity, but this profile cannot describe EC2 in the selected region.

The profile or role needs read access to EC2 in the region you selected:

> EC2 DescribeInstances was denied. Verify the selected profile has ec2:DescribeInstances permission.

Identity checks need `sts:GetCallerIdentity`. If that call is denied, CloudDeck
reports:

> AWS identity access was denied. Verify sts:GetCallerIdentity permission.

## A region is missing from the picker

CloudDeck asks each profile which regions its account has enabled, with
`ec2:DescribeRegions`. The permission is optional. It saves the answer and shows
it at once next time, while asking again in the background. The first time, the
picker shows a built-in list until the answer arrives.

If the call is denied, takes too long or fails, the picker says `This list may
be incomplete` and why, and keeps the saved list, or the built-in one, which has
no opt-in regions. Grant `ec2:DescribeRegions` to see every enabled region.
The launch form shows the same note under its region choice; it does not use the
saved list, so while the call fails it offers the built-in one.

A region your account has not enabled may refuse a listing as if your sign-in
had expired. CloudDeck asks `ec2:DescribeRegions` about it and leaves the region
out when the account has not opted in. Without that permission, the account shows
`sign-in expired`; untick the region, or grant the permission.

A region marked `(not enabled)` is one you selected earlier that the account no
longer has enabled. Untick it, or enable the region for the account. Choosing
all regions follows the account's list as it changes; a selection of particular
regions does not gain new ones.

## Missing region

On the Connect screen, the title is `Choose a region to continue`, with:

> Select an AWS region for the EC2 fleet, then connect.

Choose a region on the Connect screen before connecting. A profile's `region`
in `~/.aws/config` is only used as the initial selection.

## Profile not found or no profiles

On the welcome window:

> No AWS profiles found in ~/.aws/config.

On the Connect screen, the title is `No AWS profiles detected`, with:

> Sign in through your browser, then rescan to pick up the profile.

Check that `~/.aws/config` contains a `[profile <name>]` section. If your
profiles live somewhere else, set `Config folder` on the welcome window, or
`Settings > Amazon Web Services > Config folder`, to that folder. You can type or paste
its path, or the path of its `config` or `credentials` file. Then choose `Rescan`. If the file cannot be read, CloudDeck shows
`Could not read AWS profiles:` followed by the reason.

A profile you used before may have been removed from the file. Choose another
profile on the Connect screen, or rescan after you restore it.

## Profile uses an unsupported credential provider

> This profile uses an external credential provider that CloudDeck cannot open yet. Choose another profile.

This message appears on the Connect screen. Choose a profile that uses SSO or
static access keys; CloudDeck does not open profiles that use
`credential_process`.

## Could not reach AWS

> CloudDeck could not reach AWS. Check your network connection, then retry.

On the Connect screen:

> AWS could not be reached. Check your connection and try again.

Check your network connection, proxy, or VPN, then retry.

## AWS did not respond in time

> AWS did not respond in time. Retry the load.

Retry the load. If it keeps timing out, check your network connection, proxy,
or VPN.

## Throttled requests

> AWS is limiting requests from this account. Wait a moment, then retry.

## Windows update could not finish

Start CloudDeck again from the original portable executable. If activation
failed, CloudDeck still opens the previous version and shows the update error.
Starting with CloudDeck 0.4.1, the app clears the failed update reservation
once Windows releases the updater. You can retry without removing files by
hand. The next attempt rebuilds the inactive release, not the one you are
running. If an older version still cannot update, extract the new release ZIP
into a fresh directory and start it there.

After the first update, the original portable executable is a dispatcher, not
the running app. It reads the slot number from `.clouddeck-versions/active`,
starts that slot's `clouddeck.exe` with the original arguments, and returns its
exit status. Each slot supplies its own app and bundled extensions; subsequent
updates do not need to rewrite the dispatcher. Future releases must keep this
launch contract compatible with already-installed dispatchers.

## Running CloudDeck from a Windows terminal

Release builds of `clouddeck.exe` use the Windows GUI subsystem so launching the
app from the desktop or Start menu does not open a console window. Because
Windows shells do not wait for GUI programs, `cmd.exe` and PowerShell return
the prompt immediately instead of blocking until `clouddeck.exe` finishes.

Command-line commands (`--version`, `--help`, `check`, `providers`,
`extension list`, and the rest) still attach to the terminal they were started
from and work normally when output is piped or redirected. To make a Windows
shell wait for a CLI command to finish and inspect its output or exit status:

- **Pipe or redirect output**: `clouddeck.exe --version | Out-String` in
  PowerShell, `clouddeck.exe --version | more` in `cmd.exe`, or redirect with
  `> version.txt`.
- **Wait explicitly**: `Start-Process -Wait -NoNewWindow -FilePath .\clouddeck.exe -ArgumentList '--version'`
  in PowerShell, or `start /wait "" clouddeck.exe --version` in `cmd.exe`.

## Some regions failed

When some regions load and others fail, the fleet keeps the results it has.
With one failed region, the failure popover offers `Retry region`. With
several, each row has a `Retry` button, and `Retry all` retries every failed
region.

If a region keeps failing after a retry, check the permissions for that region
in the sections above.
