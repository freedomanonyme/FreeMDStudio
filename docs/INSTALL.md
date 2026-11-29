# Installing FreeMDStudio

1. Download **FreeMDStudio-x.y.dmg** from the [latest release](https://github.com/freedomanonyme/FreeMDStudio/releases/latest).
2. Open it and drag **FreeMDStudio** onto **Applications**.
3. Open FreeMDStudio from Applications.

## "Apple could not verify…" — the one-time step

FreeMDStudio is free and is not distributed through the App Store, so macOS asks you to confirm the first time:

1. macOS says *"FreeMDStudio" Not Opened*. Click **OK** (not "Move to Trash").
2. Open **System Settings › Privacy & Security**.
3. Scroll down to *"FreeMDStudio" was blocked to protect your Mac* and click **Open Anyway**.
4. macOS asks one last time: click **Open Anyway** again (not "Move to Trash"), and enter your password if asked.

That's it: macOS remembers your choice. FreeMDStudio opens on a small welcome window. Click **Use FreeMDStudio for My .md Files** and confirm: your `.md` files, downloaded ones included, now open in FreeMDStudio.

<!-- Screenshots of these steps: docs/gatekeeper-1.png, docs/gatekeeper-2.png (to add) -->

## "Apple could not verify…" when opening a .md file

macOS may also refuse to open a `.md` file downloaded from the internet, or received from another Mac, with an app outside the App Store. In FreeMDStudio, choose **FreeMDStudio › Avoid “Apple Could Not Verify…” on .md Files**. It removes the download mark from `.md` and `.markdown` files in Downloads, Documents and Desktop, nothing else. You can turn it off the same way.

## Make it the default Markdown app

Choose **FreeMDStudio › Make Default Markdown App** and confirm. Double-clicking any `.md` file then opens it in FreeMDStudio.

## For Terminal users

```sh
curl -fsSL https://raw.githubusercontent.com/freedomanonyme/FreeMDStudio/main/scripts/install.sh | zsh
```

## Uninstall

Drag FreeMDStudio from Applications to the Trash. If you turned on the unblock option, turn it off first (same menu), or remove `~/Library/LaunchAgents/org.freemdstudio.unblock.plist`.

## .md files still show another app's icon

macOS caches document icons. After making FreeMDStudio the default, restart your Mac, or run in Terminal (asks for your password):

```sh
sudo rm -rf /Library/Caches/com.apple.iconservices.store; killall Dock Finder
```
