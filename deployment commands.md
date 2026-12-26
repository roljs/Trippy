# On Windows, first in each new PowerShell window

Skips the desktop apps, whose symlinks Windows allows only in Developer Mode. Without it: "Building with plugins requires symlink support". tool/publish_android.ps1 does this itself.

$env:FLUTTER_WINDOWS = 'false'; $env:FLUTTER_LINUX = 'false'

# Produce Android App Bundle
flutter build appbundle --release

# Deploy Firebase Web App
flutter build web

firebase deploy --only hosting --project trippy-prod-4524f

# Deploy database rules

firebase deploy --only firestore:rules --project trippy-prod-4524f

# Let Firestore remove ended assistant connections and codes (once)

gcloud firestore fields ttls update deleteAt --collection-group=mcp_connections --enable-ttl --project trippy-prod-4524f

gcloud firestore fields ttls update deleteAt --collection-group=mcp_codes --enable-ttl --project trippy-prod-4524f

# Deploy MCP Server

gcloud run deploy trippy-mcp-server --source . --region us-central1 --port 8080 --project trippy-prod-4524f --allow-unauthenticated --set-env-vars TRIPPY_PROJECT_ID=trippy-prod-4524f,TRIPPY_PUBLIC_URL=https://trippy-mcp-server-392329008088.us-central1.run.app

# Files added by assistants

The MCP server stores them in trippy-prod-4524f.firebasestorage.app (another one: TRIPPY_STORAGE_BUCKET). Its service account must be able to create and delete objects there. The default one with the Editor role can; one of its own needs roles/storage.objectUser on the bucket.

# Order of a release that changes the sign-in

Database rules, then the MCP server, then the web app, then the Android app.

# Create an access key by hand (normally in Trippy, under Settings)

dart run bin/create_pat.dart --email kim@example.com --name "My tool"
