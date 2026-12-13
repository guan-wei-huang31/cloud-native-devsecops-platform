# Task 5 – Progressive Delivery with Argo Rollouts

Scripts that install Argo Rollouts, deploy one Canary app and one Blue/Green app through Argo CD, and open the dashboard and app UIs.
Every script prints each command (`> ...`) before running it, and all of them load the shared helpers from [`../common.ps1`](../common.ps1).

**Prerequisites:**
- The Task 2 scripts have been run: the cluster is running and `argocd login` is done.
- The app manifests are committed **and pushed**, because Argo CD reads them from GitHub.

## Flow

```mermaid
flowchart LR
    A["task5-install-rollouts.ps1<br/>Helm: controller + CRDs<br/>kubectl plugin"] --> B["task5-create-canary-app.ps1<br/>task5-create-bluegreen-app.ps1<br/>argocd app create + sync"]
    B --> C["task5-port-forward.ps1<br/>dashboard :3100 · app UIs :8001"]
    C --> D["Update image in Git<br/>argocd app sync<br/>pause · promote · abort"]
```

Canary – traffic moves to the new version in steps:

```mermaid
flowchart LR
    S0["blue 100%"] --> S1["20% new<br/>⏸ pause"]
    S1 -->|promote| S2["40%"]
    S2 --> S3["analysis<br/>(Prometheus)"]
    S3 -->|Successful| S4["60% → 80%"]
    S4 --> S5["new 100%<br/>Completed"]
    S3 -->|Failed| X["abort<br/>back to stable"]
```

Blue/Green – the new version is tested on the preview Service, then switched at once:

```mermaid
flowchart LR
    U["Update image"] --> P["New version on<br/>blue-green-preview<br/>(active stays on old)"]
    P -->|promote| A["blue-green-active<br/>→ new version"]
    A --> D["Old version removed<br/>after 30 s"]
    A -.->|undo within 30 s| R["Rollback to old"]
```

## Scripts

| Script | What it does |
|---|---|
| `task5-install-rollouts.ps1` | Installs (or upgrades) `argo/argo-rollouts` with Helm using [`argo-rollouts/values.yaml`](../../argo-rollouts/values.yaml). It downloads `kubectl-argo-rollouts.exe` if missing, then lists the pods, services, and CRDs. |
| `task5-create-canary-app.ps1` | Checks that `apps/canary-app` is pushed, then runs `argocd app create canary-app` (skipped if it already exists), syncs, and waits for the Rollout to become Healthy. |
| `task5-create-bluegreen-app.ps1` | The same steps for `apps/blue-green-app`, and also shows the active and preview Services. |
| `task5-port-forward.ps1` | Starts the Rollouts dashboard on `:3100` and `kubectl proxy` on `:8001` in the background, then samples `/color` to show which version answers. |

## Manifests

| File | Purpose |
|---|---|
| [`apps/canary-app/rollout.yaml`](../../apps/canary-app/rollout.yaml) | Canary Rollout with 5 replicas: 20% → pause → 40% → analysis → 60% → 80% → 100% |
| [`apps/canary-app/service.yaml`](../../apps/canary-app/service.yaml) | One Service for stable and canary pods; traffic is split by pod count |
| [`apps/canary-app/analysis-template.yaml`](../../apps/canary-app/analysis-template.yaml) | `canary-health` analysis step, queried from Prometheus (Task 6) |
| [`apps/blue-green-app/rollout.yaml`](../../apps/blue-green-app/rollout.yaml) | Blue/Green Rollout with 2 replicas, manual promote, and `scaleDownDelaySeconds: 30` |
| [`apps/blue-green-app/service-active.yaml`](../../apps/blue-green-app/service-active.yaml) / [`service-preview.yaml`](../../apps/blue-green-app/service-preview.yaml) | Production Service and preview Service |
| [`argocd/canary-app.yaml`](../../argocd/canary-app.yaml) / [`argocd/blue-green-app.yaml`](../../argocd/blue-green-app.yaml) | Declarative Argo CD Applications (same result as the create scripts) |

## Usage

```powershell
.\scripts\task5\task5-install-rollouts.ps1
.\scripts\task5\task5-create-canary-app.ps1
.\scripts\task5\task5-create-bluegreen-app.ps1
.\scripts\task5\task5-port-forward.ps1
```

## Demo commands

Trigger an update: change `image: argoproj/rollouts-demo:<color>` in the rollout manifest, commit and push, and then run `argocd app sync <app>`.
The available colors are blue, yellow, green, red, purple, and orange.

| Step | Canary (`-n canary-app`) | Blue/Green (`-n blue-green-app`) |
|---|---|---|
| Watch | `kubectl argo rollouts get rollout canary-app -n canary-app --watch` | `kubectl argo rollouts get rollout blue-green-app -n blue-green-app --watch` |
| Pause | `kubectl argo rollouts pause canary-app -n canary-app` | – |
| Resume / Promote | `kubectl argo rollouts promote canary-app -n canary-app` (or **Promote** in the dashboard) | `kubectl argo rollouts promote blue-green-app -n blue-green-app` (or **Promote** in the dashboard) |
| Abort | `kubectl argo rollouts abort canary-app -n canary-app` | `kubectl argo rollouts abort blue-green-app -n blue-green-app` |
| Rollback | – | `kubectl argo rollouts undo blue-green-app -n blue-green-app` |

## Where to look

| UI | URL |
|---|---|
| Rollouts dashboard | http://localhost:3100 |
| Canary app | http://localhost:8001/api/v1/namespaces/canary-app/services/canary-app:80/proxy/ |
| Blue/Green active | http://localhost:8001/api/v1/namespaces/blue-green-app/services/blue-green-active:80/proxy/ |
| Blue/Green preview | http://localhost:8001/api/v1/namespaces/blue-green-app/services/blue-green-preview:80/proxy/ |
| Argo CD | https://localhost:8080 (health shows **Suspended** while a rollout is paused) |

## Notes

- **Use `kubectl proxy` for the app UIs, not `kubectl port-forward`.** `port-forward svc/...` connects to a single pod, so the page always shows one color. Through `kubectl proxy`, the API server picks a pod for every request, so the page shows the real canary split.
- **The Rollouts dashboard has no Pause button.** To pause, use `kubectl argo rollouts pause`, or the **Pause** action on the Rollout resource in the Argo CD UI. To resume, use **Promote**.
- **Background processes stop after a reboot or `minikube stop`.** If `:3100` or `:8001` does not open, re-run `task5-port-forward.ps1`.
- **The canary weight is based on pod counts** because no ingress or service mesh is used: with 5 replicas, each new pod is 20% of the traffic.
