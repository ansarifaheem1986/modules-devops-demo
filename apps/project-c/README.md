# Project C Terraform app

Project C manages one Azure resource group per environment by reusing the shared
`modules/azure-resource-group` module. The **dev**, **stage**, and **prod**
environments each create a VNet, subnet, AKS cluster, and Linux system/user
node pools. The subnet module also creates and associates the NSG used by AKS.
QA is intentionally not configured.

## Files and responsibilities

| File | Purpose |
|---|---|
| `project-c.json` | Per-environment subscription, resource-group, VNet, subnet, NSG, AKS, node-pool, and API allowlist settings used by the deploy workflow. |
| `project-c.example.json` | Starter configuration with a placeholder subscription ID. |
| `infrastructure/tf/main.tf` | Creates each environment's VNet/subnet/NSG and AKS cluster in the matching resource group. |
| `infrastructure/tf/variables.tf` | Restricts environments to dev/stage/prod and validates Project C group, network, and AKS inputs. |
| `infrastructure/tf/versions.tf` | Pins Terraform/AzureRM and configures the Azure Storage backend. |
| `infrastructure/tf/outputs.tf` | Exposes resource-group, VNet, subnet, NSG, AKS, and cluster-admin role-assignment details. |
| `infrastructure/tf/tests/` | Mocked tests cover AKS and environment-specific network wiring. |
| `Ingress-Setup/` | AKS managed Gateway API setup, sample HTTP application, and public Gateway/HTTPRoute manifests. |
| `.github/workflows/terraform-deploy.yml` | Plans, uploads/downloads a saved plan, applies it, or destroys Project C's selected environment. |
| `.github/workflows/terraform-ci.yml` | Formats, initializes, tests, and validates Project C. |

## Environment and state configuration

Every environment's `resource_groups.default` must have a matching key in
`resource_group_settings`, with `create: true` and an explicit location. The
deploy workflow fails early if that mapping is missing.

| Environment | Resource group | Terraform state key |
|---|---|---|
| dev | `IACC-ProjectC-dev-rg-01` | `project-c-dev.tfstate` |
| stage | `IACC-ProjectC-stage-rg-01` | `project-c-stage.tfstate` |
| prod | `IACC-ProjectC-prod-rg-01` | `project-c-prod.tfstate` |

Each environment creates its VNet, subnet, NSG, and AKS cluster in its matching
resource group:

| Environment | VNet | Subnet | NSG | AKS |
|---|---|---|---|---|
| dev | `projectc-vnet-01` | `projectc-subnet-01` | `projectc-dev-aks-nsg` | `projectc-dev-aks-01` |
| stage | `projectc-vnet-stage-01` | `projectc-subnet-stage-01` | `projectc-stage-aks-nsg` | `projectc-stage-aks-01` |
| prod | `projectc-vnet-prod-01` | `projectc-subnet-prod-01` | `projectc-prod-aks-nsg` | `projectc-prod-aks-01` |

For dev, Terraform explicitly passes `IACC-ProjectC-dev-rg-01` as the resource
group to the VNet/subnet/NSG module and to the AKS cluster and control-plane
identity. The resource-placement test checks each of those resource-group
values against the dev default resource group.

Azure AKS also creates a separate **AKS-managed node resource group**
(`MC_<cluster-resource-group>_<cluster-name>_<region>`) for platform-managed
resources such as VM scale sets, load balancers, and the ingress Gateway's
public IP. The ingress public IP is provisioned when the managed Gateway
controller accepts the Kubernetes `Gateway`; it is not a standalone IP
Terraform resource and may be in that AKS-managed resource group, not
`IACC-ProjectC-dev-rg-01`. The Project C NSG, VNet, subnet, AKS cluster, and
control-plane identity are in the configured Project C resource group.

These environments intentionally use overlapping address spaces. Keep their
VNets isolated; do not peer them or route traffic between them unless their
address plans are changed to non-overlapping ranges.

