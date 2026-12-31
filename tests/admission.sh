#!/usr/bin/env bash
# Checks the admission rules of a tenant namespace on the lab:
#   tests/admission.sh <signed image, with its tag>
# Pushes an unsigned image to the registry, then removes everything it created.
set -uo pipefail

SIGNED="${1:?usage: $0 <signed image, with its tag>}"
HOST="${SIGNED%%/*}"
UNSIGNED="$HOST/apps/admission-test:unsigned-$(date +%s)"
NS=admission-test
failures=0

kc() { kubectl --context k3d-lab "$@"; }
result() { if [ "$1" = "$2" ]; then echo "ok   $3"; else echo "FAIL $3: ${4:0:300}"; failures=$((failures + 1)); fi; }
cleanup() {
    kc delete namespace "$NS" --wait=false
    kc delete pod,externalsecret -n gitlab-runner "$NS"
} >/dev/null 2>&1
trap cleanup EXIT

# pod <name> <image>: prints "accepted" or "refused", then the message
pod() {
    local out
    out=$(kc apply -f - 2>&1 <<EOF
apiVersion: v1
kind: Pod
metadata: { name: $1, namespace: $NS }
spec:
  automountServiceAccountToken: false
  imagePullSecrets: [{ name: registry-pull }]
  securityContext: { runAsNonRoot: true, runAsUser: 65532, seccompProfile: { type: RuntimeDefault } }
  containers:
    - name: app
      image: $2
      securityContext: { allowPrivilegeEscalation: false, capabilities: { drop: [ALL] } }
EOF
    ) && echo "accepted $out" || echo "refused $out"
}

# egress <name> <peer>: same, for a NetworkPolicy
egress() {
    local out
    out=$(kc apply -f - 2>&1 <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: { name: $1, namespace: $NS }
spec: { podSelector: {}, policyTypes: [Egress], egress: [$2] }
EOF
    ) && echo "accepted $out" || echo "refused $out"
}

# An image of the right registry, pushed without signature
kc apply -f - >/dev/null <<EOF
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata: { name: $NS, namespace: gitlab-runner }
spec:
  secretStoreRef: { kind: ClusterSecretStore, name: openbao-platform }
  dataFrom: [{ extract: { key: registry/ci } }]
EOF
kc wait -n gitlab-runner --for=condition=Ready "externalsecret/$NS" --timeout=60s >/dev/null
kc apply -f - >/dev/null 2>&1 <<EOF
apiVersion: v1
kind: Pod
metadata: { name: $NS, namespace: gitlab-runner }
spec:
  restartPolicy: Never
  automountServiceAccountToken: false
  containers:
    - name: crane
      image: gcr.io/go-containerregistry/crane:debug
      command: [sh, -ec]
      args: ['echo "\$password" | crane auth login "\$host" -u "\$username" --password-stdin && crane copy --platform linux/arm64 busybox:1.37 $UNSIGNED']
      envFrom: [{ secretRef: { name: $NS } }]
      env: [{ name: SSL_CERT_DIR, value: "/etc/ssl/certs:/etc/internal-ca" }]
      volumeMounts: [{ name: ca, mountPath: /etc/internal-ca }]
  volumes: [{ name: ca, configMap: { name: internal-ca } }]
EOF
kc wait -n gitlab-runner --for=jsonpath='{.status.phase}'=Succeeded "pod/$NS" --timeout=120s >/dev/null \
    || { kc logs -n gitlab-runner "$NS" --tail=5; exit 1; }

kc create namespace "$NS" >/dev/null
kc label namespace "$NS" platform.k3s-stack.io/tenant="$NS" pod-security.kubernetes.io/enforce=restricted >/dev/null
kc get secret registry-pull -n kyverno -o json \
    | jq '{apiVersion, kind, type, data, metadata: {name: .metadata.name}}' | kc apply -n "$NS" -f - >/dev/null

out=$(pod foreign docker.io/library/busybox:1.37);  result refused "${out%% *}" "image of another registry refused" "$out"
out=$(pod unsigned "$UNSIGNED");                    [[ "$out" == *"not signed by the CI"* ]] || out="other reason: $out"
result refused "${out%% *}" "unsigned image refused for its signature" "$out"
out=$(pod signed "$SIGNED");                        result accepted "${out%% *}" "signed image accepted" "$out"
image=$(kc get pod signed -n "$NS" -o jsonpath='{.spec.containers[0].image}' 2>/dev/null)
case "$image" in *@sha256:*) digest=yes ;; *) digest=no ;; esac
result yes "$digest" "tag replaced by the verified digest" "$image"
kc wait -n "$NS" --for=condition=Ready pod/signed --timeout=60s >/dev/null 2>&1 && ready=yes || ready=no
result yes "$ready" "signed image running" "$(kc get pod signed -n "$NS" --no-headers 2>&1)"
out=$(egress world '{}');                                        result refused "${out%% *}" "egress to the world refused" "$out"
out=$(egress address '{ to: [{ ipBlock: { cidr: 0.0.0.0/0 } }] }'); result refused "${out%% *}" "egress to an address refused" "$out"
out=$(egress pods '{ to: [{ podSelector: {} }] }');              result accepted "${out%% *}" "egress to pods accepted" "$out"
exit "$failures"
