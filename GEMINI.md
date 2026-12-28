# Trippy Development Rules & Workflows

## Post-Iteration Automated Workflow
Every time a new iteration is implemented successfully and all tests pass, automatically perform the following steps:

1. **Increment Version Number**:
   - In `pubspec.yaml`, increment the build number after the `+` in the `version:` entry (e.g. `version: 1.0.1+18` -> `version: 1.0.1+19`).

2. **Deploy Firestore Rules (only if necessary)**:
   - Check if `firestore.rules` has modifications.
   - If modified, run:
     ```bash
     firebase deploy --only firestore:rules --project trippy-prod-4524f
     ```

3. **Compile and Deploy Web App to Google Cloud**:
   - Compile web:
     ```bash
     flutter build web
     ```
   - Deploy web to Firebase Hosting:
     ```bash
     firebase deploy --only hosting --project trippy-prod-4524f
     ```

4. **Compile Mobile App**:
   - Compile mobile release bundle:
     ```bash
     flutter build appbundle --release
     ```

5. **Deploy MCP Server (only if necessary)**:
   - Check if MCP server files (`lib/mcp/`, `bin/trippy_mcp_server.dart`, `Dockerfile`, etc.) have modifications.
   - If modified, deploy to Cloud Run:
     ```bash
     gcloud run deploy trippy-mcp-server --source . --region us-central1 --port 8080 --project trippy-prod-4524f --allow-unauthenticated --set-env-vars TRIPPY_PROJECT_ID=trippy-prod-4524f
     ```
   - Then deploy the job that removes travel documents again, as it uses the same image: see "Remove travel documents every day" in `deployment commands.md`.
