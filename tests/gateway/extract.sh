# shellcheck shell=bash
# Sourced by caddy-smoke.sh and config.sh (needs $chart, helm, python3+PyYAML).
# Render the chart and lay out what the pod would see: /etc/caddy from the
# ConfigMap items, the container env, image and security settings.
extract() { # extract <outdir> <helm args...>
  local out="$1"; shift
  helm template t "$chart" "$@" -s templates/gateway-caddy.yaml > "$out.yaml"
  python3 - "$out" "$out.yaml" <<'PY'
import os, sys, yaml
out, src = sys.argv[1], sys.argv[2]
docs = [d for d in yaml.safe_load_all(open(src)) if d]
cm = next(d for d in docs if d["kind"] == "ConfigMap")
dep = next(d for d in docs if d["kind"] == "Deployment")
pod = dep["spec"]["template"]["spec"]
c = pod["containers"][0]
vol = next(v for v in pod["volumes"] if v["name"] == "config")
for item in vol["configMap"]["items"]:
    p = os.path.join(out, "etc-caddy", item["path"])
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w").write(cm["data"][item["key"]] + "\n")
with open(os.path.join(out, "env"), "w") as f:
    for e in c["env"]:
        f.write("%s=%s\n" % (e["name"], e.get("value", "")))
psc, sc = pod["securityContext"], c["securityContext"]
args = ["--user", "%d:%d" % (psc["runAsUser"], psc["runAsGroup"])]
for s in psc.get("sysctls", []):
    args += ["--sysctl", "%s=%s" % (s["name"], s["value"])]
if sc.get("readOnlyRootFilesystem"):
    args += ["--read-only"]
for cap in sc.get("capabilities", {}).get("drop", []):
    args += ["--cap-drop", cap]
for cap in sc.get("capabilities", {}).get("add", []):
    args += ["--cap-add", cap]
if sc.get("allowPrivilegeEscalation") is False:
    args += ["--security-opt", "no-new-privileges"]
open(os.path.join(out, "args"), "w").write("\n".join(args) + "\n")
open(os.path.join(out, "image"), "w").write(c["image"] + "\n")
open(os.path.join(out, "command"), "w").write("\n".join(c["command"]) + "\n")
open(os.path.join(out, "liveness"), "w").write("\n".join(c["livenessProbe"]["exec"]["command"]) + "\n")
open(os.path.join(out, "ports"), "w").write("\n".join(str(p["containerPort"]) for p in c["ports"]) + "\n")
PY
}
