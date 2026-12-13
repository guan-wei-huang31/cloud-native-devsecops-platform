# Task 6 – Observability for Argo Rollouts with Prometheus + Grafana

Task 6 reuses the monitoring stack from Task 3 (Prometheus + Grafana) and the rollouts from Task 5 (`canary-app`, `blue-green-app`).
It adds four config files and no new scripts: the files are applied with `kubectl apply`, and the web UIs are opened with the Task 3 and Task 5 port-forward scripts.

**Prerequisites:**
- Task 3 is done: `kube-prometheus-stack` is installed.
- Task 5 is done: Argo Rollouts is installed with `controller.metrics.enabled: true`, and both rollouts are deployed.
- `apps/canary-app/analysis-template.yaml` and the `analysis` step in `apps/canary-app/rollout.yaml` are pushed and synced (`argocd app sync canary-app`).

## Flow

```mermaid
flowchart LR
    A["task3-port-forward.ps1<br/>Prometheus :9090 · Grafana :3000"] --> C["kubectl apply<br/>ServiceMonitor · Rules · Dashboard"]
    B["task5-port-forward.ps1<br/>Rollouts dashboard :3100 · app UIs :8001"] --> C
    C --> D["Update a rollout in Git<br/>argocd app sync"]
    D --> E["Watch Grafana<br/>phase · weight · analysis"]
```

How the rollout metrics travel:

```mermaid
flowchart LR
    R["Argo Rollouts controller<br/>:8090 /metrics"] -->|scrape every 5s| P["Prometheus<br/>recording rules"]
    P -->|query| G["Grafana<br/>Argo Rollouts dashboard"]
    P -->|canary-health query| AR["AnalysisRun<br/>Successful → continue<br/>Failed → abort"]
    AR -->|analysis_run_info| R
```

## Config files

| File | Purpose |
|---|---|
| [`monitoring/prometheus/rollouts-servicemonitor.yaml`](../../monitoring/prometheus/rollouts-servicemonitor.yaml) | Scrape the Argo Rollouts controller (`argo-rollouts-metrics:8090`) every 5 s |
| [`monitoring/prometheus/rollouts-rules.yaml`](../../monitoring/prometheus/rollouts-rules.yaml) | Recording rules `rollout_status_canary_weight` and `analysis_run_status` |
| [`monitoring/grafana/rollouts-dashboard.yaml`](../../monitoring/grafana/rollouts-dashboard.yaml) | Grafana dashboard "Argo Rollouts - Progressive Delivery" (8 panels) |
| [`apps/canary-app/analysis-template.yaml`](../../apps/canary-app/analysis-template.yaml) | `canary-health` analysis: asks Prometheus whether any canary pod is unavailable; deployed by Argo CD together with the canary rollout |

## Metrics

| Exam metric | Real metric (Argo Rollouts v1.10) | Source |
|---|---|---|
| `rollout_phase` | `rollout_phase` (deprecated, still exported) and `rollout_info{phase}` | controller |
| `rollout_status_canary_weight` | Not exported, so it is computed: `100 × rollout_info_replicas_updated / rollout_info_replicas_desired` | recording rule |
| `analysis_run_status` | Not exported; it is built from `analysis_run_info{phase}`, which appears only after an AnalysisRun exists | recording rule |

## Usage

```powershell
.\scripts\task3\task3-port-forward.ps1
.\scripts\task5\task5-port-forward.ps1

kubectl apply -f monitoring/prometheus/rollouts-servicemonitor.yaml
kubectl apply -f monitoring/prometheus/rollouts-rules.yaml
kubectl apply -f monitoring/grafana/rollouts-dashboard.yaml
```

Then trigger an update and watch the dashboard:

```powershell
# 1. Change the image in apps/canary-app/rollout.yaml (e.g. yellow -> purple), commit and push
argocd app sync canary-app
kubectl argo rollouts promote canary-app -n canary-app      # continue after the 20% pause

# 2. Change the image in apps/blue-green-app/rollout.yaml, commit and push
argocd app sync blue-green-app
kubectl argo rollouts promote blue-green-app -n blue-green-app
```

## Where to look

| UI | URL | What to show |
|---|---|---|
| Prometheus | http://localhost:9090 | Status → Targets (`argo-rollouts-metrics` UP) · Query `rollout_phase == 1`, `rollout_status_canary_weight`, `analysis_run_status` |
| Grafana | http://localhost:3000/d/argo-rollouts-delivery | Phase color changes, canary weight steps 20 → 100, AnalysisRun Running → Successful |
| Rollouts dashboard | http://localhost:3100 | Steps and revisions, to compare with Grafana |

## What the dashboard shows during an update

| Rollout | Grafana |
|---|---|
| Canary | Phase **Paused** (yellow) at 20% → promote → weight 40 → **AnalysisRun Running → Successful** → 60 → 80 → 100 → **Completed** (green) |
| Blue/Green | Phase **Paused** → available pods double (old + new version) → promote → **Completed** → old pods removed after 30 s |

## Notes

- Prometheus keeps the `namespace` label for the scrape target (`argo-rollouts`), so the namespace of each rollout is stored in `exported_namespace`. The queries in the rules, the dashboard, and the AnalysisTemplate all use `exported_namespace`.
- The canary weight is based on pod counts because no ingress or service mesh is used: 1 of 5 pods on the new version means 20% of the traffic.
- AnalysisRuns are kept with the rollout history (`revisionHistoryLimit: 3`), so `analysis_run_status` keeps showing data after the first canary update.
