# OpenCTEM Helm chart

Deploys the OpenCTEM API + UI, with an optional bundled sensor and optional
bundled PostgreSQL/Redis for dev/eval.

The defaults **fail closed** rather than run an insecure platform:
`api.appEnv` defaults to `production`, which makes the render refuse to run
without a stable encryption key and JWT secret, and turns the API's
`validateProduction()` into a hard boot gate (DB TLS, Redis TLS + strong
password, ≥64-char JWT secret, encryption key, secure cookies).

The defaults are **not a production configuration** by themselves:

- the bundled PostgreSQL and Redis are on (`postgresql.enabled`,
  `redis.enabled`). They have no TLS, so an API in production mode does not
  boot against them: production uses external datastores (see
  [Datastores](#datastores-bundled--deveval-only));
- `networkPolicy.enabled` is off.

Start production installs from `values-production.yaml`.

## Versions

`appVersion` is the default tag of the API, web console and migrations images,
and must be a released [OpenCTEM](https://github.com/openctemio/openctem/releases)
tag. The release workflow of `openctemio/openctem` opens the chart PR that
bumps it after each release when it has a token that may write here (OpenCTEM
RFC-037); the **Platform release check** workflow of this repository fails when
the chart stays behind a release. CI warns when `appVersion` names a tag
that does not exist (`tests/versions/check-published.sh`).

| Chart | appVersion (OpenCTEM) | Default images |
|---|---|---|
| 0.4.1 | v0.8.0 | `openctemio/api`, `openctemio/ui`, `openctemio/migrations` (Docker Hub, never published) |
| 0.5.0 – 0.22.0 | v0.9.0 | `ghcr.io/openctemio/openctem-api`, `ghcr.io/openctemio/openctem-web`, `ghcr.io/openctemio/migrations` |
| 0.22.1 | v0.9.1 | same |
| 0.22.2 – 0.23.0 | v0.9.2 | same |
| 0.23.1 | v0.9.3 | same |
| 0.23.2 | v0.9.4 | same |
| 0.23.3 | v0.9.5 | same |
| 0.23.4 | v0.9.6 | same |
| 0.23.5 – 0.28.0 | v0.9.7 | same |
| 0.29.0 – 0.31.0 | v0.10.1 | same, plus `ghcr.io/openctemio/openctem-console` (chart 0.28.0 and later) |
| 0.32.0 – 0.38.0 | v0.12.0 | same |
| 0.39.0 – 0.40.2 | v0.19.1 | same |
| 0.41.0 – 0.41.1 | v0.21.0 | same |
| 0.42.0 and 0.42.1 | v0.22.0 | same |
| 0.43.0 - 0.44.0 | v0.23.0 | `ghcr.io/openctemio/openctem-server` instead of `openctem-api`; the others as before |
| 0.45.0 | v0.30.0 | same |
| 0.46.0 and 0.47.0 | v0.31.0 | same |
| 0.48.0 and 0.48.1 | v0.34.0 | same |
| 0.49.0 and 0.49.1 | v0.35.0 | same |
| 0.50.0 | v0.35.1 | same |
| 0.50.1 and 0.50.2 | v0.35.2 | same |
| 0.51.0 and 0.51.1 | v0.36.2 | same |
| 0.52.0 | v0.36.3 | same |
| 0.53.0 | v0.36.4 | same |
| 0.53.1 | v0.36.5 | same |
| 0.54.0 | v0.37.0 | same |
| 0.55.0 and 0.55.1 | v0.38.1 | same |
| 0.56.0 | v0.38.2 | same |
| 0.57.0 | v0.38.3 | same |
| 0.58.0 | v0.38.4 | same |

The bundled gateway (`gateway.mode: caddy`) uses
`ghcr.io/openctemio/openctem-gateway` at the same tag (chart 0.22.0 and later).

Chart 0.4.1 (v0.8.0) names Docker Hub repositories that were never published:
deploy v0.8.0 with it and the GHCR images (`--set
api.image.repository=ghcr.io/openctemio/api --set
ui.image.repository=ghcr.io/openctemio/ui --set
api.migrations.image.repository=ghcr.io/openctemio/migrations`). Do not point
chart 0.5.0+ at v0.8.0 images: those charts rename the agent to the sensor,
which needs the v0.9.0 API.

Supported PostgreSQL: **16, 17 and 18; 17 is recommended** (OpenCTEM v0.12.0 and later; 16 and 18 are tested nightly,
17 on every change). With OpenCTEM v0.9.1 (chart 0.22.1) and later, 17 and 18 work. v0.9.0's
migrations stop at migration 001483 on PostgreSQL 18 (it records NOT NULL
constraints that migration did not expect); a database left dirty by that is
recovered with `migrate force 1481` and `up` on v0.9.1. The bundled evaluation
database stays pinned to 17.

## Quick start (dev / eval)

```bash
helm dependency build charts/openctem
helm install octem charts/openctem \
  --set api.appEnv=development        # relax the production boot gates
```

Dev/eval uses the **bundled** Bitnami Postgres/Redis. Do not use it for real data.

## Production

Use the provided example values: create the Secrets listed at its top, fill
every `<PLACEHOLDER>`, and deploy:

```bash
helm upgrade --install openctem charts/openctem \
  -n openctem --create-namespace \
  -f charts/openctem/values-production.yaml
helm test openctem -n openctem      # API /health and /ready, UI /api/health
```

The render fails on what the API would refuse at boot in production: the
bundled Redis (no TLS), Redis without TLS or with `tlsSkipVerify`, PostgreSQL
`sslmode=disable`, insecure cookies, and external datastores without a host or
credentials. `values.schema.json` rejects unknown top-level keys and wrong
types.

### Size presets

`values-small.yaml`, `values-medium.yaml` and `values-large.yaml` set resources,
replica counts, the API's connection pool and `GOMEMLIMIT`, and sensor volume
sizes for three installation sizes. Layer one over your production values (the
later file wins):

```bash
helm upgrade --install openctem charts/openctem -n openctem \
  -f charts/openctem/values-production.yaml -f charts/openctem/values-medium.yaml
```

| Preset | Up to | API requests / limits | UI |
|---|---|---|---|
| small | 50 users, 10k assets, 3 sensors | 500m, 512Mi / 2, 2Gi | 1 replica |
| medium | 500 users, 100k assets, 20 sensors | 2, 2Gi / 4, 4Gi | 2-4 (HPA) |
| large | 5,000 users, 1M assets, 200 sensors | 4, 4Gi / 8, 8Gi | 3-8 (HPA) |

PostgreSQL and Redis are external in production: size them from the
[sizing guide](https://docs.openctem.io/install/sizing/), which also says which
figures are measured. A preset sets `api.goMemLimit` (`GOMEMLIMIT`) and
`database.maxOpenConns` (`DB_MAX_OPEN_CONNS`), never `api.extraEnv`, so your own
`api.extraEnv` list is kept; an entry for either name there wins.

Production checklist (the chart enforces / warns on most of these):

- **Replicas**: run the API with **one** replica. Its schedulers and
  background controllers run in every replica, so the chart refuses more than
  one (`api.replicaCount`, or autoscaling `maxReplicas`) unless
  `api.allowMultipleReplicas` is set, which only an API release that documents
  multi-replica support should use. Run the UI with 2 or more replicas
  (`values-production.yaml` sets 2), with a PodDisruptionBudget
  (`minAvailable: 1`) and `topologySpreadConstraints` so replicas don't
  co-locate.
- **External datastores** — set `postgresql.enabled=false` /
  `redis.enabled=false` and point `database.*` / `redisConfig.*` at managed
  Postgres/Redis with TLS (see "Datastores" below). For certificates from a
  private CA, `database.tls.ca.existingSecret` (with `sslMode: verify-full`)
  and `api.redis.ca.existingSecret` mount the CA (`PGSSLROOTCERT`,
  `REDIS_TLS_CA_FILE`).
- **Pod hardening** (defaults): non-root, read-only root filesystems (the API
  writes only `/tmp` and its attachments volume, the console `/tmp` and
  `.next/cache`), every capability dropped, seccomp `RuntimeDefault`, and no
  service account token in any pod.
- **Stable secrets** — see "Secrets & GitOps" below (required in production).
- **NetworkPolicy** — enable `networkPolicy.enabled` on a CNI that enforces it.

## Job signer (signed sensor jobs)

From OpenCTEM v0.12.0 every job the API hands to a sensor is signed by
`openctem-signer`, with a key the API never holds, and a production API
refuses to start without it. The chart runs it as a **sidecar container of the
API pod** (`api.signer`, on by default): the signer listens on a Unix socket
only, so a memory-backed `emptyDir` shared by the two containers carries the
socket (`SIGNER_SOCKET=/run/openctem-signer/signer.sock` on both).

What keeps the key away from the API:

- The key and the signer's state (sequence counter, signing log, scope ledger)
  are mounted into the `signer` container only. The API container mounts the
  socket directory and nothing else of the signer's.
- The signer runs as its own user (`api.signer.runAsUser`, 1001; rendering
  fails when it equals the API's), non-root, read-only root filesystem, every
  capability dropped, no privilege escalation, the runtime default seccomp
  profile, no service account token (rendering fails when
  `api.serviceAccount.automount=true`), and no port.
- It shares the pod's network namespace, as every sidecar does. It binds no
  port, but a NetworkPolicy cannot tell its traffic from the API's.
- The signer holds one ledger and one signing log, so it is a single-writer:
  rendering fails with more than one API replica, and the Deployment uses the
  `Recreate` strategy (the volumes are ReadWriteOnce).

**Key.** Create it once, outside the chart, and give the chart the Secret
(`api.signer.key.existingSecret`; the key is never in values):

```bash
docker run --rm -v "$PWD:/out" --entrypoint /app/openctem-signer \
  ghcr.io/openctemio/openctem-server:v0.23.0 keygen -out /out/signer.pem   # prints the key id (openctem-api for v0.22.x and earlier)
kubectl -n openctem create secret generic openctem-signer-key --from-file=signer.pem
```

Then **back up `signer.pem` offline** and delete the local copy. An init
container (a pinned `busybox`, same hardening) copies it from the Secret to a
memory-backed volume with mode 0400, because the signer refuses a key that
group or others can read and a Secret volume cannot give that when the pod has
an `fsGroup`. Only that init container and the signer container mount the
Secret volume. Alternatively `api.signer.key.generate=true` creates the key on
first start into its own PersistentVolumeClaim (kept on `helm uninstall`; the
signer never replaces an existing key) and logs its id; back that volume up
offline as well. In dev/eval (`api.appEnv` other than production) the key is
generated without any setting; production must choose one of the two.
Losing the key means every sensor must pin a new one.

**Production refuses to render without the signer.** `api.signer.enabled=false`
with `api.appEnv=production` fails the render (mirroring the API's refusal),
and so does `SIGNER_DANGEROUS_ALLOW_UNSIGNED_JOBS` in `api.extraEnv`.

**Scope ledger.** The signer signs a job only inside the scope people
approved. A fresh signer enforces that at once, so an install that already has
scopes would stop scanning. `api.signer.ledger.mode` therefore defaults to
`audit`: every job is signed and each one outside the ledger is recorded.
Bootstrap the ledger, then set `enforce`:

```bash
kubectl -n openctem exec deploy/<release>-openctem-api -c api -- \
  ./server -signer-ledger-export /tmp/ledger.json     # prints its SHA-256
kubectl -n openctem cp <pod>:/tmp/ledger.json ./ledger.json -c api
# a second person reviews ledger.json, then stop the signer (it holds the
# ledger lock) and import it with the signer image, for example in a throwaway
# pod that mounts the signer-state claim, with
#   openctem-signer ledger import -file /dev/stdin < ledger.json
# and finally: helm upgrade ... --set api.signer.ledger.mode=enforce
```

The full ceremony, the key set signed by an offline root
(`api.signer.keyset.existingSecret`), the ledger modes and the signer's
variables (`api.signer.extraEnv`) are in the OpenCTEM documentation,
`server/docs/architecture/job-signing.md`.

### The bundled sensor pins the signer key (`sensor.jobSigning`)

A sensor that pins nothing trusts the job-signing keys the API serves when it
first connects, so an API compromised at install time could plant its own key.
The bundled sensor therefore reads a pin from a read-only ConfigMap file
(`SENSOR_JOB_SIGNING_ROOT_FILE` or `SENSOR_JOB_SIGNING_KEYS_FILE`). A pin read
from a file is exclusive: the keys taken at pairing are not trusted next to it.

| Values | Pin | Use |
|---|---|---|
| `sensor.jobSigning.root` | The offline root's key id (`SHA256:<hex>`) or public key; the sensor accepts the signer keys of the key set it signed, so keys rotate without touching the sensor. Needs `api.signer.keyset.existingSecret` | **Required in production** (`api.appEnv=production` with the sensor enabled fails to render without it) |
| `sensor.jobSigning.keys` | Signer public keys or key ids | When you manage keys without a root |
| neither (default, `sensor.jobSigning.fromSigner=true`) | The chart signer's own public key | Development and evaluation |

With the default, the signer writes its public key (`SIGNER_PUBLISH_DIR`) to a
memory volume only it writes. A small exporter container in the API pod
(`signer-pub-exporter`, shell and curl, `sensor.jobSigning.exporter.image`)
copies it into the ConfigMap `<release>-openctem-api-signer-pub`, which the
sensor mounts read-only. The exporter is the only container with a Kubernetes
token: a projected, one-hour token of the API's service account, mounted into
it alone (the pod keeps `automountServiceAccountToken: false`), and the Role
`<release>-openctem-api-signer-pub-exporter` allows only `get` and `patch` of
that one ConfigMap. The API container mounts neither the token nor the key
volume. The sensor pod waits (`ContainerCreating`) until the key is in the
ConfigMap, so it never pairs unpinned. Notes:

- With `networkPolicy.api.egress.allowAll=false`, add the Kubernetes API
  server to `networkPolicy.api.egress.extra`, or the exporter cannot write.
- A private registry mirrors `sensor.jobSigning.exporter.image` too.
- A new signer key (a lost key volume) is republished at once; restart the
  sensor afterwards, since it reads its pin at start.

For production, create the root and the key set as the OpenCTEM job-signing
documentation describes, then:

```bash
kubectl -n openctem create secret generic openctem-signer-keyset --from-file=keyset.json
helm upgrade openctem charts/openctem -n openctem -f values.yaml \
  --set api.signer.keyset.existingSecret=openctem-signer-keyset \
  --set sensor.jobSigning.root=SHA256:<root key id>
```

## First install: platform admin and first organization

OpenCTEM has no self-registration and, by default, no self-service
organizations: the **platform administrator** creates organizations. The
administrator is not a member of any
organization (it cannot see organization data); each organization has its own
owner, who invites users or configures SSO.

Bootstrap the administrators and the first organization in the install itself:

```yaml
api:
  signupMode: disabled                  # the default: no public sign-up
  bootstrapAdmin:
    enabled: true
    email: admin@example.com                # platform administrator
    backupEmail: breakglass@example.com     # break-glass backup administrator
    org:
      name: "Example Security"             # first organization
      ownerEmail: owner@example.com         # its owner (not one of the admins)
```

1. `helm install`. After the migrations, a post-install Job runs
   `/app/bootstrap-admin`. It creates both administrators, each with a
   temporary password printed **once** to the Job log, and creates the
   organization through the normal, audited organization service. The owner
   gets a one-time set-password link (valid 24h): emailed when the platform
   has an SMTP server (admin console, System > E-mail; for a headless install
   `BOOTSTRAP_SMTP_*` in `api.bootstrapAdmin.extraEnv` stores one; the link
   base is `SMTP_BASE_URL`, which `gateway.*` sets), otherwise printed in the
   Job log.
2. Read the log once and store the credentials (the break-glass ones offline):

   ```bash
   kubectl logs -n <ns> job/<fullname>-api-bootstrap-admin
   kubectl delete -n <ns> job/<fullname>-api-bootstrap-admin
   ```

   `<fullname>` is `<release>-openctem` (or just `<release>` when the release
   name contains `openctem`); `helm install` prints the exact commands. The
   Job is **kept** until you delete it (it is not deleted on success and has
   no `ttlSecondsAfterFinished`), so the one-time credentials cannot vanish
   before you read them.
3. The administrators sign in on `/login`, open the platform console (its own site, `admin.site`),
   enroll an authenticator (TOTP) and change the temporary password.
4. The owner sets a password with the link, signs in on `/login`, then invites
   users or configures SSO for the organization.

Further organizations: admin console → Organizations → Create. The Job fails
the release on a real error. Re-running the CLI is safe (existing admins are
left unchanged, an existing organization slug is skipped), e.g. to add the
first organization to an install that skipped it:

```bash
kubectl exec -n <ns> deploy/<fullname>-api -- /app/bootstrap-admin \
  -email=admin@example.com -backup-email=breakglass@example.com \
  -org-name="Example Security" -org-owner-email=owner@example.com
```

**Why the pod log and not a Secret.** Writing the credentials to a Kubernetes
Secret would need the Job's ServiceAccount (shared with the API pods) to get
create/patch on Secrets, a namespace-wide write privilege, plus a Kubernetes
client in the API image. The pod log is already protected by `pods/log` RBAC,
the passwords are temporary (they must be changed at first sign-in) and the
owner link expires in 24h.

| Value | Default | |
|---|---|---|
| `api.signupMode` | `disabled` | `SIGNUP_MODE`, the sign-up ceiling no console change can exceed. `disabled`: no public sign-up; only the platform administrator creates organizations (admin console or the bootstrap-admin org flags). `domain`: sign-up only for addresses on an organization's verified domain, who join that organization. `open`: anyone may sign up and create an organization (hosted service; see "Hosted-service sign-up"). Any other value, and the removed `api.tenantCreationMode`, fail the render. A `SIGNUP_MODE` in `api.extraEnv` wins. |
| `api.bootstrapAdmin.enabled` | `false` | Run the post-install bootstrap Job. |
| `api.bootstrapAdmin.email` / `name` / `role` | — / — / `super_admin` | The platform administrator. |
| `api.bootstrapAdmin.backupEmail` / `backupName` | — | The break-glass backup administrator (required unless `noBackup: true`). |
| `api.bootstrapAdmin.noBackup` / `force` | `false` | `-no-backup` (not recommended) / `-force` (delete and re-create an existing admin). |
| `api.bootstrapAdmin.org.name` / `ownerEmail` | — | The first organization and its owner. Set both or neither (the render fails otherwise). |
| `api.bootstrapAdmin.org.slug` / `ownerName` | — | Optional. Empty: derived from the name / the email. |
| `api.bootstrapAdmin.backoffLimit` / `activeDeadlineSeconds` | `0` / `300` | Job retries (0: a failure is reported once) and deadline. |

The Job also gets `APP_ENCRYPTION_KEY`, the API's `api.extraEnv`,
`api.extraEnvFrom` and gateway environment, and `api.bootstrapAdmin.extraEnv`
(only this Job): `BOOTSTRAP_SMTP_HOST`, `_PORT`, `_USER`, `_PASSWORD`, `_FROM`,
`_FROM_NAME`, `_STARTTLS` store the platform SMTP server when none is stored,
so the owner's link is e-mailed. `SMTP_HOST` and the other `SMTP_*` server
settings were removed from the API (the render fails on them in
`api.extraEnv`). It runs the binary without a shell, so values with spaces or
quotes are passed verbatim.

## Single-port gateway (one HTTPS entry point)

The chart can serve the UI **and** the REST API on one hostname and one HTTPS
port, so sensors, API clients, SCIM, webhooks and browsers all use
`https://<host>` (since chart 0.7.0). It is opt-in: `gateway.mode: none` (the
default) renders no gateway, and the per-component `api.ingress` /
`ui.ingress` / `*.httpRoute` keep working (give them a different host).

| `gateway.mode` | Renders | TLS | Routes API-key clients on any `/api/*` |
|---|---|---|---|
| `ingress` | one `Ingress` | ingress (`gateway.ingress.tls`, cert-manager) | **no**: dedicated paths only |
| `httpRoute` | one Gateway API `HTTPRoute` | the parent Gateway's listener | `Bearer oct_*` and `X-API-Key` (header matches) |
| `caddy` | Caddy `Deployment` + `Service` + `ConfigMap` + `PVC` | `internal` / `acme` / `files` / `http` | all rules |

**Routing** (the same in every mode). `files/gateway/` holds the OpenCTEM
gateway's `Caddyfile`, `planes.caddy` and `entrypoint.sh`, byte for byte from
openctemio/openctem `server/deploy/gateway/` at the release in
`files/gateway/UPSTREAM`, which also holds their sha256. `planes.caddy` is generated there from the API's
plane table (OpenCTEM RFC-041), and the `ingress` and `httpRoute` path lists
are read from it at render time, so every mode routes the same paths. Do not
edit the copies: run `scripts/sync-gateway.sh vX.Y.Z`. CI
(`tests/gateway/upstream.sh`) fails when a copy differs from the pinned release
and warns when that release is behind `develop`. The main site's TLS mode files
(`files/gateway/modes/*.site`) stay chart-owned.

- to the API, by plane (prefix match): sensor `/api/v2/sensor/`,
  `/api/v1/agent/`, `/api/v1/validation/evidence`; inbound `/hooks/`,
  `/api/v1/webhooks/incoming/`; `/scim/v2/`; `/api/v1/mcp`; ops `/health`,
  `/openapi.yaml`, `/docs`; the IdP-facing `/api/v1/auth/saml/`, `/api/v1/auth/sso-test` and
  `/api/v1/auth/backchannel-logout`; the browser WebSocket `/api/v1/ws`;
- to the API as well: `/api/*` with `Authorization: Bearer oct_*` or an
  `X-API-Key` header (`httpRoute`, `caddy`), and `/api/*` with
  `Authorization: Bearer *` but no `auth_token` session cookie (`caddy` only:
  Gateway API has no "header absent" match);
- never to the API: `/metrics`, `/ready`, `/debug/*` (`caddy` answers 404; the
  other modes send them to the UI, which has no such pages), and the API's
  ports 9090 / 2345 are never exposed;
- everything else to the UI, including the browser's cookie calls to `/api/v1/*`.

Why the header rules: the UI's `/api/v1` proxy authenticates with the browser's
session cookie and drops the caller's `Authorization` header, so an API-key
client sent there gets 401. **A plain Ingress cannot match headers**, so with
`gateway.mode=ingress` API-key clients work only on the dedicated paths. If
they need every `/api/v1/*` path, use `httpRoute` (needs RegularExpression
header matching, Extended support in Envoy Gateway, Istio, Cilium, NGINX
Gateway Fabric, Traefik, ...) or `caddy`, which can also sit behind your
existing ingress/load balancer with `gateway.caddy.tls.mode=http`.

Any mode also sets, on the API, `SERVER_TRUSTED_PROXIES` (from
`gateway.trustedProxies`), and `APP_URL`, `CORS_ALLOWED_ORIGINS`,
`SMTP_BASE_URL` (from `gateway.publicUrl`, default `https://<host>`; the API
checks the WebSocket `Origin` against `CORS_ALLOWED_ORIGINS`), and on the UI
`TRUST_PROXY_HEADERS=true` and `NEXT_PUBLIC_APP_URL` (the same origin, for the
console's Content-Security-Policy). A name already in `api.extraEnv` /
`ui.extraEnv` wins.

| Value | Default | Meaning |
|---|---|---|
| `gateway.mode` | `none` | `none`, `ingress`, `httpRoute`, `caddy`. |
| `gateway.host` | — | Public DNS name (or IP for caddy `internal`/`files`). Required, except caddy `http` with `publicUrl`. |
| `gateway.publicUrl` | `https://<host>` | Public origin; set it for a non-443 port. |
| `gateway.trustedProxies` | — | **Required** with a mode. CIDRs of the pods that connect to the API (gateway/ingress controller and UI), i.e. the cluster's pod CIDR (`10.244.0.0/16` kubeadm/flannel, `10.42.0.0/16` k3s; `kubectl cluster-info dump \| grep -m1 -- --cluster-cidr`). Only these may assert the client IP for the audit log and IP allowlists. Set without a mode, it only sets `SERVER_TRUSTED_PROXIES`. |
| `gateway.ingress.className` / `.annotations` | — | WebSockets and uploads usually need e.g. `nginx.ingress.kubernetes.io/proxy-read-timeout: "3600"`, `proxy-body-size: "256m"`. |
| `gateway.ingress.tls.enabled` / `.secretName` | `true` / `<fullname>-gateway-tls` | TLS for `host`. |
| `gateway.ingress.tls.clusterIssuer` / `.issuer` | — | Adds the cert-manager annotation. |
| `gateway.httpRoute.parentRefs` | `[{name: gateway, sectionName: https}]` | The Gateway (and its HTTPS listener). |
| `gateway.httpRoute.apiKeyHeaderRouting` | `true` | The `Bearer oct_*` / `X-API-Key` header rule. |
| `gateway.caddy.image` | `ghcr.io/openctemio/openctem-gateway:<appVersion>` | The OpenCTEM gateway image: Caddy plus the layer4 module (`image.layer4: true`), which the sensor gRPC routing needs (below). The stock `caddy` image works with `layer4: false`. |
| `gateway.caddy.sensorGateway` | `""` | Sensor gRPC routing on port 443: `alpn` (default with `image.layer4` and a TLS mode), `passthrough`, `off` (default with the stock image or `tls.mode: http`). See [Sensor protocol v3](#sensor-protocol-v3-grpc-over-mutual-tls). |
| `gateway.caddy.tls.mode` | `internal` | `internal`: Caddy's own CA (LAN / IP installs). `acme`: Let's Encrypt (`tls.acme.email` required, `tls.acme.ca`). `files`: your `kubernetes.io/tls` Secret (`tls.files.secretName`, `certKey`, `keyKey`). `http`: plain HTTP on port 80 behind a TLS proxy; **refused unless `tls.allowPlainHttp: true`**. |
| `gateway.caddy.frontProxies` | `[]` | Proxies in front of Caddy whose `X-Forwarded-For` it believes (`http` mode behind an L7 proxy). |
| `gateway.caddy.service.type` | `LoadBalancer` | Exposes **443 only** (`http` mode: 80 only). `service.http.enabled` adds 80 in `acme` mode (HTTP-01 + redirect). `externalTrafficPolicy: Local` keeps the client address. |
| `gateway.caddy.persistence` | PVC `1Gi`, RWO | `/data`: certificates, ACME account, internal CA. Kept on uninstall (`helm.sh/resource-policy: keep`). `enabled: false` = `emptyDir` (a new CA on every reschedule). |
| `gateway.caddy.maxBodySize` | `256MB` | Above the API's largest per-route limit. |

The bundled Caddy runs one replica (its `/data` is ReadWriteOnce) as uid 1000
with a read-only root filesystem, every capability dropped except
`NET_BIND_SERVICE` (the image's `caddy` binary carries that file capability
and will not start without it), and `allowPrivilegeEscalation: false`; this
meets the `restricted` Pod Security Standard. Its admin API (`:2019`) stays
inside the pod.

**Internal CA** (`tls.mode=internal`): give sensors (`SSL_CERT_FILE`) and
browsers the root certificate, created on first start:

```bash
kubectl -n openctem exec deploy/<release>-openctem-gateway -- \
  cat /data/caddy/pki/authorities/local/root.crt > openctem-root-ca.crt
```

Example, bundled Caddy with your own certificate:

```bash
kubectl -n openctem create secret tls openctem-tls --cert=fullchain.pem --key=privkey.pem
helm upgrade --install openctem charts/openctem -n openctem -f values.yaml \
  --set gateway.mode=caddy --set gateway.host=ctem.example.com \
  --set 'gateway.trustedProxies={10.244.0.0/16}' \
  --set gateway.caddy.tls.mode=files --set gateway.caddy.tls.files.secretName=openctem-tls
```

With `networkPolicy.enabled`, the gateway's public port is open to any source;
in `caddy` mode the UI accepts only the gateway (unless `ui.ingress` /
`ui.httpRoute` is also enabled), and in `ingress` / `httpRoute` mode the
ingress controller (`networkPolicy.ingressController*Selector`) may reach the
API on 8080.

## Sensor protocol v3 (gRPC over mutual TLS)

OpenCTEM RFC-059. The API serves protocol v3 by itself
(`SENSOR_TRANSPORT_V3=auto`); there is nothing to turn on:

- the **HTTPS binding** (`/api/v3/sensor`, through the normal routing) is
  always served, behind any gateway or ingress;
- the **gRPC binding** (mutual TLS, the API's `sensor-mtls` port) is
  advertised to sensors only while the API's self-probe reaches it through
  the public endpoint. The endpoint is the host and port of the public URL
  (`gateway.publicUrl`, else `APP_URL`) unless `api.sensorTransport.publicHost`
  names another. A gateway that terminates TLS for that endpoint fails the
  probe, so sensors are never sent where gRPC cannot work; they stay on HTTPS.

The chart always mounts the sensor CA (made once with `genCA`, kept across
upgrades and `helm uninstall`, or yours) and exposes the mTLS port on the API
Service. `api.sensorTransport.mode=off` is the emergency switch: no v3 at all,
every sensor back on v2 at its next call.

| Value | Default | Meaning |
|---|---|---|
| `api.sensorTransport.mode` | `auto` | `SENSOR_TRANSPORT_V3`: `auto` or `off`. |
| `api.sensorTransport.publicHost` | `""` | `SENSOR_PUBLIC_HOST`, `host:port` sensors dial for gRPC. Empty: derived from the public URL. Set it for a dedicated sensor host name or the dedicated Service's address. |
| `api.sensorTransport.mtls.port` | `9443` | The API's mTLS listener (container and Service port). |
| `api.sensorTransport.mtls.certTTL` | `168h` | Client certificate lifetime (1h..720h). |
| `api.sensorTransport.mtls.trustedProxies` | `[]` | `SENSOR_MTLS_TRUSTED_PROXIES`: CIDRs whose PROXY protocol v2 header is believed. Empty: `gateway.trustedProxies` when the bundled Caddy routes sensors, else none. |
| `api.sensorTransport.mtls.ca.existingSecret` | `""` | Your sensor CA (`tls.crt`, `tls.key`). It is not the job-signing key. |
| `api.sensorTransport.dedicatedService.*` | off | The gRPC binding on its own Service (`LoadBalancer`, port 443): a separate address or any TCP load balancer. Needs `publicHost`. Never terminate TLS in front of it. |
| `gateway.caddy.image.layer4` | `true` | The gateway image has the layer4 module (the default image does). |
| `gateway.caddy.sensorGateway` | `""` | `OPENCTEM_SENSOR_GATEWAY`: `alpn`, `passthrough` or `off`. Empty: `alpn` with `image.layer4` and a TLS mode, else `off`. |

### Deployment modes

**Bundled Caddy with the layer4 image (gRPC on the same port 443).** The
default gateway image, `ghcr.io/openctemio/openctem-gateway` (Caddy plus
caddy-l4, built from openctemio/openctem `server/deploy/gateway/Dockerfile`), has
the module, so this is the default:

```yaml
gateway:
  mode: caddy
  host: ctem.example.com          # or an IP address (tls.mode internal/files)
  trustedProxies: [10.42.0.0/16]  # sensorGateway defaults to alpn
```

A TLS connection whose ClientHello offers the ALPN id `openctem-sensor/3` is
not terminated: it passes to the API's mTLS port behind a PROXY v2 header.
Browsers, API clients and HTTPS sensors never offer that id and are served as
before. Works with one host name, an IP address or no DNS at all; no public
certificate is needed for gRPC (the API mints its server certificate from the
sensor CA, which sensors pin). The API believes the PROXY header only from
`gateway.trustedProxies` (or `mtls.trustedProxies`).

**Dedicated sensor host name** (also for sensors that do not offer the ALPN id
yet): `gateway.caddy.sensorGateway: passthrough` and
`api.sensorTransport.publicHost: sensors.example.com:443`. That name must
resolve to the gateway and differ from `gateway.host`; it is routed by SNI.

**Stock Caddy image, `ingress`, `httpRoute`, any L7 load balancer.** Nothing to
set: the probe meets the gateway's own certificate, nothing is advertised and
sensors use the HTTPS binding. Keep response buffering off for
`/api/v3/sensor` so the `Subscribe` stream flows (the bundled Caddy does).

**ingress-nginx with SSL passthrough.** It routes by SNI only, so give sensors
their own host name: start the controller with `--enable-ssl-passthrough`, set
`api.sensorTransport.publicHost: sensors.example.com:443`, and add (for
example through `extraManifests`) an Ingress for that host to the API
Service's `sensor-mtls` port:

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: openctem-sensors
  annotations:
    nginx.ingress.kubernetes.io/ssl-passthrough: "true"
spec:
  ingressClassName: nginx
  rules:
    - host: sensors.example.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: openctem-api   # your API Service (kubectl get svc -l app.kubernetes.io/component=api)
                port:
                  name: sensor-mtls
```

No PROXY header is sent there, so leave `mtls.trustedProxies` empty. With
`networkPolicy.enabled`, the ingress controller (the
`networkPolicy.ingressController*Selector`s) may reach the mTLS port when
`publicHost` is set in `ingress`/`httpRoute` mode.

**Separate port or TCP load balancer.** `api.sensorTransport.dedicatedService`
with `publicHost` set to the address and port sensors reach it at.

**The API terminating TLS itself** (`SERVER_TLS_CERT_FILE`/`SERVER_TLS_KEY_FILE`,
one port without a proxy) is not supported by the chart yet: the web console,
the gateway, the probes and the ServiceMonitor reach the API over plain HTTP.
Use one of the modes above.

**Self-probe and egress.** The API dials its own public endpoint. With
`networkPolicy.api.egress.allowAll=false`, add that endpoint (the gateway's
load balancer address, port 443) to `networkPolicy.api.egress.extra`, or the
probe fails and sensors stay on HTTPS. NetworkPolicy opens the mTLS port to
the release's pods, to the ingress controller (passthrough Ingress) or to
everyone (dedicated Service): the client certificate is the access control.
Status: `GET /api/v1/sensors/transport` and the metric
`openctem_sensor_transport_grpc_advertised`.

## Secrets & GitOps (IMPORTANT — data-loss footgun)

`APP_ENCRYPTION_KEY` encrypts stored integration credentials and
`AUTH_JWT_SECRET` signs sessions. Both must stay **stable forever**: rotating
the encryption key makes all stored integration credentials permanently
undecryptable; rotating the JWT secret logs every user out.

For dev/staging the chart can auto-generate these once and reuse them across
upgrades via a cluster `lookup`. **That pattern is unsafe under GitOps**
(`helm template`, ArgoCD, Flux): `lookup` returns empty on every render, so the
keys would regenerate on every sync.

Therefore, when `api.appEnv=production` the chart is **fail-closed**: it will
refuse to render unless you provide a stable value for each. Provide **one** of:

- `api.encryption.existingSecret` / `api.auth.existingSecret` — **recommended**.
  Works cleanly with External Secrets Operator, sealed-secrets and GitOps.

  ```yaml
  api:
    encryption: { existingSecret: openctem-api-encryption, keyRef: APP_ENCRYPTION_KEY }
    auth:       { existingSecret: openctem-api-jwt,        jwtSecretKey: AUTH_JWT_SECRET }
  ```

- or explicit values `api.encryption.key` / `api.auth.jwtSecret` (kept stable in
  your values source):
  `openssl rand -hex 32` (encryption) and `openssl rand -base64 48` (JWT).

## Datastores (bundled = dev/eval only)

The bundled Bitnami Postgres/Redis subcharts are single-instance, unbacked-up,
and **Bitnami has deprecated its free Docker Hub images** (a supply-chain risk
for the bundled path). The bundled Redis also cannot terminate TLS, so it can
never satisfy the production Redis boot gate.

**Production must use external managed datastores** with TLS:
`postgresql.enabled=false` + `database.*`, `redis.enabled=false` +
`redisConfig.*` (+ `api.redis.tlsEnabled=true`, `api.migrations.sslMode=require`).

Subchart versions are **pinned** (Postgres 18.5.6, Redis 25.3.2) for
reproducible builds; bump deliberately and re-run `helm dependency update`.

The bundled Postgres image is `bitnamilegacy/postgresql:17.6.0-debian-12-r4`,
which gets no security updates (it lacks the PostgreSQL 17.12 fixes): one more
reason to run production on an external, patched PostgreSQL 17.

### Least-privilege database roles

The API should never connect as the Postgres superuser. With an external
database, use two roles (OpenCTEM `server/docs/deployment/database-roles.md`):

- `openctem_migrator` owns the schema; the migration Jobs (up and down) connect
  as it (`database.migrator.*`).
- `openctem_app` may only read and write rows; the API connects as it
  (`database.auth.*`).

Create both once, as the superuser, with the bootstrap script from the
OpenCTEM repository (idempotent; re-run it after restoring a dump):

```bash
psql "postgres://postgres@db.example.com:5432/openctem" -v ON_ERROR_STOP=1 \
  -v app_password="$APP_PW" -v migrator_password="$MIGRATOR_PW" \
  -f server/deploy/postgres/least-privilege-roles.sql
```

then set `database.auth.username=openctem_app` and
`database.migrator.username=openctem_migrator` (or point
`database.migrator.existingSecret` at a Secret with `DB_MIGRATE_USER` /
`DB_MIGRATE_PASSWORD`). `values-production.yaml` does this by default. Leaving
`database.migrator` empty keeps the single-role layout, where migrations use
`database.auth`. The bundled dev Postgres has one user and ignores it.

Optionally a third role, `openctem_console`, alone writes the platform
console's identity tables (administrators, console sessions and credentials,
the platform identity provider); the API's role then only reads
`admin_users`. Add `-v admin_user=openctem_console -v admin_password="$CONSOLE_PW"`
to the script above, then set `database.console.username=openctem_console`
and `database.console.password` (or `database.console.existingSecret` with
`DB_ADMIN_USER` / `DB_ADMIN_PASSWORD`). The API opens a second small pool as
it, and the bootstrap Job connects as it. Re-run the script with `admin_user`
after each upgrade that adds a console table (it is idempotent).

## Backups to off-cluster storage

Off by default. `backup.enabled=true` creates a CronJob that dumps the database (`pg_dump`, custom
format, checked with `pg_restore --list`), encrypts it on the way out and uploads it to S3-compatible
storage (AWS S3, Cloudflare R2, MinIO) or an SFTP host. The dump and the upload run in two containers of
one pod: the dump container holds only the database credentials, the upload container only the storage
Secret. The RPO is the schedule (daily by default). For recovery to a point in time use the managed
database's own point-in-time recovery or your Postgres operator's: a chart cannot archive WAL of an
external database. (The Compose overlay and the Ansible kit do archive WAL for self-managed Postgres.)

Create the Secret with one key, `rclone.conf`: the storage remote and a `crypt` remote layered over it.
The crypt remote encrypts file contents and names before they leave the cluster; keep its two passwords
outside the cluster too, because without them the backups cannot be read.

```ini
[offsite]
type = s3
provider = Cloudflare            # AWS, Minio, ... ; for R2 the endpoint below
access_key_id = <key id>
secret_access_key = <secret>
endpoint = https://<account id>.r2.cloudflarestorage.com

[openctem-crypt]
type = crypt
remote = offsite:my-openctem-backups
password = <output of: rclone obscure "$(openssl rand -base64 32)">
password2 = <output of: rclone obscure "$(openssl rand -base64 32)">
```

For SFTP use `type = sftp`, `host`, `user`, `shell_type = unix`, `md5sum_command = none`,
`sha1sum_command = none`, `known_hosts_file = /config/rclone/known_hosts` and
`key_file = /config/rclone/sftp_key`, and put the `known_hosts` (all of the host's key types, taken
from a channel you trust) and `sftp_key` files in the same Secret.

```bash
kubectl -n openctem create secret generic openctem-backup \
  --from-file=rclone.conf=./rclone.conf
helm upgrade --install openctem openctemio/openctem -n openctem \
  --set backup.enabled=true --set backup.rclone.existingSecret=openctem-backup
```

Give the storage credential write and read rights only (no delete) and expire old backups with a
bucket lifecycle rule; `backup.retentionDays` (default 0, no deletion) makes the job delete old
backups itself and then needs a credential that can delete, so a compromised cluster could also wipe
the history. With object lock on the bucket, a delete cannot remove a locked backup. Use a dedicated
read-only database role (`backup.database.existingSecret`, a member of `pg_read_all_data`) instead
of the application's role. `kubectl -n openctem create job --from=cronjob/<release>-backup test-backup`
runs one now. Restore a dump with `rclone cat openctem-crypt:openctem/<UTC time>/openctem.dump | pg_restore -d <new database> --no-owner`,
and rehearse that restore at least monthly. Uploaded files, the encryption key Secret and the
rest of the cluster state are not in this dump; back them up separately.

## Attachment storage

Uploaded attachments and finding evidence (`api.attachments`) live either on a
volume or in an S3-compatible bucket. Before chart 0.10.0 they were written to
the API pod's own filesystem: lost on every restart or upgrade, and split
across pods when more than one API replica ran.

| Setup | Values | Replicas |
|---|---|---|
| Volume, ReadWriteOnce (default) | `api.attachments.storage=local` (10Gi PVC at `/app/data`) | 1 (the Deployment uses `Recreate`) |
| Volume, ReadWriteMany | `api.attachments.persistence.accessModes={ReadWriteMany}` + an RWX `storageClass` (NFS, CephFS, EFS, Azure Files, ...) | any |
| S3 / MinIO | `api.attachments.storage=s3`, `s3.bucket`, `s3.existingSecret` (keys `STORAGE_ACCESS_KEY` / `STORAGE_SECRET_KEY`), `s3.endpoint` for MinIO | any |
| No persistence | `api.attachments.persistence.enabled=false` (emptyDir) | 1, files lost with the pod |

Rendering **fails** when the API can run more than one pod (`api.replicaCount > 1`,
or `api.autoscaling.enabled` with `maxReplicas > 1`) and the storage is a
ReadWriteOnce volume or an emptyDir: only one pod could mount it, or each pod
would see different files. With `existingClaim`, list `ReadWriteMany` in
`accessModes` to confirm the claim is RWX.

```bash
kubectl -n openctem create secret generic openctem-attachments-s3 \
  --from-literal=STORAGE_ACCESS_KEY=... --from-literal=STORAGE_SECRET_KEY=...
helm upgrade --install openctem openctem/openctem -n openctem \
  --set api.attachments.storage=s3 \
  --set api.attachments.s3.bucket=openctem-attachments \
  --set api.attachments.s3.existingSecret=openctem-attachments-s3
# MinIO: --set api.attachments.s3.provider=minio --set api.attachments.s3.endpoint=http://minio.storage.svc:9000
```

S3 storage needs an API release with server-wide S3 support
(`STORAGE_PROVIDER=s3`); older API images ignore it
and keep files on the pod's disk. The created PVC carries
`helm.sh/resource-policy: keep`, so `helm uninstall` leaves the files; delete
the claim by hand to remove them. Switching storage later does not move
existing files. Back the volume or bucket up together with the database.

## Rollback & down-migration

`helm rollback` reverts Kubernetes manifests **only** — it does **not**
down-migrate the database. The schema stays at the newer version, so the app
version you roll back to must be forward-compatible with it (OpenCTEM migrations
are designed to be). If it is not, revert the schema first:

```bash
# Gated, manual down-migration Job (disabled by default). Back up the DB first.
helm upgrade openctem charts/openctem -n openctem -f values-production.yaml \
  --set api.migrations.downMigration.enabled=true \
  --set api.migrations.downMigration.steps=1
# runs `migrate ... down 1`; then disable it again.
```

or run `migrate ... down <N>` by hand against the database.

## NetworkPolicy

`networkPolicy.enabled=true` renders a default-deny-ingress baseline for the
release's pods plus allow rules for the real flows (ingress→ui, ui/test→api,
test→ui, the single-port gateway's flows, api/migrations→postgres:5432
& redis:6379, api egress). Requires a CNI that enforces NetworkPolicy. The
default-deny selects only this release's pods (`app.kubernetes.io/instance`);
a dedicated namespace is still recommended.
API egress defaults to permissive (`networkPolicy.api.egress.allowAll=true`) so
threat-intel / CVE / CT feeds keep working; pin it with
`networkPolicy.api.egress.extra` when you can enumerate those endpoints.

The bundled sensor has its own policy (`sensor.networkPolicy`), rendered
whenever the sensor is enabled, with or without `networkPolicy.enabled`. The
sensor parses responses of hostile scan targets, so its pod accepts no
connection and may connect only to DNS (port 53), the API pods (port 8080 and
the sensor protocol v3 port), the bundled gateway (`gateway.mode=caddy`,
port 443) and the internet minus `sensor.networkPolicy.egress.exceptCidrs`:
RFC 1918 and ULA ranges, CGNAT, loopback and link-local, where the cloud
metadata service (`169.254.169.254`) answers. PostgreSQL, Redis, the console,
the UI and other in-cluster services are therefore refused, and the
release-wide PostgreSQL and Redis policies also exclude the sensor pods.

- If your cluster's pod or service network uses public addresses, add those
  CIDRs to `sensor.networkPolicy.egress.exceptCidrs`.
- An external `sensor.apiUrl` on a private address (an internal load
  balancer), a scan proxy, or the private ranges a sensor with
  `sensor.allowPrivateTargets=1` may scan go in
  `sensor.networkPolicy.egress.extra` (a list of NetworkPolicy egress rules).
- The Kubernetes API server of a managed cluster may have a public address;
  the sensor pod carries no service account token.

## Monitoring (optional)

Operator alerting on the running platform: what to watch, the alert rules
and a runbook per alert are in OpenCTEM
`server/docs/operations/monitoring.md`. On a cluster with the Prometheus
Operator:

```yaml
monitoring:
  enabled: true              # the API serves /metrics with a bearer token
  serviceMonitor:
    enabled: true
    labels: {release: kube-prometheus-stack}   # what your Prometheus selects
  prometheusRule:
    enabled: true
    labels: {release: kube-prometheus-stack}
  prometheusNamespaceSelector: {kubernetes.io/metadata.name: monitoring}  # with networkPolicy.enabled
```

- `monitoring.enabled` sets `METRICS_TOKEN` on the API from a Secret (random,
  generated once and kept across upgrades; or `monitoring.existingSecret`).
  Without it the API answers 404 on `/metrics`. The gateway never routes
  `/metrics`.
- The ServiceMonitor scrapes the API Service with that token and labels the
  job `openctem-api`, the name the rules use.
- The PrometheusRule holds the OpenCTEM groups `openctem-api`,
  `openctem-work` and `openctem-security` (`monitoring.prometheusRule.groups`)
  plus `ApiTargetDown`. The host, Postgres, Redis and container groups of the
  compose stack are left out: the cluster's own monitoring covers those. The
  rules are `files/monitoring/openctem-rules.yml`, a copy of the monorepo's
  `deploy/observability/prometheus/rules/openctem.yml` pinned in
  `files/monitoring/UPSTREAM`; refresh it with `scripts/sync-monitoring.sh vX.Y.Z`,
  never by hand (CI checks the copy).
- Route the alerts to Telegram or Slack in your Alertmanager. Labels carry no
  tenant or user data. Some rules read metrics added after OpenCTEM v0.9.0;
  with an older API image they stay silent.

## helm test

`helm test <release>` runs an in-cluster Pod that fetches the API `/health` and
`/ready` (PostgreSQL and Redis reachable) and the UI `/api/health`. Toggle with
`tests.enabled`.

## Bundled sensor (optional)

`sensor.enabled=true` runs a co-located OpenCTEM sensor (`openctemio-sensor`)
next to the API, for work the cluster can reach (public DAST, recon,
validation). Scanning an internal network still needs a remote sensor.

By default the sensor **pairs** with the platform: it has no API key, makes
its own Ed25519 key in its data volume, and logs a code and a fingerprint.
An administrator enters the code under **Sensors > Add sensor**, checks
that the console shows the same fingerprint, and approves it; from then on
the sensor signs every request with its key. Nothing secret goes through Helm
values or a Secret.

```bash
# 1. Enable it.
helm upgrade openctem charts/openctem -n openctem -f values.yaml \
  --set sensor.enabled=true --set sensor.apiUrl=https://api.example.com
# 2. Read the pairing code and fingerprint, then approve it in the console
#    (Sensors > Add sensor). A request that expires is replaced by a new one.
kubectl -n openctem logs deploy/openctem-openctem-sensor
```

Keep the data volume (`sensor.data.persistence`, on by default; the render
fails without it while the sensor pairs): one PersistentVolumeClaim at
`/var/lib/openctem` holding `state/` (the sensor's identity: a pod without it
has to be paired again), `outbox/` (results the platform has not accepted
yet) and `content/` (the scanner cache). Back it up like a credential; the
`content/` cache can be left out.

**Upgrading to 0.35.0 (behaviour change; the bundled sensor is v0.33.0).** An existing install with the sensor
enabled that renders an `http://` sensor API URL (the default) fails to render
after this upgrade until you choose one of the two options below. Nothing
running is changed until you do.

The same release changes `storageLayout: split` installs: the sensor's local
store (the key that encrypts its outbox) now lives on the state volume at
`state/store` (`SENSOR_STORE_DIR`, a 0700 directory with 0600 files), and job
workspaces run in an emptyDir at `/var/lib/openctem/workspaces`
(`sensor.workspaces.sizeLimit`, default `2Gi`, lost with the pod). The root
filesystem stays read-only. The first start creates the store; a sensor that
never had a writable store cannot have a queued outbox, so there is nothing
to migrate. Keep the state and outbox volumes together: an outbox that
outlives its state volume cannot be read.

The sensor refuses plain `http` to a host that is not loopback
(`SENSOR_ALLOW_INSECURE_HTTP`), and the default `sensor.apiUrl` is the
in-cluster API Service over `http`. Since chart 0.35.0 the render therefore
fails until you set `sensor.apiUrl` to an `https` URL the sensor reaches
directly (preferred), or set `sensor.allowInsecureHTTP=true` (development and
evaluation only: the sensor's traffic crosses the cluster network in clear
text, and the chart renders `SENSOR_ALLOW_INSECURE_HTTP=1`).

### Pair with a code from the console

Instead of reading the sensor's own code from its log, create one first:
**Sensors > Add sensor > Create a pairing code** and pass it to the chart.
The code is single use and expires after 10 minutes, so it is not a secret,
but prefer `--set` to committing it to a values file:

```bash
helm upgrade --install openctem charts/openctem -n openctem -f values.yaml \
  --set sensor.enabled=true --set sensor.apiUrl=https://api.example.com \
  --set sensor.pairingCode=ABCD-EFGH
```

The chart renders it as `SENSOR_PAIRING_CODE` (only with
`sensor.enrollment=pairing` and no API key). Or keep it in a Secret you
create, with `sensor.pairingCodeExistingSecret` (key `pairing-code`, or
`sensor.pairingCodeExistingSecretKey`); the code is then read from the Secret
as an environment variable.

A spent or expired code is never reused: the sensor falls back to printing its
own code in `kubectl logs`. Once the sensor is paired the code is ignored;
remove it so a later values file does not carry a dead code:

```bash
helm upgrade openctem charts/openctem -n openctem --reuse-values --set sensor.pairingCode=
```

### Keeping the identity on uninstall

`sensor.persistence.keepOnUninstall` (default `true`) annotates the volume
that holds the sensor's identity (the data volume, or the state volume with
`sensor.storageLayout=split`) with `helm.sh/resource-policy: keep`, so
`helm uninstall` does not delete the private key and a reinstall does not need
a new pairing. The trade-off: the volume stays behind after an uninstall, and
you delete it by hand when the sensor is gone for good:

```bash
kubectl -n openctem delete pvc openctem-openctem-sensor-data   # or ...-sensor-state (split layout)
```

Set it to `false` to have the volume deleted with the release (then the sensor
must be re-paired). The scanner content cache (split layout) is never kept.
A claim set with `existingClaim` is yours: the chart does not touch it.

### Re-pair a sensor

Re-pair when the sensor lost its identity (the volume was deleted, the
cluster was rebuilt) or when its key may be compromised. A re-pair keeps the
sensor's name, zones and grant; its trust returns to New until an
administrator approves the new key.

1. In the console open the sensor and choose **Re-pair...**, pick the reason
   and copy the code (single use, 10 minutes).
2. Give the sensor a new identity only if the old one is lost or compromised.
   The root filesystem is read-only, so the identity directory cannot be
   wiped from inside the pod: stop the sensor and delete its volume. If the
   identity is intact and you only need to restore the link, skip this step.

   ```bash
   helm upgrade openctem charts/openctem -n openctem --reuse-values --set sensor.replicaCount=0
   kubectl -n openctem delete pvc openctem-openctem-sensor-data   # or ...-sensor-state
   ```

3. Start the sensor with the code (the chart recreates the volume):

   ```bash
   helm upgrade openctem charts/openctem -n openctem --reuse-values \
     --set sensor.replicaCount=1 --set sensor.pairingCode=CODE
   ```

4. Wait for the pod, then compare the fingerprint printed by
   `kubectl -n openctem logs deploy/openctem-openctem-sensor` with the one the
   console shows, and approve.
5. Remove the code: `helm upgrade openctem charts/openctem -n openctem
   --reuse-values --set sensor.pairingCode=`.

The old key keeps working until you approve the new one, unless you chose
**Revoke the current key now** in the console (do that when the key may be
compromised: the old identity is then refused at once).

### When pairing goes wrong

| What you see | Cause | What to do |
|---|---|---|
| The log says the code expired or was used | The code is single use and lasts 10 minutes | Create a new code in the console and upgrade with it. The sensor falls back to printing its own code in the meantime. |
| The log mentions a rejected signature or timestamp, or the code looks valid | Clock skew between the node and the platform | Fix time synchronization on the node (NTP), then restart the pod. |
| The platform says the key is already registered | A sensor with this key exists | Re-pair it from the console (**Re-pair...**) as above; a new code does not replace an existing key. |
| Rate limited (HTTP 429) | Too many attempts | Wait for the interval in the message and do not restart the pod in a loop. |
| `x509: certificate signed by unknown authority` | The sensor does not trust the platform's CA | Set `sensor.caFingerprint` (and `sensor.platformKey`) from the console's pairing instructions, or mount the CA file the sensor trusts, and use an `https` `sensor.apiUrl`. |
| The sensor refuses its URL: plain http to a host that is not loopback | `sensor.apiUrl` is `http` | Use an `https` URL (or `sensor.allowInsecureHTTP=true` for development). |

### As a shared sensor of the instance (`sensor.enrollment=instance`)

`sensor.enrollment=instance` enrolls the bundled sensor as a **shared
sensor**: it belongs to the instance, not to an organization, and no one
approves it. The chart generates a single-use enrollment token (`octe_` and
49 letters or digits) into the Secret `<release>-openctem-sensor-enrollment`
and keeps it across upgrades. A post-install/post-upgrade Job
(`<release>-openctem-api-sensor-enrollment`) registers the token with
`bootstrap-admin sensor-token -from-env SENSOR_INSTANCE_ENROLLMENT_TOKEN`. The
API stores only its keyed hash, valid one hour, and the first sensor that
presents it spends it. The sensor reads the token from the Secret, mounted
read-only as a file (`SENSOR_INSTANCE_ENROLLMENT_TOKEN_FILE`, never the
environment), pairs with its own key on first start, and ignores the token
once its identity is in the data volume. The API pod registers the token too, in
an init container before the API answers: a sensor whose token is refused waits
15 minutes before it tries again. On a first install that init container fails
and restarts until the migrations are done.

A shared sensor runs jobs of many organizations on the platform's own
cluster, so it runs in **shared mode** (`SENSOR_SHARED_MODE=1`, which the
chart sets): every tool sandboxed and network-confined in its own task
directory, only signed jobs, and the host owner's local policy required. A
sensor enrolled at instance scope does not start without shared mode, and
shared mode does not start without these controls, so the render fails
unless all of them are in place:

- `sensor.sandbox.network=required` (not `auto`);
- the sensor's seccomp profile (`sensor.sandbox.seccompProfile=openctem`, the
  default, or your own `Localhost` profile in
  `sensor.podSecurityContext.seccompProfile`); the nodes must allow
  unprivileged user namespaces (see `sensor.sandbox.seccompProfile`);
- a local policy (`sensor.localPolicy.enabled=true`). The chart's default
  policy is a placeholder that allows only `203.0.113.0/24`; for a shared
  sensor that scans public targets, use:

```yaml
# shared-sensor.yaml
sensor:
  enabled: true
  enrollment: instance
  sandbox:
    network: required
  localPolicy:
    enabled: true
    policy: |
      apiVersion: openctem.io/sensor-policy/v1
      targets:
        # No "allow": any public target a signed job names, minus "deny" and
        # the built-in deny list (loopback, link-local, metadata, CGNAT).
        allow_private: false
      checks:
        allow: [scan, validate, retest, refresh_content]
      allow_custom_templates: false
      allow_interactsh: false
      rate:
        max_rps: 100
        max_job_seconds: 14400
```

```bash
helm upgrade openctem charts/openctem -n openctem -f values.yaml -f shared-sensor.yaml
kubectl -n openctem logs deploy/openctem-openctem-sensor   # "Enrolled: shared sensor ..."
```

Internal and heavy scanning belong on a sensor installed on its own host: a
kernel escape from a sensor on the platform's nodes would reach the
platform's data.

A shared sensor takes no organization's jobs until a super administrator
turns shared sensors on (Console > System > Platform scanning). Until that is
possible on your version, keep the default `pairing` for a sensor that must
scan now. Under GitOps, put the token in your own Secret
(`sensor.instanceEnrollment.existingSecret` / `existingSecretKey`, default key
`token`). If the token expired before the sensor enrolled, delete the Secret,
run `helm upgrade` (a new token is generated and registered), then
`kubectl rollout restart deployment/<release>-openctem-sensor`.

### With an organization enrollment token (`sensor.enrollment=token`)

`sensor.enrollment=token` enrolls the bundled sensor in an organization with
an enrollment token an administrator created under **Sensors > Enrollment
tokens** (shown once; it has an expiry, a use limit and can be revoked). The
sensor joins that organization with the token's zones, grant profile and
labels, at trust level New, without a per-sensor approval unless the token
asks for one. The chart never renders the token: put it in a Secret and name
it; the chart mounts it read-only as a file (`SENSOR_ENROLLMENT_TOKEN_FILE`,
mode 0440), never in the environment. It needs a sensor image that reads
`SENSOR_ENROLLMENT_TOKEN_FILE`.

```bash
# Paste the token, then Ctrl-D (it stays out of the shell history):
kubectl -n openctem create secret generic openctem-enrollment --from-file=token=/dev/stdin
helm upgrade openctem charts/openctem -n openctem -f values.yaml \
  --set sensor.enabled=true --set sensor.enrollment=token \
  --set sensor.enrollmentToken.existingSecret=openctem-enrollment
```

A sensor that is already paired keeps its identity and ignores the token.

An organization that still allows API-key sensors can use a key instead:

```bash
kubectl -n openctem create secret generic openctem-sensor --from-literal=api-key=<key>
helm upgrade openctem charts/openctem -n openctem -f values.yaml \
  --set sensor.enabled=true --set sensor.existingSecret=openctem-sensor
```

| Value | Default | Meaning |
|---|---|---|
| `sensor.mode` | `daemon` | The only mode: the sensor runs the scans the platform dispatches. The chart passes no mode flag: from sensor v0.21.0 the daemon taking platform commands is the sensor's default mode. `platform` (bootstrap-token self-registration) was removed in 0.9.0 and fails the render: no OpenCTEM API serves it. |
| `sensor.image.repository` / `.tag` | `ghcr.io/openctemio/sensor` / `v0.42.0` | The sensor is versioned separately from the platform, so the tag does not follow `appVersion`; pin a version. From v0.23.1 a job that carries an organization's identification (User-Agent and headers, such as a bug-bounty program's) sends it on every HTTP request, and the Tenable.sc connector is its own image (`ghcr.io/openctemio/connector-tenable`). The plain tag is the default image (`<version>-default`): nuclei with a pinned nuclei-templates release baked in, and the recon tools (subfinder, dnsx, naabu, httpx, katana). opengrep, semgrep, trivy and betterleaks run from the single-tool images (`<version>-opengrep` from v0.22.0, `-semgrep`, `-trivy`, `-betterleaks`; also `-nuclei`). See the [sensor README](https://github.com/openctemio/sensor#install). |
| `sensor.name` | empty | `SENSOR_NAME`: the name the sensor proposes when it pairs (the approving administrator may change it). Empty: the Deployment name, `<release>-openctem-sensor`. |
| `sensor.caFingerprint` / `sensor.platformKey` | empty | Pairing pins from the platform's pairing instructions (public values): `SENSOR_CA_FINGERPRINT`, the SHA-256 of the platform CA the sensor must see in the TLS chain (needs an `https` `sensor.apiUrl` with a host name), and `SENSOR_PLATFORM_KEY`, the thumbprint of the platform's pairing key. |
| `sensor.pairingCode` / `sensor.pairingCodeExistingSecret` / `.pairingCodeExistingSecretKey` | empty / empty / `pairing-code` | `SENSOR_PAIRING_CODE`: a single-use, 10-minute code from Sensors > Add sensor > Create a pairing code (or Re-pair... on a sensor). Not a secret, but prefer `--set`. The Secret alternative is read as an environment variable. See "Pair with a code from the console". |
| `sensor.allowInsecureHTTP` | `false` | Allows the default plain-`http` in-cluster `sensor.apiUrl` (`SENSOR_ALLOW_INSECURE_HTTP=1`). Off: the render fails for an `http` URL to a non-loopback host. Development only. |
| `sensor.persistence.keepOnUninstall` | `true` | `helm.sh/resource-policy: keep` on the identity volume (data, or state with the split layout): `helm uninstall` leaves it behind. |
| `sensor.apiKey` / `sensor.existingSecret` / `sensor.existingSecretKey` | — / — / `api-key` | An API key, for an organization that allows API-key sensors. Empty (the default): the sensor pairs. Prefer `existingSecret`. |
| `sensor.enrollment` | `pairing` | How a sensor without an API key gets its identity: `pairing` (an organization sensor, approved under Sensors > Add sensor), `instance` (a shared sensor of the instance, enrolled with a single-use token the chart generates and a Job registers; see above) or `token` (an organization sensor enrolled with an organization enrollment token from `sensor.enrollmentToken.existingSecret`). `instance` or `token` with an API key fails the render. |
| `sensor.instanceEnrollment.existingSecret` / `.existingSecretKey` | — / `token` | A Secret you manage holding the enrollment token instead of the generated one. |
| `sensor.enrollmentToken.existingSecret` / `.existingSecretKey` | — / `token` | The Secret holding the organization enrollment token (required with `sensor.enrollment=token`), mounted as a read-only file. |
| `sensor.tools` | empty | Optional list of the scanners the sensor offers (`-tools`), e.g. `nuclei,httpx`. Empty (recommended): every scanner installed in the image, which the sensor detects at start and reports on its heartbeat. Deprecated from sensor v0.21.0: it only narrows the detected tools and logs a warning; narrow tools with the local policy's `tools.allow` (`sensor.localPolicy`) instead. |
| `sensor.allowPrivateTargets` | empty | `"1"` sets `SENSOR_ALLOW_PRIVATE_TARGETS=1` (RFC1918 / ULA targets allowed). Empty keeps them blocked. Any other value fails the render: the sensor only recognises `1`. Reaching the in-cluster API needs nothing (the sensor's API client allows the platform's private address). |
| `sensor.scanRoots` | empty | `SENSOR_SCAN_ROOTS` for dispatched code scans; empty = `/scan`. |
| `sensor.keyAutoRenew` | empty | API key only. `SENSOR_KEY_AUTORENEW`, always rendered. Empty: on exactly when the state is on a PersistentVolumeClaim (`sensor.data.persistence.enabled`, or `sensor.state.persistence.enabled` in the split layout); `true` / `false` force it. The renewed key is kept in the state volume (`-credentials=/var/lib/openctem/state/sensor-credentials.json`), not the Secret: the renewal retires the key in the Secret, so a pod without that volume would start with a dead key. The API issues expiring keys only with `SENSOR_KEY_TTL`. |
| `sensor.storageLayout` | empty | `data`: one volume at `/var/lib/openctem` (`sensor.data`). `split`: a volume per directory (`sensor.state`, `sensor.content`, `sensor.outbox`), the layout of releases installed before 0.19.0. Empty: `split` when the release already has one of the sensor's per-directory PVCs or a per-directory `existingClaim` is set (cluster `lookup`), else `data`. Under GitOps (`helm template`: the lookup is empty) set it explicitly. See "Upgrading to 0.19.0". |
| `sensor.data.persistence.enabled` | `true` | The data layout's PersistentVolumeClaim `<release>-openctem-sensor-data` (`size` `8Gi`, `storageClass`, `accessModes`) or `existingClaim`, mounted at `/var/lib/openctem` (`state/`, `outbox/`, `content/`; the sensor creates them). It holds a credential: back it up like one. Required while the sensor pairs; requires `replicaCount: 1`, sets `Recreate` and the `fsGroup`. With an API key, `false` gives an `emptyDir` (`sensor.data.emptyDirSizeLimit`): key auto-renewal stays off and queued results are lost with the pod. Needs a sensor image without `VOLUME` declarations (v0.16.0+); with an older image the outbox and content sit on the image's anonymous volumes on top of the data volume (the outbox then lives as long as the pod, like the split layout's default emptyDir). |
| `sensor.state.persistence.enabled` | `true` | Split layout only. The sensor's state at `/var/lib/openctem/state` (`SENSOR_STATE_DIR`): its paired identity (`identity/`: private key and sensor ID), or the API key it renews on its own. A PersistentVolumeClaim `<release>-openctem-sensor-state` (`size` `128Mi`, `storageClass`, `accessModes`) or `existingClaim`. It holds a credential: back it up like one. Required while the sensor pairs. With an API key, `false` gives an `emptyDir` and key auto-renewal stays off. |
| `sensor.content.persistence.enabled` | `true` | Split layout only. Scanner content cache at `/var/lib/openctem/content` (`SENSOR_CONTENT_DIR`: trivy DB, nuclei templates, semgrep rules), so a new pod does not download it again. A PersistentVolumeClaim `<release>-openctem-sensor-content` (`size` `5Gi`) or `existingClaim`. Disposable, and kept apart from the state. `false`: an `emptyDir` (`sensor.content.emptyDirSizeLimit`). |
| `sensor.outbox.persistence.enabled` | `false` | Split layout only (its `fsGroup` applies to every sensor PVC). The sensor (v0.4.0+) keeps results in its outbox at `/var/lib/openctem/outbox` until the platform accepted them. Default: an `emptyDir`, which survives a container restart but **not** a pod deletion, reschedule or upgrade (results still queued then are lost; `helm install` prints a warning). `true` creates a PersistentVolumeClaim `<release>-openctem-sensor-outbox` (`size` `2Gi`, `storageClass`, `accessModes` `[ReadWriteOnce]`) or uses `existingClaim`; it requires `replicaCount: 1` (one sensor per outbox), sets the Deployment strategy to `Recreate`, and gives the pod `fsGroup: 999` (the image user) unless `podSecurityContext` sets one. Any sensor PVC (outbox, state, content) requires `replicaCount: 1`, sets `Recreate` and the `fsGroup`, with `fsGroupChangePolicy: OnRootMismatch` unless `podSecurityContext` sets a policy. |
| `sensor.outbox.maxBytes` / `.maxAge` / `.emptyDirSizeLimit` | empty | `SENSOR_OUTBOX_MAX_BYTES` (default `1GiB`, at most half the free space; keep it below the volume), `SENSOR_OUTBOX_MAX_AGE` (default `168h`), and the `emptyDir` size limit. |
| `sensor.localPolicy.enabled` | `false` | The sensor-local policy ([RFC-040 §5.7](https://github.com/openctemio/openctem/blob/develop/server/docs/rfcs/RFC-040-platform-sensor-mutual-distrust.md)): a read-only file set by the network owner, mounted at `/etc/openctem/sensor-policy.yaml` (`SENSOR_LOCAL_POLICY`, ConfigMap `defaultMode 0444`). The sensor refuses every job outside it (targets, ports, tools, job types, custom templates, interactsh, rate, kill switch) whatever the platform sends, and does not start when the policy is invalid. Off by default so an upgrade keeps today's behavior (the sensor reports `local_policy: absent`); **new installs should turn it on.** Keys: [`docs/LOCAL_POLICY.md`](https://github.com/openctemio/sensor/blob/main/docs/LOCAL_POLICY.md). Older sensor images ignore the file. |
| `sensor.localPolicy.policy` | example | The policy document (rendered into `<release>-openctem-sensor-policy`; changing it rolls the pod). The default mirrors the sensor's `docs/sensor-policy.example.yaml` with a documentation range (`203.0.113.0/24`): replace it. Custom templates and interactsh are off. The render fails when it is not a `openctem.io/sensor-policy/v1` document. |
| `sensor.localPolicy.existingConfigMap` / `.existingConfigMapKey` | — / `sensor-policy.yaml` | Use a ConfigMap the network owner manages (keep its RBAC away from the platform's operators) instead of `policy`. |
| `sensor.localPolicy.killSwitchFile` | empty | `SENSOR_KILL_SWITCH_FILE`: while the file exists the sensor runs no job and heartbeats "paused by local policy". Put it on a volume the host owner can write (`sensor.extraVolumes` / `extraVolumeMounts`); in-cluster, `kill_switch: true` in the policy plus a rollout does the same. |
| `sensor.podSecurityContext` | `runAsNonRoot`, uid/gid/fsGroup `999`, `fsGroupChangePolicy: OnRootMismatch`, seccomp `RuntimeDefault` | The default image runs as uid/gid 999. The single-tool images (`-nuclei`, `-trivy`, `-semgrep`, `-opengrep`, `-betterleaks`) use 1001: set `runAsUser`, `runAsGroup` and `fsGroup` to 1001 for them. `runAsNonRoot` needs the numeric `runAsUser` (the image's `USER` is a name). Keep `OnRootMismatch`: with `Always` the kubelet makes every file group-readable at each mount, and the sensor refuses an identity key its group can read, so a paired sensor would not start after its pod is replaced. |
| `sensor.securityContext` | no privilege escalation, read-only root filesystem, `drop: [ALL]` | Container hardening (RFC-040 §5.10). Set a key to `null` to drop it. |
| `sensor.sandbox.mode` | `required` | The tool sandbox (`SENSOR_SANDBOX`): `required` refuses to start unless every control is enforced, `auto` enforces what the node supports, `off` runs plain child processes. |
| `sensor.sandbox.network` | `required` | Per-task network confinement (RFC-060, `SENSOR_SANDBOX_NETWORK`): `required` (default from 0.40.0) refuses to run a task unconfined, `auto` confines when the node allows it and otherwise runs unconfined, `off` never confines. |
| `sensor.sandbox.seccompProfile` | `openctem` | `openctem` (default from chart 0.23.0): run the sensor under its own seccomp profile (the runtime default plus new namespaces), installed on the nodes by a DaemonSet (`sensor.sandbox.installProfile`, `kubeletRoot`, `installerImage`), so tasks run network-confined. `runtime-default`: the runtime's profile; tasks run unconfined. |
| `sensor.verbose` | `false` | Adds `-verbose` to the sensor's arguments (more detail in its log). |
| `sensor.netRaw` | `false` | Adds the `NET_RAW` capability (naabu SYN scans, ICMP). Off: port scans use TCP connect. |
| `sensor.writableDirs` / `.writableDirsSizeLimit` | `/tmp` / empty | `emptyDir`s mounted over the read-only root filesystem. Besides its data volume the sensor writes only `/tmp`: each scan runs with its own home directory there, and `XDG_CONFIG_HOME` / `XDG_CACHE_HOME` point the tools' configuration and cache there. Do not add `/home/openctem`: it holds the nuclei-templates release baked into the image, which the sensor scans with until its first content refresh (and for good on a host that cannot download one). |
| `sensor.extraVolumes` / `.extraVolumeMounts` | `[]` | Extra volumes for the sensor container (for example a host directory holding the kill switch file). |

## Bundled Tenable.sc connector (optional)

`tenableConnector.enabled=true` runs one small container, the Tenable.sc
connector (`ghcr.io/openctemio/connector-tenable`, managed mode, v0.3.0 and
later), next to the platform. It enrolls as a sensor of the release's single
organization. When an organization picks "This platform" in the Tenable.sc
integration dialog, the platform sends it the organization's Tenable.sc address
and API keys per job (sealed); the connector holds no keys at rest.

It is off by default (opt-in, like the bundled sensor) and does nothing until an
organization picks "This platform". A release with more than one organization
never uses it. The organization must exist first, because the registration Job
registers nothing (it prints a notice) until then:

```bash
# organization created already (console, or the bootstrap Job at install):
helm upgrade my-release openctem/openctem --reuse-values \
  --set tenableConnector.enabled=true \
  --set tenableConnector.apiUrl=https://openctem.example.com \
  --set 'tenableConnector.denyRanges={10.42.0.0/16,10.43.0.0/16}'
```

At install, enable it in the same command only when the bootstrap Job creates
the organization (`admin.*`). Needs a platform release whose `bootstrap-admin`
has `connector-token -from-env`.

What the chart renders:

- A Secret with the enrollment token (`octe_` and 49 letters or digits), made
  once and kept across upgrades; `tenableConnector.existingSecret` uses yours.
  It is a hook resource (pre-install, pre-upgrade), so it also exists when the
  first `helm upgrade` registers it; `helm uninstall` leaves it behind.
- A registration Job (post-install and pre-upgrade, after the bootstrap Job and
  the migrations) running `bootstrap-admin connector-token -if-missing
  -optional -from-env`. On an upgrade the token is registered before the
  connector Deployment is updated; every release revision restarts the
  connector, which enrolls right after. On a first install the
  connector's pod stays in `Init` until the Job is done, 3 minutes at most
  (`tenableConnector.registrationWait.seconds`). It looks for the ConfigMap
  `<release>-openctem-tenable-connector-registered`, which the chart creates
  after the Job and `helm uninstall` leaves behind. When the Job runs later, as
  always with `helm install --wait`, the platform refuses the token and the
  connector tries again after 15 minutes. To enroll at once, restart it after the
  install: `kubectl -n openctem rollout restart deploy/<release>-openctem-tenable-connector`.
- A Deployment: one replica, Recreate, non-root (65532), read-only root file
  system, all capabilities dropped, default seccomp, no service account token,
  no database or API secret in its environment. Its identity and outbox live on
  a PersistentVolumeClaim (a credential: back it up). With persistence off it
  is an emptyDir and a restarted pod cannot enroll again.
- A NetworkPolicy: no ingress; egress to DNS, the bundled gateway and the
  network (`tenableConnector.networkPolicy.tenableCIDRs`, default the internet)
  minus `tenableConnector.denyRanges`. PostgreSQL, Redis and the API pods are
  not reachable.

Set `tenableConnector.denyRanges` to this cluster's pod and service CIDRs
(required with `api.appEnv=production`): the connector refuses a Tenable.sc
address inside them, so an organization cannot aim it at the datastores.
`sensor.apiUrl` (or `tenableConnector.apiUrl`) must be an https URL of the
platform through its gateway or ingress, and the job-signing pin is
`sensor.jobSigning` unless `tenableConnector.jobSigning` is set.

## Upgrading to 0.58.0 (OpenCTEM v0.38.4)

Chart 0.58.0 moves `appVersion` from v0.38.3 to v0.38.4. The bundled sensor
(v0.46.0) and the Tenable.sc connector (v0.4.0) are unchanged, and no new value,
secret or volume is needed. Read the
[upgrade notes of v0.38.4](https://docs.openctem.io/operations/upgrade/#from-v0383-to-v0384)
first.

**Back up the database first.** The release has fifteen small migrations, which
run in the pre-upgrade Job. The API can keep running during `helm upgrade`.

What can need an action:

- **AI applications.** A connected application now makes the changes its person
  may make at once, connections made before included. To keep asking, choose
  **Ask before every change** under **Settings > AI > When AI has to ask**.
- **Own AI key.** The platform's monthly token limit no longer applies to an
  organization on its own key. Set the organization's own stop under
  **Settings > AI > Limits** if you relied on it.
- **Scripts.** A platform administrator's entries in an organization's audit log
  export carry `platform-admin` as `actor_email`. A compliance control nobody
  assessed exports as "Not assessed" with an empty priority.
- **A large audit log.** Its search index is built again while the platform
  works: about 25 seconds and 11 MB for a million entries.

To go back, restore the database backup and install chart 0.57.0: a
`helm rollback` alone leaves the newer database schema in place.

## Upgrading to 0.57.0 (OpenCTEM v0.38.3)

Chart 0.57.0 moves `appVersion` from v0.38.2 to v0.38.3 and the bundled sensor
from v0.45.0 to
[v0.46.0](https://github.com/openctemio/sensor/releases/tag/v0.46.0), which
reports the checks that got no answer, so their findings stay open. The
Tenable.sc connector (v0.4.0) is unchanged, and no new value, secret or volume
is needed. Read the
[upgrade notes of v0.38.3](https://docs.openctem.io/operations/upgrade/#from-v0382-to-v0383)
first.

**Back up the database first.** The release has six small migrations, which run
in the pre-upgrade Job. The API can keep running during `helm upgrade`.

What can need an action:

- **AI knowledge.** The built-in Member role can now read approved AI knowledge.
  Before the upgrade, check the folders approved for the whole organization with
  the classification "internal", or limit them to teams.
- **AI applications.** A connection made before stays as it is until its person
  widens it on **My connected AI apps**.
- **Scripts.** The API of a simulation run answers detection and prevention with
  one word each; saving automatic triage, use cases or the assistant over a change
  made meanwhile answers 409.

To go back, restore the database backup and install chart 0.56.0: a
`helm rollback` alone leaves the newer database schema in place.

The Docker Compose file of v0.38.3 has a new step, `db-check`. The chart has no
such step. If you run `least-privilege-roles.sql` yourself, take it from the
release you are running and run `openctem-migrate check` against the database
first, as the upgrade notes describe.

## Upgrading to 0.56.0 (OpenCTEM v0.38.2)

Chart 0.56.0 moves `appVersion` from v0.38.1 to v0.38.2. The bundled sensor
(v0.45.0) and Tenable.sc connector (v0.4.0) are unchanged, and no new value,
secret or volume is needed. Read the
[upgrade notes of v0.38.2](https://docs.openctem.io/operations/upgrade/#from-v0381-to-v0382)
first. Coming from chart 0.54.0 or older, follow the steps of
[0.55.0](#upgrading-to-0550-openctem-v0381) too, stopping the API included.

**Back up the database first.** The release has seven small migrations, which run
in the pre-upgrade Job. From v0.38.1 there is no step of your own before
`helm upgrade`.

What can need an action:

- **Restricted data and the platform's AI.** A choice of "Restricted" for the
  platform's AI ends at the upgrade unless a platform administrator marks that AI
  as internal (console, **System > AI provider**). Until then only "Internal" data
  is sent. After marking it, an administrator of the organization chooses
  "Restricted" again. Choices for an organization's own provider stay.
- **Temporary limits.** After the upgrade a platform administrator opens
  `GET /api/v1/admin/limits/without-previous` and sets a limit for every
  organization it lists. What earlier temporary limits replaced is lost.
- **AI applications.** A connection made before keeps what it was allowed and gets
  nothing more by itself. To let one do work, connect it again (with Claude Code,
  run `claude mcp logout openctem` first).
- **Scripts.** The AI tool `finding_stats` renames `by_severity` to
  `by_severity_all_states`, and the header of the downloaded findings CSV changes
  from "Assigned to" to "Assignee".

The AI assistant also starts an earlier conversation anew for the model unless it
is set to restricted data; the person still reads all of it.

To go back, restore the database backup and install chart 0.55.1: a
`helm rollback` alone leaves the newer database schema in place.

## Upgrading to 0.55.1 (start order of the Tenable.sc connector)

OpenCTEM stays v0.38.1. With `tenableConnector.enabled=true` at a first install,
the connector could present its enrollment token before the platform knew it, and
then waited 15 minutes. Its pod now waits for the registration, 3 minutes at most.
A connector that is already enrolled restarts once, as with every upgrade, and
keeps its identity. In an air-gapped cluster mirror one more image, busybox, and
set `tenableConnector.registrationWait.image`. Coming from chart 0.54.0 or older, read the section below too.

To go back to chart 0.55.0, `helm rollback` is enough: the database schema is the
same.

## Upgrading to 0.55.0 (OpenCTEM v0.38.1)

Chart 0.55.0 moves `appVersion` from v0.37.0 to v0.38.1 and brings everything of
v0.38.0. The bundled sensor (v0.45.0) and Tenable.sc connector (v0.4.0) are
unchanged, and no new value, secret or volume is needed. Read the upgrade notes
of [v0.38.0](https://docs.openctem.io/operations/upgrade/#from-v0370-to-v0380)
and [v0.38.1](https://docs.openctem.io/operations/upgrade/#from-v0380-to-v0381)
first.

**After the upgrade nobody can use AI**, owners included, until an owner or
administrator chooses who can under **Settings > AI > Who can use AI**. The
built-in Member role can no longer set the business unit of an asset group.

The bundled sensor as a shared sensor (`sensor.enrollment=instance`) could present
its enrollment token before the platform knew it, and then waited 15 minutes. The
API pod now registers the token before the API answers. A sensor that is already
enrolled is not affected.

The bundled PostgreSQL (`postgresql.enabled=true`, evaluation only) could still be
killed for lack of memory during an install. It now gets 1Gi and at most 1536Mi
(`postgresql.primary.resourcesPreset: medium`) instead of 512Mi and at most 768Mi,
and the upgrade restarts it once. The node needs 1Gi of memory and half a CPU free
for it. When it has less, the database pod stays `Pending`: set
`postgresql.primary.resourcesPreset: small` to keep the old size. If you set
`postgresql.primary.resources` or `postgresql.primary.resourcesPreset`, your values
stay. The migrations run before the upgrade changes the database, so give it the
memory first: run `helm upgrade` with your current chart version, your values and
`--set postgresql.primary.resourcesPreset=medium`, and wait until the database is
ready. An external database is not affected.

1. **Back up the database.**
2. **Stop the API.** The migrations run in the pre-upgrade Job, while the old API
   pod would still be working. The site does not answer until the upgrade is
   done. With the release `openctem` in the namespace `openctem`:

   ```bash
   kubectl -n openctem scale deploy --replicas=0 \
     -l app.kubernetes.io/instance=openctem,app.kubernetes.io/component=api
   ```

   `helm upgrade` starts it again. End long database sessions of other tools too.
3. **Upgrade with a long timeout**, because Helm stops waiting after 5 minutes by
   default: `helm upgrade ... --timeout 35m`. A migration waits up to 16 minutes
   for a table that is in use, so `api.migrations.activeDeadlineSeconds` is now
   1800 instead of 600. If your values set it lower, raise it; with millions of
   findings set it, and the timeout, higher still.

Do not delete the migration Job or its pod while it runs. If the Job fails, the
API stays stopped: read the log of the Job. When it says that a table was in use,
nothing was changed; run the same `helm upgrade` again. When it says "marked
dirty", do not start the old version: follow "If the upgrade was cut off" in the
[v0.38.0 release notes](https://github.com/openctemio/openctem/releases/tag/v0.38.0).

To go back, stop all open work of AI agents, restore the database backup and
install chart 0.54.0: a `helm rollback` alone leaves the newer database schema in
place.

## Upgrading to 0.54.0 (OpenCTEM v0.37.0)

Chart 0.54.0 moves `appVersion` from v0.36.5 to v0.37.0. The bundled sensor
(v0.45.0) and Tenable.sc connector (v0.4.0) are unchanged, and no new value,
secret or volume is needed.

**Back up the database first.** The migrations run in the pre-upgrade Job. They
remove no table or column. They build one index on the findings table, which
needs free disk space and takes longer on a large table; findings can be read
and written meanwhile. Read the
[upgrade notes of v0.37.0](https://docs.openctem.io/operations/upgrade/#from-v0365-to-v0370)
before you upgrade: the built-in Member and Viewer roles no longer see leaked
accounts, custom roles read AI answers on the findings they may open, and
automations that ask the AI need an owner with that permission.

To go back, restore the database backup and install chart 0.53.1: a
`helm rollback` alone leaves the newer database schema in place.

## Upgrading to 0.53.1 (OpenCTEM v0.36.5)

Chart 0.53.1 moves `appVersion` from v0.36.4 to v0.36.5. The release has no new
migration, value, secret or volume. It brings back the token limit field and the
start button on the page of new AI work. Coming from an older chart, read the
sections below too.

To go back to chart 0.53.0, `helm rollback` is enough: the database schema is
the same.

## Upgrading to 0.53.0 (OpenCTEM v0.36.4)

Chart 0.53.0 moves `appVersion` from v0.36.3 to v0.36.4. The bundled sensor
(v0.45.0) and Tenable.sc connector (v0.4.0) are unchanged, and no new value,
secret or volume is needed.

**Back up the database first.** The migrations run in the pre-upgrade Job. They
remove no table or column. Read the
[upgrade notes of v0.36.4](https://docs.openctem.io/operations/upgrade/#from-v0363-to-v0364)
before you upgrade: a CI/CD project whose gate policy blocks can turn red when
an expected scan did not run, and exceptions approved by too few people stop
closing new findings.

To go back, restore the database backup and install chart 0.52.0: a
`helm rollback` alone leaves the newer database schema in place.

## Upgrading to 0.52.0 (OpenCTEM v0.36.3)

Chart 0.52.0 moves `appVersion` from v0.36.2 to v0.36.3. The bundled sensor
(v0.45.0) and Tenable.sc connector (v0.4.0) are unchanged, and no new value,
secret or volume is needed.

**Back up the database first.** The migrations run in the pre-upgrade Job and
remove two tables that nothing uses. Read the
[upgrade notes of v0.36.3](https://docs.openctem.io/operations/upgrade/#from-v0362-to-v0363)
before you upgrade: several things behave differently. Automations with a
condition, repositories with two default branches and scripts that change the
scope with an API key need a look.

**The console's host name.** The bundled gateway now serves the console only
under its own name (`gateway.host` in port mode, `admin.site.host` in host mode,
and with `tls.mode=http` also the name in `admin.publicUrl`) and, in port mode,
`localhost`, so `kubectl port-forward` with `https://localhost:8443/` keeps
working. Any other name, such as a load balancer's address, gets `421`: reach
the console by one of these names.

Before you go back, approve or reject what waits on the Scope page and switch
off Tenable.sc connectors that wait for a scope confirmation. Then restore the
database backup and install chart 0.51.1: a `helm rollback` alone leaves the
newer database schema in place.

## Upgrading to 0.51.0 (OpenCTEM v0.36.2)

Chart 0.51.0 moves `appVersion` from v0.35.2 to v0.36.2. This brings the changes
of v0.36.0, v0.36.1 and v0.36.2 at once; v0.36.0 was tagged but has no images.
The bundled sensor (v0.45.0) and Tenable.sc connector (v0.4.0) are unchanged, and
no new value, secret or volume is needed.

**Back up the database first.** The migrations of the three releases run in the
pre-upgrade Job. Read the upgrade notes of
[v0.36.0](https://docs.openctem.io/operations/upgrade/#from-v035-to-v036),
[v0.36.1](https://github.com/openctemio/openctem/releases/tag/v0.36.1) and
[v0.36.2](https://github.com/openctemio/openctem/releases/tag/v0.36.2): several
things behave differently. Among them:

- a GitHub workflow's `create_ticket` step follows a create policy;
- dashboards leave out-of-scope assets and findings out
  (`SCOPE_HIDE_OUT_OF_SCOPE=false` in `api.extraEnv` turns this off);
- a repository scan closes a finding only when it ran the same rules;
- a script that replaces the ticket route table with an API key stops working.

**With the [least-privilege database roles](#least-privilege-database-roles)**,
run the release's `least-privilege-roles.sql` again after the upgrade.

To go back, restore the database backup and install chart 0.50.2: a
`helm rollback` alone leaves the newer database schema in place.

## Upgrading to 0.50.2 (sensor v0.45.0, memory of the bundled PostgreSQL)

Chart 0.50.2 moves the bundled sensor (`sensor.image.tag`) from v0.44.1 to
v0.45.0. With it, shared sensors work with their default settings. Read the
[release notes](https://github.com/openctemio/sensor/releases/tag/v0.45.0).

The bundled PostgreSQL (`postgresql.enabled=true`, evaluation only) had a
memory limit of 192Mi and could be killed during an install. Chart 0.50.2 gives
it 512Mi and at most 768Mi (`postgresql.primary.resourcesPreset: small`).

**The upgrade restarts the bundled PostgreSQL once**; the API answers with
errors for that moment. The node needs 512Mi of memory and half a CPU free for
it; on a small test cluster set `micro`. If you set
`postgresql.primary.resources` or `postgresql.primary.resourcesPreset`, your
values stay and nothing restarts for this. An external database is not
affected.

## Upgrading to 0.50.1 (OpenCTEM v0.35.2)

Chart 0.50.1 moves `appVersion` from v0.35.1 to v0.35.2, a fix release. The
image names, the gateway files, the bundled sensor (v0.44.1) and the bundled
Tenable.sc connector (v0.4.0) are unchanged, and there is no new migration.

If you name an AI model yourself (`AI_PLATFORM_MODEL`, the platform console, or
Settings > AI of an organization), check that the provider still has it: your
value is kept. Read the
[release notes](https://github.com/openctemio/openctem/releases/tag/v0.35.2).

## Upgrading to 0.50.0 (OpenCTEM v0.35.1)

Chart 0.50.0 moves `appVersion` from v0.35.0 to v0.35.1, a security release:
upgrade soon. The image names, the gateway files and the bundled sensor
(v0.44.1) are unchanged. The two migrations of v0.35.1 run in the existing
pre-upgrade Job; back up the database first as usual. Read
"After the upgrade" in the
[release notes](https://github.com/openctemio/openctem/releases/tag/v0.35.1).

The bundled Tenable.sc connector (`tenableConnector.image.tag`, off by default)
moves from v0.3.0 to v0.4.0
([release notes](https://github.com/openctemio/connector-tenable/releases/tag/v0.4.0)).

## Upgrading to 0.49.1 (sensor v0.44.1)

Chart 0.49.1 moves the bundled sensor (`sensor.image.tag`) from v0.44.0 to
v0.44.1. Nothing else changes. If you set scanner variables such as `TRIVY_*`
on the sensor, read the
[release notes](https://github.com/openctemio/sensor/releases/tag/v0.44.1)
first.

## Upgrading to 0.49.0 (OpenCTEM v0.35.0)

Chart 0.49.0 moves `appVersion` from v0.34.0 to v0.35.0. The image names and the
gateway files are unchanged; the bundled sensor (`sensor.image.tag`) moves from
v0.43.2 to v0.44.0. The platform
migrations of v0.35.0 run in the existing pre-upgrade Job; back up the database
first as usual.

- **`HTTPS_PROXY` and `NO_PROXY` are read** (platform behaviour change). When
  `OPENCTEM_EGRESS_PROXY` is not set, the API routes its outbound requests
  through the standard `HTTPS_PROXY` (with `NO_PROXY`). If you set
  `HTTPS_PROXY` in `api.extraEnv` for another reason, check it or set
  `NO_PROXY`; a malformed value stops the start. To route the platform's own
  outbound requests through a proxy, set `OPENCTEM_EGRESS_PROXY` and
  `OPENCTEM_EGRESS_NO_PROXY` in `api.extraEnv` (take a proxy value that holds a
  password from a Secret with `api.extraEnvFrom`), or use System > Outbound
  connections in the console.
- **`OPENCTEM_HTTPSEC_FEED_PROXY`** and `OPENCTEM_HTTPSEC_FEED_NO_PROXY` are
  deprecated; they still work when no other proxy is set. Move to
  `OPENCTEM_EGRESS_PROXY` and `OPENCTEM_EGRESS_NO_PROXY`.
- **Least-privilege roles**: with `database.migrator`, run
  `server/deploy/postgres/least-privilege-roles.sql` of v0.35.0 again as the
  PostgreSQL superuser after the upgrade has applied the migrations, with the
  same `-v` values as the first run. It is safe to run again.

## Upgrading to 0.48.0 (OpenCTEM v0.34.0, console site behind a load balancer)

Chart 0.48.0 moves `appVersion` from v0.31.0 to v0.34.0 and the bundled sensor
(`sensor.image.tag`) from v0.43.0 to v0.43.2. The image names are unchanged.
The platform migrations of v0.32.0 to v0.34.0 run in the existing pre-upgrade
Job; back up the database first as usual. The bundled gateway files now carry
the console peer rules: inside the pod, the console site refuses direct peers
on the pod's own network unless they are listed in `gateway.caddy.frontProxies`.
The `SSO_ENTRA_*` variables are gone from the platform: set Microsoft Entra ID
per organization in the console (an `api.extraEnv` entry with that prefix stops
the API at start).


With the console site on (`gateway.mode=caddy`) and published through a
`LoadBalancer` or `NodePort` Service, a private range in `admin.allowedCidrs`
(the default) now stops the render until you confirm how client addresses
arrive: name the proxies in front in `gateway.caddy.frontProxies`, or set
`admin.loadBalancerPreservesSource=true` when the load balancer keeps the
client's source address (`externalTrafficPolicy: Local` without source NAT, or
the PROXY protocol). A ClusterIP console site is unchanged.

## Upgrading to 0.47.0 (bundled Tenable.sc connector)

No change unless you set `tenableConnector.enabled=true` (see above).

## Upgrading to 0.46.0 (OpenCTEM v0.31.0)

Chart 0.46.0 moves `appVersion` from v0.30.0 to v0.31.0 and the bundled sensor
(`sensor.image.tag`) from v0.42.1 to v0.43.0. The image names are unchanged.

What changed in the platform between v0.30.0 and v0.31.0, as far as a
Kubernetes install is concerned:

- **No new required value, no new component, no removed setting.** The new
  migrations (edge link tables and two columns on the finding source records)
  run in the existing pre-upgrade Job; back up the database first as usual.
- **Gateway files unchanged**: the bundled gateway files are byte for byte
  those of v0.30.0 (only the recorded upstream commit moved).
- **Alert rules**: `monitoring.prometheusRule` gains `FeedStale`,
  `FeedFreshness` and `DashboardFactsParked`.
- **Sensor v0.43.0** adds the edge mode (a sensor that checks the public scope
  from outside and hands sealed pages to a mailbox). It is off unless you
  configure it; the chart does not template it. The seccomp profile file is
  unchanged.

## Upgrading to 0.45.0 (OpenCTEM v0.30.0)

Chart 0.45.0 moves `appVersion` from v0.23.0 to v0.30.0 (charts 0.44.0 and
earlier cannot run v0.24.0 or later by default; set `api.image.tag` and the
other image tags yourself if you need to). The image names are unchanged
(`openctem-server`, `openctem-web`, `openctem-console`, `openctem-gateway`,
`migrations`), and the bundled gateway files are byte for byte those of v0.23.0.

What changed in the platform between v0.23.0 and v0.30.0, as far as a
Kubernetes install is concerned:

- **No new required value, no new component, no removed setting.** Every new
  environment variable is optional. Migrations run in the existing pre-upgrade
  Job.
- **Audit history is append only for the API role** (v0.24.0 and later). The
  tenant audit log and its chain are no longer updated or deleted by the API's
  database role; retention and rebaseline go through functions that the schema
  owner's migration creates. With the least-privilege roles
  (`database.migrator`), run `server/deploy/postgres/least-privilege-roles.sql`
  of v0.30.0 again as the PostgreSQL superuser **after** the upgrade has
  applied the migrations, with the same `-v` values as the first run. It is
  safe to run again. Until you do, the new release works; the API role just
  keeps privileges it no longer needs. Without the split roles there is nothing
  to do.
- **Outbound calls never reach the console** (v0.28.0). The chart sets
  `OPENCTEM_HTTPSEC_PLATFORM_HOSTS` on the API to the console Service, as the
  Compose stack does. A `OPENCTEM_HTTPSEC_PLATFORM_HOSTS` entry in
  `api.extraEnv` replaces it (list the console Service in it too).
- **Vulnerability feed settings** (optional). The API fetches the signed feeds
  itself, or through a sensor (`sensor.feedRelay`); nothing is needed by
  default. For an internal mirror, a proxy or an offline folder, set these
  through `api.extraEnv`: `VULNFEED_BASE_URL`, `VULNFEED_MIRRORS`,
  `VULNFEED_BUNDLE_DIR` (also mount the folder read-only with
  `api.extraVolumes` and `api.extraVolumeMounts`), `VULNFEED_ROOT_KEY_ID`,
  `OPENCTEM_HTTPSEC_FEED_PROXY` and `OPENCTEM_HTTPSEC_FEED_NO_PROXY` (the proxy
  value may hold a password: take it from a Secret with `api.extraEnvFrom`
  rather than writing it in values). A mirror on a private address also needs
  its range in `OPENCTEM_HTTPSEC_ALLOW_PRIVATE_CIDRS`, which the API checks at
  start-up. Setting `VULNFEED_BASE_URL` or `VULNFEED_MIRRORS` pins the feed
  address; unset, a platform administrator manages it in the console.
- **New optional variables**: `SIGNUP_PERSONAL_ORGANIZATION` (first-start value
  of the sign-up policy switch, only with `SIGNUP_MODE=open`; the console owns
  it afterwards) and `RATE_LIMIT_TOKEN_EXCHANGE_PER_MIN` (production refuses a
  value above 20; leave it unset). SAML sign-in needs `APP_URL` (the
  `gateway.*` settings set it; otherwise add it to `api.extraEnv`); the API refuses to start in production while an
  organization has SAML enabled and no public origin is set.
- **Bundled sensor** `v0.42.0` becomes `v0.42.1` (`sensor.image.tag`).
- **Not in the chart**: the Compose installer's `./openctem doctor`,
  `support-bundle` and `relay-command` host commands, and the Compose relay
  overlay. The chart's own relay is `sensor.profile=relay`.

Upgrade from chart 0.44.0 (v0.23.0): `helm upgrade <release> <chart> --version
0.45.0 -f your-values.yaml`, then the SQL step above if you use split roles.
A fresh install needs nothing beyond the Production section.

## Upgrading to 0.43.0 (OpenCTEM v0.23.0, server image renamed)

OpenCTEM publishes its server image as `ghcr.io/openctemio/openctem-server`
from v0.23.0; `ghcr.io/openctemio/openctem-api` keeps the tags of v0.9.0 to
v0.22.x and receives no new ones. The chart's default `api.image.repository`
follows:

| Value | Old default | New default |
|---|---|---|
| `api.image.repository` | `ghcr.io/openctemio/openctem-api` | `ghcr.io/openctemio/openctem-server` |

- Default values: nothing to do.
- Values that set `api.image.repository` to `ghcr.io/openctemio/openctem-api`
  (or a mirror path ending in `/openctem-api`): change it to the new name, or
  the pull of v0.23.0 fails with "not found".
- `global.imageRegistry`: mirror `openctem-server` into the registry
  (`<registry>/openctem-server`, with its signature) before upgrading.
- Running v0.22.x or earlier with this chart (`api.image.tag`): also set
  `api.image.repository=ghcr.io/openctemio/openctem-api`.
- Kubernetes object names (`<release>-openctem-api-*`) do not change.

## Upgrading to 0.42.1 (PostgreSQL 17.12 security release)

PostgreSQL 17.12 (2026-11-12) is an upstream security release; it fixes
CVE-2026-6460 (authenticated arbitrary code execution, CVSS 8.8) among others.
The chart's backup job (`backup.dump.image`) now pins `postgres:17-alpine` at
17.12. The chart does not run your production database: upgrade your managed
or self-run PostgreSQL 17 server to 17.12 and restart it. A minor release needs
no dump, restore or data migration; rebuild any third-party C extensions you
have added. The bundled Bitnami database (dev/eval only) stays on 17.6, the last
image Bitnami published under `bitnamilegacy`: do not keep data you care about in it.

## Upgrading to 0.40.0 (the sensor sandbox is required)

Before 0.40.0 the bundled sensor ran with `SENSOR_SANDBOX_NETWORK=auto`: on a
node that could not confine tool tasks (no seccomp profile on the node, user
namespaces refused) it logged a warning and ran the tools with the pod's full
network. From 0.40.0 both settings default to `required`, so that case stops
the sensor (or refuses the task) with a clear error instead of degrading.

- The bundled sensor moves to v0.41.1, which needs platform v0.22.0 or later (this chart ships v0.22.0). Chart 0.40.0 and 0.40.1 named v0.38.3, whose image was never published to ghcr.io (use 0.40.2 or later). Since v0.38.3 it uses a PID namespace per confined task and refuses io_uring. The seccomp profile (`docker/seccomp/sensor.json`) changed slightly, so the file on the nodes is refreshed by the chart's installer; its name is the same.
- New value `sensor.sandbox.mode` (`SENSOR_SANDBOX`): `required` by default;
  `auto` enforces what the node supports and logs the rest; `off` runs plain
  child processes. `sensor.sandbox.network` (`SENSOR_SANDBOX_NETWORK`) now
  defaults to `required` as well.
- How the profile reaches the nodes (unchanged, and the simplest secure
  option): the chart's installer DaemonSet (`sensor.sandbox.installProfile:
  true`) copies the sensor's own seccomp profile to
  `<kubelet root>/seccomp/openctem/sensor-<digest>.json` (root, no
  capabilities, read-only root filesystem, one hostPath). The profile is the
  sensor release's `docker/seccomp/sensor.json`, copied into the chart at
  release time and named by its digest, so a new sensor version brings a new
  file and the old one keeps serving pods that are still rolling. Where a
  hostPath is refused, install the file yourself and set `installProfile:
  false`.
- Before upgrading, check each node: the DaemonSet runs on it, and user
  namespaces are allowed (on Ubuntu 23.10 and later,
  `kernel.apparmor_restrict_unprivileged_userns=0` or an AppArmor profile that
  permits them). Look for the sensor's `runtime.sandbox_network` check on the
  Sensors page after the upgrade.
- Escape hatch for nodes that cannot be fixed (a restricted namespace, a
  managed pool): `sensor.sandbox.mode: auto` and `sensor.sandbox.network:
  auto`, with `sensor.sandbox.seccompProfile: runtime-default` if the
  DaemonSet cannot run. Tasks then run unconfined and the platform keeps jobs
  that need confinement for other sensors. A render with
  `seccompProfile: runtime-default` and the new defaults fails and names this
  fix. `sensor.enrollment: instance` (a shared sensor) accepts only `required`.
- The sensor's NetworkPolicy (`sensor.networkPolicy`, on by default since
  0.36.0) is unchanged: no ingress, egress only to DNS, the API (and the
  gateway) and the internet minus `sensor.networkPolicy.egress.exceptCidrs`;
  list scan targets in private ranges under `sensor.networkPolicy.egress.extra`.

## Upgrading to 0.39.0 (appVersion v0.19.1, console origin)

- `appVersion` moves from v0.12.0 to v0.19.1 and the bundled sensor from v0.35.0
  to v0.37.0 (the first sensors below v0.36.0 send CTIS 1.x, which the platform
  no longer accepts). Read the OpenCTEM release notes between the two versions
  before upgrading; migrations run in the usual pre-upgrade Job.
- New value `admin.publicUrl` and a derived `ADMIN_PUBLIC_URL` on the API: the
  console's public origin, which console security keys and passkeys are bound
  to. Empty derives it from `admin.site`: `https://<admin.site.host>` in host
  mode, or the gateway host on `admin.site.port` in port mode with
  `gateway.mode=caddy`. A name set in `api.extraEnv` wins. Without a derivable
  origin the API uses the origin of `APP_URL`. Changing the origin makes
  registered keys unusable (sign in with TOTP or a recovery code and register
  again).
- `tests/versions/check-published.sh` now warns when `appVersion` is not the
  newest platform release.

## Upgrading to 0.44.0 (relay profile)

- New value `sensor.profile` (default empty: the image tag as given, nothing
  changes). `relay` runs the bundled sensor from the sensor's relay profile
  image, `<sensor.image.tag>-relay`: no tool at all (the sensor binary on a
  distroless static base), it only relays the platform's signed feeds and
  reports `feed.relay@1` alone, so the platform never places a scan on it.
  See "Feed relay" below.
- The bundled sensor moves to v0.42.0, the first sensor release that
  publishes the `-relay` image. Scans now work each target host under a
  per-host budget, at the Standard pacing level by default (20 requests per
  second and 8 in flight per host) instead of the tools' own job-wide rates;
  a throttled host is reported as a coverage gap instead of counted as
  covered. To run faster on hosts you own, set `SENSOR_PACING_LEVEL=fast` on
  the sensor. The seccomp profile file is unchanged from v0.41.1.

## Upgrading to 0.38.0 (feed relay toggles)

- New values: `sensor.feedRelay.enabled` (default `true`),
  `sensor.feedRelay.origins` (default `[]`) and `feedRelay.newInstallRelay`
  (default `false`). See "Feed relay" below.
- `feedRelay.newInstallRelay` stays off until the chart's `appVersion` ships an
  OpenCTEM image whose `bootstrap-admin` knows `-feed-relay` (an older image
  fails the enrollment Job on the unknown flag); that chart release turns it
  on. Set it to `true` yourself only with such an `api.image.tag`.
- **Existing installs stay direct** either way: the flag is ignored when the
  feed delivery setting already exists, and the feed relay migration writes
  `direct` on every database that already has users.

### Feed relay

With feed relay the API makes no outbound requests for feeds. A platform-owned
(instance-scope, shared) sensor downloads the signed feed files and uploads
them to the API; the spool lives in PostgreSQL, so the API needs no volume or
extra environment.

- The bundled sensor relays by default when it is a shared sensor
  (`sensor.enrollment=instance`) with a pinned job-signing key. `sensor.feedRelay.enabled=false`
  renders `SENSOR_FEED_RELAY=0`: this sensor never relays. The platform never
  falls back to direct by itself, so turn feed delivery to direct in the
  console as well.
- A relay that should not scan: `sensor.profile=relay` (with
  `sensor.enrollment=instance` and a sensor release that publishes the image,
  v0.42.0 or later). The chart renders the `<tag>-relay` image and
  `SENSOR_FEED_RELAY=1` (the sensor refuses to start when it cannot relay),
  and refuses `sensor.tools` and `sensor.feedRelay.enabled=false` with it. The
  relay image needs about 256Mi of memory and a quarter of a CPU: lower
  `sensor.resources`. Its only network need is HTTPS to the API and to the
  feed origins. Run one to three relays for redundancy (one release each, or
  the bundled scanning sensor next to one relay), and designate them under
  Console > System > Feed delivery.
- `feedRelay.newInstallRelay=true` makes a new database start in relay mode:
  the Job runs `bootstrap-admin sensor-token ... -feed-relay` and the bundled
  sensor that enrolls with the token becomes the relay. It is only passed when
  `sensor.feedRelay.enabled=true`.
- `sensor.feedRelay.origins` adds https origins (a mirror) to the official
  ones (the `openctemio/vulnfeed-bundles` and release feed GitHub release
  URLs). An origin is the full download prefix and is matched exactly (for a
  vulnerability feed mirror: its `VULNFEED_BASE_URL` plus `/latest/download`).
  The signer's `SIGNER_FEED_ORIGINS` is rendered as the official origins plus
  this list (a set `SIGNER_FEED_ORIGINS` replaces the signer's built-in
  official list, so the chart always includes it); without it the signer
  refuses the origin. The sensor NetworkPolicy already
  allows HTTPS to the public internet; a mirror on a private address needs a
  rule in `sensor.networkPolicy.egress.extra`.
- Threat model: the relay only issues GET requests to allowlisted origins and
  uploads signed files; the API verifies signatures. Turning it off is host
  policy and can only narrow. Extra origins widen the allowlist and therefore
  must be in the signer's list too.

## Upgrading to 0.37.0 (the bundled sensor pins the job-signing key)

- **Production renders with `sensor.enabled=true` fail without
  `sensor.jobSigning.root`** (and `sensor.jobSigning.root` needs
  `api.signer.keyset.existingSecret`). See "The bundled sensor pins the signer
  key".
- Otherwise the bundled sensor now pins the chart signer's own public key,
  through the `signer-pub-exporter` container, the ConfigMap
  `<release>-openctem-api-signer-pub` and a Role limited to it. The pin is
  exclusive: a sensor that paired with another platform's keys refuses its
  jobs. Set `sensor.jobSigning.fromSigner=false` to keep the previous
  behaviour (no pin).
- Private registries: mirror `sensor.jobSigning.exporter.image`.

## Upgrading to 0.36.0 (shared sensor mode, sensor NetworkPolicy, sensor resources)

- The bundled sensor is v0.35.0 (its seccomp profile is unchanged).

- **`sensor.enrollment=instance` now runs the sensor in shared mode** and the
  render fails without `sensor.sandbox.network=required`, the sensor's seccomp
  profile and `sensor.localPolicy.enabled=true` (see "As a shared sensor of
  the instance"). Before, such a sensor spent its single-use token, then
  stopped with "enrolled as a shared sensor of the instance; set
  SENSOR_SHARED_MODE=1" and crash-looped. If yours did, add the values, then
  re-enroll it: delete the token Secret `<release>-openctem-sensor-enrollment`
  and the identity (the data or state volume), run `helm upgrade` (a new token
  is generated and registered) and restart the sensor.
- The instance enrollment token reaches the sensor as a read-only file
  (`SENSOR_INSTANCE_ENROLLMENT_TOKEN_FILE`) instead of an environment variable.
- **New `sensor.networkPolicy` (on by default)**: the sensor pod accepts no
  connection and reaches only DNS, the API (and the bundled gateway) and
  public addresses. A sensor whose `sensor.apiUrl` or scan targets are on
  private addresses needs `sensor.networkPolicy.egress.extra` (see
  "NetworkPolicy"), or `sensor.networkPolicy.enabled=false`.
- **Default sensor resources**: requests 500m CPU / 1Gi, limits 2 CPU / 2Gi
  (the size presets keep their own). Set `sensor.resources` to change them.

## Upgrading to 0.35.0 (sensor pairing code, kept identity volume)

- **The render fails for an enabled sensor with an `http` API URL.** The sensor
  refuses plain `http` to a host that is not loopback, and the default URL is
  the in-cluster API Service over `http`. Set `sensor.apiUrl` to an `https`
  URL, or `sensor.allowInsecureHTTP=true` for development.
- The sensor's identity volume now carries `helm.sh/resource-policy: keep`
  (`sensor.persistence.keepOnUninstall`, default `true`): after
  `helm uninstall` it must be deleted by hand. The annotation is written on
  the next upgrade.
- New: `sensor.pairingCode`, `sensor.pairingCodeExistingSecret`, and the
  "Re-pair a sensor" runbook.

## Upgrading to 0.34.0 (bundled sensor v0.29.1)

The bundled sensor's default image is v0.29.1 (was v0.23.2), the newest sensor
release; `files/seccomp/openctem-sensor.json` is that release's profile. A
values file that pins `sensor.image.tag` keeps its tag. The sensor's identity
and outbox stay on its volume, so it does not pair again. CI now fails when
`sensor.image.tag` is not the newest sensor release or the seccomp profile is
not that release's file (`tests/versions/check-published.sh`).

## Upgrading to 0.32.0 (OpenCTEM v0.12.0)

The default images are OpenCTEM v0.12.0 (the bundled sensor stays at its
pinned version). Do not install this chart version before the v0.12.0 images
exist. There was no 0.11.0 chart. Changes you must act on:

- **The job signer is required in production** ([Job signer](#job-signer-signed-sensor-jobs)).
  Before `helm upgrade`, create the key Secret (`api.signer.key.existingSecret`)
  or opt in to `api.signer.key.generate=true`, and **back the key up offline**.
  The upgrade starts the signer in `audit` mode (`api.signer.ledger.mode`);
  bootstrap the scope ledger and switch to `enforce` afterwards. The API pod
  gets the `Recreate` strategy and must stay at one replica.
- **Remove `AI_TRIAGE_ENABLED`** from `api.extraEnv` and `api.extraEnvFrom`
  sources: the API refuses to start while it is set (AI triage is turned on
  per organization in Settings > AI). The render fails on it in `api.extraEnv`.
- The bootstrap Job passes `-print-secrets`: `bootstrap-admin` refuses to
  print one-time credentials into anything but a terminal otherwise, and the
  Job log is where the chart documents reading them.
- OpenCTEM v0.12.0 drops database columns in its migrations, which the
  previous API version cannot run against: take a `pg_dump` first and plan a
  short downtime (the migrations Job runs before the new API starts). If
  the install uses the least-privilege database roles, run the role script
  again (see OpenCTEM's release notes).

## Private registry / air-gapped

Run OpenCTEM from your own registry (Harbor, Nexus, a GitLab registry) with every
image pinned by digest. Nothing changes while the keys below are empty.

1. Copy each image **and its cosign signature** into your registry. The signatures
   are OCI referrers of the image digest, so copy them with the image
   (`cosign copy` or `oras cp -r`), keeping the digest. Verify against your copy
   with the same certificate identity and issuer as the original
   (`cosign verify <your-registry>/openctem/openctem-server@sha256:...`).
2. Set the keys:

| Key | Effect |
|---|---|
| `global.imageRegistry` | Replaces the `ghcr.io/openctemio` prefix of every OpenCTEM image (`openctem-server`, `migrations`, `openctem-web`, `openctem-console`, `openctem-gateway`, `sensor`). The repository basename stays. Images whose `repository` you overrode to another host are used as written. |
| `api.image.digest`, `api.migrations.image.digest`, `ui.image.digest`, `console.image.digest`, `gateway.caddy.image.digest`, `sensor.image.digest` | `sha256:<64 hex>`. Rendered as `repository:tag@digest`: the tag stays for people, the runtime pulls by the digest. A malformed value fails the render. The bootstrap, enrollment and migration (up and down) Jobs use the same references as the Deployments. |
| `imagePullSecrets` | Registry credentials, applied to every pod and Job of the chart. |

Third-party images are not touched by `global.imageRegistry`; mirror them and set
their own keys:

| Image | Key |
|---|---|
| `helm test` Pod (busybox) | `tests.image.repository` / `.tag` |
| Backup CronJob (rclone, postgres) | `backup.rclone.image.repository` / `.tag`, `backup.dump.image.repository` / `.tag` |
| Sensor seccomp installer (busybox) | `sensor.sandbox.installerImage` (full reference) |
| Tenable.sc connector start (busybox) | `tenableConnector.registrationWait.image` (full reference) |
| Signer key installer (busybox) | `api.signer.keyInstaller.image.repository` / `.tag` |
| Signer public key exporter (curl) | `sensor.jobSigning.exporter.image` (full reference) |
| Bundled PostgreSQL / Redis (evaluation only) | `postgresql.image.repository`, `redis.image.repository`. The Bitnami subcharts also read `global.imageRegistry`: with it set they pull `<registry>/bitnamilegacy/postgresql` and `<registry>/bitnamilegacy/redis`. Production uses an external database and `postgresql.enabled=false`, `redis.enabled=false`. |

Example (see `tests/private-registry/values.yaml`, which CI renders):

```yaml
global:
  imageRegistry: registry.example.com/openctem
imagePullSecrets:
  - name: regcred
api:
  image:
    digest: sha256:<api digest>
  migrations:
    image:
      digest: sha256:<migrations digest>
ui:
  image:
    digest: sha256:<web digest>
console:
  image:
    digest: sha256:<console digest>
```

The digest is the integrity anchor: a mirror that serves different bytes under
the digest fails the pull. Keep the mirror's cosign signatures so the images can
still be verified end to end.

## Upgrading to 0.31.0 (private registry support)

New `image.digest` keys and `global.imageRegistry` ([Private registry / air-gapped](#private-registry--air-gapped)).
Defaults are empty: rendered references do not change on upgrade.

## Upgrading to 0.30.0 (optional backup CronJob)

New `backup.*` values add an optional off-cluster backup CronJob ([Backups to off-cluster
storage](#backups-to-off-cluster-storage)). It is off by default: nothing changes on upgrade.

## Upgrading to 0.29.0 (OpenCTEM v0.10.1)

The default images are OpenCTEM v0.10.1 and the bundled sensor v0.23.2. The
API of v0.10.0 and later refuses to start in two cases that earlier charts
caused, so this chart changes both:

- **`FINGERPRINT_KEY` is required outside development.** It keys the
  fingerprints of stored secret findings. The chart now sets it from
  `api.fingerprint`: by default from the encryption key's own Secret
  (`APP_ENCRYPTION_KEY`), which is the value an existing install must keep so
  its stored fingerprints stay valid. On a new install, give it its own value
  (`api.fingerprint.existingSecret`, or `api.fingerprint.key`, at least 32
  characters: `openssl rand -hex 32`), so rotating the encryption key never
  changes a finding's identity. Before you rotate the encryption key on an
  install that uses the default, set `api.fingerprint.key` to the old key.
  A `FINGERPRINT_KEY` from `api.extraEnvFrom` is overridden by the chart's
  entry: use `api.fingerprint.existingSecret` or `api.extraEnv` instead.
- **`SENSOR_LATEST_VERSION` and `SENSOR_MIN_VERSION` are refused.** Each
  sensor product's release line is built into the API and changes with an API
  upgrade. `api.sensorReleaseChannel` is removed: a value under it fails the
  render, and so do those names (and `SENSOR_SDK_*_VERSION`) in
  `api.extraEnv`.
- **A first install must not use `helm install --wait`** with the migrations
  Job as a post-install hook: the API refuses to start until the schema
  exists, so it cannot become ready, and Helm runs post-install hooks only
  after the wait succeeds. Install without `--wait` (Helm still waits for the
  migrations Job); the API restarts onto the migrated schema.

## Upgrading to 0.28.0 (the platform console as its own service)

The platform console is now its own app and process, on its own origin, and
the tenant web app has no console at all (RFC-022 revision 21):

- **Needs an `appVersion` that publishes `ghcr.io/openctemio/openctem-console`**
  (the openctem release after PR 2443). With an older `appVersion`, set
  `console.image.tag` to a release that has it, or `console.enabled=false`.
- **`console`**: a new Deployment and ClusterIP Service
  (`<release>-openctem-console`, port 3000), non-root, read-only root
  filesystem, no service-account token. It talks to the API's console listener
  (`admin.listener`) and to the API for the brand. With `networkPolicy.enabled`
  only the bundled gateway (or `console.ingress`'s controller) reaches it, and
  the API's console listener is reachable only from the console pods.
- **`admin.site.mode`** replaces `admin.site.enabled` (setting the old key
  fails the render): `port` (default), `host` or `off`.
  - `host` is the recommended production setup: the console on its own DNS name
    (`admin.site.host`, for example `admin.example.com`) on port 443, a
    different origin for the browser.
  - `port` serves it on `admin.site.port` (now **8443**, was 8444) of
    `gateway.host`, behind the ClusterIP Service
    `<release>-openctem-gateway-admin`: `kubectl port-forward
    svc/<release>-openctem-gateway-admin 8443`, then `https://localhost:8443/`.
    Port numbers are not a security control (browsers share cookies across the
    ports of a host): use it for evaluation or a private network.
  - Never publish the console through a public tunnel without a zero-trust
    (identity-aware) proxy in front of it.
- **The console is at the root of its site**: there is no `/admin` path any
  more. The platform identity provider's redirect URI becomes
  `<console origin>/login/callback`; update it at the identity provider.
- **`console.ingress`** (gateway.mode ingress, httpRoute or none; needs
  `admin.site.mode=host`): an Ingress or HTTPRoute for `admin.site.host` to
  the console Service. The console passes the client address the controller
  saw to the API, which checks `admin.allowedCidrs` on it, so the render
  requires: `console.ingress.allowedSourceRanges` (the controller's source
  range list; for an HTTPRoute enforce the same ranges in the Gateway's
  policy), `gateway.trustedProxies` covering the console pods, and
  `networkPolicy.enabled` with the ingress controller selector (only the
  controller may reach the console, which believes the address its caller
  sends). The controller must see the real client address (for example
  `externalTrafficPolicy: Local`). Port mode exists only with the bundled
  Caddy. With more than one API replica or autoscaling the console needs
  `api.auth.jwtSecret` or `api.auth.existingSecret` (its CSRF key derives from
  it).
- **`api.plane`** (`OPENCTEM_PLANE`, default `all`): only `all` is supported;
  serving the tenant and console planes from separate API deployments needs two
  releases and is a follow-up. Other values fail the render.
- **Sensor mTLS port**: `api.sensorTransport.mtls.port` defaults to **9443**
  (was 8443, now the console's port) and the bundled gateway routes sensors to
  it. Sensors still dial 443. A `publicHost` that names port 8443 for a
  dedicated Service must be updated with it.
- The gateway files gain `servers.common` and the console site proxies to the
  console service (`OPENCTEM_CONSOLE_UPSTREAM`).
- `gateway.trustedProxies` must also cover the console pods (the pod CIDR
  already does).

## Upgrading to 0.27.0 (the platform console as its own plane)

The platform administration console moves off the public surface:

- **`admin.listener`** (on by default): the API serves the console API only on
  its own listener in the pod (`ADMIN_LISTEN_ADDR`, the pod IP and port 8081,
  plain HTTP inside the cluster) behind the `<release>-openctem-api-admin`
  Service; the main port answers 404 for `/api/v1/admin`. The UI's console
  proxy talks to it (`ADMIN_API_URL`). With `networkPolicy.enabled`, only the UI
  pods reach that port. IPv6-only pods: `admin.listener.bindPodIP=false`.
- **`admin.allowedCidrs`**: the client networks that may reach the console
  (`ADMIN_ALLOWED_CIDRS`; default private networks only). Add your office or
  VPN range, or `0.0.0.0/0` and `::/0` for an internet-facing console. When
  the console site is published through a `LoadBalancer` or `NodePort`
  Service (host mode on the gateway Service, or `admin.site.service.type`), the
  render refuses private ranges in this list unless
  `gateway.caddy.frontProxies` names the proxies in front or
  `admin.loadBalancerPreservesSource=true` confirms that the load balancer keeps
  client addresses (`externalTrafficPolicy: Local` without source NAT, or the
  PROXY protocol). The bundled gateway also refuses direct peers on the pod's
  own network unless they are trusted proxies.
- **`admin.site`** (gateway.mode=caddy only, on by default): the bundled Caddy
  serves the console on its own site, on a second port of `gateway.host`
  (`admin.site.port`, 8444) behind the ClusterIP Service
  `<release>-openctem-gateway-admin` (reach it with
  `kubectl port-forward svc/<release>-openctem-gateway-admin 8444`, then
  `https://localhost:8444/admin`; see 0.28.0 for the console service, port
  8443 and `admin.site.mode`), or on its own DNS name
  (`admin.site.host`, served on port 443 by name: the browser then isolates it
  from the main site entirely). The UI then serves the console only there and
  the main site answers 404 for `/admin` and `/api/v1/admin`. Other gateway
  modes keep the console on the main host.

Administrators sign in again on the console's own sign-in page (email,
password, then the authenticator code). To keep the old layout:
`admin.listener.enabled=false` and `admin.site.mode=off`.
## Upgrading to 0.33.0 (organization enrollment token)

- New `sensor.enrollment=token` and `sensor.enrollmentToken.*`: the bundled
  sensor enrolls in an organization with an enrollment token created under
  Sensors > Enrollment tokens, mounted from your Secret as a file. Needs an
  OpenCTEM release with organization enrollment tokens and a sensor image
  that reads `SENSOR_ENROLLMENT_TOKEN_FILE`. Nothing changes for `pairing` or
  `instance`.

## Upgrading to 0.25.0 (bundled sensor as a shared sensor)

- New `sensor.enrollment` (default `pairing`, unchanged behavior) and
  `sensor.instanceEnrollment.*`. `instance` enrolls the bundled sensor as a
  shared sensor of the instance with a single-use token the chart generates
  and a post-install/post-upgrade Job registers. It needs an OpenCTEM release
  that serves instance enrollment tokens (`bootstrap-admin sensor-token`) and
  a sensor image with `SENSOR_INSTANCE_ENROLLMENT_TOKEN`.
- **Existing installs whose bundled sensor is an organization sensor keep it:**
  nothing changes while `sensor.enrollment` stays `pairing`. Setting
  `instance` on such a release does not move the sensor either. It keeps the
  identity in its data volume and ignores the token (the scope of a sensor is
  fixed when it is created). To make it a shared sensor, retire it in the
  organization's Sensors page, delete its data volume (or give it a new
  `sensor.data.persistence.existingClaim`), set `sensor.enrollment=instance`
  and upgrade: it enrolls afresh as a shared sensor.

## Upgrading to 0.24.0 (sign-up ceiling)

- **`api.tenantCreationMode` is removed**, replaced by `api.signupMode`
  (`SIGNUP_MODE` on the API, which refuses to start while
  `TENANT_CREATION_MODE` is set). The render fails while
  `api.tenantCreationMode` or a `TENANT_CREATION_MODE` entry in `api.extraEnv`
  is set: `admin_only` is `api.signupMode: disabled` (the default, so just
  delete the line), `self_service` is `api.signupMode: open`.
- The admin console's sign-up setting can now only keep sign-up at or below
  `api.signupMode`; existing users, organizations and sessions are unaffected.
- `SIGNUP_MODE` is read by OpenCTEM releases after v0.9.7. An older API ignores
  it and keeps public sign-up closed, whatever `api.signupMode` says.

### Hosted-service sign-up

`api.signupMode: open` verifies every self-registered address, so the API
refuses to start until the platform e-mail is set (`api.bootstrapAdmin` with
`BOOTSTRAP_SMTP_*` in `api.bootstrapAdmin.extraEnv`, or install once with
`disabled` and set System → E-mail). In production it also needs Cloudflare
Turnstile:

```yaml
api:
  signupMode: open
  extraEnv:
    - name: CAPTCHA_TURNSTILE_SITE_KEY
      value: "0x4AAAA..."
  extraEnvFrom:
    - secretRef:
        name: openctem-turnstile   # holds CAPTCHA_TURNSTILE_SECRET
```

## Upgrading to 0.23.0 (the sensor runs confined by default)

The bundled sensor now runs under its own seccomp profile
(`sensor.sandbox.seccompProfile: openctem`) and its image is v0.23.0. When the
sensor is enabled, a DaemonSet copies the profile to each node's
`<kubelet root>/seccomp/openctem/` (root, no capabilities, read-only root
filesystem, a hostPath to that directory only), and the sensor pod uses it as a
`Localhost` profile, so each tool task runs network-confined. A namespace
whose Pod Security admission refuses hostPath volumes refuses the DaemonSet:
install the profile on the nodes yourself (`sensor.sandbox.installProfile:
false`) or keep the previous behaviour with
`sensor.sandbox.seccompProfile: runtime-default` (tasks then run unconfined,
and the platform keeps jobs that need confinement for other sensors). Nothing
changes when `sensor.enabled` is false.

## Upgrading to 0.22.0 (production hardening)

- **Gateway image**: `gateway.mode: caddy` now runs
  `ghcr.io/openctemio/openctem-gateway:<appVersion>` with `image.layer4: true`,
  so the sensor gRPC binding shares port 443 (`sensorGateway` defaults to
  `alpn`). To keep the stock image, set `gateway.caddy.image.repository: caddy`,
  `tag: 2.11.4-alpine`, `layer4: false`. The gateway pod sets the namespaced
  sysctl `net.ipv4.ip_unprivileged_port_start=0` so the non-root image binds
  443 on any container runtime.
- **Read-only root filesystems** for the API and the console, with `/tmp` (and
  the console's `.next/cache`) as emptyDirs. A custom image that writes
  elsewhere needs `api.volumes` / `api.volumeMounts` (or `ui.*`) for that path.
- **No service account token** in the API, console, sensor or Job pods
  (`api.serviceAccount.automount` and `ui.serviceAccount.automount` default to
  `false`).
- **API readiness** probes `/ready` (PostgreSQL and Redis reachable); liveness
  stays `/health`. The console's probes use `/api/health`.
- **Fail-fast production render**: with `api.appEnv: production`, the bundled
  Redis, Redis without TLS or with `tlsSkipVerify`, `sslmode=disable` and
  insecure cookies fail the render, as do external datastores without a host
  or credentials.
- **`SMTP_*` in `api.extraEnv` fails the render** (the API removed those
  settings and refuses to start with them): set the SMTP server in the admin
  console, or `BOOTSTRAP_SMTP_*` in the new `api.bootstrapAdmin.extraEnv`. The
  bootstrap Job now gets `APP_ENCRYPTION_KEY`, which it needs to e-mail the
  owner's link.
- **Size presets** set `api.goMemLimit` and `database.maxOpenConns` instead
  of `api.extraEnv`; remove the two entries you copied into your own
  `api.extraEnv` (an entry there still wins).
- **Database credentials** reach the migration and bootstrap Jobs as
  `PGUSER` / `PGPASSWORD` instead of inside a URL, so passwords with `@ : / ?
  #` or spaces work.
- **Bundled datastores** (evaluation only) are pinned to
  `bitnamilegacy/postgresql:17.6.0-debian-12-r4` and
  `bitnamilegacy/redis:8.2.1-debian-12-r0` instead of the subcharts' floating
  `latest` (which moved to PostgreSQL 18). An existing evaluation release whose
  database was initialised by PostgreSQL 18 cannot start on 17: set
  `postgresql.image.tag` back, or reinstall.
- **NetworkPolicy**: the default-deny selects the release's pods only.
- **`values.schema.json`**: unknown top-level keys and wrong types fail the
  render.

## Upgrading to 0.19.0 (one sensor data volume)

New installs keep the sensor's state, outbox and content cache on ONE
PersistentVolumeClaim, `<release>-openctem-sensor-data`, mounted at
`/var/lib/openctem` (`sensor.storageLayout: data`). A release that already
has the per-directory PVCs (`-state`, `-outbox`, `-content`) keeps them:
`sensor.storageLayout` empty picks `split` when the cluster `lookup` finds
one, so `helm upgrade` never drops the volume that holds the sensor's
identity. Under GitOps (`helm template`, ArgoCD, Flux) the lookup is empty:
**set `sensor.storageLayout: split` before upgrading an existing sensor**,
or the render switches to a new, empty data volume and the old PVCs are
pruned (a paired sensor would have to pair again).

To move an existing sensor to one volume (optional; the split layout keeps
working), with `S` the sensor's name (`<release>-openctem-sensor`):

1. Back up the `$S-state` claim, then stop the sensor:
   `kubectl -n openctem scale deploy/$S --replicas=0`.
2. Create a claim Helm does not own, copy `state/` and `outbox/` into it
   (`content/` is downloaded again), and give its root to the sensor's user:

   ```yaml
   apiVersion: v1
   kind: PersistentVolumeClaim
   metadata: {name: sensor-data}
   spec: {accessModes: [ReadWriteOnce], resources: {requests: {storage: 8Gi}}}
   ---
   apiVersion: v1
   kind: Pod
   metadata: {name: sensor-copy}
   spec:
     restartPolicy: Never
     containers:
       - name: copy
         image: alpine
         command: ["sh", "-c", "for d in state outbox; do mkdir -p /to/$d && cp -a /old-$d/. /to/$d/; done; chown $(stat -c %u:%g /to/state) /to"]
         volumeMounts:
           - {name: state, mountPath: /old-state, readOnly: true}
           - {name: outbox, mountPath: /old-outbox, readOnly: true}
           - {name: data, mountPath: /to}
     volumes:
       - {name: state, persistentVolumeClaim: {claimName: <S>-state}}
       - {name: outbox, persistentVolumeClaim: {claimName: <S>-outbox}}   # emptyDir: {} when sensor.outbox.persistence was off
       - {name: data, persistentVolumeClaim: {claimName: sensor-data}}
   ```

3. When the pod completed, switch the release:
   `helm upgrade openctem openctem/openctem -n openctem --reuse-values --set sensor.storageLayout=data --set sensor.data.persistence.existingClaim=sensor-data`.
4. Check that the sensor comes back as the same sensor (no new pairing code
   in its log, the same sensor online under Settings → Sensors). Helm
   deletes the chart-created `-state`, `-outbox` and `-content` claims on
   that upgrade, so keep the backup from step 1 until then.

## Upgrading to 0.18.0 (sensor protocol v3 is automatic)

Breaking: needs an OpenCTEM API with automatic protocol v3 (it refuses
`SENSOR_TRANSPORT_V3_ENABLED`, which charts 0.16.0 and 0.17.0 set).

- `api.sensorTransport.enabled` and `api.sensorTransport.gatewayPassthrough`
  are removed; setting either (even `enabled: false`) fails the render.
  Remove them. v3 is served by default; to keep it off set
  `api.sensorTransport.mode: off`.
- `gatewayPassthrough: true` becomes `gateway.caddy.sensorGateway: passthrough`
  with `gateway.caddy.image.layer4: true` (keep `publicHost`). With a single
  host name, drop `publicHost` and use `alpn` (the default with the layer4
  image).
- The API now always gets the sensor CA (the chart makes and keeps
  `<release>-openctem-api-sensor-ca`, or `mtls.ca.existingSecret`) and the
  `sensor-mtls` port on its Service, unless `mode: off`.
- `api.sensorTransport.publicHost` is optional (derived from the public URL);
  `dedicatedService` needs it.
- `SENSOR_TRANSPORT_V3_ENABLED` in `api.extraEnv` fails the render.
- Gateway files re-synced from openctem (`sensors/alpn.wrappers` new; the MCP
  plane adds its OAuth paths).

## Upgrading to 0.16.0 (sensor protocol v3)

Nothing changed until `api.sensorTransport.enabled=true` (removed in 0.18.0). The gateway files
were re-synced from openctem (`files/gateway/sensors/` is new; the stock Caddy
image keeps working with the passthrough off).

## Upgrading to 0.15.0 (sensor pairing, sensor v0.11.0)

- **The bundled sensor pairs by default.** With no `sensor.apiKey` or
  `sensor.existingSecret` the render no longer fails: the sensor pairs (see
  [Bundled sensor](#bundled-sensor-optional)). Releases that set an API key
  keep using it. Pairing needs `sensor.state.persistence.enabled` (the
  default).
- **Default image `v0.11.0`** (nuclei and the recon tools), and
  **`sensor.tools` defaults to empty**: the sensor offers every scanner in the
  image instead of nuclei only. Set `sensor.tools: nuclei` to keep the old
  allowlist.
- **`sensor.writableDirs` defaults to `/tmp` only.** The old default also
  mounted empty directories over `/home/openctem`, `/scan`, `/cache` and
  `/config`, which hid the nuclei-templates release baked into the image. A
  values file that lists `/home/openctem` keeps hiding it: remove it.
- **`fsGroupChangePolicy: OnRootMismatch`** is set whenever the sensor pod has
  an `fsGroup` (unless `sensor.podSecurityContext` sets a policy): the kubelet
  no longer makes the files of the sensor volumes group-readable at every
  mount, which would make the sensor refuse its identity key after a pod
  replacement.

## Upgrading to 0.11.0 (hardened sensor, sensor-local policy)

The bundled sensor now runs hardened by default: as uid/gid 999 with
`runAsNonRoot`, seccomp `RuntimeDefault`, no privilege escalation, no
capabilities and a read-only root filesystem, with `emptyDir`s for the
directories it writes (`sensor.writableDirs`). The default image (uid 999)
needs nothing. With a single-tool image (`-nuclei`, `-trivy`, `-semgrep`,
`-betterleaks`, uid 1001) set `sensor.podSecurityContext.runAsUser`,
`runAsGroup` and `fsGroup` to `1001`. A tool that writes somewhere else needs
that directory in `sensor.writableDirs`, or
`sensor.securityContext.readOnlyRootFilesystem: false`. Naabu SYN scans need
`sensor.netRaw: true`.

**Per-task network confinement (OpenCTEM RFC-060).** The sensor runs each tool in its own network namespace. The tool's traffic leaves only through the task's egress forwarder, which admits only the task's targets.

The container runtime's default seccomp profile blocks the namespaces this needs, so from chart 0.23.0 the sensor runs under its own profile by default (`sensor.sandbox.seccompProfile: openctem`). A confined sensor (v0.19.0 or later) tells the platform so (`net.confined@1`), and the platform sends it the jobs that need confinement, such as a nuclei job with a web scope; other sensors leave those jobs queued.

How it works:

1. The sensor runs under its own Localhost profile, which is the runtime default plus `clone`/`unshare` of new namespaces. The profile file is named by its digest, so a new profile rolls the pods.
2. Let the installer DaemonSet copy the profile to each node, or set `installProfile: false` and put it in `<kubelet root>/seccomp/openctem/` yourself.
3. Make sure the node also allows unprivileged user namespaces. On Ubuntu 23.10 and later, `kernel.apparmor_restrict_unprivileged_userns=1` takes every capability away inside a new user namespace for AppArmor-unconfined processes, so confinement cannot set it up. Either use a runtime that applies its default AppArmor profile, or allow user namespaces for the sensor.
4. Check the result: the sensor reports whether each task ran confined (`network_enforced`), and its setup checklist on the Sensors page shows the `runtime.sandbox_network` check with the fix for the cause it detected.

Where a DaemonSet with a hostPath cannot run (a restricted namespace, a managed node pool), set `sensor.sandbox.seccompProfile: runtime-default`, `sensor.sandbox.network: auto` and `sensor.sandbox.mode: auto` (the defaults are `required`, which refuses to run there): the sensor then runs unconfined and the platform keeps confinement-needing jobs for other sensors.

`sensor.localPolicy` adds the sensor-local policy (off by default, so nothing
changes until you enable it). Enable it with ranges of your own: see the
values table above.

## Upgrading to 0.10.0 (attachments on a volume or S3)

The API now keeps attachments on a 10Gi ReadWriteOnce PVC at `/app/data` by
default (see [Attachment storage](#attachment-storage)); the cluster needs a
default StorageClass, or set `api.attachments.persistence.storageClass`. With a
ReadWriteOnce volume the API Deployment switches to the `Recreate` strategy
(a short gap during upgrades) unless `api.deploymentStrategy` is set.

**Several API replicas** (`api.replicaCount > 1` or autoscaling; see the
replica limit in [Production](#production)) no longer render on that default: choose
`api.attachments.storage=s3` or a ReadWriteMany volume. Files written to the
pod's filesystem by earlier chart versions are not migrated (they were lost on
every pod restart anyway).

## Upgrading to 0.9.3 (image names from the openctem monorepo)

The API and the web console now ship from one repository,
[openctemio/openctem](https://github.com/openctemio/openctem) (`api/` and
`web/`), and one `vX.Y.Z` tag publishes both. The default images follow the new
names:

| Value | Old default | New default |
|---|---|---|
| `api.image.repository` | `ghcr.io/openctemio/api` | `ghcr.io/openctemio/openctem-api` |
| `ui.image.repository` | `ghcr.io/openctemio/ui` | `ghcr.io/openctemio/openctem-web` |

`values-production.yaml` named the bare Docker Hub repositories `openctemio/api`
and `openctemio/ui`, which were never published; it now uses the GHCR names
too. The new names are published from OpenCTEM v0.9.0. The old GHCR names keep
receiving identical copies for a transition window, and they are the ones to
use when you pin `api.image.tag` / `ui.image.tag` to v0.8.0 or older.
`api.migrations.image` (`ghcr.io/openctemio/migrations`) is unchanged.

## Upgrading to 0.9.0 (sensor state and content volumes, platform mode removed)

- **The bundled sensor gets two PersistentVolumeClaims by default**:
  `<release>-openctem-sensor-state` (128Mi, the API key the sensor renews on
  its own) and `<release>-openctem-sensor-content` (5Gi, the scanner content
  cache), and the Deployment switches to `Recreate`. The cluster needs a
  default StorageClass (or set `storageClass` / `existingClaim`). To keep
  emptyDirs, set `sensor.state.persistence.enabled=false` and
  `sensor.content.persistence.enabled=false`. With more than one replica
  both must be off (a sensor is one identity; replicas sharing a key are
  flagged as a cloned identity by the platform).
- **Key auto-renewal is on by default** (with the state volume):
  `SENSOR_KEY_AUTORENEW=true` and `-credentials` in the state volume. The
  first renewal retires the key in the Secret; the pod keeps the renewed key
  in the volume. If you regenerate the key under Settings → Sensors and put
  it in the Secret, a sensor before the state-directory release still
  prefers the file: delete `sensor-credentials.json` from the state volume
  (newer sensors notice the changed key themselves). `sensor.keyAutoRenew:
  false` keeps the old behaviour.
- **`sensor.mode: platform` is removed** with `sensor.bootstrapToken`,
  `sensor.name`, `sensor.maxConcurrent` and `sensor.executors`: it ran
  bootstrap-token self-registration, which no OpenCTEM API serves, so it
  never registered. The render fails while `sensor.mode=platform` is set,
  and an old `agent:` block without an API key fails with the same pointer:
  create a sensor under Settings → Sensors and set `sensor.apiKey` or
  `sensor.existingSecret`.

## Upgrading to 0.8.0 (admin-only organizations, bootstrap-tenant removed)

- **Behaviour change:** the API now gets `TENANT_CREATION_MODE=admin_only`
  (`api.tenantCreationMode`). Signed-in users can no longer create
  organizations; the platform administrator does, in the admin console.
  Existing organizations and memberships are unaffected. To keep the old
  behaviour set `api.tenantCreationMode: self_service`.
- **`api.bootstrapTenant` is removed**, with its Job and its
  `<fullname>-api-bootstrap-tenant` Secret (the `bootstrap-tenant` CLI is no
  longer in the API image). The render fails while
  `api.bootstrapTenant.enabled` is `true`; use `api.bootstrapAdmin.org.*`
  instead (see "First install" above) and delete the `api.bootstrapTenant`
  block from your values.
- The bootstrap-admin Job no longer swallows failures, defaults to
  `backoffLimit: 0`, and is kept after success until you delete it. It is a
  `post-install` hook, so upgrades never re-run it.

## Upgrading to 0.5.0 (OpenCTEM v0.9.0: agents are now sensors)

Chart 0.5.0 sets `appVersion: v0.9.0` and completes the agent → sensor rename
(RFC-023 §9.5). Read the platform's
[upgrade guide](https://github.com/openctemio/docs/blob/main/operations/upgrade-to-v0.9.md)
first: migration `000230` renames tables and columns, so **scale the API (and
UI) to zero before `helm upgrade`** — the migration Job is a `pre-upgrade`
hook and old API pods fail on the renamed schema while it runs.

**Values.** An old values file with `agent:` keeps working (only retired `AGENT_*`
names in `api.extraEnv` must be renamed, see the last row):

| Old (chart ≤ 0.4.x) | New | Automatic mapping |
|---|---|---|
| `agent.<key>` | `sensor.<key>` | Every key, same name. `helm upgrade` prints a deprecation notice listing them. |
| `agent.image.repository: ghcr.io/openctemio/agent` (+ `tag`) | `sensor.image` (`ghcr.io/openctemio/sensor:v0.9.1`) | The frozen agent image and its tag are ignored (its `v0.2.x` tags do not exist on the sensor repository). A custom repository (mirror) is kept with its tag. |
| `agent.allowPrivateTargets: true` / `false` | `sensor.allowPrivateTargets: "1"` / `""` | Note: chart ≤ 0.4.x rendered `"true"`, which the binary ignores, so `true` never took effect. It now does; the notice says so. |
| (always `-platform` + bootstrap token) | — | Removed in 0.9.0: an `agent:` block needs `sensor.apiKey` or `sensor.existingSecret` (the API key of a sensor created under Settings → Sensors), else the render fails. |
| `agent.existingSecret` / `existingSecretKey` | `sensor.existingSecret` / `existingSecretKey` | Used unchanged. |
| `api.extraEnv` `AGENT_*` (`AGENT_KEY_TTL`, `AGENT_PUBLIC_API_URL`, `AGENT_CONFIG_TEMPLATES_DIR`, `AGENT_LB_*`) | `SENSOR_*` | **None since chart 0.13.0:** the API no longer reads the old names and refuses to start with them, so the render fails and names each replacement. Rename them in your values. |

The render **fails**, naming the keys (never the values), only when `agent:`
and `sensor:` set the same key to different values (the same rule the sensor
applies to its environment variables), or when `api.extraEnv` uses a retired
`AGENT_*` name. A `sensor.*` value
equal to the chart default counts as unset.

**What happens to the old objects.** The `<fullname>-agent` Deployment and its
`<fullname>-agent-bootstrap` Secret are no longer part of the release, so
`helm upgrade` deletes them and creates `<fullname>-sensor` (component label
`sensor`) and `<fullname>-sensor-credentials`. A Secret you referenced with
`existingSecret` is not owned by the release and is used as is. The new pod
starts from scratch: the old pod kept its sensor credentials only in its
container filesystem.

## Values

Every value in [`values.yaml`](values.yaml), with its type, default and the
description from its `# --` comment (generated with
[helm-docs](https://github.com/norwoodj/helm-docs); see
[CONTRIBUTING.md](../../CONTRIBUTING.md)). Long defaults are in `values.yaml`.

<!-- values-table:start -->
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `admin` | object | see `values.yaml` | --------------------------------------------------------------------------- |
| `admin.allowedCidrs` | list | `["127.0.0.0/8","::1/128","10.0.0.0/8","172.16.0.0/12","192.168.0.0/16","fc00::/7"]` | Client networks that may reach the console (ADMIN_ALLOWED_CIDRS, and the bundled Caddy's console site). Default: private networks only. Add your office/VPN range, or 0.0.0.0/0 and ::/0 for an internet-facing console. |
| `admin.listener.bindPodIP` | bool | `true` | Bind the pod IP (a private address, as the API requires). Set false for IPv6-only pods: the listener then binds every interface with ADMIN_LISTEN_ALLOW_ALL_INTERFACES=true; enable networkPolicy so only the console pods reach it. |
| `admin.listener.enabled` | bool | `true` | Serve the console API on its own listener in the API pod (ADMIN_LISTEN_ADDR); the main port then answers 404 for /api/v1/admin. The console reaches it through the <api>-admin Service (ADMIN_API_URL). |
| `admin.listener.port` | int | `8081` | Port of the console listener (plain HTTP, cluster-internal only). |
| `admin.loadBalancerPreservesSource` | bool | `false` | Confirm that the Service publishing the console site (gateway.mode=caddy with a LoadBalancer or NodePort Service) keeps the client's source address (externalTrafficPolicy: Local on a load balancer that does not source-NAT, or the PROXY protocol). Without it the render refuses a private range in allowedCidrs there: a source-NATing load balancer would make every visitor look like a client of that range. |
| `admin.publicUrl` | string | `""` | Public origin of the console (ADMIN_PUBLIC_URL): the origin console security keys and passkeys are registered for. Empty: derived from admin.site (https://<admin.site.host> in host mode; the gateway host on admin.site.port in port mode with gateway.mode=caddy); with neither, the API uses the origin of APP_URL. Changing it makes registered keys unusable. A name you already set in api.extraEnv wins. |
| `admin.site.host` | string | `""` | The console's own DNS name, for mode=host (example: admin.example.com). |
| `admin.site.mode` | string | `"port"` | How the console is reached: host: its own DNS name (admin.site.host, for example admin.example.com) on the gateway's port 443. RECOMMENDED for production: a different host is a different origin for the browser (the strongest isolation) and needs no extra port. port: a second port of gateway.host (admin.site.port) behind a ClusterIP Service (kubectl port-forward). Different ports are NOT a security control: browsers share cookies across ports of one host, so use it for evaluation or a private network. off: no console site (the console is not published). Only the bundled Caddy (gateway.mode=caddy) serves it; for ingress or httpRoute use console.ingress with mode=host. |
| `admin.site.port` | int | `8443` | Port of the console site in port mode. |
| `admin.site.service.type` | string | `"ClusterIP"` | Service for the console port (port mode). ClusterIP keeps it off the network: kubectl port-forward svc/<release>-gateway-admin 8443, then https://localhost:8443/. LoadBalancer/NodePort publish it (the allow-list above still applies). |
| `api.affinity` | object | `{}` | Pod affinity/anti-affinity. For HA, spread replicas across nodes. See topologySpreadConstraints below for a lighter-weight alternative; use one or the other. Example soft anti-affinity is in values-production.yaml. |
| `api.allowMultipleReplicas` | bool | `false` | Opt in to more than one API replica. Only set this once the deployed API version documents multi-replica support. |
| `api.appEnv` | string | `"production"` | Application environment. "production" (the secure default) turns validateProduction() into a HARD BOOT GATE: it requires DB TLS, Redis TLS + a >=32-char Redis password, a >=64-char JWT secret, an encryption key, and secure cookies — the API refuses to start otherwise. Set to "development" or "staging" ONLY as a conscious opt-out (e.g. to run the bundled, non-TLS Redis for a demo). See values-production.yaml for the required prod values. |
| `api.attachments` | object | see `values.yaml` | Uploaded attachments and finding evidence. Without this, files were written to the pod's own filesystem: lost on every restart/upgrade, and split across pods with more than one replica. |
| `api.attachments.persistence.accessModes` | list | `["ReadWriteOnce"]` | ReadWriteOnce (default) serves one replica, and the Deployment then uses the Recreate strategy unless api.deploymentStrategy is set (a rolling update could not attach the volume on another node). ReadWriteMany (NFS, CephFS, EFS, Azure Files, ...) allows several. |
| `api.attachments.persistence.enabled` | bool | `true` | PersistentVolumeClaim at /app/data. false = emptyDir (files are lost when the pod goes; single replica only). |
| `api.attachments.persistence.existingClaim` | string | `""` | Use an existing claim instead of creating one. For more than one replica it must be ReadWriteMany: list ReadWriteMany in accessModes below to confirm it. |
| `api.attachments.s3.endpoint` | string | `""` | Empty: AWS S3. Otherwise the S3 endpoint URL, e.g. http://minio.storage.svc:9000 (private addresses are allowed here: this is operator configuration, not tenant input). |
| `api.attachments.s3.existingSecret` | string | `""` | Secret holding the access key and secret key (keys below). Recommended; otherwise the chart creates one from accessKey/secretKey. |
| `api.attachments.s3.provider` | string | `"s3"` | s3 or minio (path-style addressing when endpoint is set). |
| `api.attachments.s3.region` | string | `""` | Empty: us-east-1. |
| `api.attachments.storage` | string | `"local"` | local: files on a volume mounted at /app/data (persistence below). s3: an S3-compatible bucket (AWS S3, MinIO, ...; s3.* below). Needs an API release with server-wide S3 storage (STORAGE_PROVIDER=s3, openctemio/openctem#781); older APIs ignore it and write to the pod's disk. More than one API replica (replicaCount > 1, or autoscaling with maxReplicas > 1) needs s3 or a ReadWriteMany volume: rendering fails otherwise. Switching storage later does not move existing files. |
| `api.auth.cookieSecure` | bool | `true` | AUTH_COOKIE_SECURE — must be true in production (HTTPS). |
| `api.auth.existingSecret` | string | `""` | Source AUTH_JWT_SECRET from an existing Secret instead of the chart. |
| `api.auth.jwtSecret` | string | `""` | JWT signing secret (AUTH_JWT_SECRET). STABLE across upgrades — rotating it logs every user out. Leave blank to auto-generate-once and persist (via cluster lookup); production should set an explicit value or existingSecret. Must be >= 64 characters in production. |
| `api.auth.jwtSecretKey` | string | `"AUTH_JWT_SECRET"` |  |
| `api.auth.provider` | string | `"local"` | AUTH_PROVIDER: "local" (built-in email/password, the product default), "oidc" (Keycloak) or "hybrid". "oidc"/"hybrid" additionally require the Keycloak block to be configured in production. |
| `api.autoscaling.enabled` | bool | `false` |  |
| `api.autoscaling.maxReplicas` | int | `100` |  |
| `api.autoscaling.minReplicas` | int | `1` |  |
| `api.autoscaling.targetCPUUtilizationPercentage` | int | `80` |  |
| `api.bootstrapAdmin` | object | see `values.yaml` | Bootstrap the first PLATFORM administrators (RFC-022) and, optionally, the first organization. Runs /app/bootstrap-admin as a post-install hook Job after the migrations. The primary admin and a break-glass backup super admin are each created as a sign-in account with a temporary password printed ONCE to the Job log. Both sign in on /login, enroll an authenticator when opening the admin console (its own site, admin.site), and must change the temporary password first. The backup is local (never bound to the platform identity provider, exempt from "require IdP"); every sign-in with it is audited (high), logged with alert=break_glass_sign_in and emailed to the other admins (system SMTP). Store its credentials offline and test it at least every 90 days. The completed Job (and its log) is KEPT until you delete it: read the credentials with `kubectl logs job/<fullname>-api-bootstrap-admin` (the exact command is in NOTES), store them, then `kubectl delete job/...`. Re-running is safe: existing admins are left unchanged and an existing organization slug is skipped; any other error fails the Job and the release. |
| `api.bootstrapAdmin.backoffLimit` | int | `0` | Retries. 0: a failure is reported once, never retried (each attempt would print a new log the operator has to find). |
| `api.bootstrapAdmin.backupEmail` | string | `""` | Break-glass backup administrator (required unless noBackup=true). |
| `api.bootstrapAdmin.extraEnv` | list | `[]` | Extra environment for the bootstrap-admin Job only, for example BOOTSTRAP_SMTP_HOST / _PORT / _USER / _PASSWORD / _FROM, the SMTP server it stores as the platform e-mail setting when none is stored (change it later in the admin console, System > E-mail). Take the password from a Secret with valueFrom.secretKeyRef. |
| `api.bootstrapAdmin.noBackup` | bool | `false` | Skip the break-glass backup (not recommended). |
| `api.bootstrapAdmin.org` | object | `{"name":"","ownerEmail":"","ownerName":"","slug":""}` | First organization (optional). Set name AND ownerEmail together. Created through the normal, audited organization service. The owner gets a one-time set-password link (valid 24h): emailed when the platform has an SMTP server (admin console, System > E-mail, or BOOTSTRAP_SMTP_* in api.bootstrapAdmin.extraEnv; the link base is SMTP_BASE_URL, set by gateway.* or api.extraEnv), otherwise printed once to the Job log. The owner must not be one of the platform admins (admins cannot be organization members). |
| `api.bootstrapAdmin.org.name` | string | `""` | Organization name, e.g. "Acme Security". |
| `api.bootstrapAdmin.org.ownerEmail` | string | `""` | Owner's email (a new sign-in account unless it already exists). |
| `api.bootstrapAdmin.org.ownerName` | string | `""` | Owner's display name. Empty: derived from the email. |
| `api.bootstrapAdmin.org.slug` | string | `""` | URL slug. Empty: derived from the name. |
| `api.deploymentStrategy` | object | `{}` |  |
| `api.encryption.existingSecret` | string | `""` | Source APP_ENCRYPTION_KEY from an existing Secret instead of the chart. |
| `api.encryption.key` | string | `""` | APP_ENCRYPTION_KEY (AES-256-GCM) for integration credentials at rest. Without it, non-dev deployments refuse to boot; a wrong/rotated key makes all stored credentials undecryptable. STABLE across upgrades — never rotated automatically. Leave blank to auto-generate-once and persist; production should set an explicit value or existingSecret. Accepts 32 raw / 64 hex / 44 base64 chars. |
| `api.encryption.keyRef` | string | `"APP_ENCRYPTION_KEY"` |  |
| `api.extraEnv` | list | `[]` |  |
| `api.extraEnvFrom` | list | `[]` |  |
| `api.fingerprint.existingSecret` | string | `""` | Source FINGERPRINT_KEY from an existing Secret instead of the chart. |
| `api.fingerprint.key` | string | `""` | FINGERPRINT_KEY: keys the fingerprints of stored secret findings, so the same secret found twice is one finding. The API (v0.10.0 and later) refuses to start without it outside development. Empty = the encryption key above (APP_ENCRYPTION_KEY), which keeps the fingerprints an existing install stored valid. A new install should set its own value (at least 32 characters, `openssl rand -hex 32`) or existingSecret, so rotating the encryption key never changes a finding's identity. On an existing install, an own value must equal the current encryption key. Before you rotate the encryption key while this is empty, set it to the old key. A FINGERPRINT_KEY entry in api.extraEnv takes precedence. |
| `api.fingerprint.keyRef` | string | `"FINGERPRINT_KEY"` |  |
| `api.goMemLimit` | string | `""` | GOMEMLIMIT for the API (Go's soft memory limit, e.g. "1600MiB"), about 80% of resources.limits.memory, so the garbage collector works harder before the kernel OOM-kills the pod. Empty: not set. The size presets set it. A GOMEMLIMIT entry in api.extraEnv takes precedence. |
| `api.httpRoute` | object | see `values.yaml` | Expose API service via gateway-api HTTPRoute |
| `api.image.digest` | string | `""` | Pin by digest (sha256:<64 hex>): rendered as repository:tag@digest, the digest is what the runtime pulls (the tag stays for people). Empty: pull by tag. |
| `api.image.pullPolicy` | string | `"IfNotPresent"` |  |
| `api.image.repository` | string | `"ghcr.io/openctemio/openctem-server"` | Server (API) image. ghcr.io/openctemio/openctem-server from OpenCTEM v0.23.0; v0.9.0 to v0.22.x are ghcr.io/openctemio/openctem-api and v0.8.0 and earlier ghcr.io/openctemio/api: set this to the old name to run such a release with this chart. |
| `api.image.tag` | string | `""` |  |
| `api.ingress.annotations` | object | `{}` |  |
| `api.ingress.className` | string | `""` |  |
| `api.ingress.enabled` | bool | `false` |  |
| `api.ingress.hosts[0].host` | string | `"api.chart-example.local"` |  |
| `api.ingress.hosts[0].paths[0].path` | string | `"/"` |  |
| `api.ingress.hosts[0].paths[0].pathType` | string | `"ImplementationSpecific"` |  |
| `api.ingress.tls` | list | `[]` |  |
| `api.livenessProbe` | object | `{"httpGet":{"path":"/health","port":"http"}}` | /health answers while the process runs; /ready also checks PostgreSQL and Redis (503 while either is unreachable), so a pod that lost its datastores leaves the Service without being restarted. |
| `api.migrations.activeDeadlineSeconds` | int | `1800` | Hard timeout for the migration Job in seconds, all its retries together. Kubernetes stops a migration that is still running then, so keep it longer than the 16 minutes a migration waits for a table that is in use, and give `helm upgrade` a longer `--timeout` than this. |
| `api.migrations.affinity` | object | `{}` |  |
| `api.migrations.backoffLimit` | int | `6` | Job backoffLimit (retries before Job is marked failed). The Job is a post-install hook and starts while the bundled PostgreSQL is still starting on a first install; each failed attempt waits twice as long as the one before, so 6 retries outlast a slow image pull. |
| `api.migrations.downMigration` | object | `{"activeDeadlineSeconds":1800,"backoffLimit":0,"enabled":false,"steps":1}` | Manual, gated DOWN-migration Job for controlled rollbacks. DISABLED by default. `helm rollback` does NOT down-migrate — it only reverts the Kubernetes manifests, leaving the DB at the NEWER schema. If the older app version is not forward-compatible with that schema you must revert the schema yourself. Enabling this renders a one-shot Job that runs `migrate ... down <steps>`. Run it deliberately (never as an automatic hook), confirm the target step count, and take a DB backup first. |
| `api.migrations.downMigration.steps` | int | `1` | Number of migrations to revert (passed to `migrate ... down N`). |
| `api.migrations.enabled` | bool | `true` | Enable the database migrations Job. |
| `api.migrations.extraArgs` | list | `[]` | Extra args appended BEFORE the "up" subcommand. |
| `api.migrations.extraEnv` | list | `[]` | Extra environment variables for the migration container. |
| `api.migrations.hooks` | object | `{"enabled":true}` | Run as a Helm hook (post-install,pre-upgrade). When false, the Job is applied as a plain resource (useful for GitOps flows). |
| `api.migrations.image.digest` | string | `""` | Pin by digest (sha256:<64 hex>): rendered as repository:tag@digest, the digest is what the runtime pulls (the tag stays for people). Empty: pull by tag. |
| `api.migrations.image.pullPolicy` | string | `"IfNotPresent"` |  |
| `api.migrations.image.repository` | string | `"ghcr.io/openctemio/migrations"` |  |
| `api.migrations.image.tag` | string | `""` | Image tag for the migrations image. Defaults to .Chart.AppVersion. |
| `api.migrations.nodeSelector` | object | `{}` |  |
| `api.migrations.podSecurityContext` | object | see `values.yaml` | Pod-level security context of the migration Jobs (up and down). migrate only reads the SQL files baked into the image and talks to Postgres, so it runs unprivileged under the "restricted" Pod Security Standard. Empty ({}) used to run it as the image's user: root. |
| `api.migrations.resources` | object | `{}` |  |
| `api.migrations.securityContext` | object | see `values.yaml` | Container-level security context of the migration Jobs. |
| `api.migrations.sslMode` | string | `""` | Override the Postgres sslmode used in the connection URL. Blank = "disable" when postgresql.enabled, otherwise "require". |
| `api.migrations.tolerations` | list | `[]` |  |
| `api.nodeSelector` | object | `{}` |  |
| `api.plane` | string | `"all"` | Which planes the API serves (OPENCTEM_PLANE): all \| tenant \| admin. Only `all` is supported: this chart runs one API Deployment. Serving the tenant plane and the console plane from separate API deployments needs two releases (a follow-up); any other value fails the render. |
| `api.podAnnotations` | object | `{}` |  |
| `api.podDisruptionBudget` | object | `{"enabled":false,"maxUnavailable":"","minAvailable":1}` | Optional PodDisruptionBudget. Set minAvailable OR maxUnavailable. |
| `api.podLabels` | object | `{}` |  |
| `api.podSecurityContext` | object | see `values.yaml` | Pod-level security context (safe non-root defaults; API image runs as uid 1000). |
| `api.readinessProbe.httpGet.path` | string | `"/ready"` |  |
| `api.readinessProbe.httpGet.port` | string | `"http"` |  |
| `api.readinessProbe.timeoutSeconds` | int | `6` |  |
| `api.redis.ca` | object | `{"existingSecret":"","key":"ca.crt"}` | CA that signed the Redis server certificate, when it is not publicly trusted (REDIS_TLS_CA_FILE). A Secret in the release namespace; the chart mounts it read-only and points REDIS_TLS_CA_FILE at it. |
| `api.redis.tlsEnabled` | bool | `false` | REDIS_TLS_ENABLED. Production REQUIRES TLS. The bundled Bitnami Redis does not terminate TLS, so production must point at an external Redis with TLS (redis.enabled=false + redisConfig.*) and set this true. |
| `api.redis.tlsSkipVerify` | bool | `false` | REDIS_TLS_SKIP_VERIFY — must stay false in production. |
| `api.replicaCount` | int | `1` | Replica count. Keep 1 for now. The API runs its schedulers and background controllers in every replica and is not yet safe with more than one: with 2+ replicas scheduled scans fire twice, the audit hash chain forks and report emails are sent twice. The chart refuses more than 1 replica (replicaCount or autoscaling maxReplicas) unless allowMultipleReplicas is true. |
| `api.resources` | object | `{"limits":{"cpu":"1","memory":"1Gi"},"requests":{"cpu":"100m","memory":"256Mi"}}` | CPU requests are REQUIRED for the CPU-target HPA to function. Memory limit is 1Gi (not 512Mi): the Go API does ingest/enrichment and threat-intel loading that spikes memory; 512Mi OOM-kills under load. Tune down only if you have measured a smaller working set. |
| `api.securityContext` | object | see `values.yaml` | Container-level security context. The root filesystem is read-only: the API writes only /tmp (an emptyDir: feed chunks, uploads in flight) and, with api.attachments.storage=local, /app/data (the attachments volume). |
| `api.sensorTransport.dedicatedService.annotations` | object | `{}` | Service annotations (load balancer settings). |
| `api.sensorTransport.dedicatedService.enabled` | bool | `false` | Render the `<api>-sensors` Service. |
| `api.sensorTransport.dedicatedService.loadBalancerSourceRanges` | list | `[]` | Source ranges allowed to reach the load balancer. |
| `api.sensorTransport.dedicatedService.port` | int | `443` | Service port (publicHost names the port sensors dial). |
| `api.sensorTransport.dedicatedService.type` | string | `"LoadBalancer"` | LoadBalancer \| NodePort \| ClusterIP |
| `api.sensorTransport.mode` | string | `"auto"` | SENSOR_TRANSPORT_V3: `auto` serves v3 and picks the bindings itself. `off` serves no v3 at all (every sensor back to v2 at its next call): the emergency switch. |
| `api.sensorTransport.mtls.ca.existingSecret` | string | `""` | Secret (tls.crt, tls.key) with your sensor CA. Empty: the chart makes one and keeps it across upgrades and uninstall. |
| `api.sensorTransport.mtls.certTTL` | string | `"168h"` | Client certificate lifetime (1h..720h). |
| `api.sensorTransport.mtls.port` | int | `9443` | The API's mTLS listener port (container and Service). 9443 keeps 8443 free for the console's own port (admin.site.port); sensors still dial 443. |
| `api.sensorTransport.mtls.trustedProxies` | list | `[]` | SENSOR_MTLS_TRUSTED_PROXIES: CIDRs whose PROXY protocol v2 header the mTLS listener believes. Empty: gateway.trustedProxies when the bundled Caddy routes sensors (gateway.caddy.sensorGateway alpn or passthrough), else none (the TCP peer is the sensor's address). |
| `api.sensorTransport.publicHost` | string | `""` | SENSOR_PUBLIC_HOST: host:port sensors dial for gRPC. Empty: the host and port of the public URL (gateway.publicUrl, else APP_URL), reached through the gateway's ALPN routing. Set it for a dedicated sensor host name (gateway.caddy.sensorGateway=passthrough, an ingress-nginx ssl-passthrough Ingress) or the dedicatedService address. Advertised to sensors only while the self-probe passes either way. |
| `api.service.annotations` | object | `{}` |  |
| `api.service.nodePort` | string | `nil` |  |
| `api.service.port` | int | `80` |  |
| `api.service.type` | string | `"ClusterIP"` |  |
| `api.serviceAccount.annotations` | object | `{}` |  |
| `api.serviceAccount.automount` | bool | `false` | Mount the service account token. The API never calls the Kubernetes API, so it is off: a token in the pod is a credential nobody uses. |
| `api.serviceAccount.create` | bool | `true` |  |
| `api.serviceAccount.name` | string | `""` |  |
| `api.signer.enabled` | bool | `true` | Run the signer sidecar and set SIGNER_SOCKET on the API. false is refused while api.appEnv=production. The sidecar keeps one ledger and one signing log, so the API pod runs as a single replica (rendering fails otherwise) and its Deployment uses the Recreate strategy. |
| `api.signer.extraEnv` | list | `[]` | Extra signer environment, for example SIGNER_TENANT_RATE or SIGNER_LEDGER_MIN_APPROVALS. |
| `api.signer.key.existingSecret` | string | `""` | Name of an existing Secret that holds the signing key (PEM PKCS#8 Ed25519, from `openctem-signer keygen`). Preferred in production: the key then exists outside the cluster's volumes. Never put the key in values. |
| `api.signer.key.generate` | bool | `false` | Create the key on first start into api.signer.key.persistence (the signer never replaces an existing key) and log its id. In dev/eval (api.appEnv other than production) this is what happens without existingSecret; production must choose one of the two. |
| `api.signer.key.persistence.existingClaim` | string | `""` | Use an existing claim for the generated key. |
| `api.signer.key.persistence.size` | string | `"16Mi"` |  |
| `api.signer.key.persistence.storageClass` | string | `""` |  |
| `api.signer.key.secretKey` | string | `"signer.pem"` | Key inside that Secret. |
| `api.signer.keyInstaller` | object | `{"image":{"pullPolicy":"IfNotPresent","repository":"busybox","tag":"1.37.0"}}` | Copies the key from its Secret into a memory-backed volume with mode 0400, which the signer demands and a Secret volume cannot give (the pod's fsGroup widens its mode). Used only with key.existingSecret. Runs as the signer's user with every capability dropped; the Secret is mounted into it alone. |
| `api.signer.keyset.existingSecret` | string | `""` | Secret that holds a key set signed by an offline root key (SIGNER_KEYSET_FILE, public, optional). Sensors then pin the root, and signer keys rotate without pairing sensors again. |
| `api.signer.keyset.key` | string | `"keyset.json"` |  |
| `api.signer.ledger.mode` | string | `"audit"` | SIGNER_LEDGER: audit signs every job and records each one outside the scope ledger (an upgraded install starts with an empty ledger); enforce refuses a job outside the ledger. Run the ledger bootstrap (see the README, "Job signer"), then set enforce. Empty: the mode recorded in the ledger (enforce on a signer that never signed, audit on one that was upgraded to the ledger). |
| `api.signer.persistence.state.existingClaim` | string | `""` | Volume for the signer's sequence counter, signing log and scope ledger. Keep and back it up: losing it resets the ledger. |
| `api.signer.persistence.state.size` | string | `"1Gi"` |  |
| `api.signer.persistence.state.storageClass` | string | `""` |  |
| `api.signer.resources.limits.memory` | string | `"256Mi"` |  |
| `api.signer.resources.requests.cpu` | string | `"25m"` |  |
| `api.signer.resources.requests.memory` | string | `"64Mi"` |  |
| `api.signer.runAsGroup` | string | `""` | Group of the signer; empty: the API pod's group. |
| `api.signer.runAsUser` | int | `1001` | The signer's user. Must differ from the API's user; its group is the API's (api.podSecurityContext.runAsGroup, else 1000) so the API can open the socket (mode 0660). The image sets up the directories for 1001. |
| `api.signupMode` | string | `"disabled"` | The API's sign-up ceiling (SIGNUP_MODE); no API or admin console change can exceed it. disabled — no public sign-up: accounts come from the platform administrator, invitations or an organization's SSO, and only the platform administrator creates organizations (admin console, or api.bootstrapAdmin.org). The default, and the right setting for self-hosted and on-prem installs. domain — sign-up only for addresses on an organization's verified domain; those people join that organization (internal portals). open — anyone may sign up and create an organization (hosted service). The API refuses to start without the platform e-mail and, in production, the Turnstile keys (CAPTCHA_TURNSTILE_SITE_KEY in api.extraEnv, CAPTCHA_TURNSTILE_SECRET from a Secret in api.extraEnvFrom). A SIGNUP_MODE entry in api.extraEnv takes precedence. |
| `api.startupProbe` | object | `{"failureThreshold":30,"httpGet":{"path":"/health","port":"http"},"periodSeconds":5}` | startupProbe is ENABLED by default: first boot can be slow (app init + threat-intel load) and without it a slow start trips livenessProbe and the kubelet kills the pod in a crash loop. failureThreshold*periodSeconds = 30*5 = up to 150s of grace before liveness takes over. Set to {} to disable. |
| `api.tolerations` | list | `[]` |  |
| `api.topologySpreadConstraints` | list | `[]` | topologySpreadConstraints (values-driven, templated). Keeps the >= 2 replicas off a single node/zone. Empty by default; values-production.yaml ships a soft (ScheduleAnyway) hostname spread. Supports `tpl` for dynamic label values. |
| `api.volumeMounts` | list | `[]` |  |
| `api.volumes` | list | `[]` |  |
| `backup.activeDeadlineSeconds` | int | `7200` | Hard stop for one run. |
| `backup.database.existingSecret` | string | `""` | Optional Secret with a dedicated read-only role (member of pg_read_all_data) for the dump. Empty: the migration role, or the API's role when no split is configured. The API's DML-only role works when it can read every table and sequence. |
| `backup.database.passwordKey` | string | `"DB_PASSWORD"` |  |
| `backup.database.userKey` | string | `"DB_USER"` |  |
| `backup.dump.image.pullPolicy` | string | `"IfNotPresent"` |  |
| `backup.dump.image.repository` | string | `"docker.io/library/postgres"` | Needs pg_dump of the database's major version or newer. |
| `backup.dump.image.tag` | string | `"17-alpine@sha256:d3244e8ce3f165ee3c93d9c4a4b1d0fe48b3a89e2287b717fdcbbde92d405065"` |  |
| `backup.enabled` | bool | `false` | Create the backup CronJob. Requires `rclone.existingSecret`. |
| `backup.nodeSelector` | object | `{}` |  |
| `backup.path` | string | `"openctem"` | Folder inside the storage remote. |
| `backup.podSecurityContext` | object | see `values.yaml` | Pod security context. fsGroup lets the non-root user read the mounted Secret. |
| `backup.rclone.existingSecret` | string | `""` | Secret in the release namespace with the key `rclone.conf`: the storage remote (s3 or sftp) and, layered over it, a `crypt` remote that encrypts file contents and names on the way out (the password stays in the Secret, keep a copy outside the cluster: without it the backups are unreadable). An sftp host key list and key file go in the same Secret and are referenced as /config/rclone/<key>. |
| `backup.rclone.image.pullPolicy` | string | `"IfNotPresent"` |  |
| `backup.rclone.image.repository` | string | `"docker.io/rclone/rclone"` |  |
| `backup.rclone.image.tag` | string | `"1.75.2@sha256:2687085f718d3c628f7fdfb77c52a1d344332aed543110bb88088f2c70d43eb5"` | Pinned by tag and digest (rclone publishes no image signature). |
| `backup.rclone.remote` | string | `"openctem-crypt"` | Name of the crypt remote in rclone.conf; backups are written through it. |
| `backup.resources` | object | `{"limits":{"memory":"1Gi"},"requests":{"cpu":"100m","memory":"128Mi"}}` | Resources of both containers. |
| `backup.retentionDays` | int | `0` | Delete backups older than this many days after each upload. 0 (default) deletes nothing: the credential then needs no delete right and the bucket's lifecycle rule prunes (recommended). A value above 0 needs a credential that can delete, so a compromised cluster could also wipe the history. |
| `backup.schedule` | string | `"17 2 * * *"` | Cron schedule (UTC unless the cluster's CronJob timezone says otherwise). |
| `backup.scratchSizeLimit` | string | `"10Gi"` | Size limit of the scratch volume that holds the dump before upload; at least the compressed size of the database. |
| `backup.securityContext.allowPrivilegeEscalation` | bool | `false` |  |
| `backup.securityContext.capabilities.drop[0]` | string | `"ALL"` |  |
| `backup.securityContext.readOnlyRootFilesystem` | bool | `true` |  |
| `backup.tolerations` | list | `[]` |  |
| `console` | object | see `values.yaml` | --------------------------------------------------------------------------- |
| `console.cacheSizeLimit` | string | `"128Mi"` | Size limit of the /app/console/.next/cache emptyDir. |
| `console.enabled` | bool | `true` | Deploy the console. false: no console in the cluster (the console API stays reachable for the bootstrap CLI only). |
| `console.extraEnv` | list | `[]` | Extra environment variables (list of name/value or valueFrom). |
| `console.image.digest` | string | `""` | Pin by digest (sha256:<64 hex>): rendered as repository:tag@digest, the digest is what the runtime pulls (the tag stays for people). Empty: pull by tag. |
| `console.image.repository` | string | `"ghcr.io/openctemio/openctem-console"` | Console image (console/ in openctemio/openctem). Needs an appVersion that publishes it: the release after openctem PR 2443. |
| `console.image.tag` | string | `""` | Defaults to the chart's appVersion. |
| `console.ingress` | object | see `values.yaml` | Console behind your own Ingress / HTTPRoute (gateway.mode=ingress, httpRoute or none), on admin.site.host (needs admin.site.mode=host). The client-network gate is then your ingress controller's source range list (allowedSourceRanges, required), and the console passes the client address the controller saw to the API, which also checks admin.allowedCidrs on it. For that the controller must see the real client address (for example externalTrafficPolicy: Local or the PROXY protocol on the load balancer) and overwrite X-Forwarded-For, gateway.trustedProxies must cover the console pods, and networkPolicy must be enabled with the ingress controller selector (rendering fails otherwise): the console believes the address its caller sends. Not for gateway.mode=caddy (the bundled gateway serves the console site). |
| `console.ingress.allowedSourceRanges` | list | `[]` | Client networks that may reach the console (CIDRs). Required with console.ingress.enabled; rendered into sourceRangeAnnotation for an Ingress. For an HTTPRoute the chart cannot render a gate: enforce the same ranges in your Gateway's policy. |
| `console.ingress.parentRefs` | list | `[]` | HTTPRoute parentRefs when gateway.mode=httpRoute. |
| `console.ingress.sourceRangeAnnotation` | string | `"nginx.ingress.kubernetes.io/whitelist-source-range"` | Annotation key that carries allowedSourceRanges on the Ingress (default: ingress-nginx; set your controller's key). |
| `console.ingress.tls.secretName` | string | `""` | Defaults to <console fullname>-tls. |
| `console.podSecurityContext` | object | see `values.yaml` | Pod-level security context (the console image runs as uid 1001). |
| `console.securityContext` | object | see `values.yaml` | Container-level security context. The root filesystem is read-only: Next.js writes only /tmp and /app/console/.next/cache, both emptyDirs. |
| `console.service.port` | int | `3000` | ClusterIP only; the gateway or console.ingress publishes it. |
| `database.auth.createSecret` | bool | `true` | Create credentials secret from values below when existingSecret is not set. |
| `database.auth.existingSecret` | string | `""` | Existing secret containing DB_USER and DB_PASSWORD keys. |
| `database.auth.password` | string | `""` |  |
| `database.auth.passwordKey` | string | `"DB_PASSWORD"` |  |
| `database.auth.userKey` | string | `"DB_USER"` |  |
| `database.auth.username` | string | `""` |  |
| `database.console` | object | see `values.yaml` | The platform console's own role (openctem server/docs/deployment/database-roles.md, "The console role"): when set, the API writes administrators, console sessions and the platform identity provider through a second small pool as this role (DB_ADMIN_USER), and bootstrap-admin connects as it. Run least-privilege-roles.sql with `-v admin_user=... -v admin_password=...` first: it creates the role and takes write on those tables away from the API's role. Needs `migrator`. Empty = the API's role writes them (as before). External databases only. |
| `database.console.existingSecret` | string | `""` | Existing secret holding the console role's user and password keys. Empty = the database.auth secret (created with these keys when createSecret). |
| `database.host` | string | `""` | Settings in this section are used only when postgresql.enabled=false. |
| `database.maxOpenConns` | string | `""` | DB_MAX_OPEN_CONNS (bundled or external database): the API's pool size. Empty: the API default (25). The size presets set it; keep it below the server's max_connections. A DB_MAX_OPEN_CONNS entry in api.extraEnv takes precedence. |
| `database.migrator` | object | see `values.yaml` | Least-privilege split (openctem server/docs/deployment/database-roles.md): the API cannot change the schema. When `username` (or an existing secret) is set, the migration Jobs connect as this schema owner (openctem_migrator) and only the API keeps `database.auth` above, which should then be the DML-only role (openctem_app). Run the openctem server/deploy/postgres/least-privilege-roles.sql once as the Postgres superuser before the first install. Empty = migrations use database.auth (the old single-role layout). External databases only. |
| `database.migrator.existingSecret` | string | `""` | Existing secret holding the migrator user and password keys. Empty = the database.auth secret (created with these keys when createSecret). |
| `database.name` | string | `"openctem"` |  |
| `database.port` | int | `5432` |  |
| `database.tls.ca` | object | `{"existingSecret":"","key":"ca.crt"}` | CA that signed the PostgreSQL server certificate, for api.migrations.sslMode verify-ca / verify-full with a private CA. A Secret in the release namespace; mounted read-only into the API, the migration and bootstrap Jobs, with PGSSLROOTCERT pointing at it. |
| `extraManifests` | list | `[]` |  |
| `feedRelay.newInstallRelay` | bool | `false` | Pass -feed-relay on the instance-enrollment Job. Also needs sensor.feedRelay.enabled=true (a sensor that never relays cannot be the relay). false: new installs stay direct, like existing ones. Off by default until the chart's appVersion ships `-feed-relay` (older images fail the enrollment Job on the unknown flag); the chart turns it on with that appVersion bump. |
| `fullnameOverride` | string | `""` |  |
| `gateway.caddy` | object | see `values.yaml` | ------------------------------------------------------------------------- |
| `gateway.caddy.frontProxies` | list | `[]` | CIDRs of proxies IN FRONT of Caddy whose X-Forwarded-For Caddy believes (tls.mode=http behind an L7 proxy). Empty: none. |
| `gateway.caddy.image.digest` | string | `""` | Pin by digest (sha256:<64 hex>): rendered as repository:tag@digest, the digest is what the runtime pulls (the tag stays for people). Empty: pull by tag. |
| `gateway.caddy.image.layer4` | bool | `true` | The image carries the layer4 module. Needed by sensorGateway alpn and passthrough, and makes alpn the default (sensor gRPC and the web share port 443). |
| `gateway.caddy.image.repository` | string | `"ghcr.io/openctemio/openctem-gateway"` | The OpenCTEM gateway image (Caddy plus the caddy-l4 module, built from openctemio/openctem server/deploy/gateway/Dockerfile and published with every release). The stock caddy image works too, with layer4=false (sensors then use the HTTPS binding). |
| `gateway.caddy.image.tag` | string | `""` | Empty: the chart appVersion. |
| `gateway.caddy.maxBodySize` | string | `"256MB"` | Largest request body (the API enforces the real per-route limits). |
| `gateway.caddy.persistence.enabled` | bool | `true` | PersistentVolumeClaim for /data (certificates, ACME account, the internal CA). Keep it: losing it re-issues the internal CA and every sensor and browser must trust the new root. false = emptyDir. |
| `gateway.caddy.podSecurityContext` | object | see `values.yaml` | Caddy runs as a non-root user and binds 443/80. The pod sets the namespaced sysctl net.ipv4.ip_unprivileged_port_start=0 (a "safe" sysctl, allowed by every Pod Security Standard), so the OpenCTEM image, whose binary has no file capability, can bind them on any runtime. The stock caddy image's binary carries the file capability cap_net_bind_service, so the container keeps NET_BIND_SERVICE in its bounding set: with every capability dropped the kernel refuses to execute it. Dropping ALL and adding back only NET_BIND_SERVICE is allowed by the "restricted" Pod Security Standard. |
| `gateway.caddy.sensorGateway` | string | `""` | OPENCTEM_SENSOR_GATEWAY: how this gateway carries the sensor gRPC binding on its port 443. Empty: `alpn` when image.layer4 is true, else `off`. `alpn`: a TLS connection that offers the sensor ALPN id (openctem-sensor/3) passes through untouched to the API's mTLS listener; works with one host name or an IP address. `passthrough`: alpn, plus a dedicated sensor host name (the host of api.sensorTransport.publicHost) routed by SNI, for sensors that do not offer the id. `off`: sensors use the HTTPS binding. alpn and passthrough need image.layer4 and a TLS mode other than http. |
| `gateway.caddy.service.externalTrafficPolicy` | string | `"Local"` | Local keeps the client's source address (audit log, IP allowlists) for LoadBalancer/NodePort; Cluster SNATs it to a node address. |
| `gateway.caddy.service.http` | object | `{"enabled":false,"nodePort":null,"port":80}` | Also expose port 80 (acme: HTTP-01 + HTTP->HTTPS redirect). In tls.mode=http port 80 is the only port and is always exposed. |
| `gateway.caddy.service.type` | string | `"LoadBalancer"` | LoadBalancer \| NodePort \| ClusterIP |
| `gateway.caddy.tls.allowPlainHttp` | bool | `false` | Must be true to use tls.mode=http (no encryption between the client and this gateway unless a TLS proxy sits in front). |
| `gateway.caddy.tls.files.secretName` | string | `""` | kubernetes.io/tls Secret with tls.crt (full chain) and tls.key. |
| `gateway.caddy.tls.mode` | string | `"internal"` | internal \| acme \| files \| http internal: certificates from Caddy's own CA (LAN / IP installs). Give sensors and browsers the root (see NOTES after install). acme: Let's Encrypt (or acme.ca) for a public DNS name; needs 443 reachable from the Internet (TLS-ALPN-01), or enable service.http for HTTP-01 and the HTTP->HTTPS redirect. files: your certificate: a kubernetes.io/tls Secret (files.secretName). http: plain HTTP on port 80, ONLY behind a proxy that terminates TLS; refused unless allowPlainHttp=true. |
| `gateway.host` | string | `""` | Public hostname (DNS name, or an IP address in caddy internal/files mode). Required for every mode except caddy with tls.mode=http. |
| `gateway.httpRoute` | object | see `values.yaml` | ------------------------------------------------------------------------- |
| `gateway.httpRoute.apiKeyHeaderRouting` | bool | `true` | Route /api/* with `Authorization: Bearer oct_*` or `X-API-Key` to the API. |
| `gateway.ingress` | object | see `values.yaml` | ------------------------------------------------------------------------- |
| `gateway.ingress.annotations` | object | `{}` | Controller-specific annotations. WebSockets and large uploads usually need tuning, e.g. for ingress-nginx: nginx.ingress.kubernetes.io/proxy-body-size: "256m" nginx.ingress.kubernetes.io/proxy-read-timeout: "3600" nginx.ingress.kubernetes.io/proxy-send-timeout: "3600" |
| `gateway.ingress.tls.clusterIssuer` | string | `""` | Convenience: adds cert-manager.io/cluster-issuer (or .../issuer). |
| `gateway.ingress.tls.enabled` | bool | `true` | Terminate TLS at the ingress for `host`. |
| `gateway.ingress.tls.secretName` | string | `""` | kubernetes.io/tls Secret. Default: <fullname>-gateway-tls (which cert-manager creates when an issuer below is set). |
| `gateway.mode` | string | `"none"` | none (default; nothing changes) \| ingress \| httpRoute \| caddy |
| `gateway.publicUrl` | string | `""` | Public origin, used for APP_URL, CORS_ALLOWED_ORIGINS and SMTP_BASE_URL. Default: https://<host>. Set it when clients use a non-443 port (e.g. https://ctem.example.com:8443) or in caddy http mode. |
| `gateway.trustedProxies` | list | `[]` | REQUIRED when mode != none: CIDRs/IPs the API trusts to report the client address (SERVER_TRUSTED_PROXIES). These are the hops that connect to the API: the gateway pods (or the ingress controller / Gateway pods) and the UI pods. Pod IPs change, so give the cluster's POD CIDR, e.g. kubeadm+flannel 10.244.0.0/16, k3s 10.42.0.0/16, GKE/EKS: the VPC/pod range. kubectl cluster-info dump \| grep -m1 -- --cluster-cidr Anything outside this list is recorded as its own TCP peer, so nothing can choose the IP written to the audit log or matched by IP allowlists. |
| `global.imageRegistry` | string | `""` | Private registry or mirror for the OpenCTEM images. When set, it replaces the ghcr.io/openctemio prefix of every OpenCTEM image (api, migrations, ui, console, gateway, sensor); the repository basenames stay (openctem-server, migrations, openctem-web, openctem-console, openctem-gateway, sensor). Example: registry.example.com/openctem. It does NOT touch third-party images (postgresql and redis subcharts, busybox, rclone, postgres): override their repository keys yourself, see "Private registry / air-gapped" in the README. The mirror must hold the images AND their cosign signatures (OCI referrers). |
| `global.security.allowInsecureImages` | bool | `true` | The bundled Bitnami subcharts (evaluation only) refuse images outside docker.io/bitnami unless this is true; postgresql.image and redis.image pin bitnamilegacy releases. |
| `imagePullSecrets` | list | `[]` |  |
| `monitoring.enabled` | bool | `false` | Turn on the API's /metrics (bearer token METRICS_TOKEN). Off: /metrics answers 404. The gateway never routes /metrics, whatever this says. |
| `monitoring.existingSecret` | string | `""` | Secret holding the metrics token under `metricsTokenKey`. Empty: the chart creates one with a random token, kept across upgrades. |
| `monitoring.metricsTokenKey` | string | `"metrics-token"` |  |
| `monitoring.prometheusNamespaceSelector` | object | `{}` | With networkPolicy.enabled: where Prometheus runs, allowed to reach the API port. Both empty: any namespace (set them in production). |
| `monitoring.prometheusPodSelector` | object | `{}` |  |
| `monitoring.prometheusRule.enabled` | bool | `false` | Create a PrometheusRule with the OpenCTEM alert rules (files/monitoring/openctem-rules.yml, synced from the monorepo). |
| `monitoring.prometheusRule.groups` | list | `["openctem-api","openctem-work","openctem-security"]` | Rule groups to include. The other groups of the file need the compose stack's exporters (blackbox, node, cAdvisor, Postgres, Redis); on Kubernetes the cluster's own monitoring usually covers those. |
| `monitoring.prometheusRule.labels` | object | `{}` |  |
| `monitoring.serviceMonitor.enabled` | bool | `false` | Create a ServiceMonitor (monitoring.coreos.com/v1) that scrapes the API with the token. Needs monitoring.enabled. |
| `monitoring.serviceMonitor.interval` | string | `"30s"` |  |
| `monitoring.serviceMonitor.labels` | object | `{}` | Extra labels, e.g. the `release` label your Prometheus selects on. |
| `monitoring.serviceMonitor.scrapeTimeout` | string | `"10s"` |  |
| `nameOverride` | string | `""` |  |
| `networkPolicy.api` | object | `{"egress":{"allowAll":true,"extra":[]}}` | Egress policy for the API. The API reaches out to threat-intel / CVE / Certificate-Transparency feeds over HTTPS and needs DNS. Kept permissive by default (all egress) so those feeds are not silently broken; tighten `api.egress` to explicit CIDRs/ports if your environment allows it. |
| `networkPolicy.api.egress.allowAll` | bool | `true` | Allow all egress from the API (recommended unless you can enumerate every threat-intel endpoint). When false, only the explicit rules below (DNS + the datastore rules) are permitted. |
| `networkPolicy.api.egress.extra` | list | `[]` | Extra egress rules (NetworkPolicyEgressRule objects) appended when allowAll=false. Use to pin threat-intel egress to known CIDRs. |
| `networkPolicy.enabled` | bool | `false` | Master switch for all NetworkPolicy resources in this chart. |
| `networkPolicy.ingressControllerNamespaceSelector` | object | `{}` | Label selector identifying the namespace(s) your ingress controller runs in, used to allow inbound traffic to the UI. Empty {} allows from ALL namespaces (podSelector only). Example: { kubernetes.io/metadata.name: ingress-nginx } |
| `networkPolicy.ingressControllerPodSelector` | object | `{}` | Pod selector for the ingress controller within the namespace above. |
| `postgresql.auth.database` | string | `"openctem"` |  |
| `postgresql.auth.password` | string | `""` |  |
| `postgresql.auth.username` | string | `"openctem"` |  |
| `postgresql.enabled` | bool | `true` | Deploy bundled Bitnami PostgreSQL subchart. DEV/EVAL ONLY — see note above. |
| `postgresql.image` | object | `{"repository":"bitnamilegacy/postgresql","tag":"17.6.0-debian-12-r4"}` | Pinned: the subchart's own default is the floating `latest` tag, which moved to PostgreSQL 18. OpenCTEM is tested on PostgreSQL 17 (the version the Compose stack runs). bitnamilegacy images get no more updates: one more reason to keep the bundled database to evaluation. |
| `postgresql.primary.resourcesPreset` | string | `"medium"` | Size of the bundled database: `nano`, `micro`, `small` (512Mi requested, 768Mi at most), `medium` (1Gi requested, 1536Mi at most), `large`, ... or `none`. An install can reach the limit of `small`. The subchart's own default, `nano`, stops at 192Mi, and PostgreSQL was killed for it during an install. For your own numbers set `postgresql.primary.resources`; it wins over this. |
| `redis.architecture` | string | `"standalone"` |  |
| `redis.auth.enabled` | bool | `true` |  |
| `redis.auth.existingSecret` | string | `""` |  |
| `redis.auth.existingSecretPasswordKey` | string | `"redis-password"` |  |
| `redis.auth.password` | string | `""` |  |
| `redis.enabled` | bool | `true` | Deploy bundled Bitnami Redis subchart. DEV/EVAL ONLY — see note above. |
| `redis.image` | object | `{"repository":"bitnamilegacy/redis","tag":"8.2.1-debian-12-r0"}` | Pinned for reproducible installs (the subchart's default is `latest`). |
| `redisConfig.auth.createSecret` | bool | `true` | Create password secret from values below when existingSecret is not set. |
| `redisConfig.auth.existingSecret` | string | `""` | Existing secret containing REDIS_PASSWORD key. |
| `redisConfig.auth.password` | string | `""` |  |
| `redisConfig.auth.passwordKey` | string | `"REDIS_PASSWORD"` |  |
| `redisConfig.db` | int | `0` |  |
| `redisConfig.host` | string | `""` | Settings in this section are used only when redis.enabled=false. |
| `redisConfig.port` | int | `6379` |  |
| `sensor.affinity` | object | `{}` |  |
| `sensor.allowInsecureHTTP` | bool | `false` | SENSOR_ALLOW_INSECURE_HTTP=1. The sensor refuses plain http to a host that is not loopback, and the default apiUrl is the in-cluster API service over http, so the render fails until you either set an https apiUrl (preferred) or set this to true, which accepts that the sensor's requests (signed, but the API key of an API-key sensor and the jobs are not encrypted) cross the cluster network in clear text. Development and evaluation only. |
| `sensor.allowPrivateTargets` | string | `""` | SENSOR_ALLOW_PRIVATE_TARGETS. Empty (default): RFC1918 / IPv6 ULA targets are refused — co-located sensors are for external-reachable work; internal scanning belongs on a remote sensor. "1": allow private targets. Loopback, link-local/IMDS and CGNAT stay blocked either way. The sensor only recognises "1", so any other value fails the render. (Reaching the in-cluster API needs no setting: since sdk-go v0.7.2 the sensor's API client allows the platform's private address.) |
| `sensor.apiKey` | string | `""` | The sensor's API key (SENSOR_API_KEY), for organizations that allow API-key sensors. Empty, with no existingSecret (the default): the sensor pairs. It makes its own key in the state volume and logs a code; an administrator enters the code under Sensors > Add sensor, compares the fingerprint and approves it. For production put a key in existingSecret, not here. |
| `sensor.apiUrl` | string | `""` | Override the API base URL (SENSOR_API_URL). Defaults to the in-cluster API service. It must reach the API directly: the sensor refuses redirects. |
| `sensor.caFingerprint` | string | `""` | SENSOR_CA_FINGERPRINT, from the platform's pairing instructions (a public value): the SHA-256 of the platform CA the sensor must see in the TLS chain. Needs an https apiUrl with a host name. Empty: not pinned. |
| `sensor.content.emptyDirSizeLimit` | string | `""` | emptyDir size limit when persistence is off (empty: none). |
| `sensor.content.persistence.enabled` | bool | `true` | Back the content cache with a PersistentVolumeClaim (needs replicaCount 1; switches the Deployment to Recreate). Off: an emptyDir (emptyDirSizeLimit). |
| `sensor.data` | object | see `values.yaml` | The data volume (sensor.storageLayout data) at /var/lib/openctem. It holds the sensor's private key or renewed API key: back it up like a credential (the content/ cache can be left out). Pairing needs it persistent. With an API key and persistence off it is an emptyDir and key auto-renewal stays off. |
| `sensor.data.emptyDirSizeLimit` | string | `""` | emptyDir size limit when persistence is off (empty: none). |
| `sensor.data.persistence.enabled` | bool | `true` | Back the data with a PersistentVolumeClaim (<release>-openctem-sensor-data; needs replicaCount 1, switches the Deployment to Recreate, gives the pod fsGroup sensor.outbox.persistence.fsGroup unless podSecurityContext sets one). |
| `sensor.data.persistence.existingClaim` | string | `""` | Use this pre-created claim instead of creating one. |
| `sensor.data.persistence.size` | string | `"8Gi"` | The state is tiny; the outbox is capped by sensor.outbox.maxBytes and the content cache takes most of it (the trivy DB ~1.5 GB per version). |
| `sensor.data.persistence.storageClass` | string | `""` | Empty: the cluster's default StorageClass. |
| `sensor.enabled` | bool | `false` | Enable the bundled co-located sensor. Disabled by default (opt-in). |
| `sensor.enrollment` | string | `"pairing"` | How a sensor without an API key gets its identity. "pairing" (the default): an organization sensor, approved by an organization administrator under Sensors > Add sensor. "instance": a shared sensor of the instance (api RFC-100). The chart generates a single-use enrollment token into a Secret, a post-install/post-upgrade Job registers it with `bootstrap-admin sensor-token` (valid one hour), and the sensor enrolls with it (a read-only file, SENSOR_INSTANCE_ENROLLMENT_TOKEN_FILE) on first start, without anyone approving it. It runs in shared mode (SENSOR_SHARED_MODE=1), so the render fails without sandbox.network=required, the sensor's seccomp profile and localPolicy.enabled=true. A shared sensor takes no organization's jobs until a super administrator turns shared sensors on (Console > System > Platform scanning). A sensor that is already paired keeps its identity (no forced migration); see the README. "token": an organization sensor enrolled with an organization enrollment token an administrator created under Sensors > Enrollment tokens (shown once; put it in a Secret and name it in sensor.enrollmentToken.existingSecret). The sensor joins that organization with the token's zones, grant profile and labels, at trust level New, without a per-sensor approval unless the token asks for one. Needs a sensor image that reads SENSOR_ENROLLMENT_TOKEN_FILE. |
| `sensor.enrollmentToken.existingSecret` | string | `""` | Pre-created Secret holding the organization enrollment token (sensor.enrollment=token, required then). The chart never renders the token; it is mounted read-only as a file (SENSOR_ENROLLMENT_TOKEN_FILE), never put in the environment. |
| `sensor.enrollmentToken.existingSecretKey` | string | `""` | Key within the secret. Empty: "token". |
| `sensor.existingSecret` | string | `""` | Name of a pre-created Secret holding the API key. Takes precedence over apiKey; nothing secret is then rendered by Helm. |
| `sensor.existingSecretKey` | string | `""` | Key within the secret. Empty: "api-key". |
| `sensor.extraEnv` | list | `[]` |  |
| `sensor.extraVolumeMounts` | list | `[]` |  |
| `sensor.extraVolumes` | list | `[]` | Extra volumes and mounts for the sensor container (for example a host directory holding the kill switch file). |
| `sensor.feedRelay.enabled` | bool | `true` | Let this sensor relay the platform's signed feed files (RFC-142): the API makes no outbound feed requests; a shared sensor with a pinned job-signing key downloads the files from allowlisted https origins (GET only) and uploads them to the API. true (default) leaves SENSOR_FEED_RELAY unset (the sensor default, on when it can). false renders SENSOR_FEED_RELAY=0: this sensor never relays (host policy, narrow only). The platform does not fall back to direct by itself: with false, turn feed delivery to direct in the console, or a relay install gets no feed updates. |
| `sensor.feedRelay.origins` | list | `[]` | Extra https origins (a mirror) on top of the official feed origins (SENSOR_FEED_RELAY_ORIGINS). The full https download prefix, matched exactly: for a vulnerability feed mirror, the mirror's VULNFEED_BASE_URL plus /latest/download, for example https://mirror.example.com/vulnfeed-bundles/releases/latest/download. The chart renders the job signer's allowlist (SIGNER_FEED_ORIGINS) as the official origins plus these; do not set that variable in api.signer.extraEnv as well. The sensor NetworkPolicy already allows HTTPS to the public internet; a mirror on a private address needs a rule in sensor.networkPolicy.egress.extra. |
| `sensor.image.digest` | string | `""` | Pin by digest (sha256:<64 hex>): rendered as repository:tag@digest, the digest is what the runtime pulls (the tag stays for people). Empty: pull by tag. |
| `sensor.image.pullPolicy` | string | `"IfNotPresent"` |  |
| `sensor.image.repository` | string | `"ghcr.io/openctemio/sensor"` |  |
| `sensor.image.tag` | string | `"v0.46.0"` | Sensor image tag. The sensor is versioned separately from the platform, so this does NOT follow the chart appVersion. The plain tag is the default image (the same as <version>-default): nuclei with a pinned nuclei-templates release baked in, and the recon tools subfinder, dnsx, naabu, httpx and katana. Single-tool variants are <version>-<variant>: -nuclei, -betterleaks, -semgrep, -trivy (uid 1001: see podSecurityContext). Pin a version for reproducible installs. |
| `sensor.instanceEnrollment.existingSecret` | string | `""` | Pre-created Secret holding the token (octe_ and 49 letters or digits) instead of the generated one, for GitOps. |
| `sensor.instanceEnrollment.existingSecretKey` | string | `""` | Key within the secret. Empty: "token". |
| `sensor.jobSigning.exporter.image` | string | see `values.yaml` | Image of the exporter: it needs sh and curl. |
| `sensor.jobSigning.exporter.resources.limits.cpu` | string | `"50m"` |  |
| `sensor.jobSigning.exporter.resources.limits.memory` | string | `"32Mi"` |  |
| `sensor.jobSigning.exporter.resources.requests.cpu` | string | `"5m"` |  |
| `sensor.jobSigning.exporter.resources.requests.memory` | string | `"16Mi"` |  |
| `sensor.jobSigning.fromSigner` | bool | `true` | With neither root nor keys and the chart's job signer enabled: pin that signer's own public key. The signer writes it to a volume only it writes (SIGNER_PUBLISH_DIR), a small exporter container in the API pod (it alone holds a Kubernetes token, allowed only get/patch of the one ConfigMap <api>-signer-pub) copies it into that ConfigMap, and the sensor mounts it read-only. The API container never sees the token or the volume. The sensor pod waits until the key is there. false: no pin (the sensor trusts the keys the API serves at pairing). |
| `sensor.jobSigning.keys` | list | `[]` | Signer public keys to pin (SHA256:<64 hex> key ids or base64 Ed25519 keys), as an alternative to root (no key rotation without a values change). |
| `sensor.jobSigning.root` | string | `""` | The installation's offline job-signing root (`openctem-signer root keygen`): its key id (SHA256:<64 hex>) or base64 Ed25519 public key. The sensor then accepts the signer keys of the key set this root signed (api.signer.keyset.existingSecret must serve it). REQUIRED with api.appEnv=production when the sensor is enabled. |
| `sensor.keyAutoRenew` | string | `""` | Renew the sensor API key before it expires and when the platform asks (SENSOR_KEY_AUTORENEW). The renewed key is kept in the state volume (/var/lib/openctem/state/sensor-credentials.json), not the Secret: the renewal retires the key in the Secret. Empty (default): on exactly when state.persistence.enabled (a renewed key on an emptyDir is lost with the pod, which then starts with the retired key). true / false force it. |
| `sensor.localPolicy` | object | see `values.yaml` | The sensor-local policy (api RFC-040 §5.7): a read-only file the network owner writes, mounted at /etc/openctem/sensor-policy.yaml. The sensor refuses every job outside it (targets, ports, tools, job types, custom templates, interactsh, rate, kill switch) whatever the platform sends; a policy it cannot load stops it. Off by default so an upgrade keeps today's behavior (the sensor then reports local_policy "absent"); new installs should turn it on and replace the example ranges. Keys: docs/LOCAL_POLICY.md in openctemio/sensor. Needs sensor >= the release that ships the local policy (older images ignore the file). |
| `sensor.localPolicy.existingConfigMap` | string | `""` | A pre-created ConfigMap holding sensor-policy.yaml (kept out of this release so whoever installs the platform need not own the policy). Takes precedence over policy. |
| `sensor.localPolicy.existingConfigMapKey` | string | `"sensor-policy.yaml"` | Key of the policy in existingConfigMap. |
| `sensor.localPolicy.killSwitchFile` | string | `""` | SENSOR_KILL_SWITCH_FILE: while this file exists the sensor runs no job and heartbeats "paused by local policy". It must sit on a volume the host owner can write (extraVolumes/extraVolumeMounts); empty: none. kill_switch: true in the policy plus a rollout is the in-cluster way. |
| `sensor.localPolicy.policy` | string | see `values.yaml` | The policy document, rendered into a ConfigMap when existingConfigMap is empty. Mirrors the sensor's docs/sensor-policy.example.yaml (custom templates and interactsh off). |
| `sensor.mode` | string | `"daemon"` | How the sensor runs. Only "daemon": `-daemon -enable-commands`, running the scans the platform dispatches. It authenticates with its own key (pairing, the default) or with an API key (apiKey / existingSecret). "platform" (the bootstrap-token self-registration chart <= 0.4.x ran) was removed in chart 0.9.0: no OpenCTEM API serves /api/v1/platform/register, so it never registered. |
| `sensor.name` | string | `""` | Name the sensor proposes when it pairs (SENSOR_NAME); the administrator who approves it may change it. Empty: the sensor's Deployment name (<release>-openctem-sensor). |
| `sensor.netRaw` | bool | `false` | Add the NET_RAW capability (naabu SYN scans, ICMP). Off: port scans use TCP connect. |
| `sensor.networkPolicy.egress.exceptCidrs` | list | see `values.yaml` | Ranges the sensor may never reach directly (the cluster's pod and service networks and the private LAN behind the nodes, CGNAT, and link-local, where the cloud metadata service 169.254.169.254 answers). Add your cluster's pod/service CIDRs here when they are public addresses. The API pods stay reachable by pod selector. |
| `sensor.networkPolicy.egress.extra` | list | `[]` | Extra egress rules (NetworkPolicyEgressRule list), for example an external sensor.apiUrl or a scan proxy on a private address, or the private ranges an internal-scanning sensor (allowPrivateTargets) may reach. |
| `sensor.networkPolicy.enabled` | bool | `true` | Render the sensor NetworkPolicy: no ingress at all; egress only to DNS, the API pods (and the bundled gateway with gateway.mode=caddy), and addresses outside networkPolicy.egress.exceptCidrs. |
| `sensor.nodeSelector` | object | `{}` |  |
| `sensor.outbox` | object | see `values.yaml` | The sensor's outbox: results kept at /var/lib/openctem/outbox until the platform accepted them. maxBytes and maxAge apply in both layouts; persistence and emptyDirSizeLimit only to storageLayout split (fsGroup to every sensor PVC). Split layout: by default it is an emptyDir, which survives a container restart but NOT a pod deletion, reschedule or upgrade: results still queued then are lost. Enable persistence for a PVC. |
| `sensor.outbox.emptyDirSizeLimit` | string | `""` | emptyDir size limit when persistence is off (empty: none). |
| `sensor.outbox.maxAge` | string | `""` | SENSOR_OUTBOX_MAX_AGE (empty: 168h). |
| `sensor.outbox.maxBytes` | string | `""` | SENSOR_OUTBOX_MAX_BYTES (empty: the sensor's default, 1GiB and at most half of the free space). Keep it below the volume size. |
| `sensor.outbox.persistence.enabled` | bool | `false` | Back the outbox with a PersistentVolumeClaim. Needs replicaCount 1 (one sensor process per outbox) and switches the Deployment to the Recreate strategy (a ReadWriteOnce volume). |
| `sensor.outbox.persistence.existingClaim` | string | `""` | Use this pre-created claim instead of creating one. |
| `sensor.outbox.persistence.fsGroup` | int | `999` | fsGroup given to the pod (unless podSecurityContext sets one) so the image's user (uid/gid 999) can write the volumes (outbox, state, content); applied when any of them is a PersistentVolumeClaim, with fsGroupChangePolicy OnRootMismatch (see podSecurityContext). |
| `sensor.outbox.persistence.storageClass` | string | `""` | Empty: the cluster's default StorageClass. |
| `sensor.pairingCode` | string | `""` | SENSOR_PAIRING_CODE (with sensor.enrollment=pairing): a code an administrator created under Sensors > Add sensor > Create a pairing code. It is single use and expires after 10 minutes, so it is not a secret, but prefer `--set sensor.pairingCode=CODE` to committing it. The sensor never reuses a spent code (an expired or used one makes it fall back to printing its own code in its log), and once it is paired the code is ignored: remove it with `helm upgrade --reuse-values --set sensor.pairingCode=`. Empty: the sensor prints its own code in `kubectl logs`. A code created by Re-pair... in the console re-pairs an existing sensor (README "Re-pair a sensor"). |
| `sensor.pairingCodeExistingSecret` | string | `""` | Pre-created Secret holding the pairing code, as an alternative to pairingCode (it takes precedence); the code is read as the SENSOR_PAIRING_CODE environment variable from the Secret. |
| `sensor.pairingCodeExistingSecretKey` | string | `""` | Key within the secret. Empty: "pairing-code". |
| `sensor.persistence.keepOnUninstall` | bool | `true` | Keep the volume that holds the sensor's identity (the data volume, or the state volume with storageLayout split) when the release is uninstalled (helm.sh/resource-policy: keep), so the sensor is not paired again after a reinstall. The volume is then left behind: delete it by hand to remove the identity. Has no effect on a claim set with existingClaim (the chart does not own it). |
| `sensor.platformKey` | string | `""` | SENSOR_PLATFORM_KEY, from the platform's pairing instructions (a public value): the thumbprint of the platform's pairing key; pairing refuses another key. Empty: not pinned. |
| `sensor.podAnnotations` | object | `{}` |  |
| `sensor.podLabels` | object | `{}` |  |
| `sensor.podSecurityContext` | object | see `values.yaml` | Pod security context. The sensor image runs as uid/gid 999 (the single-tool -nuclei/-trivy/-semgrep/-betterleaks images use 1001: set runAsUser/runAsGroup/fsGroup to 1001 for them). runAsNonRoot needs a numeric runAsUser because the image's USER is a name. Keep fsGroupChangePolicy OnRootMismatch: the kubelet then sets the group of a volume's files only while the volume's root lacks it (a new volume). With the default, Always, every mount makes each file group-readable, and the sensor refuses an identity key its group can read: a paired sensor would not start after its pod is replaced. |
| `sensor.profile` | string | `""` | The sensor's image profile (sensor repository docs/PROFILES.md). Empty (default): the image tag as given (the standard image: scanning and, on a shared sensor, the feed relay). "relay": the relay profile image (<tag>-relay): no tool at all, it only relays the platform's signed feeds and reports feed.relay@1 alone, so the platform never places a scan on it. Use it for a platform without outbound access whose sensor should not scan. Needs sensor.enrollment=instance (a relay is a shared sensor), sensor.feedRelay.enabled=true, no sensor.tools, and a sensor release that publishes the image (v0.42.0 or later). The relay is then required (SENSOR_FEED_RELAY=1): the sensor refuses to start when it cannot relay. It needs about 256Mi and a quarter of a CPU; lower sensor.resources to match. |
| `sensor.region` | string | `"default"` | SENSOR_REGION reported by the sensor. |
| `sensor.replicaCount` | int | `1` |  |
| `sensor.resources` | object | `{"limits":{"cpu":"2","memory":"2Gi"},"requests":{"cpu":"500m","memory":"1Gi"}}` | Requests and limits of the sensor pod (its scanners run in it). The default keeps a runaway scan from starving the platform on the same nodes; the values-small/medium/large presets size it to their tier. |
| `sensor.sandbox` | object | see `values.yaml` | Per-task network confinement (OpenCTEM RFC-060): each tool runs in its own network namespace, and its traffic leaves only through the task's egress forwarder, which admits only the task's scope. |
| `sensor.sandbox.installProfile` | bool | `true` | With seccompProfile openctem: install the profile with a DaemonSet (root, no capabilities, read-only root filesystem, writes only the kubelet's seccomp/openctem directory). false: install it yourself at <kubelet root>/seccomp/openctem/<the file name the Deployment names>. |
| `sensor.sandbox.installerImage` | string | see `values.yaml` | Image of the installer: it needs sh, cp, chmod, mv and sleep. The sensor images from v0.18.0 have no shell, so the default is busybox, pinned by digest. Empty: the sensor image (releases before v0.18.0). |
| `sensor.sandbox.kubeletRoot` | string | `"/var/lib/kubelet"` | The kubelet's root directory on the nodes. |
| `sensor.sandbox.mode` | string | `"required"` | The tool sandbox (SENSOR_SANDBOX): required (default): the sensor refuses to start unless every control is enforced; auto: enforce what the node supports and log the rest; off: plain child processes. |
| `sensor.sandbox.network` | string | `"required"` | required (default): refuse to run a task unconfined, so a node that cannot confine fails loudly; auto: confine when the node allows it, else run unconfined and report it (the escape hatch, with mode auto, for nodes where the profile cannot be installed); off: never. |
| `sensor.sandbox.seccompProfile` | string | `"openctem"` | openctem (default): the sensor's own profile (the runtime's default plus clone/unshare of new namespaces), installed on the nodes by a DaemonSet (installProfile) and used as a Localhost profile, so each task runs network-confined and the sensor can take jobs that need it (a web scope). The node must also allow unprivileged user namespaces (on Ubuntu 23.10+, kernel.apparmor_restrict_unprivileged_userns=0 or an AppArmor profile that permits them). runtime-default: the container runtime's seccomp profile, which blocks the namespaces confinement needs (tasks then run unconfined under auto, and fail under required); use it where a DaemonSet with a hostPath cannot run. |
| `sensor.scanRoots` | string | `""` | SENSOR_SCAN_ROOTS: ':'-separated directories that filesystem targets of dispatched code scans (betterleaks, semgrep, trivy fs) must resolve inside. Empty: the sensor's working directory (/scan in the image). |
| `sensor.securityContext` | object | see `values.yaml` | Container security context: no privilege escalation, a read-only root filesystem (the directories the sensor and its tools write are emptyDirs or the state/content/outbox volumes: see writableDirs) and no capabilities (netRaw adds NET_RAW back). |
| `sensor.state.persistence.enabled` | bool | `true` | Back the state with a PersistentVolumeClaim (needs replicaCount 1; switches the Deployment to Recreate). |
| `sensor.state.persistence.existingClaim` | string | `""` | Use this pre-created claim instead of creating one. |
| `sensor.state.persistence.storageClass` | string | `""` | Empty: the cluster's default StorageClass. |
| `sensor.storageLayout` | string | `""` | Where the sensor keeps its data. "data": ONE volume at /var/lib/openctem holding state/ (identity, renewed key), outbox/ (undelivered results) and content/ (scanner cache): sensor.data. "split": a volume per directory (sensor.state, sensor.outbox, sensor.content), the layout of releases installed before chart 0.19.0. Empty: split when the release already has one of the sensor's per-directory PVCs (or a per-directory existingClaim is set), else data. Under GitOps (helm template, where the cluster lookup is empty) set it explicitly: "split" for an existing sensor until you migrate (README "Upgrading to 0.19.0"). The data layout needs a sensor image without VOLUME declarations (v0.16.0+). |
| `sensor.terminationGracePeriodSeconds` | int | `45` | Seconds Kubernetes waits after SIGTERM. The sensor drains for up to 30s and hands unfinished work back so the platform re-queues it at once; the Kubernetes default (30) can cut that off. |
| `sensor.tolerations` | list | `[]` |  |
| `sensor.tools` | string | `""` | Optional comma-separated allowlist of the scanners the sensor offers (-tools). Empty (default): every scanner installed in the image, which the sensor detects at start and reports on its heartbeat. |
| `sensor.verbose` | bool | `false` |  |
| `sensor.workspaces.sizeLimit` | string | `"2Gi"` | storageLayout split: size limit of the emptyDir the sensor runs jobs in (/var/lib/openctem/workspaces). Lost with the pod. The sensor's local store (the key that encrypts the outbox) lives on the state volume at state/store, so keep the state and outbox volumes together: an outbox that outlives its state volume cannot be read. |
| `sensor.writableDirs` | list | `["/tmp"]` | Writable emptyDirs mounted over the read-only root filesystem. Besides its state, content and outbox volumes the sensor writes only /tmp: each scan runs with its own home directory there, and the tools' configuration and cache go there too (XDG_CONFIG_HOME, XDG_CACHE_HOME). Do not mount over /home/openctem: it holds the nuclei-templates release baked into the image, which the sensor scans with until its first content refresh (and for good when it cannot download one). |
| `sensor.writableDirsSizeLimit` | string | `""` | emptyDir size limit of each writable directory (empty: none). |
| `tenableConnector.affinity` | object | `{}` |  |
| `tenableConnector.apiUrl` | string | `""` | https URL of the platform through its gateway or ingress. Empty: the sensor.apiUrl. The connector never talks to the API pods directly. |
| `tenableConnector.caFingerprint` | string | `""` | SHA-256 fingerprint of the platform's private CA (empty: the sensor.caFingerprint, else the system roots). |
| `tenableConnector.denyRanges` | list | `[]` | CIDRs of this cluster's pod and service networks (and any other network the connector must never reach). It refuses a Tenable.sc address inside them and its NetworkPolicy excepts them, so a tenant cannot aim it at PostgreSQL, Redis or the API. Loopback and link-local (the cloud metadata service) are always refused. Required with api.appEnv=production. |
| `tenableConnector.enabled` | bool | `false` | Run the connector. Disabled by default (opt-in), like the bundled sensor. It does nothing until an organization picks "This platform" in the Tenable.sc dialog, holds no keys at rest, and is never used by a release with more than one organization. The organization must exist first: create it, then `helm upgrade --set tenableConnector.enabled=true`, or enable it at install when the bootstrap Job creates the organization (admin.*). Until the organization exists the registration Job prints a notice and registers nothing. |
| `tenableConnector.existingSecret` | string | `""` | Pre-created Secret holding the enrollment token (octe_ and 49 letters or digits). Empty: the chart makes one and keeps it across upgrades. |
| `tenableConnector.existingSecretKey` | string | `"token"` | Key in that Secret. |
| `tenableConnector.image.digest` | string | `""` | Pin by digest (sha256:<64 hex>). |
| `tenableConnector.image.pullPolicy` | string | `"IfNotPresent"` |  |
| `tenableConnector.image.repository` | string | `"ghcr.io/openctemio/connector-tenable"` |  |
| `tenableConnector.image.tag` | string | `"v0.4.0"` | Connector image tag. Versioned separately from the platform. |
| `tenableConnector.jobSigning` | object | `{"keys":[],"root":""}` | The job-signing pin, as sensor.jobSigning (empty: sensor.jobSigning, else the chart signer's own key when sensor.enabled). Required with api.appEnv=production. |
| `tenableConnector.networkPolicy.egress.extra` | list | `[]` | Extra egress rules (NetworkPolicyEgressRule list), for example an ingress controller inside the cluster. |
| `tenableConnector.networkPolicy.enabled` | bool | `true` | Render the connector's NetworkPolicy (no ingress; egress to DNS, the gateway and the addresses below, never the datastores). |
| `tenableConnector.networkPolicy.tenableCIDRs` | list | `[]` | Where the connector may reach the platform and Tenable.sc. Empty: the whole internet minus denyRanges. Give explicit CIDRs (the Tenable.sc server and the platform's address) to narrow it; never list cluster ranges here. |
| `tenableConnector.nodeSelector` | object | `{}` |  |
| `tenableConnector.persistence.accessModes[0]` | string | `"ReadWriteOnce"` |  |
| `tenableConnector.persistence.enabled` | bool | `true` | Keep the connector's identity and outbox on a PersistentVolumeClaim. Off: an emptyDir, and a restarted pod cannot enroll again because its token is spent. Holds a credential: back it up like one. |
| `tenableConnector.persistence.existingClaim` | string | `""` | Use this pre-created claim instead of creating one. |
| `tenableConnector.persistence.keepOnUninstall` | bool | `true` | Keep the claim when the release is uninstalled (helm.sh/resource-policy: keep). |
| `tenableConnector.persistence.size` | string | `"128Mi"` |  |
| `tenableConnector.persistence.storageClass` | string | `""` | Empty: the cluster's default StorageClass. |
| `tenableConnector.podAnnotations` | object | `{}` |  |
| `tenableConnector.podLabels` | object | `{}` |  |
| `tenableConnector.podSecurityContext.fsGroup` | int | `65532` |  |
| `tenableConnector.podSecurityContext.fsGroupChangePolicy` | string | `"OnRootMismatch"` |  |
| `tenableConnector.podSecurityContext.runAsGroup` | int | `65532` |  |
| `tenableConnector.podSecurityContext.runAsNonRoot` | bool | `true` |  |
| `tenableConnector.podSecurityContext.runAsUser` | int | `65532` |  |
| `tenableConnector.podSecurityContext.seccompProfile.type` | string | `"RuntimeDefault"` |  |
| `tenableConnector.registrationWait.image` | string | see `values.yaml` | Image that waits (full reference): it needs sh and sleep. |
| `tenableConnector.registrationWait.seconds` | int | `180` | On a first install the connector waits up to this many seconds until its enrollment token is registered. Presented earlier, the token is refused and the connector tries again after 15 minutes. Keep it below the timeout of `helm install --wait`. 0: no wait. |
| `tenableConnector.resources.limits.cpu` | string | `"500m"` |  |
| `tenableConnector.resources.limits.memory` | string | `"256Mi"` |  |
| `tenableConnector.resources.requests.cpu` | string | `"50m"` |  |
| `tenableConnector.resources.requests.memory` | string | `"64Mi"` |  |
| `tenableConnector.securityContext.allowPrivilegeEscalation` | bool | `false` |  |
| `tenableConnector.securityContext.capabilities.drop[0]` | string | `"ALL"` |  |
| `tenableConnector.securityContext.readOnlyRootFilesystem` | bool | `true` |  |
| `tenableConnector.securityContext.runAsGroup` | int | `65532` |  |
| `tenableConnector.securityContext.runAsNonRoot` | bool | `true` |  |
| `tenableConnector.securityContext.runAsUser` | int | `65532` |  |
| `tenableConnector.tolerations` | list | `[]` |  |
| `tests.enabled` | bool | `true` |  |
| `tests.image.pullPolicy` | string | `"IfNotPresent"` |  |
| `tests.image.repository` | string | `"busybox"` | Small image with wget (busybox). Pinned for reproducibility. |
| `tests.image.tag` | string | `"1.37.0"` |  |
| `tests.timeoutSeconds` | int | `10` | Overall timeout (seconds) for each curl/wget probe. |
| `ui.affinity` | object | `{}` |  |
| `ui.autoscaling.enabled` | bool | `false` |  |
| `ui.autoscaling.maxReplicas` | int | `100` |  |
| `ui.autoscaling.minReplicas` | int | `1` |  |
| `ui.autoscaling.targetCPUUtilizationPercentage` | int | `80` |  |
| `ui.cacheSizeLimit` | string | `"256Mi"` | Size limit of the /app/.next/cache emptyDir (the image optimizer and fetch cache). |
| `ui.config.backendUrl` | string | `""` | keep blank to set default backend url as the internal api service |
| `ui.config.nodeEnv` | string | `"production"` |  |
| `ui.deploymentStrategy` | object | `{}` |  |
| `ui.extraEnv` | list | `[]` |  |
| `ui.extraEnvFrom` | list | `[]` |  |
| `ui.httpRoute` | object | see `values.yaml` | Expose UI service via gateway-api HTTPRoute |
| `ui.image.digest` | string | `""` | Pin by digest (sha256:<64 hex>): rendered as repository:tag@digest, the digest is what the runtime pulls (the tag stays for people). Empty: pull by tag. |
| `ui.image.pullPolicy` | string | `"IfNotPresent"` |  |
| `ui.image.repository` | string | `"ghcr.io/openctemio/openctem-web"` | Web console image (web/ in openctemio/openctem). Releases up to v0.8.0 exist only as ghcr.io/openctemio/ui. |
| `ui.image.tag` | string | `""` |  |
| `ui.ingress.annotations` | object | `{}` |  |
| `ui.ingress.className` | string | `""` |  |
| `ui.ingress.enabled` | bool | `false` |  |
| `ui.ingress.hosts[0].host` | string | `"ui.chart-example.local"` |  |
| `ui.ingress.hosts[0].paths[0].path` | string | `"/"` |  |
| `ui.ingress.hosts[0].paths[0].pathType` | string | `"ImplementationSpecific"` |  |
| `ui.ingress.tls` | list | `[]` |  |
| `ui.livenessProbe` | object | `{"httpGet":{"path":"/api/health","port":"http"}}` | /api/health answers without rendering a page or calling the API. |
| `ui.nodeSelector` | object | `{}` |  |
| `ui.podAnnotations` | object | `{}` |  |
| `ui.podDisruptionBudget` | object | `{"enabled":false,"maxUnavailable":"","minAvailable":1}` | Optional PodDisruptionBudget. Set minAvailable OR maxUnavailable. |
| `ui.podLabels` | object | `{}` |  |
| `ui.podSecurityContext` | object | see `values.yaml` | Pod-level security context (UI image runs as uid 1001 "nextjs"). |
| `ui.readinessProbe.httpGet.path` | string | `"/api/health"` |  |
| `ui.readinessProbe.httpGet.port` | string | `"http"` |  |
| `ui.replicaCount` | int | `1` | Replica count. Default 1 for dev/eval. PRODUCTION should run >= 2 for HA (see values-production.yaml). Pair with podDisruptionBudget + topologySpreadConstraints when running >= 2. |
| `ui.resources` | object | `{"limits":{"cpu":"500m","memory":"256Mi"},"requests":{"cpu":"50m","memory":"128Mi"}}` | CPU requests are REQUIRED for the CPU-target HPA to function. |
| `ui.securityContext` | object | see `values.yaml` | Container-level security context. The root filesystem is read-only: Next.js writes only /tmp and /app/.next/cache, both emptyDirs. |
| `ui.service.annotations` | object | `{}` |  |
| `ui.service.nodePort` | string | `nil` |  |
| `ui.service.port` | int | `80` |  |
| `ui.service.type` | string | `"ClusterIP"` |  |
| `ui.serviceAccount.annotations` | object | `{}` |  |
| `ui.serviceAccount.automount` | bool | `false` | Mount the service account token (the console never calls the Kubernetes API). |
| `ui.serviceAccount.create` | bool | `true` |  |
| `ui.serviceAccount.name` | string | `""` |  |
| `ui.startupProbe` | object | `{}` | Optional startupProbe. Empty {} disables it. |
| `ui.tolerations` | list | `[]` |  |
| `ui.topologySpreadConstraints` | list | `[]` | topologySpreadConstraints (values-driven, templated). See api section. |
| `ui.volumeMounts` | list | `[]` |  |
| `ui.volumes` | list | `[]` |  |
<!-- values-table:end -->
