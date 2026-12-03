# ShelveSync GoodReads Automation

A Microsoft Edge extension and Windows native host that copy your Goodreads session cookie to the ShelfSync KOReader plugin on a USB-connected Kindle, with one click.

## How it works

1. Clicking the extension button reads your Goodreads cookies from Edge.
2. Edge passes them to a local PowerShell script through native messaging.
3. The script finds the Kindle and replaces only `goodreads.cookie` in `koreader/plugins/shelfsync.koplugin/shelfsync_config.lua`. The rest of the file is preserved.
4. The file is read back to verify the write. If verification fails, the script tries to restore the previous config.

## Requirements

- Windows with Windows PowerShell 5.1
- Microsoft Edge, signed in to [Goodreads](https://www.goodreads.com/)
- A Kindle with KOReader and the ShelfSync plugin, connected by USB (MTP, or a USB drive with "Kindle" in its name)
- An existing `shelfsync_config.lua` in the plugin folder, containing a quoted `cookie` value (it may be empty):

```lua
return {
  goodreads = {
    cookie = '',
  },
}
```

## Installation

1. Download the zip from [Releases](https://github.com/dliedke/ShelveSync-GoodReads-Automation/releases) and extract it to a permanent folder, or clone the repository:

   ```powershell
   git clone https://github.com/dliedke/ShelveSync-GoodReads-Automation.git
   cd ShelveSync-GoodReads-Automation
   ```

2. Register the native host for the current user (no administrator rights needed):

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

3. Open `edge://extensions`, enable **Developer mode**, choose **Load unpacked** and select the `extension` folder.
4. Check that the extension ID is `cjocgdaoohkbpbhkhgmnabkcdknkfmnh`.

If you move the folder, run `install.ps1` again and reload the extension from its new location.

## Usage

1. Sign in to Goodreads in Edge.
2. Connect the Kindle by USB and unlock it.
3. Click the **Send Goodreads cookie to Kindle** button.
4. Wait for the **OK** badge, then restart KOReader.

## Troubleshooting

| Message | What to do |
| --- | --- |
| Goodreads session not found | Sign in to Goodreads in Edge. |
| No Kindle with the ShelfSync plugin found | Connect and unlock the Kindle, and check that the plugin is installed. |
| More than one device with the ShelfSync plugin is connected | Leave only one connected. |
| `shelfsync_config.lua` does not exist | Create the file in the plugin folder. |
| Field `goodreads.cookie` not found | Add the quoted field shown above. |
| A cookie saved in the ShelfSync menu takes priority | Clear the cookie in the ShelfSync menu. |
| Config was NOT restored | Copy the backup (see below) to the plugin folder as `shelfsync_config.lua`. |

## Security

- The cookie gives access to your Goodreads session. Treat it like a password.
- The extension and host send it only to the Kindle, not to any network service.
- The previous config is saved **unencrypted** at `%LOCALAPPDATA%\ShelfSyncCookie\shelfsync_config.bak.lua`.
- Never commit or share `shelfsync_config.lua`. It is excluded by `.gitignore`.

## Visual Studio

Open `ShelveSync-GoodReads-Automation.slnx` in Visual Studio 2026. The project only organizes the files; nothing is compiled.

## Uninstall

1. Remove the extension from `edge://extensions`.
2. Remove the host registration and the backup:

   ```powershell
   Remove-Item 'HKCU:\Software\Microsoft\Edge\NativeMessagingHosts\com.shelfsync.goodreads_cookie'
   Remove-Item "$env:LOCALAPPDATA\ShelfSyncCookie" -Recurse
   ```

3. Delete the repository folder.

## Disclaimer

Unofficial project, not affiliated with Goodreads, Amazon, KOReader or ShelfSync.
