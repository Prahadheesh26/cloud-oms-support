#!/usr/bin/env bash
# Cloud OMS Support project. Run inside a GitHub Codespace:  bash setup.sh
set -euo pipefail
step(){ echo; echo "========== $1 =========="; }

step "1. Create the order app"
cat > app.py <<'EOF'
import json
from http.server import BaseHTTPRequestHandler, HTTPServer

ORDERS = [{"id": 1, "item": "Laptop", "status": "SHIPPED"},
          {"id": 2, "item": "Mouse", "status": "PENDING"}]

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        routes = {"/health": {"status": "ok"}, "/orders": ORDERS}
        body = routes.get(self.path, {"error": "not found"})
        self.send_response(200 if self.path in routes else 404)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(body).encode())

HTTPServer(("0.0.0.0", 8000), Handler).serve_forever()
EOF

step "2. Containerise it with Docker"
cat > Dockerfile <<'EOF'
FROM python:3.12-slim
WORKDIR /app
COPY app.py .
USER nobody
CMD ["python", "-u", "app.py"]
EOF
docker build -t oms:v1 .

step "3. Install Kubernetes tools and create a cluster"
mkdir -p "$HOME/bin"; export PATH="$HOME/bin:$PATH"
if ! command -v kind >/dev/null; then
  curl -fsSLo "$HOME/bin/kind" https://kind.sigs.k8s.io/dl/v0.29.0/kind-linux-amd64
  chmod +x "$HOME/bin/kind"
fi
if ! command -v kubectl >/dev/null; then
  V=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
  curl -fsSLo "$HOME/bin/kubectl" "https://dl.k8s.io/release/$V/bin/linux/amd64/kubectl"
  chmod +x "$HOME/bin/kubectl"
fi
kind get clusters | grep -qx oms || kind create cluster --name oms
kubectl config use-context kind-oms
kind load docker-image oms:v1 --name oms

step "4. Deploy 2 copies of the app"
cat > k8s.yaml <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: oms
spec:
  replicas: 2
  selector:
    matchLabels: {app: oms}
  template:
    metadata:
      labels: {app: oms}
    spec:
      containers:
      - name: oms
        image: oms:v1
        ports: [{containerPort: 8000}]
        readinessProbe:
          httpGet: {path: /health, port: 8000}
        livenessProbe:
          httpGet: {path: /health, port: 8000}
---
apiVersion: v1
kind: Service
metadata:
  name: oms
spec:
  selector: {app: oms}
  ports: [{port: 80, targetPort: 8000}]
EOF
kubectl apply -f k8s.yaml
kubectl rollout status deploy/oms --timeout=180s
kubectl get pods

step "5. Health check script"
cat > healthcheck.sh <<'EOF'
#!/usr/bin/env bash
# Checks the service from inside the cluster; restarts the app if it fails.
URL=http://oms/health
if kubectl exec deploy/oms -- python -c "import urllib.request; urllib.request.urlopen('$URL', timeout=5)"; then
  echo "$(date '+%F %T') OK" | tee -a health.log
else
  echo "$(date '+%F %T') FAILED - restarting" | tee -a health.log
  [ "${1:-}" = "--check-only" ] || kubectl rollout restart deploy/oms
fi
EOF
chmod +x healthcheck.sh
./healthcheck.sh

step "6. Simulate an incident: release a broken version"
START=$(date +%s)
kubectl set image deploy/oms oms=oms:v2-missing
kubectl rollout status deploy/oms --timeout=40s || true
EVIDENCE=$(kubectl get pods)
echo "$EVIDENCE"
./healthcheck.sh --check-only

step "7. Fix it with a rollback"
FIX=$(date +%s)
kubectl rollout undo deploy/oms
kubectl rollout status deploy/oms --timeout=120s
END=$(date +%s)

step "8. Write the RCA and README"
cat > RCA.md <<EOF
# RCA: Failed release of order service (simulated incident)

- Date: $(date '+%F')
- Detection: rollout did not complete within 40 seconds
- Impact: the health check during the incident is recorded in health.log
- Root cause: deployment pointed to an image tag that did not exist (oms:v2-missing)
- Fix: kubectl rollout undo
- Rollback time: $((END-FIX)) seconds (incident total: $((END-START)) seconds)
- Prevention: build and test the image in CI before release

## Evidence
\`\`\`
$EVIDENCE
\`\`\`
EOF
cat > README.md <<'EOF'
# Cloud OMS Support

A small order service run and supported like a production app.

    Client -> Kubernetes Service -> 2 app pods (Docker image, Python)

- Docker image running as a non-root user
- Kubernetes (kind) deployment with readiness and liveness probes
- Shell health check with automatic restart
- Simulated failed release, rollback and RCA (see RCA.md)
- GitHub Actions pipeline that builds and tests the image

Run it in a GitHub Codespace: `bash setup.sh`
EOF
mkdir -p .github/workflows
cat > .github/workflows/ci.yml <<'EOF'
name: ci
on: [push]
jobs:
  build-and-test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: docker build -t oms:ci .
      - run: docker run -d -p 8000:8000 oms:ci
      - run: sleep 3 && curl -f http://localhost:8000/health
EOF

step "9. Publish to GitHub"
git add app.py Dockerfile k8s.yaml healthcheck.sh health.log RCA.md README.md .github setup.sh
git commit -m "Cloud OMS support project"
git push

step "DONE"
cat RCA.md
