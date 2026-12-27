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

# Remove travel documents every day

The job `trippy-tidy-documents` removes passports 30 days after their trip, and documents of deleted trips and of people who left. It is in the image of the MCP server, so deploy it again after each deployment of the server. These commands are for PowerShell.

The image that the server runs now:

$image = gcloud run services describe trippy-mcp-server --region us-central1 --project trippy-prod-4524f --format 'value(spec.template.spec.containers[0].image)'

First without `--apply`, which only reports how many it would remove. Look at the log before going on:

gcloud run jobs deploy trippy-tidy-documents --image $image --command /app/tidy_travel_documents --region us-central1 --project trippy-prod-4524f --set-env-vars TRIPPY_PROJECT_ID=trippy-prod-4524f --max-retries 1 --task-timeout 30m

gcloud run jobs execute trippy-tidy-documents --wait --region us-central1 --project trippy-prod-4524f

Then the same with `--args=--apply`, as after each later deployment of the server:

gcloud run jobs deploy trippy-tidy-documents --image $image --command /app/tidy_travel_documents --args=--apply --region us-central1 --project trippy-prod-4524f --set-env-vars TRIPPY_PROJECT_ID=trippy-prod-4524f --max-retries 1 --task-timeout 30m

Once, to start it every day. The account may only run this job:

gcloud services enable cloudscheduler.googleapis.com --project trippy-prod-4524f

gcloud iam service-accounts create trippy-daily-jobs --display-name 'Starts the daily jobs of Trippy' --project trippy-prod-4524f

gcloud run jobs add-iam-policy-binding trippy-tidy-documents --member serviceAccount:trippy-daily-jobs@trippy-prod-4524f.iam.gserviceaccount.com --role roles/run.invoker --region us-central1 --project trippy-prod-4524f

gcloud scheduler jobs create http trippy-tidy-documents-daily --location us-central1 --schedule '0 10 * * *' --time-zone Etc/UTC --uri https://run.googleapis.com/v2/projects/trippy-prod-4524f/locations/us-central1/jobs/trippy-tidy-documents:run --http-method POST --oauth-service-account-email trippy-daily-jobs@trippy-prod-4524f.iam.gserviceaccount.com --project trippy-prod-4524f

A run that could not finish a trip fails and names it in its log. The next day it tries again.

# Files added by assistants

The MCP server stores them in trippy-prod-4524f.firebasestorage.app (another one: TRIPPY_STORAGE_BUCKET). Its service account must be able to create and delete objects there. The default one with the Editor role can; one of its own needs roles/storage.objectUser on the bucket.

# Order of a release that changes the sign-in

Database rules, then the MCP server, then the web app, then the Android app.

# Create an access key by hand (normally in Trippy, under Settings)

dart run bin/create_pat.dart --email kim@example.com --name "My tool"
