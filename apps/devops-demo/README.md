# DevOps Demo Terraform app

The devops-demo Terraform root manages its configured resource groups using the
shared `modules/azure-resource-group` module. AKS is not configured in this
app. The AKS module is intentionally not called here; its active integration is
in Project C, where it is wired to that environment's VNet subnet and access
settings.

The JSON files contain the per-environment subscription and resource-group
settings. `devops-demo.example.json` is a starter template with a placeholder
subscription ID.

## Local checks

From the repository root:

```bash
jq empty apps/devops-demo/devops-demo.json apps/devops-demo/devops-demo.example.json
terraform -chdir=apps/devops-demo/infrastructure/tf init -backend=false -input=false
terraform -chdir=apps/devops-demo/infrastructure/tf validate -no-color
terraform -chdir=apps/devops-demo/infrastructure/tf test -no-color
```
