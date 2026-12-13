# Cloud-Native DevSecOps Platform

A Kubernetes platform that combines **GitOps delivery**, **policy-as-code security**, **progressive delivery**, and **observability with alerting**, built entirely from CNCF tools.

Every change reaches the cluster through Git. Unsafe workloads are rejected before they run. New versions roll out gradually behind automated health checks, and engineers see sync drift, application health, and rollout progress on dashboards and in alerts.

## Architecture

```mermaid
flowchart LR
    Dev["Engineer"] -->|git push| Git["GitHub<br/>manifests · policies · dashboards"]
    Git -->|pull & sync| Argo["Argo CD"]

    subgraph K8s["Kubernetes cluster"]
        Argo -->|apply| API["API server"]
        API -->|admission webhook| Kyv["Kyverno<br/>policy-as-code"]
        API --> Apps["Applications"]
        Roll["Argo Rollouts<br/>canary · blue/green"] -->|manages| Apps
        Prom["Prometheus"] -->|scrape| Argo
        Prom -->|scrape| Roll
        Roll -->|analysis query| Prom
        Prom --> Graf["Grafana"]
        Prom -->|firing alerts| AM["Alertmanager"]
    end
```

## Project tasks

The platform is built in six tasks. Each task builds on the previous ones, and Tasks 2–6 each have their own script folder with a README, diagrams, and demo commands.

| Task | Capability | Tools | Scripts and config |
|---|---|---|---|
| **Task 1** | Architecture and design: how GitOps, policy-as-code, progressive delivery, and observability work together | – | This README |
| **Task 2** | GitOps deployment: sync, drift detection, rollback, health monitoring | Argo CD | [`scripts/task2`](scripts/task2/) · [`apps/gitops-app`](apps/gitops-app/) · [`argocd/`](argocd/) |
| **Task 3** | Platform observability and alerting for GitOps drift and application health | Prometheus, Alertmanager, Grafana | [`scripts/task3`](scripts/task3/) · [`monitoring/`](monitoring/) |
| **Task 4** | Security policy enforcement: block unsafe workloads, audit governance rules | Kyverno | [`scripts/task4`](scripts/task4/) · [`policies/`](policies/) |
| **Task 5** | Progressive delivery: canary with automated analysis, and blue/green | Argo Rollouts | [`scripts/task5`](scripts/task5/) · [`apps/canary-app`](apps/canary-app/) · [`apps/blue-green-app`](apps/blue-green-app/) |
| **Task 6** | Deployment observability: rollout phase, canary weight, and analysis results | Prometheus, Grafana | [`scripts/task6`](scripts/task6/) · [`monitoring/`](monitoring/) |

## Features

### GitOps deployment – Argo CD (Task 2)
- Applications are declared in Git ([`argocd/`](argocd/)) and synced to the cluster by Argo CD.
- **Drift detection:** a manual change in the cluster (for example `kubectl scale`) marks the app **OutOfSync**. Syncing restores the state stored in Git.
- **Rollback** to any previous Git revision from the CLI or the UI.
- **Health monitoring:** a failed deployment (bad image, missed progress deadline) marks the app **Degraded**.

### Observability and alerting – Prometheus, Alertmanager, Grafana (Task 3)
- Prometheus scrapes the Argo CD and Argo Rollouts controllers through `ServiceMonitor` resources.
- Alert rules for Argo CD ([`argocd-rules.yaml`](monitoring/prometheus/argocd-rules.yaml)):

  | Alert | Fires when |
  |---|---|
  | `ArgoCDAppOutOfSync` | The live cluster differs from Git (configuration drift) |
  | `ArgoCDAppNotHealthy` | Application health is not Healthy (Degraded, Missing, …) |
  | `ArgoCDAppSyncFailed` | A sync operation failed in the last 5 minutes |
  | `ArgoCDMetricsDown` | Prometheus cannot scrape Argo CD, so the alerts above would be blind |

- Alertmanager groups alerts by name and routes them to team receivers (`argocd-team`, `platform-team`).
- Grafana dashboards are stored in Git as ConfigMaps and loaded automatically:
  - **Argo CD – GitOps Health:** health, sync status, sync operations, reconciliations, application metadata.
  - **Argo Rollouts – Progressive Delivery:** rollout phase, canary traffic weight, AnalysisRun results, pod counts per version.

### Policy-as-code security – Kyverno (Task 4)
Policies are `ValidatingPolicy` resources written in CEL ([`policies/`](policies/)):

| Policy | Mode | Rule |
|---|---|---|
| `disallow-privileged-containers` | **Enforce** | Rejects containers with `privileged: true` |
| `require-resource-limits` | **Enforce** | Rejects containers without CPU and memory limits |
| `require-app-label` | **Audit** | Allows the workload, but records a missing `app` label in a PolicyReport |

Through autogen, the rules also cover Deployments, StatefulSets, DaemonSets, Jobs, and CronJobs, so a non-compliant Deployment is rejected right away.
Compliant and non-compliant examples are in [`policies/tests/`](policies/tests/).

