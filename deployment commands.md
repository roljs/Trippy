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

# Order of a release that changes the sign-in

Database rules, then the MCP server, then the web app, then the Android app.

# Create an access key by hand (normally in Trippy, under Settings)

dart run bin/create_pat.dart --email kim@example.com --name "My tool"