All clusters use one Ubuntu Linux system node and one Linux user node, each
`Standard_D2s_v5`. The API endpoint is public but restricted to
`68.201.190.123/32`. Microsoft Entra ID is enabled with Azure RBAC, and the
principal configured by object ID
`da45dc58-166f-4dde-a109-775375cf65c3` receives the **Azure Kubernetes Service
Cluster User** and **Azure Kubernetes Service RBAC Cluster Admin** roles on
every cluster. The Cluster User role permits `az aks get-credentials`; the
Cluster Admin role provides full Kubernetes authorization. From that laptop, use
`az aks get-credentials`, `kubelogin convert-kubeconfig -l azurecli`, then
`kubectl`. Update the API CIDR if the laptop's public IP changes.

The subnet NSG explicitly permits Azure Load Balancer probes and virtual
network traffic, and allows public inbound TCP 80/443 for Gateway ingress.
Default outbound rules remain enabled for AKS control-plane and image-pull
dependencies. The Kubernetes API uses a separate IP allowlist.

The Gateway controller provisions a public IP for its external Gateway. The
test Gateway accepts public HTTP. See [Ingress-Setup](./Ingress-Setup/README.md)
for feature enablement, test manifests, endpoint discovery, and cleanup. Use
TLS and a reviewed, restricted design before exposing production workloads.

The GitHub Actions service principal used for Terraform must be able to create
role assignments: Network Contributor on the AKS subnet and the two AKS RBAC
roles on each cluster. An Azure administrator should grant it **Role Based
Access Control Administrator** at the Project C resource-group scope (rather
than Owner at subscription scope). For dev, the scope is
`/subscriptions/<subscription-id>/resourceGroups/IACC-ProjectC-dev-rg-01`.
Repeat for the stage and prod resource groups if those environments will also
be deployed. In the reported failure, the GitHub Actions service principal's
object ID is `d3375ec1-05f4-472c-bdfa-e86a3777099a`. An Azure administrator
should run the following after signing in to the correct subscription:

```bash
SUBSCRIPTION_ID="$(jq -r '.environments.dev.subscription_id' apps/project-c/project-c.json)"
DEV_RESOURCE_GROUP="IACC-ProjectC-dev-rg-01"
DEPLOYMENT_SP_OBJECT_ID="d3375ec1-05f4-472c-bdfa-e86a3777099a"
SCOPE="/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/${DEV_RESOURCE_GROUP}"

az role assignment create \
  --assignee-object-id "$DEPLOYMENT_SP_OBJECT_ID" \
  --assignee-principal-type ServicePrincipal \
  --role "Role Based Access Control Administrator" \
  --scope "$SCOPE"

az role assignment list \
  --assignee "$DEPLOYMENT_SP_OBJECT_ID" \
  --scope "$SCOPE" \
  --include-inherited \
  --query "[?roleDefinitionName=='Role Based Access Control Administrator'].{role:roleDefinitionName,scope:scope}" \
  --output table
```

Use the **service principal object ID** shown as `object id` in the Azure
authorization error, not the application/client ID. Confirm the verification
command shows the role on the Project C dev resource-group scope, wait for
Azure RBAC propagation, then generate and review a **new Terraform plan**
before applying. If the role is already listed but the 403 persists, check
that the workflow is authenticating as this same object ID and that the grant
has no restrictive condition preventing role assignments. Running the local
ingress setup script also requires permission to update the selected AKS
resource.

The current Azure role-assignment listing shows this deployment service
principal has a subscription-level **Owner** assignment with an ABAC condition,
not an unrestricted Owner grant. That condition restricts assigning or
deleting the Owner, User Access Administrator, and Role Based Access Control
Administrator roles. The failed operation requests **Network Contributor**,
which is not one of those listed role IDs; if the same 403 continues, have an
Azure administrator inspect the failed `Microsoft.Authorization/roleAssignments/write`
event and the workflow's authenticated principal. Do not change the module to
grant Network Contributor to the deployment principal: the required subnet
assignment is for the AKS control-plane identity.

The dev system and user pools use `Standard_D2s_v4` because East US currently
has no `standardDSv5Family` vCPU quota in the configured subscription. Azure
reported `standardDSv4Family` with 10 vCPUs available when checked. Stage and
prod remain configured for `Standard_D2s_v5`; request enough East US DSv5 quota
before deploying those environments, or choose another approved VM size with
available quota. Recheck quotas and regional SKU availability before applying.
Review the compute and Azure-managed public Gateway load balancer costs for
each environment.

The configuration carries forward the subscription ID and `eastus` region from
the Project B template. Confirm these are correct for Project C before running
a real plan. Never store service-principal credentials or storage keys in the
JSON files.

