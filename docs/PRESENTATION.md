---
marp: true
title: Automated GKE + Artifactory OSS
paginate: true
theme: default
style: |
  section { font-size: 28px; }
  h1 { color: #0f172a; }
  h2 { color: #0d9488; }
  code { background: #f1f5f9; }
---

# Automated GKE & JFrog Artifactory OSS

**GCP project:** projectgcp11  
**GitHub repo:** TestJFrogGH  
**State bucket:** projectgcp11-tf-state  
**License model:** Artifactory OSS (free)

GitOps lab: Terraform → GKE Spot → Argo CD → Artifactory OSS

---

## Agenda

1. Problem & goals
2. Naming map (GCP vs GitHub)
3. Architecture
4. Terraform / networking / GKE
5. Argo CD + Helm
6. GitHub Actions lifecycle
7. Cost, security, demo

---

## Problem & goals

**Problem:** Repeatable lab for Artifactory on GKE without manual setup; clean teardown when idle.

**Goals**
- IaC for VPC + GKE
- GitOps for Artifactory OSS
- One-file lifecycle switch (`infra-config.yaml`)
- Low cost via Spot nodes

**Non-goals:** Commercial license, multi-region HA, full prod hardening

---

## Naming map

| Layer | Name | Purpose |
|-------|------|---------|
| GCP project | `projectgcp11` | Cloud resources |
| GitHub repo | `TestJFrogGH` | GitOps + Actions |
| State bucket | `projectgcp11-tf-state` | Terraform state |
| Cluster | `jfrog-gke` | Zonal GKE |

> ProjectGCP11 = GCP · TestJFrogGH = GitHub — both required.

---

## Architecture (happy path)

```
Push to main (state: active)
  → GitHub Actions
  → terraform apply
  → Install Argo CD + register repo (GH_PAT)
  → Apply Artifactory Application
  → Namespace jfrog: Artifactory OSS + PostgreSQL
```

Destroy path: `state: destroy` → `terraform destroy` → validate `Destroy complete!`

---

## Infrastructure highlights

- VPC `jfrog-vpc`, subnet `10.10.0.0/24`
- Private GKE nodes + Cloud NAT
- Spot pool: `e2-standard-4`, min 1 / max 3
- Zone `us-central1-a`
- GCS backend prefix `terraform/state`

---

## GitOps delivery

- Chart: `artifactory-oss` @ `107.90.x` from charts.jfrog.io
- Values nested under `artifactory:`
- nginx disabled (no LoadBalancer)
- Fixed Postgres Secret + `existingSecret`
- Values injected into Application at CI apply time

---

## CI secrets & triggers

**Secrets:** `PROJECT_ID`, `TF_STATE_BUCKET`, `GOOGLE_CREDENTIALS`, `GH_PAT`

**Triggers:** push to `main` (path filters) · `workflow_dispatch`

**Control file**

```yaml
state: active   # deploy
# state: destroy  # tear down
```

---

## Cost & security (test)

**Cost:** Spot VMs · min 1 node · no nginx LB · destroy when idle

**Security (lab):** SA JSON in Actions · GH_PAT for Argo Git · tighten master auth / WIF for prod

---

## Demo checklist

1. `state: active` → run workflow
2. Application Healthy in Argo CD
3. Pods Ready in `jfrog`
4. Port-forward `:8082`
5. Ping `/artifactory/api/system/ping` → OK
6. Optional destroy validation

---

## Thank you / Questions

**Docs:** `docs/PROJECT_DOCUMENTATION.md`  
**HTML deck:** `docs/PRESENTATION.html`  
**Repo:** github.com/nir351988/TestJFrogGH
