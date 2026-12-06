# DevOps Demo AKS

The devops-demo Terraform root creates an AKS cluster in the selected
environment's default resource group by calling `modules/azure-aks`. Each
configured environment (dev, qa, stage, and prod) has its own cluster.

Each cluster has:

- A Linux Ubuntu system node pool (`system`), one `Standard_D2s_v5` node.
- A separate Linux user node pool (`user`), one `Standard_D2s_v5` node.
- A system-assigned managed identity and Azure CNI networking.
- No pinned Kubernetes version; Azure selects its current default.

The resource group is created by the shared `modules/azure-resource-group`
module. Cluster names, DNS prefixes, and pool sizing are configured in
`devops-demo.json`; `devops-demo.example.json` shows the dev configuration
shape.

## Plan and deploy

Use the **Terraform Deploy** workflow with application `devops-demo` and the
intended environment. Run `plan`, review the plan and costs, then apply only
the exact reviewed plan using its workflow run ID. The workflow uses a separate
Terraform state key per application and environment.

AKS incurs ongoing compute and related Azure charges. The current configuration
creates clusters in all four environments, with two one-node pools per cluster.
Do not apply without reviewing the real plan and confirming the VM size is
available in the selected region.

## Local checks

From the repository root:

```bash
jq empty apps/devops-demo/devops-demo.json apps/devops-demo/devops-demo.example.json
terraform fmt -check -recursive modules/azure-aks
terraform -chdir=modules/azure-aks init -backend=false -input=false
terraform -chdir=modules/azure-aks validate -no-color
terraform -chdir=modules/azure-aks test -no-color
terraform -chdir=apps/devops-demo/infrastructure/tf init -backend=false -input=false
terraform -chdir=apps/devops-demo/infrastructure/tf validate -no-color
terraform -chdir=apps/devops-demo/infrastructure/tf test -no-color
```