## Recorded implementation steps

1. **Created the app folder:** used the Project B Terraform layout under
   `apps/project-c/`.
2. **Renamed configuration files:** use `project-c.json` and
   `project-c.example.json`.
3. **Set Project C metadata and environments:** configured Project C tags and
   separate dev, stage, and prod groups. Each default group name exactly matches
   its creation-settings map key.
4. **Updated input validation:** only dev, stage, and prod are allowed; group
   names must follow `IACC-ProjectC-<environment>-rg-NN`.
5. **Reused the shared module:** the source remains
   `../../../../modules/azure-resource-group`, valid from this Terraform root.
6. **Connected deployment:** the workflow reads Project C's JSON, runs from
   Project C's Terraform root, uses `project-c-<environment>.tfstate`, and
   stores/downloads plan artifacts from Project C's directory.
7. **Added CI coverage:** formatting, initialization, and mocked Terraform
   tests cover Project C network and AKS integration.
8. **Added managed network creation:** Project C supplies VNet address spaces
   to the subnet module, which creates the VNet before its subnet and associated
   NSG in each environment.
9. **Added AKS and owner access:** each environment uses the AKS module with
   Linux system/user pools, Azure RBAC Cluster Admin assignment, and the
   laptop-IP-restricted public API endpoint.
10. **Added test ingress:** `Ingress-Setup/` enables the AKS-managed Gateway API
   and deploys a public HTTP test route.
11. **Validated locally:** formatting, JSON checks, backend-free initialization,
   Terraform validation, and mocked tests are run as described below. Live
   deployment has been attempted, but successful Azure deployment must still be
   confirmed from the GitHub Actions run and Azure resource inventory.

## Local checks

Run these commands from the repository root:

```bash
jq empty apps/project-c/project-c.json apps/project-c/project-c.example.json
terraform fmt -check -recursive apps/project-c/infrastructure/tf
terraform -chdir=apps/project-c/infrastructure/tf init -backend=false -input=false
terraform -chdir=apps/project-c/infrastructure/tf validate -no-color
terraform -chdir=apps/project-c/infrastructure/tf test -no-color
```

## Deployment

### Console steps for dev

Run these commands from the repository root on branch `project-c`. Terraform
uses the repository's **Terraform Deploy** GitHub Actions workflow and remote
state; ingress is enabled from your terminal after Terraform succeeds.

1. **Check the selected configuration and subscription:**

   ```bash
   jq empty apps/project-c/project-c.json
   SUBSCRIPTION_ID="$(jq -r '.environments.dev.subscription_id' apps/project-c/project-c.json)"
   DEV_RESOURCE_GROUP="$(jq -r '.environments.dev.resource_groups.default' apps/project-c/project-c.json)"
   printf 'Subscription: %s\nResource group: %s\n' "$SUBSCRIPTION_ID" "$DEV_RESOURCE_GROUP"
   ```

2. **Have a subscription administrator confirm provider registration.**
   Provider registration is subscription-wide and is not managed by the AKS
   module. Check both namespaces:

   ```bash
   az login
   az account set --subscription "$SUBSCRIPTION_ID"
   az account show --query id --output tsv
   az provider show --namespace Microsoft.ManagedIdentity --query registrationState --output tsv
   az provider show --namespace Microsoft.ContainerService --query registrationState --output tsv
   ```

   The account ID printed must match `$SUBSCRIPTION_ID`. If either provider
   reports `NotRegistered`, a subscription administrator runs the matching
   registration command, for example:

   ```bash
   az provider register --namespace Microsoft.ManagedIdentity
   az provider register --namespace Microsoft.ContainerService
   ```

   Registration is asynchronous. Re-run `az provider show` for each namespace
   and continue only after both report `Registered`. Do not rerun deployment
   while either namespace is still `Registering`.

