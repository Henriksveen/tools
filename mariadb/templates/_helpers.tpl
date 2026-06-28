{{- define "mariadb.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "mariadb.fullname" -}}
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

{{- define "mariadb.mariadbFullname" -}}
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

{{- define "mariadb.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "mariadb.labels" -}}
helm.sh/chart: {{ include "mariadb.chart" . }}
{{ include "mariadb.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{- define "mariadb.selectorLabels" -}}
app.kubernetes.io/name: {{ include "mariadb.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "mariadb.rootSecretName" -}}
{{- $fromSub := "" -}}
{{- if .Values.mariadb.settings -}}
{{- $fromSub = .Values.mariadb.settings.existingSecret -}}
{{- end -}}
{{- if $fromSub -}}
{{- $fromSub -}}
{{- else if .Values.externalSecrets.rootCredential.secretName -}}
{{- .Values.externalSecrets.rootCredential.secretName -}}
{{- else -}}
{{- printf "%s-root" (include "mariadb.fullname" .) -}}
{{- end -}}
{{- end -}}

{{- define "mariadb.userSecretName" -}}
{{- $fromSub := "" -}}
{{- if .Values.mariadb.userDatabase -}}
{{- $fromSub = .Values.mariadb.userDatabase.existingSecret -}}
{{- end -}}
{{- if $fromSub -}}
{{- $fromSub -}}
{{- else if .Values.externalSecrets.userCredential.secretName -}}
{{- .Values.externalSecrets.userCredential.secretName -}}
{{- else -}}
{{- printf "%s-user" (include "mariadb.fullname" .) -}}
{{- end -}}
{{- end -}}

{{- define "mariadb.backupSecretName" -}}
{{- if .Values.externalSecrets.backupCredential.secretName -}}
{{- .Values.externalSecrets.backupCredential.secretName -}}
{{- else -}}
{{- printf "%s-backup" (include "mariadb.fullname" .) -}}
{{- end -}}
{{- end -}}

{{- define "mariadb.backupServiceAccountName" -}}
{{- if .Values.backup.serviceAccount.name -}}
{{- .Values.backup.serviceAccount.name -}}
{{- else -}}
{{- printf "%s-backup" (include "mariadb.fullname" .) -}}
{{- end -}}
{{- end -}}

{{- define "mariadb.backupHost" -}}
{{- if .Values.backup.connection.host -}}
{{- .Values.backup.connection.host -}}
{{- else -}}
{{- include "mariadb.mariadbFullname" . -}}
{{- end -}}
{{- end -}}

{{- define "mariadb.backupCredentialSecretName" -}}
{{- if .Values.backup.connection.existingCredentialSecret -}}
{{- .Values.backup.connection.existingCredentialSecret -}}
{{- else -}}
{{- include "mariadb.rootSecretName" . -}}
{{- end -}}
{{- end -}}

{{- define "mariadb.validate" -}}
{{- if .Values.externalSecrets.enabled -}}
{{- if not .Values.externalSecrets.secretStoreRef.name -}}
{{- fail "externalSecrets.enabled=true requires externalSecrets.secretStoreRef.name" -}}
{{- end -}}
{{- if and .Values.externalSecrets.rootCredential.enabled (not (and .Values.mariadb.settings .Values.mariadb.settings.existingSecret)) -}}
{{- fail "externalSecrets.rootCredential.enabled=true requires mariadb.settings.existingSecret" -}}
{{- end -}}
{{- if and .Values.externalSecrets.userCredential.enabled (not (and .Values.mariadb.userDatabase .Values.mariadb.userDatabase.existingSecret)) -}}
{{- fail "externalSecrets.userCredential.enabled=true requires mariadb.userDatabase.existingSecret" -}}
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
{{- else if ne .Values.backup.azure.authMethod "secret" -}}
{{- fail "backup.azure.authMethod must be one of: workloadIdentity, secret" -}}
{{- end -}}
{{- if and (eq .Values.backup.azure.authMethod "secret") (not (or .Values.backup.azure.connectionStringSecret .Values.externalSecrets.backupCredential.enabled)) -}}
{{- fail "backup.azure.authMethod=secret requires backup.azure.connectionStringSecret or externalSecrets.backupCredential.enabled=true" -}}
{{- end -}}
{{- end -}}
{{- end -}}
