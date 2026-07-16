# Project Documentation: Automated GKE + JFrog Artifactory OSS

**Project name:** ProjectGCP11 (GCP) / TestJFrogGH (GitOps)  
**Document version:** 1.0  
**Last updated:** 2026-07-16  
**Classification:** Internal / Testing  

---

## 1. Executive summary

This project delivers a **production-shaped, cost-conscious GitOps pipeline** that automatically provisions Google Kubernetes Engine (GKE) on Google Cloud Platform and deploys **JFrog Artifactory OSS** using Terraform, Argo CD, and GitHub Actions.

A single control file (`infra-config.yaml`) drives the entire lifecycle:

| State | Pipeline behaviour |
|-------|--------------------|
| `active` | `terraform apply` → install Argo CD → deploy Artifactory OSS |
| `destroy` | `terraform destroy` (validated via log grep for `Destroy complete!`) |

The design prioritises **low cost** (Spot VMs, minimal chart footprint), **repeatability** (IaC + GitOps), and **safe teardown** for lab/test usage.

---

## 2. Scope and objectives

### 2.1 In scope

- GCP networking (custom VPC, subnet, Cloud NAT)
- Zonal GKE cluster with Spot node pool (`e2-standard-4`)
- Remote Terraform state on GCS
- Argo CD installation on the cluster
- Artifactory OSS via official Helm chart (`charts.jfrog.io`, revision `107.90.x`)
- GitHub Actions CI/CD with deploy/destroy branching
- Fixed PostgreSQL credentials to avoid Helm password-drift failures

### 2.2 Out of scope

- Commercial JFrog licenses / Artifactory Pro features
- Multi-region HA / multi-AZ production topology
- Public Ingress / TLS termination (nginx disabled; ClusterIP access via port-forward)
- Workload Identity Federation for GitHub (JSON SA key used for testing)

### 2.3 Success criteria

- Push to `main` with `state: active` provisions cluster and syncs Artifactory to Healthy
- Artifactory API responds `OK` on `/artifactory/api/system/ping`
- Push with `state: destroy` tears down infrastructure and CI validates `Destroy complete!`

---

## 3. Naming map (important)

