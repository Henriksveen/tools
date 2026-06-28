{{/*
Expand the name of the chart.
*/}}
{{- define "mariadb-sonnet.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
Truncate to 63 chars because some Kubernetes name fields are limited.
*/}}
{{- define "mariadb-sonnet.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart label value.
*/}}
{{- define "mariadb-sonnet.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels applied to every resource.
*/}}
{{- define "mariadb-sonnet.labels" -}}
helm.sh/chart: {{ include "mariadb-sonnet.chart" . }}
{{ include "mariadb-sonnet.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels used in matchLabels / Service selectors.
*/}}
{{- define "mariadb-sonnet.selectorLabels" -}}
app.kubernetes.io/name: {{ include "mariadb-sonnet.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Backup-specific labels.
*/}}
{{- define "mariadb-sonnet.backupLabels" -}}
{{ include "mariadb-sonnet.labels" . }}
app.kubernetes.io/component: backup
{{- end }}

{{/*
Backup ServiceAccount name.
*/}}
{{- define "mariadb-sonnet.backupServiceAccountName" -}}
{{- if .Values.backupServiceAccount.name }}
{{- .Values.backupServiceAccount.name }}
{{- else }}
{{- printf "%s-backup" (include "mariadb-sonnet.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}

{{/*
Resolve the MariaDB host for the backup job.
Falls back to the Service created by the upstream sub-chart: <release>-mariadb.
*/}}
{{- define "mariadb-sonnet.backupMariadbHost" -}}
{{- if .Values.backup.mariadbHost }}
{{- .Values.backup.mariadbHost }}
{{- else }}
{{- printf "%s-mariadb" .Release.Name }}
{{- end }}
{{- end }}

{{/*
Blob path prefix — strip trailing slash then append one.
Produces an empty string when pathPrefix is unset.
*/}}
{{- define "mariadb-sonnet.blobPathPrefix" -}}
{{- if .Values.backup.azure.pathPrefix }}
{{- .Values.backup.azure.pathPrefix | trimSuffix "/" | printf "%s/" }}
{{- end }}
{{- end }}
