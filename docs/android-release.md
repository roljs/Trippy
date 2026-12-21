# Publishing the Android app to Google Play

`tool/publish_android.ps1` builds the app bundle and uploads it to Google Play with [Gradle Play Publisher](https://github.com/Triple-T/gradle-play-publisher).

## Use

```powershell
# Version from pubspec.yaml, to internal testing
.\tool\publish_android.ps1

# Another track: internal, alpha (closed testing), beta (open testing) or production
.\tool\publish_android.ps1 -Track beta

# Upload and let Google Play check it, then discard it: nothing is published
.\tool\publish_android.ps1 -DryRun

# Upload the bundle that is already built
.\tool\publish_android.ps1 -SkipBuild
```

Raise `version:` in `pubspec.yaml` first: Google Play takes each version code only once. A release on a testing track can be promoted to production in Play Console, where Google reviews it as before.

## Setup on a new computer

1. Signing key as before: `android/key.properties` and `android/upload-keystore.jks`, both kept out of git.
2. The Google Play service account key (`google-play-publishing@trippy-prod-4524f.iam.gserviceaccount.com`), a JSON file. Add its path to `android/key.properties`:
   ```
   playServiceAccountKey=C:/path/to/key.json
   ```
   or set the environment variable `PLAY_SERVICE_ACCOUNT_KEY`. Without it, uploading is turned off and builds work as before.

The service account was invited in Play Console under **Users and permissions**. Its rights there decide which tracks it can release to. To stop it, remove it there or delete its key in Google Cloud under **IAM & Admin → Service accounts**.

Never commit the JSON key. It can publish to the Play listing.
