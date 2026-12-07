# Task 3 – Alerting for Argo CD with Prometheus + Alertmanager

Scripts that install the monitoring stack, open its web UIs, and trigger the Argo CD alerts.
Every script prints each command (`> ...`) before running it, and all of them load the shared helpers from [`../common.ps1`](../common.ps1).

**Prerequisite:** run the Task 2 scripts first. The cluster must be running, `argocd login` must be done, and `gitops-app` must be Synced + Healthy.

## Flow

```mermaid
flowchart LR
    A["task3-install-monitoring.ps1<br/>Helm: Prometheus + Alertmanager + Grafana"] --> B["task3-port-forward.ps1<br/>:9090 · :3000 · :9093"]
    B --> C["kubectl apply<br/>ServiceMonitor · Rules · Dashboard"]
    C --> D["task3-trigger-alerts.ps1<br/>drift · delete · restore"]
```

How an alert travels:

```mermaid
flowchart LR
    Argo["Argo CD<br/>:8082 /metrics"] -->|scrape every 5s| Prom["Prometheus<br/>alert rules"]
    Prom -->|query| Graf["Grafana<br/>dashboard"]
    Prom -->|firing alerts| AM["Alertmanager<br/>receiver: argocd-team"]
```

## Scripts

| Script | What it does |
|---|---|
| `task3-install-monitoring.ps1` | Installs (or upgrades) `kube-prometheus-stack` with Helm using [`monitoring/values.yaml`](../../monitoring/values.yaml), then lists the release, pods, services, and CRDs. |
| `task3-port-forward.ps1` | Opens Prometheus `:9090`, Grafana `:3000` (admin / admin), and Alertmanager `:9093` in the background, then checks each health endpoint. |
| `task3-trigger-alerts.ps1` | `-Mode drift`: scales the live Deployment to 5 replicas → **ArgoCDAppOutOfSync**.<br/>`-Mode delete`: deletes the Deployment + Service → **ArgoCDAppNotHealthy**.<br/>`-Mode restore`: runs `argocd app sync` to restore the state in Git. |

## Config files (applied with kubectl)

| File | Purpose |
|---|---|
| [`monitoring/prometheus/argocd-servicemonitor.yaml`](../../monitoring/prometheus/argocd-servicemonitor.yaml) | Scrape Argo CD metrics (8082 application controller, 8083 server) |
| [`monitoring/prometheus/argocd-rules.yaml`](../../monitoring/prometheus/argocd-rules.yaml) | Alert rules (NotHealthy, OutOfSync, SyncFailed, MetricsDown) and the `argocd_app_health_status` recording rule |
| [`monitoring/grafana/argocd-dashboard.yaml`](../../monitoring/grafana/argocd-dashboard.yaml) | Grafana dashboard "Argo CD - GitOps Health" (health, sync, metadata panels) |

## Usage

```powershell
.\scripts\task3\task3-install-monitoring.ps1
.\scripts\task3\task3-port-forward.ps1

kubectl apply -f monitoring/prometheus/argocd-servicemonitor.yaml
kubectl apply -f monitoring/prometheus/argocd-rules.yaml
kubectl apply -f monitoring/grafana/argocd-dashboard.yaml

.\scripts\task3\task3-trigger-alerts.ps1 -Mode drift     # alert fires in ~20 s
.\scripts\task3\task3-trigger-alerts.ps1 -Mode restore
.\scripts\task3\task3-trigger-alerts.ps1 -Mode delete
.\scripts\task3\task3-trigger-alerts.ps1 -Mode restore
```

## Where to look

| UI | URL | What to show |
|---|---|---|
| Prometheus | http://localhost:9090 | Status → Targets (argocd-metrics UP) · Query `argocd_app_info` · Alerts (Pending → Firing) |
| Grafana | http://localhost:3000/d/argocd-gitops-health | Health / Sync panels change color |
| Alertmanager | http://localhost:9093 | Alert under receiver `argocd-team` (refresh the page) |

## Notes

- Argo CD v3 does not export `argocd_app_health_status`. Health and sync status are labels on `argocd_app_info`, so a recording rule rebuilds the old metric name.
- Argo CD marks the app **Missing** only when *all* of its resources are deleted. That is why `-Mode delete` removes both the Deployment and the Service.
- Timings are short for the demo (scrape every 5 s, evaluate every 5 s, `for: 5s`). In production, use longer values such as `for: 5m`.
