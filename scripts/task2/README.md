# Task 2 – Cluster Management with Argo CD

Scripts that start the local environment, connect to Argo CD, and create the `gitops-app` Application.
Every script prints each command (`> ...`) before running it, so the terminal output shows which CLI produced each result.
All scripts load the shared helpers from [`../common.ps1`](../common.ps1).

## Flow

```mermaid
flowchart LR
    A["task2-start-env.ps1<br/>Docker → Minikube → Argo CD pods"] --> B["task2-argocd-forwarding.ps1<br/>port-forward :8080 → argocd login"]
    B --> C["task2-create-app-cli.ps1<br/>argocd app create gitops-app"]
    C --> D["Demo in Argo CD<br/>sync · drift · rollback · health"]
```

GitOps workflow shown in the demo:

```mermaid
flowchart LR
    Git["Git repo<br/>apps/gitops-app"] -->|desired state| Argo["Argo CD"]
    Argo -->|sync| K8s["Kubernetes cluster"]
    K8s -->|live state| Argo
```

## Scripts

| Script | What it does | Verifies |
|---|---|---|
| `task2-start-env.ps1` | Starts Docker Desktop and Minikube if needed, then waits for the node and the Argo CD pods to be Ready. Skips anything already running. | `kubectl get nodes`, `namespaces`, `pods -n argocd` |
| `task2-argocd-forwarding.ps1` | Port-forwards `svc/argocd-server` to `https://localhost:8080` and runs `argocd login` with the initial admin password (hidden in the output). | `argocd repo list`, `argocd cluster list` |
| `task2-create-app-cli.ps1` | Creates the `gitops-app` Application (manual sync, path `apps/gitops-app`) and skips this step if the app already exists. | `argocd app get gitops-app` |

## Usage

```powershell
.\scripts\task2\task2-start-env.ps1
.\scripts\task2\task2-argocd-forwarding.ps1          # -Port 8443 to use another port
.\scripts\task2\task2-create-app-cli.ps1
```

## Demo commands (after the scripts)

| Step | Command |
|---|---|
| Sync | `argocd app sync gitops-app` |
| Simulate drift | `kubectl scale deployment gitops-app -n gitops-app --replicas=5` |
| Detect drift | `argocd app get gitops-app` (Sync Status: OutOfSync) |
| Correct drift | `argocd app sync gitops-app` |
| Rollback | `argocd app history gitops-app` → `argocd app rollback gitops-app <ID>` |
| Health failure | Commit an invalid image tag in `apps/gitops-app/deployment.yaml` → sync → Degraded (`progressDeadlineSeconds: 10`) |
