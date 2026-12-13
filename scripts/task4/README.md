# Task 4 – Security Policy Enforcement with Kyverno

Scripts that install Kyverno, apply three security policies, and test that unsafe workloads are blocked.
Every script prints each command (`> ...`) before running it, and all of them load the shared helpers from [`../common.ps1`](../common.ps1).

**Prerequisite:** run `task2-start-env.ps1` so the cluster is running.

## Flow

```mermaid
flowchart LR
    A["task4-install-kyverno.ps1<br/>Helm: Kyverno"] --> B["task4-apply-policies.ps1<br/>3 policies + policy-test ns"]
    B --> C["task4-test-policies.ps1<br/>deny → fix → audit → report → cleanup"]
```

How Kyverno checks a request:

```mermaid
flowchart LR
    U["kubectl apply<br/>(namespace policy-test)"] --> API["Kubernetes API server"]
    API -->|admission webhook| K["Kyverno"]
    K -->|"Deny policy violated"| X["❌ Rejected<br/>nothing is created"]
    K -->|"Audit policy violated"| W["✅ Created<br/>fail in PolicyReport"]
    K -->|"all policies pass"| OK["✅ Created<br/>pass in PolicyReport"]
```

## Policies

All three are `ValidatingPolicy` resources (`policies.kyverno.io/v1`, rules written in CEL). The older `ClusterPolicy` kind is deprecated in Kyverno v1.20.

| File | Policy | Mode | Rule |
|---|---|---|---|
| [`policies/disallow-privileged.yaml`](../../policies/disallow-privileged.yaml) | `disallow-privileged-containers` | **Deny** (Enforce) | No container may set `securityContext.privileged: true` |
| [`policies/require-resource-limits.yaml`](../../policies/require-resource-limits.yaml) | `require-resource-limits` | **Deny** (Enforce) | Every container must set `limits.cpu` and `limits.memory` |
| [`policies/require-labels.yaml`](../../policies/require-labels.yaml) | `require-app-label` | **Audit** | The `app` label is required; violations are only reported |

- The policies apply to Pods and, through autogen, to Deployments, StatefulSets, DaemonSets, Jobs, and CronJobs. A bad Deployment is therefore rejected right away.
- **Scope: only the `policy-test` namespace is checked** (`namespaceSelector: In [policy-test]`). The policies therefore cannot affect the platform (Argo CD, monitoring, Argo Rollouts) or the apps from Tasks 2, 5, and 6. In addition, [`kyverno/values.yaml`](../../kyverno/values.yaml) keeps the platform namespaces away from the Kyverno webhook entirely.

## Test manifests (`policies/tests/`)

| File | App | Problem | Result |
|---|---|---|---|
| `bad-privileged.yaml` | payment-service | `privileged: true` | ❌ Rejected |
| `bad-no-limits.yaml` | payment-service | No CPU or memory limits | ❌ Rejected |
| `good-deployment.yaml` | payment-service | Both problems fixed | ✅ Created |
| `bad-no-label.yaml` | fraud-detection | No `app` label | ✅ Created, reported as **fail** |

## Scripts

| Script | What it does |
|---|---|
| `task4-install-kyverno.ps1` | Installs (or upgrades) `kyverno/kyverno` with Helm. The chart is pinned to **3.10.0** (Kyverno v1.20.0). The script checks that `ValidatingPolicy` v1 is available, which needs Kyverno v1.17.0 or newer, then lists the pods, CRDs, and admission webhooks. |
| `task4-apply-policies.ps1` | Applies the 3 policies, waits until they are ready, lists them, and creates the `policy-test` namespace. |
| `task4-test-policies.ps1` | `-Mode deny`: applies the 2 bad manifests. Each one counts as rejected only if kubectl fails **and** the error is a Kyverno admission denial **and** it names the expected policy.<br/>`-Mode fix`: applies the corrected app, which is created.<br/>`-Mode audit`: applies the app without the label, which is allowed.<br/>`-Mode report`: waits until both apps are running, payment-service passes all 3 policies, and fraud-detection fails `require-app-label`, then shows the results.<br/>`-Mode cleanup`: deletes `policy-test`. |

## Usage

```powershell
.\scripts\task4\task4-install-kyverno.ps1
.\scripts\task4\task4-apply-policies.ps1

.\scripts\task4\task4-test-policies.ps1 -Mode deny
.\scripts\task4\task4-test-policies.ps1 -Mode fix
.\scripts\task4\task4-test-policies.ps1 -Mode audit
.\scripts\task4\task4-test-policies.ps1 -Mode report
.\scripts\task4\task4-test-policies.ps1 -Mode cleanup
```

## Reports and logs

| Command | Shows |
|---|---|
| `kubectl get validatingpolicy` | The policies and their actions (Deny / Audit) |
| `kubectl get policyreport -A` | Pass / fail per resource in every namespace |
| `kubectl get policyreport -n policy-test -o yaml` | The detailed result of each policy |
| `kubectl logs -n kyverno deploy/kyverno-admission-controller` | Admission controller logs |

## Notes

- **PolicyReports take about 1 minute to appear** after a resource is created. They are written in the background by the reports controller.
- **Audit vs Enforce:** a new rule usually starts in Audit mode, so you can see how many workloads would break. You switch it to Deny once those workloads are fixed.
- PolicyReports exist only for `policy-test`, because the other namespaces are outside the policy scope.
