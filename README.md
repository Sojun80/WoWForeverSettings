# WoW Forever settings

Addons (`forever/Interface/AddOns`) and settings (`forever/WTF`) for WoW Forever, kept in step between PCs by **WoW Sync**.

## Using it

Close WoW first, then open **WoW Sync** (desktop shortcut, or double-click `WoWSync.cmd`).

- **Push** on the PC you just played on. It uploads that PC's addons and settings.
- **Pull** on the PC you're about to play on. It downloads them into the game.

These files are never synced, so each PC keeps its own graphics, resolution and controller setup: `Config.wtf`, `GamePadConfig*.json`, `gamecontrollerdb.txt`, `cache.md5` and `*.old`.

## Safety

- **Before every pull**, the PC's current `WTF` folder is copied to `%LOCALAPPDATA%\WoWSync\backups`. The newest 10 are kept, and a PC's first pull backs up its addons too. **Open backups** opens that folder.
- **Changes are never dropped silently.** If you would overwrite changes the other PC never synced, you're asked first. The overwritten version stays in git history, and a pull also saves it as a local `backup/<date>` branch.

## New PC

Install Git:

```powershell
winget install --id Git.Git -e
```

Make an SSH key for this PC and print it:

```powershell
ssh-keygen -t ed25519 -f "$HOME\.ssh\id_ed25519_gitea" -N '""'; Get-Content "$HOME\.ssh\id_ed25519_gitea.pub"
```

Add the printed key in Gitea under Settings → SSH / GPG Keys. Then add this to `%USERPROFILE%\.ssh\config`:

```
Host gitea
    HostName wilkinsnas.local
    User git
    Port 30009
    IdentityFile ~/.ssh/id_ed25519_gitea
    IdentitiesOnly yes
```

Clone this repo:

```powershell
git clone gitea:sojun/WoWForeverSettings.git "$HOME\WoWSync"
```

Start WoW Sync:

```powershell
& "$HOME\WoWSync\WoWSync.cmd"
```

Then click **Pull**. The first run makes a desktop shortcut and looks for `World of Warcraft\_forever_`. If it can't find it, use **Change...** to pick the folder.

## Command line

```powershell
.\WoWSync.ps1 -Action push
```

```powershell
.\WoWSync.ps1 -Action pull
```

Add `-Yes` to skip the overwrite questions.
