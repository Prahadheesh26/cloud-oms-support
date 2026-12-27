# Cloud OMS Support

A small order service run and supported like a production app.

    Client -> Kubernetes Service -> 2 app pods (Docker image, Python)

- Docker image running as a non-root user
- Kubernetes (kind) deployment with readiness and liveness probes
- Shell health check with automatic restart
- Simulated failed release, rollback and RCA (see RCA.md)
- GitHub Actions pipeline that builds and tests the image

Run it in a GitHub Codespace: `bash setup.sh`
