# Azure Kubernetes Service

Creates an Azure Kubernetes Service (AKS) cluster with a Linux system node pool
and a separate Linux user node pool. The resource group must already exist.
The subscription must have the `Microsoft.ManagedIdentity` resource provider
registered before deployment. Resource-provider registration is a
subscription-wide prerequisite and is managed outside this reusable module;
register it once through an Azure administrator rather than importing or
managing it as an AKS module resource.
The cluster uses a user-assigned control-plane identity, Azure CNI Overlay, and
Microsoft Entra authentication with Azure RBAC. The control-plane identity gets
Network Contributor on the provided node subnet; the configured Entra principal
gets the Azure Kubernetes Service Cluster User and RBAC Cluster Admin roles.

## Inputs

| Input | Type | Default |
|---|---|---|
| `name` | string | required |
| `resource_group_name` | string | required |
| `location` | string | required |
| `dns_prefix` | string | required |
| `kubernetes_version` | string or null | null (Azure default) |
| `system_node_pool` | object with `name`, `vm_size`, `node_count` | required |
| `user_node_pool` | object with `name`, `vm_size`, `node_count`, `min_count`, `max_count` | required |
| `subnet_id` | string | required |
| `api_server_authorized_ip_ranges` | list(string) | required; empty disables the authorized-range restriction |
| `admin_principal_object_id` | Entra object ID (GUID) | required |
| `tags` | map(string) | `{}` |

Pool names must be 1-12 lowercase letters or numbers and start with a letter.
Both pools require a VM size and a positive whole-number node count. The user
pool always has autoscaling enabled; its `min_count`, `node_count`, and
`max_count` must be whole numbers satisfying
`1 <= min_count <= node_count <= max_count`. Terraform ignores changes to the
live user-pool node count so it does not revert changes made by the AKS
cluster autoscaler.

## Example

```hcl
module "aks" {
  source = "../../../../modules/azure-aks"

  name                = "devops-demo-dev-aks-01"
  resource_group_name = module.resource_group.name
  location            = module.resource_group.location
  dns_prefix          = "devops-demo-dev-aks"

  system_node_pool = {
    name       = "system"
    vm_size    = "Standard_D2s_v5"
    node_count = 1
  }

  user_node_pool = {
    name       = "user"
    vm_size    = "Standard_D2s_v5"
    node_count = 1
    min_count  = 1
    max_count  = 2
  }

  subnet_id = module.subnet.id
  api_server_authorized_ip_ranges = ["203.0.113.10/32"]
  admin_principal_object_id       = "00000000-0000-0000-0000-000000000000"

  tags = {
    application = "devops-demo"
  }
}
```

The cluster's default pool is configured with Ubuntu Linux as a `System` pool;
the additional pool is Linux `User`. Nodes use Azure CNI Overlay with pod and
service CIDRs `172.16.0.0/16` and `172.20.0.0/16`; ensure these ranges do not
overlap the VNet or networks connected to it. The public Kubernetes API is restricted to the supplied authorized ranges.
An empty `api_server_authorized_ip_ranges` list omits the authorized-ranges
profile and exposes the public API endpoint to all source IPs; use only when
that network exposure is intentional. Run `az aks get-credentials`,
then `kubelogin convert-kubeconfig -l azurecli`, and use `kubectl`; access is
granted by the cluster-admin role assignment after Azure RBAC propagation.
Local Kubernetes accounts are disabled so access uses Microsoft Entra
authentication. The identity running Terraform must be permitted to create the
Network Contributor and AKS RBAC Cluster Admin role assignments at their
respective scopes.
Choose a VM size available for AKS in the target Azure region. Running AKS
incurs ongoing control-plane and compute costs; inspect and approve the real
Terraform plan before applying.

## Validation

From the repository root:

```bash
terraform fmt -check -recursive modules/azure-aks
terraform -chdir=modules/azure-aks init -backend=false -input=false
terraform -chdir=modules/azure-aks validate -no-color
terraform -chdir=modules/azure-aks test -no-color
```