3. **Ensure the deployment service principal can create role assignments.**
   The dev resource group must exist before granting the role at its scope. If
   it does not exist yet, first create it through a reviewed Terraform
   deployment using an identity authorized to create the resource group. Once
   it exists, an Azure administrator authorized to grant roles runs:

   ```bash
   DEPLOYMENT_SP_OBJECT_ID="d3375ec1-05f4-472c-bdfa-e86a3777099a"
   SCOPE="/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/${DEV_RESOURCE_GROUP}"

   az ad sp show \
     --id "$DEPLOYMENT_SP_OBJECT_ID" \
     --query '{objectId:id,appId:appId,displayName:displayName}' \
     --output json

   az role assignment create \
     --assignee-object-id "$DEPLOYMENT_SP_OBJECT_ID" \
     --assignee-principal-type ServicePrincipal \
     --role "Role Based Access Control Administrator" \
     --scope "$SCOPE"

   az role assignment list \
     --assignee "$DEPLOYMENT_SP_OBJECT_ID" \
     --scope "$SCOPE" \
     --include-inherited \
     --query "[?roleDefinitionName=='Role Based Access Control Administrator'].{role:roleDefinitionName,scope:scope}" \
     --output table
   ```

   Verify the listed scope is the dev resource group and allow time for role
   propagation. In the earlier error, the service principal has a conditional
   subscription Owner grant, so an administrator with authority to grant this
   role may need to perform the assignment. If Terraform still reports
   `Microsoft.Authorization/roleAssignments/write`, stop and have an
   administrator inspect the Azure authorization event and workflow identity.

4. **Create and review a new dev plan:**

   ```bash
   gh auth status
   gh workflow run terraform-deploy.yml --ref project-c \
     -f application=project-c \
     -f environment=dev \
     -f action=plan
   gh run list --workflow terraform-deploy.yml --branch project-c --limit 5
   ```

   Open the new plan run, confirm it succeeded, and review its Terraform plan.
   Record that successful plan run's ID. It should include the dev resource
   group, `projectc-vnet-01`, `projectc-subnet-01`, the subnet NSG, AKS
   cluster, control-plane identity, and required role assignments. Do not apply
   if any resource is in an unexpected group or the plan includes unexpected
   changes.
   If a previous apply failed or the configuration changed, always create a new
   plan; do not reuse an older saved plan.

5. **Apply that exact reviewed plan.** Keep the branch/commit unchanged between
   plan and apply. Enter the run ID from the successful plan above:

   ```bash
   read -r -p "Successful plan run ID: " PLAN_RUN_ID
   gh workflow run terraform-deploy.yml --ref project-c \
     -f application=project-c \
     -f environment=dev \
     -f action=apply \
     -f plan_run_id="$PLAN_RUN_ID"
   gh run list --workflow terraform-deploy.yml --branch project-c --limit 5
   ```

   Watch the new apply run in GitHub and confirm it succeeds before continuing.
   The workflow downloads that plan artifact and verifies the application,
   environment, source commit, and run ID. If this check fails, create a fresh
   plan on the current commit and apply using its run ID.

6. **Enable ingress and provision its public address from your terminal.**
   Azure CLI **2.86.0 or later**, `kubectl`, and `kubelogin` are required.
   Check the version and upgrade with `az upgrade` if it is older than 2.86.0;
   then sign in as the configured Entra cluster administrator:

   ```bash
   az version --query '"azure-cli"' --output tsv
   az upgrade
   az version --query '"azure-cli"' --output tsv
   az login
   az account set --subscription "$SUBSCRIPTION_ID"
   az account show --query '{subscription:id,name:name}' --output table
   bash apps/project-c/Ingress-Setup/setup.sh dev
   ```

   The setup script enables AKS managed Gateway API, retrieves kubeconfig,
   applies the sample service and Gateway, waits for an address, and prints the
   HTTP endpoint. Check it with:

   ```bash
   kubectl get gateway project-c-gateway --namespace ingress-demo
   kubectl get gatewayclass approuting-istio
   ```

   Verify Terraform-managed resources are in the dev resource group and locate
   the ingress IP:

   ```bash
   az group show --name "$DEV_RESOURCE_GROUP" --query '{name:name,location:location}' --output table
   az network vnet show \
     --resource-group "$DEV_RESOURCE_GROUP" \
     --name projectc-vnet-01 \
     --query '{name:name,resourceGroup:resourceGroup,provisioningState:provisioningState}' \
     --output table
   az network nsg show \
     --resource-group "$DEV_RESOURCE_GROUP" \
     --name projectc-dev-aks-nsg \
     --query '{name:name,resourceGroup:resourceGroup,provisioningState:provisioningState}' \
     --output table
   az aks show \
     --resource-group "$DEV_RESOURCE_GROUP" \
     --name projectc-dev-aks-01 \
     --query '{name:name,resourceGroup:resourceGroup,provisioningState:provisioningState,nodeResourceGroup:nodeResourceGroup}' \
     --output table
   AKS_NODE_RESOURCE_GROUP="$(az aks show \
     --resource-group "$DEV_RESOURCE_GROUP" \
     --name projectc-dev-aks-01 \
     --query nodeResourceGroup --output tsv)"
   az network public-ip list \
     --resource-group "$AKS_NODE_RESOURCE_GROUP" \
     --query '[].{name:name,ipAddress:ipAddress,provisioningState:provisioningState}' \
     --output table
   ```

   The application-routing public IP is created by the AKS-managed controller,
   not by Terraform, and can be in the AKS `MC_*` managed node resource group.
   This is an Azure-managed exception to Project C resource-group placement;
   Terraform-managed app resources remain in `IACC-ProjectC-dev-rg-01`.

