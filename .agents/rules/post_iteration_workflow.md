# Post-Iteration Automated Workflow

Every time a new iteration is implemented successfully and all tests pass, automatically execute the following steps:

1. **Increment Version Number**:
   - In `pubspec.yaml`, increment the build number after the `+` in the version field (e.g., `version: 1.0.1+18` becomes `version: 1.0.1+19`).

2. **Deploy Firestore Rules (Only if necessary)**:
   - Check if `firestore.rules` has changes.
   - If modified, run:
     ```bash
     firebase deploy --only firestore:rules --project trippy-prod-4524f
     ```

3. **Compile and Deploy Web App to Google Cloud**:
   - Build the web bundle:
     ```bash
     flutter build web
     ```
   - Deploy to Firebase Hosting:
     ```bash
     firebase deploy --only hosting --project trippy-prod-4524f
     ```

4. **Compile Mobile App**:
   - Build the release mobile bundle:
     ```bash
     flutter build appbundle --release
     ```

5. **Deploy New MCP Server (Only if necessary)**:
   - Check if MCP server code or dependencies (`lib/mcp/`, `bin/trippy_mcp_server.dart`, `Dockerfile`, etc.) have changed.
   - If modified, run:
     ```bash
     gcloud run deploy trippy-mcp-server --source . --region us-central1 --port 8080 --project trippy-prod-4524f --allow-unauthenticated --set-env-vars TRIPPY_PROJECT_ID=trippy-prod-4524f
     ```
