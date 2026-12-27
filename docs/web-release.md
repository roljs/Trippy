# Publishing the website

[`.github/workflows/web.yml`](../.github/workflows/web.yml) builds the website on GitHub and publishes it on Firebase Hosting: **Actions → Web → Run workflow**, or push a tag such as `web-1.2.1-38`. The button works only once the workflow is on `main`. It is live for everyone at once.

From a computer it works as before, see [`deployment commands.md`](../deployment%20commands.md).

It publishes only the website. Database rules and the MCP server are deployed from a computer, before the website if they changed too.

## The key

The secret `FIREBASE_HOSTING_KEY` is a key of the service account `github-web-deploy@trippy-prod-4524f.iam.gserviceaccount.com`, whose only role is Firebase Hosting Admin. To stop it, delete the key in Google Cloud under **IAM & Admin → Service accounts**.

## Approval

The workflow publishes through the GitHub environment `website`. To be asked before each release, add yourself under **Settings → Environments → website → Required reviewers**.
