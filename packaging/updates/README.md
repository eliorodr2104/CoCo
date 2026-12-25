# Updates

CoCo updates itself with [Sparkle 2](https://sparkle-project.org). A released copy reads
`https://github.com/eliorodr2104/CoCo/releases/latest/download/appcast.xml` once a day, and
installs a `.dmg` only if its EdDSA signature matches the public key inside the app.

Until there is a key, builds have no updater: the app says so in `Settings → About`, and the
release workflow makes no `appcast.xml`.

## The key, once

Run this first, for Sparkle's tools to be in `.build`:

```sh
xcodebuild -resolvePackageDependencies -project CoCo.xcodeproj -scheme CoCo -derivedDataPath .build/DerivedData
```

1. Make the pair. The private key goes to your login keychain, and the public one is printed.

   ```sh
   .build/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys --account com.reix.coco
   ```

2. Give the private key to GitHub Actions, straight from the keychain.

   ```sh
   security find-generic-password -s https://sparkle-project.org -a com.reix.coco -w | gh secret set SPARKLE_EDDSA_KEY --repo eliorodr2104/CoCo
   ```

Then put the printed public key in the `SPARKLE_PUBLIC_ED_KEY` build setting of the `CoCo` target
and commit it. It is no secret.

Keep the keychain item: without that private key, copies already out there accept no update.

## Each release

- `packaging/updates/<version>.txt` has the highlights for the feed, one a line as
  `Name: what it is`. The app does not show them: its card offers the version and its size.
- `ReleaseHighlights` in the app has what the new version shows after it is installed.
- The workflow makes `CFBundleVersion` from the version, because that is what Sparkle compares.
- `releases/latest` skips prereleases, so a beta is never offered to anybody.
