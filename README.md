# Automated GKE + JFrog Artifactory OSS

GitOps lab for provisioning **GKE** on GCP (`projectgcp11`) and deploying **Artifactory OSS** via Terraform, Argo CD, and GitHub Actions.

| Item | Value |
|------|-------|
| **GCP project** | `projectgcp11` |
| **GitHub repo** | [nir351988/TestJFrogGH](https://github.com/nir351988/TestJFrogGH) |
| **TF state bucket** | `projectgcp11-tf-state` |
| **Cluster** | `jfrog-gke` (`us-central1-a`, Spot `e2-standard-4`) |
| **Lifecycle control** | `infra-config.yaml` → `active` \| `destroy` |

## Documentation

- **[Detailed project document](docs/PROJECT_DOCUMENTATION.md)** — architecture, runbooks, security, acceptance criteria
- **[Presentation deck](docs/PRESENTATION.html)** — open in a browser; use ← → / Space to navigate

## Quick start

1. Configure GitHub secrets: `PROJECT_ID`, `TF_STATE_BUCKET`, `GOOGLE_CREDENTIALS`, `GH_PAT`
2. Keep `infra-config.yaml` as `state: active`
3. Push to `main` or run **Actions → Deploy / Destroy GKE + Artifactory OSS**
4. Access Artifactory:

```bash
gcloud container clusters get-credentials jfrog-gke --zone us-central1-a --project projectgcp11
kubectl -n jfrog port-forward svc/artifactory-oss 8082:8082
# http://localhost:8082/artifactory/api/system/ping
```

5. Tear down: set `state: destroy` and push.

## Layout

```text
infra-config.yaml
terraform/          # VPC + zonal Spot GKE
kubernetes/         # Argo CD Application + Helm values + Postgres secret
.github/workflows/  # deploy-destroy.yml
docs/               # documentation + presentation
```
