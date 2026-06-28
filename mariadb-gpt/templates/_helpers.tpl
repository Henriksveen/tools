{{- define "mariadb-gpt.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "mariadb-gpt.fullname" -}}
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

{{- define "mariadb-gpt.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "mariadb-gpt.labels" -}}
helm.sh/chart: {{ include "mariadb-gpt.chart" . }}
app.kubernetes.io/name: {{ include "mariadb-gpt.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{- define "mariadb-gpt.selectorLabels" -}}
app.kubernetes.io/name: {{ include "mariadb-gpt.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "mariadb-gpt.mariadbFullname" -}}
{{- if .Values.mariadb.fullnameOverride -}}
{{- .Values.mariadb.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-mariadb" .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "mariadb-gpt.secretName" -}}
{{- if .Values.externalSecrets.target.name -}}
{{- .Values.externalSecrets.target.name -}}
{{- else if .Values.mariadb.settings.existingSecret -}}
{{- .Values.mariadb.settings.existingSecret -}}
{{- else -}}
{{- printf "%s-credentials" (include "mariadb-gpt.fullname" .) -}}
{{- end -}}
{{- end -}}

{{- define "mariadb-gpt.backupServiceAccountName" -}}
{{- if .Values.backups.serviceAccount.name -}}
{{- .Values.backups.serviceAccount.name -}}
{{- else -}}
{{- printf "%s-backup" (include "mariadb-gpt.fullname" .) -}}
{{- end -}}
{{- end -}}
