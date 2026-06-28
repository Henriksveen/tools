# mariadb

Clean MariaDB wrapper chart built on `groundhog2k/mariadb`.

Adds two production-focused capabilities:
- External Secrets Operator integration for root/user/backup credentials.
- Scheduled logical backups to Azure Blob Storage with Workload Identity or connection-string auth.

## Design goals

- Keep upstream MariaDB behavior intact (`mariadb.*` passes through).
- Keep secret wiring deterministic (single source of truth in subchart secret names).
- Fail fast on invalid config with clear template errors.
- Keep templates small, composable, and easy to audit.

## Quick start

```bash
helm dependency build ./mariadb
helm install db ./mariadb -n data --create-namespace
```

## External Secrets contract

When enabling External Secrets, set subchart secret names explicitly:

- `mariadb.settings.existingSecret` for root password.
- `mariadb.userDatabase.existingSecret` for app-user credentials.

This chart uses those exact names for generated `ExternalSecret` targets, so ESO and MariaDB always reference the same Secret objects.

## Backup contract

Enable with `backup.enabled=true` and provide:

- `backup.azure.storageAccount`
- `backup.azure.container`

Auth modes:

- `backup.azure.authMethod=workloadIdentity` (recommended):
  - requires `backup.azure.workloadIdentity.clientId`
- `backup.azure.authMethod=secret`:
  - provide `backup.azure.connectionStringSecret` + key, or
  - enable `externalSecrets.backupCredential.enabled=true`

Backup job runs `mariadb-dump`, uploads with Azure CLI, optional retention prune via `backup.retentionDays`.

## Key files

- `mariadb/templates/_helpers.tpl` naming + validation + secret resolution
- `mariadb/templates/externalsecrets.yaml` ESO resources
- `mariadb/templates/backup-serviceaccount.yaml` backup SA + Workload Identity wiring
- `mariadb/templates/backup-configmap.yaml` backup shell script
- `mariadb/templates/backup-cronjob.yaml` backup CronJob