### Progressive delivery – Argo Rollouts (Task 5)
- **Canary** ([`apps/canary-app`](apps/canary-app/)): 20% → manual approval → 40% → **automated analysis** → 60% → 80% → 100%.
  The analysis step queries Prometheus and aborts the rollout automatically if any canary pod becomes unavailable.
- **Blue/Green** ([`apps/blue-green-app`](apps/blue-green-app/)): the new version is served on a preview Service for testing. Promotion switches production traffic at once, and the old version stays available for 30 seconds for an instant rollback.

### Rollout observability (Task 6)
The rollout metrics feed the Grafana dashboard, and the same Prometheus data drives the automated canary analysis. Metrics therefore do more than display a rollout: they decide whether it continues.

## Tech stack

| Component | Version | Installed with |
|---|---|---|
| Kubernetes (Minikube, Docker driver) | v1.37 | `minikube start` |
| Argo CD | v3.6 | manifests |
| kube-prometheus-stack (Prometheus, Alertmanager, Grafana) | chart 94.5.0 | Helm, [`monitoring/values.yaml`](monitoring/values.yaml) |
| Argo Rollouts | v1.10.2 (chart 2.43.12) | Helm, [`argo-rollouts/values.yaml`](argo-rollouts/values.yaml) |
| Kyverno | v1.20.0 (chart 3.10.0) | Helm, [`kyverno/values.yaml`](kyverno/values.yaml) |

## Repository structure

```
├── apps/                    # Application manifests deployed by Argo CD
│   ├── gitops-app/          #   Deployment + Service
│   ├── canary-app/          #   Canary Rollout + AnalysisTemplate
│   └── blue-green-app/      #   Blue/Green Rollout + active / preview Services
├── argocd/                  # Argo CD Application definitions
├── argo-rollouts/           # Helm values for Argo Rollouts
├── kyverno/                 # Helm values for Kyverno
├── monitoring/
│   ├── values.yaml          # Helm values for kube-prometheus-stack
│   ├── prometheus/          # ServiceMonitors, alert and recording rules
│   └── grafana/             # Dashboards (ConfigMaps)
├── policies/                # Kyverno policies
│   └── tests/               # Compliant / non-compliant test workloads
└── scripts/                 # PowerShell automation (see each folder's README)
```

## Getting started

**Prerequisites:** Windows with PowerShell 5.1+, Docker Desktop, Minikube, kubectl, Helm, and the Argo CD CLI, with Argo CD installed in the `argocd` namespace.

```powershell
# Task 2 – start the cluster, connect to Argo CD, create the app
.\scripts\task2\task2-start-env.ps1
.\scripts\task2\task2-argocd-forwarding.ps1
.\scripts\task2\task2-create-app-cli.ps1

# Task 3 – monitoring and alerting
.\scripts\task3\task3-install-monitoring.ps1
.\scripts\task3\task3-port-forward.ps1
kubectl apply -f monitoring/prometheus/ -f monitoring/grafana/   # also covers Task 6 (rollout metrics and dashboard)

# Task 4 – policy-as-code
.\scripts\task4\task4-install-kyverno.ps1
.\scripts\task4\task4-apply-policies.ps1

# Task 5 – progressive delivery
.\scripts\task5\task5-install-rollouts.ps1
.\scripts\task5\task5-create-canary-app.ps1
.\scripts\task5\task5-create-bluegreen-app.ps1
.\scripts\task5\task5-port-forward.ps1
```

Each script prints every command before it runs (`> ...`) and can safely be run again. Shared helpers are in [`scripts/common.ps1`](scripts/common.ps1). Each script folder has its own README with diagrams and demo commands (see [Project tasks](#project-tasks)).

## Web UIs

| UI | URL |
|---|---|
| Argo CD | https://localhost:8080 |
| Prometheus | http://localhost:9090 |
| Grafana (admin / admin) | http://localhost:3000 |
| Alertmanager | http://localhost:9093 |
| Argo Rollouts dashboard | http://localhost:3100 |

## Design notes

- **Metrics that newer versions no longer export.** Argo CD v3 and Argo Rollouts v1.10 do not export `argocd_app_health_status`, `rollout_status_canary_weight`, or `analysis_run_status`. Prometheus recording rules rebuild them from `argocd_app_info`, the replica counts, and `analysis_run_info`.
- **Canary traffic without a service mesh.** Traffic is split by pod count: 5 replicas means each pod carries 20%. The demo UI is opened through `kubectl proxy`, because `kubectl port-forward` sticks to a single pod and would hide the split.
- **Scoped enforcement.** The Kyverno policies only check the `policy-test` namespace, and the platform namespaces are excluded at the webhook level. As a result, a Kyverno outage cannot block Argo CD, monitoring, or Argo Rollouts.
- **Demo-friendly timings.** Scrape interval, rule evaluation, and alert `for` durations are set to 5 seconds, so alerts react within about 20 seconds. Production setups would use longer windows, such as `for: 5m`.
- **Local-only credentials.** The Grafana password in `monitoring/values.yaml` is for a local lab cluster only.
