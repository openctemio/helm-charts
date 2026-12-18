{{/*
The bundled Tenable.sc connector (tenableConnector.*). Names, labels and the
resolved settings the templates share.
*/}}
{{- define "openctem.tenableConnectorFullname" -}}
{{ include "openctem.componentFullname" (dict "context" . "component" "tenable-connector") }}
{{- end }}

{{- define "openctem.tenableConnectorSelectorLabels" -}}
{{ include "openctem.selectorLabels" . }}
app.kubernetes.io/component: tenable-connector
{{- end }}

{{- define "openctem.tenableConnectorLabels" -}}
{{ include "openctem.labels" . }}
app.kubernetes.io/component: tenable-connector
{{- end }}

{{- define "openctem.tenableConnectorSecretName" -}}
{{- .Values.tenableConnector.existingSecret | default (printf "%s-enrollment" (include "openctem.tenableConnectorFullname" .)) -}}
{{- end }}

{{- define "openctem.tenableConnectorSecretKey" -}}
{{- .Values.tenableConnector.existingSecretKey | default "token" -}}
{{- end }}

{{/*
The addresses the connector refuses as a Tenable.sc target, always including
loopback, the unspecified address and link-local (the cloud metadata service
answers there), plus tenableConnector.denyRanges: the cluster's pod and
service networks. Renders a JSON list.
*/}}
{{- define "openctem.tenableConnectorDenyRanges" -}}
{{- $tc := .Values.tenableConnector -}}
{{- $builtin := list "127.0.0.0/8" "0.0.0.0/8" "169.254.0.0/16" "::1/128" "fe80::/10" -}}
{{- $out := list -}}
{{- range $c := (concat $builtin ($tc.denyRanges | default list)) -}}
{{- if not (has (toString $c) $out) -}}{{- $out = append $out (toString $c) -}}{{- end -}}
{{- end -}}
{{- if and (eq (toString $.Values.api.appEnv) "production") (not $tc.denyRanges) -}}
{{- fail "\n\ntenableConnector.enabled=true with api.appEnv=production needs tenableConnector.denyRanges: the CIDRs of this cluster's pod and service networks (and any other network the connector must never reach). The connector refuses a Tenable.sc address inside them, so a tenant cannot aim it at the database, Redis or the API.\n" -}}
{{- end -}}
{{- $out | toJson -}}
{{- end }}

{{/*
The platform URL the connector enrolls against: tenableConnector.apiUrl, else
sensor.apiUrl. Must be https and reach the platform through the gateway or
ingress, never the API pods.
*/}}
{{- define "openctem.tenableConnectorApiUrl" -}}
{{- $sensor := include "openctem.sensor" . | fromYaml -}}
{{- $u := .Values.tenableConnector.apiUrl | default $sensor.apiUrl | default "" -}}
{{- if not (hasPrefix "https://" (lower $u)) -}}
{{- fail "\n\ntenableConnector.enabled=true needs tenableConnector.apiUrl (or sensor.apiUrl): the https URL of the platform through its gateway or ingress, for example https://openctem.example.com. The connector never talks to the API pods directly.\n" -}}
{{- end -}}
{{- $u -}}
{{- end }}

{{/* The job-signing pin: tenableConnector.jobSigning, else sensor.jobSigning. A JSON dict with root and keys. */}}
{{- define "openctem.tenableConnectorJobSigning" -}}
{{- $sensor := include "openctem.sensor" . | fromYaml -}}
{{- $own := .Values.tenableConnector.jobSigning | default dict -}}
{{- $theirs := $sensor.jobSigning | default dict -}}
{{- $root := $own.root | default $theirs.root | default "" -}}
{{- $keys := $own.keys | default $theirs.keys | default list -}}
{{- $pinRe := "^(SHA256:[0-9a-fA-F]{64}|[A-Za-z0-9+/]{43}=)$" -}}
{{- if and $root (not (regexMatch $pinRe (toString $root))) -}}
{{- fail "\n\ntenableConnector.jobSigning.root (or sensor.jobSigning.root) must be the offline root's key id (SHA256:<64 hex digits>) or its base64 Ed25519 public key.\n" -}}
{{- end -}}
{{- range $k := $keys -}}
{{- if not (regexMatch $pinRe (toString $k)) -}}
{{- fail (printf "\n\ntenableConnector.jobSigning.keys: %q is neither a key id (SHA256:<64 hex digits>) nor a base64 Ed25519 public key.\n" (toString $k)) -}}
{{- end -}}
{{- end -}}
{{- if and (eq (toString $.Values.api.appEnv) "production") (not $root) -}}
{{- fail "\n\ntenableConnector.enabled=true with api.appEnv=production needs tenableConnector.jobSigning.root (or sensor.jobSigning.root): the installation's offline job-signing root. Without it the connector would trust the signer key the API serves when it first connects.\n" -}}
{{- end -}}
{{- dict "root" $root "keys" $keys | toJson -}}
{{- end }}
