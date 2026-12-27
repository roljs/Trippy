# Publishing the Android app to Google Play

`tool/publish_android.ps1` (Windows) and `tool/publish_android.sh` (macOS) build the app bundle and upload it to Google Play with [Gradle Play Publisher](https://github.com/Triple-T/gradle-play-publisher).

## Use

Windows:

```powershell
.\tool\publish_android.ps1                 # version from pubspec.yaml, to internal testing
.\tool\publish_android.ps1 -Track beta     # internal, alpha (closed), beta (open) or production
.\tool\publish_android.ps1 -DryRun         # upload and let Google Play check it, then discard it
.\tool\publish_android.ps1 -SkipBuild      # upload the bundle that is already built
```

macOS:

```bash
tool/publish_android.sh
tool/publish_android.sh --track beta
tool/publish_android.sh --dry-run
tool/publish_android.sh --skip-build
```

Raise `version:` in `pubspec.yaml` first: Google Play takes each version code only once. A release on a testing track can be promoted to production in Play Console, where Google reviews it as before.

## The Google Play key

The scripts sign in as the service account `google-play-publishing@trippy-prod-4524f.iam.gserviceaccount.com`. Its key is kept in the system's secure storage, not in a file:

| | Where | Who can read it |
|---|---|---|
| Windows | `%USERPROFILE%\.trippy\google-play-key.dpapi`, encrypted with Windows data protection (DPAPI) | Only the same Windows user on the same computer |
| macOS | Login Keychain, item `trippy-google-play` | The same macOS user; the Keychain may ask for the login password |

For each run, the script reads the key and passes its contents to the upload in the environment variable `ANDROID_PUBLISHER_CREDENTIALS`, only for that run. It is never written to disk.

Store the key once per computer, then delete the JSON file:

```powershell
.\tool\publish_android.ps1 -SaveKey C:\path\to\key.json
```

```bash
tool/publish_android.sh --save-key /path/to/key.json
```

`-ForgetKey` / `--forget-key` removes it again. Storing a new key replaces the old one.

Without a stored key, the build still accepts a key file, through `playServiceAccountKey=C:/path/to/key.json` in `android/key.properties` or the environment variable `PLAY_SERVICE_ACCOUNT_KEY`, for example on a build server. With no key at all, uploading is turned off and builds work as before.

The service account was invited in Play Console under **Users and permissions**. Its rights there decide which tracks it can release to. To stop it, remove it there or delete its key in Google Cloud under **IAM & Admin → Service accounts**. Never commit the JSON key: it can publish to the Play listing.

## Signing

The app is signed as before, with `android/key.properties` and `android/upload-keystore.jks`, both kept out of git.

## From GitHub

[`.github/workflows/android.yml`](../.github/workflows/android.yml) does the same on GitHub, without a computer of your own: **Actions → Android → Run workflow**. Enter the version as in `pubspec.yaml`, such as `1.2.2 (39)`: it is the title of the run, which stops if it does not match. You also choose the track, or a dry run. It does not offer production: promote a tested release in Play Console.

It needs these secrets, under **Settings → Secrets and variables → Actions**:

| Name | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | `android/upload-keystore.jks`, encoded as base64 |
| `ANDROID_KEY_PROPERTIES` | The contents of `android/key.properties`. Its paths are ignored |
| `GOOGLE_PLAY_KEY` | The JSON key of the service account above |
