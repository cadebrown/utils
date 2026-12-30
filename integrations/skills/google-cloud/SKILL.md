---
name: google-cloud
description: Choose gcloud, bq or a configured Google Cloud MCP service for Cloud Run, Resource Manager, Cloud Storage or BigQuery. Use Workspace access for Drive, Docs and Gmail.
---

# Select a Google Cloud account and project

Check the intended account, project and region before a cloud operation. Inspect the local selection with `gcloud config list --format=json` and limit any reported output to the relevant fields. Prefer explicit flags for one-off work. Leave the user's active configuration alone.

| Task | Command family | Hosted connection |
| --- | --- | --- |
| Inspect a service or revision | `gcloud run services`, `gcloud run revisions` | `cloud-run` |
| Identify a project or folder | `gcloud projects`, `gcloud resource-manager folders` | `cloud-resmgr` |
| Inspect a bucket or object | `gcloud storage` | `cloud-storage` |
| Inspect a dataset or table | `bq show` | `bigquery` |

Use an authorized native connection when it covers the task. For repeatable operations use CLI output in JSON. Prefer resource metadata over downloading contents. A BigQuery query can cost money. Check the billing project, location and estimated bytes with a dry run before running a billable query.

Confirm that the chosen client supports the endpoint's authentication method. A configured URL, a working CLI login and application default credentials are distinct. Never paste tokens into configuration, tool arguments or a handoff. For a missing grant, identify the specific service and operation. Keep service enablement, IAM changes, deployments and sign-ins separate from diagnosis.

See [Google's supported endpoints](https://docs.cloud.google.com/mcp/supported-products) and [client authentication](https://docs.cloud.google.com/mcp/authenticate-mcp). Recheck the resource after an interrupted write before deciding whether to repeat it.
