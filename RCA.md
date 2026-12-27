# RCA: Failed release of order service (simulated incident)

- Date: 2026-12-27
- Detection: rollout did not complete within 40 seconds
- Impact: the health check during the incident is recorded in health.log
- Root cause: deployment pointed to an image tag that did not exist (oms:v2-missing)
- Fix: kubectl rollout undo
- Rollback time: 12 seconds (incident total: 53 seconds)
- Prevention: build and test the image in CI before release

## Evidence
```
NAME                   READY   STATUS         RESTARTS   AGE
oms-65c57fff9b-kzgf5   1/1     Running        0          47s
oms-65c57fff9b-r8v5g   1/1     Running        0          47s
oms-7f56575985-zhd7n   0/1     ErrImagePull   0          40s
```