## After the successful dev deployment

The Terraform apply completed successfully in GitHub Actions run
[47672033466](https://github.com/ansarifaheem1986/modules-devops-demo/actions/runs/47672033466).
The Terraform-managed dev resources are configured in
`IACC-ProjectC-dev-rg-01`. The next steps are to connect to AKS, enable the
managed Gateway API, deploy the sample route, and verify its public endpoint.

### 1. Prepare Azure CLI and sign in

The managed Gateway setup requires Azure CLI **2.86.0 or later**, plus
`kubectl` and `kubelogin`. Check the installed version first. If installed
through Homebrew, upgrade it with `brew upgrade azure-cli`; otherwise use
`az upgrade`.

```bash
az version --query '"azure-cli"' --output tsv
```

If installed through Homebrew:

```bash
brew upgrade azure-cli
```

Otherwise:

```bash
az upgrade
```

Then sign in and select the Project C subscription:

```bash
az login
az account set --subscription ca96aa9c-57ea-4595-972b-15cf344b72e3
az account show --query '{subscription:id,name:name}' --output table
```

Confirm the selected subscription is the Project C subscription and the CLI
version is at least 2.86.0 before running the ingress setup.

### 2. Connect to the dev cluster

```bash
az aks show \
  --resource-group IACC-ProjectC-dev-rg-01 \
  --name projectc-dev-aks-01 \
  --query '{name:name,state:provisioningState,resourceGroup:resourceGroup,nodeResourceGroup:nodeResourceGroup}' \
  --output table

az aks get-credentials \
  --resource-group IACC-ProjectC-dev-rg-01 \
  --name projectc-dev-aks-01 \
  --overwrite-existing

kubelogin convert-kubeconfig -l azurecli
kubectl get nodes -o wide
kubectl get pods --all-namespaces
```

The configured Entra principal must be the one used by `az login` and have
received the AKS Cluster User and Cluster Admin role assignments. If
authorization is denied immediately after the Terraform apply, wait for Azure
RBAC propagation and retry.

### 3. Enable managed ingress and deploy the sample app

From the repository root on the `project-c` branch:

```bash
bash apps/project-c/Ingress-Setup/setup.sh dev
```

The script enables the AKS Application Routing Gateway API, retrieves cluster
credentials, installs the sample nginx workload, creates the Gateway and
HTTPRoute, then waits for and prints the HTTP endpoint. It will stop early if
the Azure CLI version is below 2.86.0.

### 4. Verify the Gateway and public endpoint

```bash
kubectl get gatewayclass approuting-istio
kubectl get gateway project-c-gateway --namespace ingress-demo --watch
```

When the Gateway receives an address, stop the watch with `Ctrl+C`, then test
the printed address:

```bash
curl -i http://<gateway-address>/
```

You should receive the sample nginx page. To inspect the Azure-side ingress
IP, query the AKS-managed node resource group:

```bash
AKS_NODE_RESOURCE_GROUP="$(az aks show \
  --resource-group IACC-ProjectC-dev-rg-01 \
  --name projectc-dev-aks-01 \
  --query nodeResourceGroup --output tsv)"

az network public-ip list \
  --resource-group "$AKS_NODE_RESOURCE_GROUP" \
  --query '[].{name:name,ipAddress:ipAddress,state:provisioningState}' \
  --output table
```

The ingress controller creates/manages the public IP after the Gateway is
accepted. It is not a standalone Terraform resource and can reside in the AKS
`MC_*` managed node resource group rather than the Project C resource group.
The current listener is public HTTP for testing only; configure DNS and TLS,
review exposure and source restrictions, before using it for production.

### 5. Continue operations safely

- Check the GitHub apply run and Azure inventory if you need to verify deployed
  state. Don’t rerun `az provider register` now that both required providers
  report `Registered`.
- Deploy stage or prod only after checking their quota. They still use
  `Standard_D2s_v5`, and the configured East US DSv5 quota was zero. Create and
  review a separate plan for each environment before applying.
- To remove only the sample ingress workload (not the AKS cluster), run:

  ```bash
  kubectl delete -f apps/project-c/Ingress-Setup/gateway.yaml
  kubectl delete -f apps/project-c/Ingress-Setup/sample-app.yaml
  ```

- Do not run Terraform `destroy` unless you intend to delete the selected
  environment's infrastructure and have reviewed that destroy plan.



=============================================================================

Post first apply failed then run the below commands and make sure your SP have the owner access to the subscription. 


SUBSCRIPTION_ID="ca96aa9c-57ea-4595-972b-15cf344b72e3"
DEV_RESOURCE_GROUP="IACC-ProjectC-dev-rg-01"
DEPLOYMENT_SP_OBJECT_ID="d3375ec1-05f4-472c-bdfa-e86a3777099a"
SCOPE="/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/${DEV_RESOURCE_GROUP}"

az account set --subscription "$SUBSCRIPTION_ID"

az ad sp show \
  --id "$DEPLOYMENT_SP_OBJECT_ID" \
  --query '{objectId:id,appId:appId,displayName:displayName}' \
  --output json

az role assignment create \
  --assignee-object-id "$DEPLOYMENT_SP_OBJECT_ID" \
  --assignee-principal-type ServicePrincipal \
  --role "Role Based Access Control Administrator" \
  --scope "$SCOPE"


  az role assignment list \
  --assignee "$DEPLOYMENT_SP_OBJECT_ID" \
  --scope "$SCOPE" \
  --include-inherited \
  --query "[?roleDefinitionName=='Role Based Access Control Administrator'].{role:roleDefinitionName,scope:scope}" \
  --output table

  az account set --subscription ca96aa9c-57ea-4595-972b-15cf344b72e3

az provider show \
  --namespace Microsoft.ContainerService \
  --query registrationState \
  --output tsv

az provider register --namespace Microsoft.ContainerService

az provider show \
  --namespace Microsoft.ContainerService \
  --query registrationState \
  --output tsv

  az provider show \
  --namespace Microsoft.ContainerService \
  --query registrationState \
  --output tsv

az provider show --namespace Microsoft.ContainerService --query registrationState --output tsv

###OUTPUTL: Registered

Run a new Project C dev Terraform plan.
Review it to confirm it targets the expected resources and resource group.
Apply that exact plan.





=================================================================================

1.Upgrade/check Azure CLI. The managed Gateway API setup needs Azure CLI 2.86.0 or later, plus kubectl and kubelogin. If Azure CLI was installed with Homebrew, run brew upgrade azure-cli; otherwise use az upgrade. Then verify with:

az version --query '"azure-cli"' --output tsv

2.Sign in and select the Project C subscription:

az login
az account set --subscription ca96aa9c-57ea-4595-972b-15cf344b72e3
az account show --query '{subscription:id,name:name}' --output table


3.Connect to AKS and verify access:

az aks get-credentials \
  --resource-group IACC-ProjectC-dev-rg-01 \
  --name projectc-dev-aks-01 \
  --overwrite-existing

kubelogin convert-kubeconfig -l azurecli
kubectl get nodes -o wide
kubectl get pods --all-namespaces

4. Set up public test ingress from the repository root on branch project-c:

bash apps/project-c/Ingress-Setup/setup.sh dev

The script enables the AKS-managed Gateway API and deploys a sample app and HTTP route.

5.Verify the Gateway and test its endpoint:

kubectl get gatewayclass approuting-istio
kubectl get gateway project-c-gateway --namespace ingress-demo --watch

When an address appears, stop watching with Ctrl+C, then test:
curl -i http://<gateway-address>/

