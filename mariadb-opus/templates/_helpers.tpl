{{/*
Expand the name of the chart.
*/}}
{{- define "mariadb-opus.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create a default fully qualified app name.

IMPORTANT: this MUST match the name the upstream groundhog2k/mariadb subchart
generates for its Service/StatefulSet, otherwise the backup job and credential
wiring point at the wrong objects. The subchart uses the same Bitnami-style
algorithm, so as long as fullnameOverride is mirrored the names line up.
*/}}
{{- define "mariadb-opus.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Name of the upstream MariaDB Service / StatefulSet.

The subchart is aliased as "mariadb". Its fullname honours
`.Values.mariadb.fullnameOverride` first, then falls back to a name derived
from the release. We reproduce that here so other templates can address it.
*/}}
{{- define "mariadb-opus.mariadbFullname" -}}
{{- if .Values.mariadb.fullnameOverride -}}
{{- .Values.mariadb.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default "mariadb" .Values.mariadb.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Chart label value (name + version).
*/}}
{{- define "mariadb-opus.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Common labels applied to resources owned by THIS chart.
*/}}
{{- define "mariadb-opus.labels" -}}
helm.sh/chart: {{ include "mariadb-opus.chart" . }}
{{ include "mariadb-opus.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{/*
Selector labels.
*/}}
{{- define "mariadb-opus.selectorLabels" -}}
app.kubernetes.io/name: {{ include "mariadb-opus.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
Common annotations.
*/}}
{{- define "mariadb-opus.annotations" -}}
{{- with .Values.commonAnnotations }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{/* ----------------------------------------------------------------------- */}}
{{/* Derived secret names. Centralised so the ExternalSecret, the subchart    */}}
{{/* wiring (in values via tpl is not possible, so done in templates), and    */}}
{{/* the backup job all agree on the same Secret names.                       */}}
{{/* ----------------------------------------------------------------------- */}}

{{/*
Root Secret name — SINGLE SOURCE OF TRUTH is mariadb.settings.existingSecret.
Resolution order:
  1. mariadb.settings.existingSecret   (the subchart actually consumes this)
  2. externalSecrets.rootCredential.secretName (explicit override)
  3. "<fullname>-root"                  (generated default)
This guarantees the ExternalSecret target and the subchart reference can never
drift: set existingSecret once and both sides follow.
*/}}
{{- define "mariadb-opus.rootSecretName" -}}
{{- $fromSub := "" -}}
{{- if .Values.mariadb.settings -}}
{{- $fromSub = .Values.mariadb.settings.existingSecret -}}
{{- end -}}
{{- if $fromSub -}}
{{- $fromSub -}}
{{- else if .Values.externalSecrets.rootCredential.secretName -}}
{{- .Values.externalSecrets.rootCredential.secretName -}}
{{- else -}}
{{- printf "%s-root" (include "mariadb-opus.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
User DB Secret name — SINGLE SOURCE OF TRUTH is
mariadb.userDatabase.existingSecret. Same resolution contract as root.
*/}}
{{- define "mariadb-opus.userSecretName" -}}
{{- $fromSub := "" -}}
{{- if .Values.mariadb.userDatabase -}}
{{- $fromSub = .Values.mariadb.userDatabase.existingSecret -}}
{{- end -}}
{{- if $fromSub -}}
{{- $fromSub -}}
{{- else if .Values.externalSecrets.userCredential.secretName -}}
{{- .Values.externalSecrets.userCredential.secretName -}}
{{- else -}}
{{- printf "%s-user" (include "mariadb-opus.fullname" .) -}}
{{- end -}}
{{- end -}}

{{- define "mariadb-opus.backupSecretName" -}}
{{- if .Values.externalSecrets.backupCredential.secretName -}}
{{- .Values.externalSecrets.backupCredential.secretName -}}
{{- else -}}
{{- printf "%s-backup" (include "mariadb-opus.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
Backup ServiceAccount name.
*/}}
{{- define "mariadb-opus.backupServiceAccountName" -}}
{{- if .Values.backup.serviceAccount.name -}}
{{- .Values.backup.serviceAccount.name -}}
{{- else -}}
{{- printf "%s-backup" (include "mariadb-opus.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
Resolve the DB host the backup job connects to. Defaults to the upstream
MariaDB service name when not explicitly overridden.
*/}}
{{- define "mariadb-opus.backupHost" -}}
{{- if .Values.backup.connection.host -}}
{{- .Values.backup.connection.host -}}
{{- else -}}
{{- include "mariadb-opus.mariadbFullname" . -}}
{{- end -}}
{{- end -}}

{{/*
Resolve the Secret + key holding the password the backup job uses.
Falls back to the root ExternalSecret target when not set.
*/}}
{{- define "mariadb-opus.backupCredentialSecretName" -}}
{{- if .Values.backup.connection.existingCredentialSecret -}}
{{- .Values.backup.connection.existingCredentialSecret -}}
{{- else -}}
{{- include "mariadb-opus.rootSecretName" . -}}
{{- end -}}
{{- end -}}

{{/*
Validation helper: fail fast on obviously broken configuration.
*/}}
{{- define "mariadb-opus.validate" -}}
{{- if .Values.externalSecrets.enabled -}}
{{- if not .Values.externalSecrets.secretStoreRef.name -}}
{{- fail "externalSecrets.enabled=true requires externalSecrets.secretStoreRef.name" -}}
{{- end -}}
{{- if and .Values.externalSecrets.rootCredential.enabled (not (and .Values.mariadb.settings .Values.mariadb.settings.existingSecret)) -}}
{{- fail "externalSecrets.rootCredential.enabled=true requires mariadb.settings.existingSecret to be set (single source of truth for the Secret name)" -}}
{{- end -}}
{{- if and .Values.externalSecrets.userCredential.enabled (not (and .Values.mariadb.userDatabase .Values.mariadb.userDatabase.existingSecret)) -}}
{{- fail "externalSecrets.userCredential.enabled=true requires mariadb.userDatabase.existingSecret to be set (single source of truth for the Secret name)" -}}
{{- end -}}
{{- end -}}
{{- if .Values.backup.enabled -}}
{{- if not .Values.backup.azure.storageAccount -}}
{{- fail "backup.enabled=true requires backup.azure.storageAccount" -}}
{{- end -}}
{{- if not .Values.backup.azure.container -}}
{{- fail "backup.enabled=true requires backup.azure.container" -}}
{{- end -}}
{{- if eq .Values.backup.azure.authMethod "workloadIdentity" -}}
{{- if not .Values.backup.azure.workloadIdentity.clientId -}}
{{- fail "backup.azure.authMethod=workloadIdentity requires backup.azure.workloadIdentity.clientId" -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
