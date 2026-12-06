# Project C Ingress Setup

This folder installs a **testing-only** public HTTP route for each Project C
AKS environment using the AKS Application Routing managed Gateway API
implementation (`approuting-istio`). It also deploys a small nginx sample
service so the route can be tested end to end.

The managed Gateway API instructions follow the
[AKS Application Routing Gateway API documentation](https://learn.microsoft.com/azure/aks/app-routing-gateway-api).
The retired managed NGINX ingress is intentionally not used; Microsoft support
for it ended in November 2026.

The Gateway controller provisions an external Azure Load Balancer and its
public IP when the `Gateway` resource is accepted. The IP is controller-managed
and may change if the Gateway is deleted and recreated. This folder does not
create a separate static Public IP resource. HTTP on port 80 is enabled by
default; an HTTPS listener template is commented in `gateway.yaml` because it
requires a DNS hostname and certificate.

## Prerequisites

- The selected Project C AKS cluster has been deployed successfully.
- Azure CLI, `kubectl`, and `kubelogin` are installed.
- Azure CLI version **2.86.0 or later** is required by the managed Gateway API
  feature. Check with `az version --query '"azure-cli"' --output tsv`; upgrade
  with `az upgrade` or `brew upgrade azure-cli` before continuing.
- Sign in with the Entra principal configured as the cluster admin:

  ```bash
  az login
  az account set --subscription <project-c-subscription-id>
  ```

- The current public IP is in the AKS API-server authorized range
  (`68.201.190.123/32` by default). If it changes, update
  `api_server_authorized_ranges` in `project-c.json`, run plan/apply, and retry.

## Install for one environment

From the repository root, run the script for each environment:

```bash
bash apps/project-c/Ingress-Setup/setup.sh dev
bash apps/project-c/Ingress-Setup/setup.sh stage
bash apps/project-c/Ingress-Setup/setup.sh prod
```

The script enables the AKS Application Routing Gateway API feature, retrieves
the cluster credentials, configures Azure CLI authentication for `kubectl`,
waits for the Gateway API CRD, and applies the sample service and Gateway
resources.

To run `kubectl` directly after access is granted, retrieve credentials and
configure Entra login:

```bash
az aks get-credentials \
  --resource-group IACC-ProjectC-dev-rg-01 \
  --name projectc-dev-aks-01 \
  --overwrite-existing
kubelogin convert-kubeconfig -l azurecli
kubectl get nodes
```

For stage or prod, replace the resource group and cluster name with the matching
values from `project-c.json`.

Get the Gateway address or watch until Azure assigns it:

```bash
kubectl get gateway project-c-gateway -n ingress-demo -w
```

Then open `http://<gateway-address>/` in a browser. The public route accepts
HTTP from the internet for this test workload. The subnet NSG allows inbound
TCP 80 and 443 from the `Internet` service tag and Azure Load Balancer probes;
virtual-network traffic remains allowed and default outbound rules remain
enabled for AKS control-plane and image-pull dependencies.

To enable HTTPS, provide a DNS hostname and trusted certificate, create the
`app-tls` secret in `ingress-demo` (commands are commented in `gateway.yaml`),
then enable the HTTPS listener and set matching `HTTPRoute.spec.hostnames`.
Port 443 is permitted by the NSG but no HTTPS route is active until that is
configured.

The Kubernetes API endpoint is separate from application ingress and remains
restricted to `68.201.190.123/32`. The configured Entra principal receives the
**Azure Kubernetes Service RBAC Cluster Admin** role for each cluster, which
allows full Kubernetes administration after role-assignment propagation.

## Cleanup

Remove the sample Gateway and app before destroying the AKS infrastructure:

```bash
kubectl delete -f apps/project-c/Ingress-Setup/gateway.yaml
kubectl delete -f apps/project-c/Ingress-Setup/sample-app.yaml
```

The AKS Application Routing feature itself is managed by AKS. Keep this
HTTP-only, publicly reachable configuration for testing; use TLS, DNS,
appropriate source restrictions, and a reviewed production network design
before exposing production applications.
