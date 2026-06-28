# mariadb-opus

Production-ready Helm chart for **MariaDB** that wraps the upstream
[`groundhog2k/mariadb`](https://github.com/groundhog2k/helm-charts) chart and
adds two operational capabilities:

1. **Backups** — a `CronJob` that runs `mariadb-dump`, compresses the output and
   uploads it to **Azure Blob Storage** using **Azure Workload Identity**
   (or a storage connection string), with age-based retention pruning.
2. **External Secrets** — credentials are synced from your secret backend
   (Azure Key Vault, HashiCorp Vault, AWS Secrets Manager, …) using the
   [External Secrets Operator](https://external-secrets.io) (ESO) CRDs.

The actual database (StatefulSet, Service, PVC, hardened pod security) is owned
by the upstream subchart; this wrapper only adds the pieces above and wires the
credentials together.

---

## Scope

**Provided**
- Production defaults over groundhog2k/mariadb (pinned `4.5.0`, MariaDB `12.3.2`).
- Scheduled logical backups to Azure Blob Storage (Workload Identity).
- ESO `ExternalSecret` resources for root, application-user and backup creds.

**Out of scope (non-goals)**
- Replication / Galera / multi-master HA — handle via the upstream StatefulSet.
- In-cluster backup storage — backups go to Azure Blob only.
- Custom init scripts beyond groundhog2k's built-in `customScripts`/`extraScripts`.
- Backup at-rest encryption — rely on Azure Storage Service Encryption.
- Automated restore — **manual**, documented below (CRD-based restore is future work).

---

## Prerequisites

| Requirement | Notes |
|---|---|
| Kubernetes ≥ 1.27 | `CronJob.timeZone` requires 1.27+ |
| Helm ≥ 3.8 | |
| External Secrets Operator | Only if `externalSecrets.enabled=true`. CRDs `external-secrets.io/v1`. |
| A `SecretStore`/`ClusterSecretStore` | Points ESO at your provider. |
| Azure Workload Identity | Webhook installed; a user-assigned Managed Identity federated to the backup `ServiceAccount`. |
| Backup image | Must contain **both** `mariadb-dump` and `az` CLI (see below). |

### Backup image

The default `mcr.microsoft.com/azure-cli` image does **not** contain the MariaDB
client. Build a small image and push it to your registry:

```dockerfile
FROM mcr.microsoft.com/azure-cli:2.62.0
RUN apk add --no-cache mariadb-client bash coreutils
```

Set `backup.image.repository` / `backup.image.tag` to that image.

---

## Installing

```bash
helm dependency build ./mariadb-opus     # pulls groundhog2k/mariadb 4.5.0
helm install orders-db ./mariadb-opus -n data --create-namespace \
  -f examples/values-production.yaml
```

See `examples/values-production.yaml` for a complete, commented configuration.

---

## Credential wiring (important)

Helm cannot push a value computed in this parent chart into the subchart at
render time. To avoid the generated Secret name and the name the subchart reads
drifting apart, the **Secret name is owned by the subchart values**:

| Credential | Single source of truth | ESO creates a Secret with this name |
|---|---|---|
| Root password | `mariadb.settings.existingSecret` | same |
| App user DB | `mariadb.userDatabase.existingSecret` | same |

So with `externalSecrets.rootCredential.enabled=true` you **must** set
`mariadb.settings.existingSecret`. The chart fails fast (via `fail`) if you
don't. The `ExternalSecret` targets exactly that name, and produces the keys the
upstream image expects:

- Root: `MARIADB_ROOT_PASSWORD`
- User: `MARIADB_DATABASE`, `MARIADB_USER`, `MARIADB_PASSWORD`

The backup job reuses the root Secret by default
(`backup.connection.existingCredentialSecret` overrides this).

---

## Key values

| Key | Default | Description |
|---|---|---|
| `externalSecrets.enabled` | `false` | Render `ExternalSecret` resources. |
| `externalSecrets.secretStoreRef.{name,kind}` | `"" / ClusterSecretStore` | Store ESO reads from. |
| `externalSecrets.rootCredential.remoteRef.key` | `""` | Provider key for the root password. |
| `externalSecrets.userCredential.*` | — | Provider keys for the app user. `database.value` allows a literal DB name. |
| `backup.enabled` | `false` | Schedule the backup CronJob. |
| `backup.schedule` | `0 2 * * *` | Cron schedule. |
| `backup.azure.authMethod` | `workloadIdentity` | `workloadIdentity` or `secret`. |
| `backup.azure.storageAccount` / `container` | `""` | Required when backups are on. |
| `backup.azure.workloadIdentity.clientId` | `""` | Managed Identity client ID. |
| `backup.retentionDays` | `30` | Prune blobs older than N days (0 = keep all). |
| `mariadb.*` | — | Passed verbatim to groundhog2k/mariadb. |

Run `helm show values ./mariadb-opus` for the fully-commented set.

---

## Backups

A successful run uploads a single object:

```
<container>/<blobPrefix>/<release-mariadb-fullname>-<UTC-timestamp>.sql.gz
```

**Manual / on-demand backup**

```bash
kubectl create job -n data --from=cronjob/orders-db-backup \
  manual-$(date +%s)
kubectl logs -n data -l mariadb-opus/component=backup -f
```

The job fails (non-zero) if the dump is empty or the upload fails, so a red Job
status is a real failure — wire alerting to `kube_job_failed`.

---

## Restore (manual procedure)

> Automated/CRD-based restore is a non-goal for this chart. Restores are
> deliberate, manual operations.

### 1. Pick the backup blob

```bash
az storage blob list \
  --account-name acmebackups --auth-mode login \
  --container-name mariadb --prefix orders-db/ \
  --query "sort_by([].{name:name,created:properties.creationTime}, &created)" -o table
```

### 2. Download it

```bash
az storage blob download \
  --account-name acmebackups --auth-mode login \
  --container-name mariadb \
  --name orders-db/orders-db-mariadb-20260101T010000Z.sql.gz \
  --file ./restore.sql.gz
gunzip ./restore.sql.gz   # -> restore.sql
```

### 3. Stream it into the running database

Get the root password from the synced Secret:

```bash
ROOT_PW=$(kubectl get secret -n data orders-db-root \
  -o jsonpath='{.data.MARIADB_ROOT_PASSWORD}' | base64 -d)
```

Restore through a temporary client pod (no need to expose the DB):

```bash
kubectl run -n data mariadb-restore --rm -i --restart=Never \
  --image docker.io/mariadb:12.3.2 -- \
  mariadb -h orders-db-mariadb -u root -p"${ROOT_PW}" < ./restore.sql
```

> A dump taken with `--all-databases` recreates every schema. For a single-DB
> dump, pre-create the database or add `--one-database <db>` to the client.

### 4. Verify

```bash
kubectl run -n data mariadb-check --rm -it --restart=Never \
  --image docker.io/mariadb:12.3.2 -- \
  mariadb -h orders-db-mariadb -u root -p"${ROOT_PW}" \
  -e "SHOW DATABASES; SELECT NOW();"
```

### Point-in-time / disaster recovery notes
- These are **logical** backups; they restore to the dump instant, not PITR.
  For PITR enable binlogs and ship them separately (out of scope here).
- To restore into a **fresh** cluster, install the chart first (empty DB), then
  run steps 1–4 against the new Service.

---

## Uninstalling

```bash
helm uninstall orders-db -n data
```

`ExternalSecret`s use `deletionPolicy: Retain`, so the underlying provider
secrets are never touched. The synced Kubernetes Secrets are garbage-collected
with the `ExternalSecret` (owner refs). The PVC retention follows
`mariadb.storage.persistentVolumeClaimRetentionPolicy`.
