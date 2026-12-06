# Azure Kubernetes Service

Creates an Azure Kubernetes Service (AKS) cluster with a Linux system node pool
and a separate Linux user node pool. The resource group must already exist.
The cluster uses a system-assigned managed identity and Azure CNI networking.

## Inputs

| Input | Type | Default |
|---|---|---|
| `name` | string | required |
| `resource_group_name` | string | required |
| `location` | string | required |
| `dns_prefix` | string | required |
| `kubernetes_version` | string or null | null (Azure default) |
| `system_node_pool` | object with `name`, `vm_size`, `node_count` | required |
| `user_node_pool` | object with `name`, `vm_size`, `node_count` | required |
| `tags` | map(string) | `{}` |

Pool names must be 1-12 lowercase letters or numbers and start with a letter.
Both pools require a VM size and a positive whole-number node count.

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
  }

  tags = {
    application = "devops-demo"
  }
}
```

The cluster's default pool is configured as a Linux `System` pool; the
additional pool is configured as a Linux `User` pool. Choose a VM size available
for AKS in the target Azure region. Running AKS incurs ongoing control-plane and
compute costs; inspect and approve the real Terraform plan before applying.

## Validation

From the repository root:

```bash
terraform fmt -check -recursive modules/azure-aks
terraform -chdir=modules/azure-aks init -backend=false -input=false
terraform -chdir=modules/azure-aks validate -no-color
terraform -chdir=modules/azure-aks test -no-color
```