| Concept | Value | Role |
|---------|-------|------|
| **GCP project ID** | `projectgcp11` | Cloud billing / resource container |
| **GCP project number** | `522505634222` | GCP numeric ID |
| **GitHub GitOps repo** | [nir351988/TestJFrogGH](https://github.com/nir351988/TestJFrogGH) | Source of truth for IaC + manifests + Actions |
| **Terraform state bucket** | `projectgcp11-tf-state` | GCS backend (`prefix: terraform/state`) |
| **GKE cluster** | `jfrog-gke` | Zone `us-central1-a` |
| **Alternate unused bucket** | `jf-terraform-test-buck` | Exists in GCP; **not** used by this pipeline |

---

## 4. Architecture

### 4.1 High-level flow

```text
┌─────────────────┐     push / workflow_dispatch      ┌──────────────────────┐
│  Developer /    │ ─────────────────────────────────►│  GitHub Actions      │
│  Git (main)     │                                   │  deploy-destroy.yml  │
└────────┬────────┘                                   └──────────┬───────────┘
         │                                                       │
         │ infra-config.yaml                                     │
         │ state: active | destroy                               ▼
         │                                          ┌────────────────────────┐
         │                                          │  Read state            │
         │                                          └──────────┬─────────────┘
         │                         ┌───────────────────────────┴───────────────────────────┐
         │                         │ active                                                │ destroy
         │                         ▼                                                       ▼
         │              terraform init/apply                                    terraform init/destroy
         │                         │                                                       │
         │                         ▼                                                       ▼
         │              GKE + VPC + Spot nodes                                 Validate "Destroy complete!"
         │                         │
         │                         ▼
         │              Install Argo CD + register GH repo (GH_PAT)
         │                         │
         │                         ▼
         │              Apply Artifactory Argo CD Application
         │                         │
         ▼                         ▼
┌─────────────────────────────────────────────┐
│  GKE (jfrog-gke)                            │
│   ├─ argocd/   Argo CD control plane        │
│   └─ jfrog/    Artifactory OSS + PostgreSQL │
└─────────────────────────────────────────────┘
```

### 4.2 Network design

| Resource | Spec |
|----------|------|
| VPC | `jfrog-vpc` (custom, no auto-subnets) |
| Subnet | `jfrog-subnet` — `10.10.0.0/24` in `us-central1` |
| Pods secondary range | `10.20.0.0/16` |
| Services secondary range | `10.30.0.0/20` |
| Master CIDR | `172.16.0.0/28` (private nodes, public control-plane endpoint) |
| Egress | Cloud Router + Cloud NAT |

### 4.3 Compute design

| Item | Value |
|------|-------|
| Cluster type | Zonal GKE |
| Location | `us-central1-a` |
| Node pool | Spot VMs |
| Machine type | `e2-standard-4` (4 vCPU / 16 GiB) |
| Autoscaling | min 1 / max 3 |
| Disk | 50 GB `pd-standard` |

Private nodes keep workloads off public IPs; GitHub Actions reaches the cluster via the **public** control-plane endpoint (`enable_private_endpoint = false`).

### 4.4 Application design

| Component | Detail |
|-----------|--------|
| Chart | `artifactory-oss` from `https://charts.jfrog.io` |
| Target revision | `107.90.x` (resolved e.g. to `107.90.19`) |
| Namespace | `jfrog` |
| Delivery | Argo CD Application (`kubernetes/jfrog-argocd-app.yaml`) |
| Values | Nested under `artifactory:` (OSS chart wraps parent artifactory chart) |
| DB | Bundled PostgreSQL; credentials from `kubernetes/postgresql-secret.yaml` |
| Access | ClusterIP service `artifactory-oss:8082` (nginx LoadBalancer disabled) |

---

## 5. Repository structure

```text
TestJFrogGH/
├── infra-config.yaml                 # Lifecycle switch: active | destroy
├── README.md
├── docs/
│   ├── PROJECT_DOCUMENTATION.md      # This document
│   └── PRESENTATION.html             # Slide deck (open in browser)
├── terraform/
│   ├── main.tf                       # Backend, VPC, GKE, Spot pool
│   ├── variables.tf
│   └── outputs.tf
├── kubernetes/
│   ├── jfrog-argocd-app.yaml       # Argo CD Application
│   ├── jfrog-values.yaml             # Canonical Helm overrides
│   ├── values.yaml                   # Mirror of jfrog-values (valueFiles alias)
│   └── postgresql-secret.yaml        # Fixed DB credentials
└── .github/workflows/
    └── deploy-destroy.yml            # Deploy / destroy orchestration
```

---

## 6. Terraform details

### 6.1 Backend

```hcl
backend "gcs" {
  prefix = "terraform/state"
}
```

Bucket is supplied at init time:

```bash
terraform init -backend-config="bucket=${TF_STATE_BUCKET}"
```

### 6.2 Providers

- Terraform `>= 1.0`
- Google provider `~> 5.0`

### 6.3 Key resources

- `google_project_service` — enable Compute, Container, IAM, CRM APIs
- `google_compute_network` / `subnetwork` / `router` / `nat` / firewall
- `google_container_cluster` — zonal, VPC-native, private nodes, Workload Identity pool
- `google_container_node_pool` — Spot `e2-standard-4`, autoscaling 1–3

### 6.4 Outputs

- `cluster_name`
- `cluster_endpoint` (sensitive)
- `cluster_location`
- `cluster_ca_certificate` (sensitive)
- `network_name`, `subnet_name`

---

## 7. GitHub Actions workflow

**File:** `.github/workflows/deploy-destroy.yml`  
**Triggers:** push to `main` (path-filtered) and `workflow_dispatch`

### 7.1 Required secrets

| Secret | Purpose |
|--------|---------|
| `PROJECT_ID` | GCP project (`projectgcp11`) |
| `TF_STATE_BUCKET` | GCS state bucket (`projectgcp11-tf-state`) |
| `GOOGLE_CREDENTIALS` | SA JSON key for Terraform / gcloud / kubectl |
| `GH_PAT` | PAT for Argo CD Git repository registration |

### 7.2 Job graph

1. **`read-state`** — parse `infra-config.yaml` → output `active` or `destroy`
2. **`deploy`** (if active)
   - Auth to GCP, install `gke-gcloud-auth-plugin` + kubectl
   - `terraform init` / `apply -auto-approve`
   - `get-gke-credentials`
   - Install Argo CD (`stable` manifests, **server-side apply**)
   - Wait for Argo CD components
   - Register GitHub repo secret in Argo CD using `GH_PAT`
   - Apply PostgreSQL secret
   - Inject Helm values into Application and `kubectl apply`
3. **`destroy`** (if destroy)
   - `terraform destroy -auto-approve | tee destroy.log`
   - Fail unless log contains `Destroy complete!`

---

## 8. Argo CD and Artifactory

### 8.1 Why values are injected

The GitHub repo may be private. Multi-source Applications that reference `$values` from Git failed without credentials. The pipeline therefore:

1. Keeps canonical overrides in `jfrog-values.yaml` / `values.yaml`
2. Substitutes them into `helm.values` on the Application at apply time
3. Still registers the repo with Argo CD via `GH_PAT` for future Git-based sources

### 8.2 Resource tuning (Spot node)

| Setting | Value | Rationale |
|---------|-------|-----------|
| Artifactory heap | `-Xms1g -Xmx2g` | Fit in 16 GiB with sidecars + Argo CD |
| Artifactory CPU/mem | 500m–1500m / 2–3 Gi | Constrained single-node budget |
| PostgreSQL | 250m–500m / 512Mi–1Gi | Coexist with Artifactory |
| nginx | disabled | Avoid extra LoadBalancer + pods |
| Optional JF modules | disabled | Reduce CPU/RAM |

### 8.3 PostgreSQL credential strategy

Helm/Bitnami password helpers can regenerate Secrets while an existing PVC retains the old password → CrashLoopBackOff (`password authentication failed`).

**Mitigation:**

- Fixed Secret: `kubernetes/postgresql-secret.yaml`
- Chart uses `existingSecret: artifactory-oss-postgresql`
- Argo CD `ignoreDifferences` on that Secret’s `/data`
- Workflow applies the Secret **before** the Application sync

### 8.4 Accessing Artifactory (test)

```bash
gcloud container clusters get-credentials jfrog-gke \
  --zone us-central1-a --project projectgcp11

kubectl -n jfrog port-forward svc/artifactory-oss 8082:8082
# Browser / curl: http://localhost:8082/artifactory
# Health:        http://localhost:8082/artifactory/api/system/ping
```

Default admin credentials are chart-generated (check Artifactory docs / initial secret for OSS bootstrap). For this test build, validate with the ping endpoint first.

---

## 9. Operational runbooks

### 9.1 Deploy / update

1. Ensure `infra-config.yaml` has `state: active`
2. Commit and push to `main` on `TestJFrogGH` (or run **Actions → Deploy / Destroy → Run workflow**)
3. Monitor: https://github.com/nir351988/TestJFrogGH/actions
4. Verify:

```bash
kubectl -n argocd get application artifactory-oss
kubectl -n jfrog get pods
```

### 9.2 Destroy

1. Set `infra-config.yaml` → `state: destroy`
2. Push to `main`
3. Confirm CI log contains `Destroy complete!`
4. Optionally empty/delete leftover GCS objects if needed (state bucket itself is retained)

### 9.3 Common failures

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| `gke-gcloud-auth-plugin not found` | Missing GKE auth plugin in CI | Install via `setup-gcloud` components (already in workflow) |
| CRD annotation too long | Client-side apply of Argo CD | Use `--server-side --force-conflicts` |
| Artifactory CrashLoop / DB auth | Secret ≠ Postgres PVC password | Re-apply `postgresql-secret.yaml`; recreate PVC only if passwords diverged |
| Application ComparisonError on Git | Missing repo credentials | Ensure `GH_PAT` secret + `repo-github` Argo Secret |

---

## 10. Security notes (test environment)

- Service account JSON key stored as `GOOGLE_CREDENTIALS` (acceptable for lab; prefer WIF in production)
- `GH_PAT` grants Argo CD Git access — rotate when tests end
- Master authorized networks allow `0.0.0.0/0` for CI simplicity — tighten for production
- Postgres passwords live in-repo under `kubernetes/postgresql-secret.yaml` for test repeatability — move to Secret Manager / Sealed Secrets for real environments
- Do not commit local notes files such as `credsandinfo` (gitignored)

---

## 11. Cost considerations

| Lever | Effect |
|-------|--------|
| Spot node pool | Large discount vs on-demand; nodes may be reclaimed |
| Min nodes = 1 | Keeps idle cost low |
| nginx disabled | No LoadBalancer hourly charge |
| Zonal cluster | Cheaper than regional control plane |
| `state: destroy` | Full teardown when idle |

Expect Artifactory + Argo CD + system pods to pressure a single `e2-standard-4`; autoscaler may add a second Spot node under load.

---

## 12. Verification checklist (acceptance)

- [ ] Terraform apply completes without error
- [ ] `kubectl get nodes` shows Ready Spot node(s)
- [ ] Argo CD pods Running in `argocd`
- [ ] Application `artifactory-oss` Health = Healthy
- [ ] `artifactory-oss-0` Ready (e.g. 7/7) and Postgres Ready
- [ ] `GET /artifactory/api/system/ping` returns `OK`
- [ ] Destroy path validates `Destroy complete!`

---

## 13. References

- GitHub repo: https://github.com/nir351988/TestJFrogGH  
- JFrog Helm charts: https://charts.jfrog.io  
- Argo CD install: https://argo-cd.readthedocs.io/  
- GKE Terraform: https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/container_cluster  
- Presentation deck: [docs/PRESENTATION.html](./PRESENTATION.html)

---

## 14. Document history

| Version | Date | Author | Notes |
|---------|------|--------|-------|
| 1.0 | 2026-07-16 | Project team | Initial documentation after successful deploy |
