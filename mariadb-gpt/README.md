# mariadb-gpt

Production-oriented MariaDB wrapper chart.

It uses `groundhog2k/mariadb` as upstream dependency and adds:

- External Secrets Operator `ExternalSecret` for credentials.
- CronJob backups to Azure Blob Storage.
- Azure Workload Identity-friendly backup service account annotations.
- Retained PVC defaults and conservative MariaDB resource defaults.

## Prerequisites

- Helm 3.
- External Secrets Operator CRDs installed when `externalSecrets.enabled=true`.
- Azure Workload Identity configured when using Azure AD auth for backups.
- Storage container already created.

## Install

```sh
helm dependency update ./mariadb-gpt
helm upgrade --install mariadb ./mariadb-gpt -n database --create-namespace -f values-prod.yaml
```

## Credentials

The upstream chart reads credentials from `mariadb.settings.existingSecret` and `mariadb.userDatabase.existingSecret`.

When `externalSecrets.enabled=true`, this chart creates one Kubernetes Secret through External Secrets Operator. Use that same Secret for upstream MariaDB:

```yaml
externalSecrets:
  enabled: true
  secretStoreRef:
    name: azure-key-vault
    kind: ClusterSecretStore
  target:
    name: prod-mariadb-credentials
  data:
    rootPassword:
      secretKey: mariadb-root-password
      remoteRef:
        key: prod-mariadb
        property: rootPassword
    database:
      secretKey: mariadb-database
      remoteRef:
        key: prod-mariadb
        property: database
    user:
      secretKey: mariadb-user
      remoteRef:
        key: prod-mariadb
        property: user
    password:
      secretKey: mariadb-password
      remoteRef:
        key: prod-mariadb
        property: password

mariadb:
  settings:
    existingSecret: prod-mariadb-credentials
  userDatabase:
    existingSecret: prod-mariadb-credentials
    name:
      secretKey: mariadb-database
    user:
      secretKey: mariadb-user
    password:
      secretKey: mariadb-password
```

## Backups

Backups run `mariadb-dump`, gzip output, then upload to Azure Blob Storage with `az storage blob upload`.

The default auth mode is `login`, intended for Workload Identity. Annotate the backup service account with Azure client ID:

```yaml
backups:
  enabled: true
  schedule: "0 2 * * *"
  serviceAccount:
    annotations:
      azure.workload.identity/client-id: "00000000-0000-0000-0000-000000000000"
  podLabels:
    azure.workload.identity/use: "true"
  azure:
    storageAccount: mystorageacct
    container: mariadb-backups
    blobPrefix: prod/mariadb
    authMode: login
  secretName: prod-mariadb-credentials
```

Assign the federated identity a role such as `Storage Blob Data Contributor` scoped to the storage account or container.

## Restore

Automated restore is intentionally out of scope. Manual restore flow:

1. Download a dump from Azure Blob Storage.
2. Decompress it with `gzip -d`.
3. Restore into a new or existing MariaDB instance with `mariadb` CLI.
4. Validate application-level data before pointing traffic at restored database.

Example:

```sh
az storage blob download --account-name mystorageacct --container-name mariadb-backups --name prod/mariadb/app-20260626T020000Z.sql.gz --file restore.sql.gz --auth-mode login
gzip -d restore.sql.gz
mariadb --host mariadb.database.svc.cluster.local --user app --password app < restore.sql
```

## Notes

- Replication and multi-master HA are not implemented here. Upgrade to Galera or another HA pattern separately.
- Backups are not encrypted by this chart. Use Azure Storage encryption and storage account policy.
- The backup image installs `mariadb-client` at runtime to keep the chart simple. For stricter production environments, override `backups.image` with a pinned internal image that already contains `az`, `mariadb-dump`, and `gzip`.
