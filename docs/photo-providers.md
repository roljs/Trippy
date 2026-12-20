# Photo services in the Photo Hub

Albums of every service can be linked and opened with one tap, with no setup.
Uploading from Trippy and showing photos by trip day needs an app registration
with the service. Until a build has one, the service is offered as a plain link.

Registrations are public client IDs (no secrets), given at build time:

| Service | Build option | Register at |
|---|---|---|
| Adobe Lightroom | `--dart-define=TRIPPY_ADOBE_CLIENT_ID=...` and, for Android, `--dart-define=TRIPPY_ADOBE_REDIRECT_URI=...` | developer.adobe.com: a project with the Lightroom Services API, with a single-page app credential for the web and a native app credential for Android |
| Microsoft OneDrive | `--dart-define=TRIPPY_MICROSOFT_CLIENT_ID=...` | entra.microsoft.com, App registrations: accounts in any directory and personal accounts, delegated `Files.ReadWrite.All` |
| Google Drive | `--dart-define=TRIPPY_GOOGLE_DRIVE=true` | The existing Google Cloud project: enable the Google Drive API and add the `drive.file` scope to the consent screen |

Redirect addresses to register:

- Web: `https://trippy-prod-4524f.web.app/auth.html` (single-page app type)
- Android: `com.roljs.trippy://oauth/callback`. Adobe assigns its own address;
  pass it as `TRIPPY_ADOBE_REDIRECT_URI` and add its scheme next to
  `com.roljs.trippy` in `AndroidManifest.xml`.

For Google Drive on the web, also add the web address as an authorised
JavaScript origin of the OAuth client.

## Limits to know about

- Google Drive: Trippy asks only for the folders and photos it created itself
  (`drive.file`). It does not see photos other people added to a shared folder.
  Seeing them needs the `drive` scope, which requires a security review by Google.
- Sign-in tokens stay in the secure storage of each device and are never sent to
  Trippy or shown to other members.
- The adapters are tested against recorded answers only. Try each one with a real
  account before turning it on for everybody.

# Invite links on Android

`web/.well-known/assetlinks.json` lets Android open invite links straight in the
app. It lists the certificate of the local release key. If Google Play signs the
app, add the certificate from Play Console (Setup, App signing) as well.
Once there is a public store page, build the web app with
`--dart-define=TRIPPY_ANDROID_STORE_URL=...` to offer it on the invite page.
