# Installing Switcher

This build is **self-signed** — it is not notarized by Apple. macOS Gatekeeper
therefore flags downloaded copies as untrusted. That is expected and harmless;
follow the steps below to install and open it.

## 1. Download and unpack

1. Download the `Switcher-<version>.zip` asset from the
   [Releases](../../releases) page.
2. Double-click the zip to unpack `Switcher.app`.

## 2. Move it to /Applications

Drag `Switcher.app` into your `Applications` folder, or run:

```sh
mv ~/Downloads/Switcher.app /Applications/
```

## 3. Remove the quarantine flag

Because the file was downloaded from the internet, macOS adds a *quarantine*
attribute that blocks self-signed apps. Remove it once in Terminal:

```sh
xattr -cr /Applications/Switcher.app
```

> If you skipped step 2 and the app is still in `~/Downloads`, run
> `xattr -cr ~/Downloads/Switcher.app` instead.

## 4. Open the app

Open `/Applications/Switcher.app`. On first launch you may need to
**right-click → Open → Open** to confirm you trust it.

## 5. Grant permissions

On first launch, Switcher asks for two permissions — allow both:

- **Input Monitoring** — so global hotkeys can receive keyboard events.
- **Accessibility** — so it can convert selected text in other apps.

Use the buttons in the onboarding window; they open the correct System Settings
panes directly.

## Why does macOS warn?

Apple only lets downloaded apps open silently when they are signed with a paid
**Developer ID** certificate **and** notarized. This is a personal, self-signed
build, so Gatekeeper cannot verify the developer. Removing the quarantine flag
(step 3) is the standard way to run a self-signed app on your own Mac.

## Updating

When a new release comes out, repeat the steps above. Because the build is
self-signed, macOS may ask you to grant the two permissions again after an
update.
