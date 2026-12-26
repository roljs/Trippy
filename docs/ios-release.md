# Building and publishing the iOS app

iOS builds need a Mac, so they run on GitHub's macOS runners: [`.github/workflows/ios.yml`](../.github/workflows/ios.yml).

| When | What it does | Needs |
|---|---|---|
| Every push to `main`, every pull request | Unsigned release build, to catch iOS build breaks | Nothing |
| By hand: **Actions → iOS → Run workflow**, or a pushed tag such as `ios-1.1.0-36` | Signed build, uploaded to App Store Connect; it appears in TestFlight after Apple processes it (usually 5–30 minutes) | The setup below |

From a terminal:

```powershell
gh workflow run ios.yml
```

```powershell
gh workflow run ios.yml -f build_number=37
```

The button and `gh workflow run` work only once the workflow is on `main`. From any other branch, push a tag that starts with `ios-` instead:

```powershell
git tag ios-1.1.0-36
```

```powershell
git push origin ios-1.1.0-36
```

Raise `version:` in `pubspec.yaml` first, or pass a build number: App Store Connect takes each build number only once per version. A TestFlight build is submitted for App Store review in App Store Connect, as before.

## One-time setup

### 1. The app in App Store Connect

The bundle ID is `com.roljs.trippy`. Register it under **Certificates, Identifiers & Profiles → Identifiers** in the Apple Developer site if it isn't there, and create the app in App Store Connect under **Apps → +** with that bundle ID.

### 2. An App Store Connect API key

In App Store Connect, **Users and Access → Integrations → App Store Connect API → Team Keys**, generate a key with the **Admin** role. Admin is needed because the workflow signs with Apple's cloud-managed distribution certificate and lets Xcode create the provisioning profile. Note the **Key ID** and the **Issuer ID** shown above the list, and download the `.p8` file: Apple offers it only once.

### 3. The GitHub secrets

In the repository, **Settings → Secrets and variables → Actions**:

| Name | Kind | Value |
|---|---|---|
| `APP_STORE_CONNECT_KEY_ID` | Secret | Key ID |
| `APP_STORE_CONNECT_ISSUER_ID` | Secret | Issuer ID |
| `APP_STORE_CONNECT_KEY_P8` | Secret | The whole contents of the `.p8` file, including the `BEGIN`/`END` lines |
| `APPLE_TEAM_ID` | Variable | The 10-character Team ID, under **Membership details** in the Apple Developer site |

Or with `gh`, from the folder holding the key:

```powershell
gh secret set APP_STORE_CONNECT_KEY_ID
```

```powershell
gh secret set APP_STORE_CONNECT_ISSUER_ID
```

```powershell
Get-Content -Raw .\AuthKey_XXXXXXXXXX.p8 | gh secret set APP_STORE_CONNECT_KEY_P8
```

```powershell
gh variable set APPLE_TEAM_ID
```

Then delete the `.p8` file, or keep it somewhere safe outside the repository. Never commit it: it can publish builds and manage the team's certificates. To stop it, revoke the key in App Store Connect.

### 4. Sign in with Apple

The App Store asks apps that sign in with Google to offer Sign in with Apple too. Trippy shows it on iOS, Android and the web, so that an account made with Apple opens everywhere.

1. In the Apple Developer site, **Identifiers → com.roljs.trippy**: tick **Sign in with Apple** and save.
2. In the Firebase console, **Authentication → Sign-in method → Add new provider → Apple**: turn it on and save. That is enough for the iOS app; Android and the web need step 3 as well.
3. For signing in on Android and the web, and so that deleting an account in the apps also removes Trippy from the user's Apple Account, as Apple asks, give Firebase a key it can use for that:
   - In the Apple Developer site, **Keys → +**: name it "Trippy Sign in with Apple", tick **Sign in with Apple**, **Configure** it with the primary App ID `com.roljs.trippy`, then register and download the `.p8` file.
   - In **Identifiers → + → Services IDs**, register `com.roljs.trippy.signin`. Open it, tick **Sign in with Apple** and **Configure** it: primary App ID `com.roljs.trippy`, domain `trippy-prod-4524f.firebaseapp.com`, return URL `https://trippy-prod-4524f.firebaseapp.com/__/auth/handler`. Add a second domain, `trippy-mcp-server-392329008088.us-central1.run.app`, with the return URL `https://trippy-mcp-server-392329008088.us-central1.run.app/apple/return`: browsers on iPhone and iPad sign in through it.
   - In Firebase, open the Apple provider again. Enter that Services ID and, under **OAuth code flow configuration**, your Team ID, the key's Key ID and the contents of its `.p8` file. Firebase refuses the key without a Services ID.

   Without this, Apple sign-in fails on Android and the web. Accounts are still deleted, but Apple keeps listing Trippy among the user's apps that use Sign in with Apple.

### 5. Firestore rules

Deleting an account takes the user out of trips others own, which the rules allowed only the owner to do before. Deploy the rules once:

```powershell
firebase deploy --only firestore:rules
```

## Deleting an account

**Settings → Delete account**, shown when signed in. The user signs in once more to confirm. Trips only they are in are deleted, with their documents. They leave the trips they share, and an editor (or else another member) takes over the trips they owned. Groups they started are deleted or dissolved, and their assistants and keys stop working. Then the Firebase account is deleted.

## How signing works

No certificate or provisioning profile is stored anywhere. The workflow archives the app unsigned and signs it ad hoc with `ios/Runner/Runner.entitlements`, so that Sign in with Apple stays in. Then `xcodebuild -exportArchive` signs it with the team's cloud-managed distribution certificate, creates or updates the App Store profile through the API key, and uploads the result (`destination: upload` in [`ios/ExportOptions.plist`](../ios/ExportOptions.plist)). The key is written only to the runner's temporary folder for that run.

## Optional build settings

Builds don't pass any `--dart-define` values, the same as the Android script, so the features that read them (`TRIPPY_ADOBE_CLIENT_ID`, `TRIPPY_MICROSOFT_CLIENT_ID`, `TRIPPY_GOOGLE_DRIVE` and others in `lib/state/`) stay off in these builds.
