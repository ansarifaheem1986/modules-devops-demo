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
| `infrastructure/tf/outputs.tf` | Exposes resource-group, network, AKS, runner egress, and role-assignment details. |
| `infrastructure/tf/tests/` | Mocked tests cover AKS, runner egress allowlisting, and environment-specific network wiring. |
| `modules/azure-github-runner/` | Creates the shared private GitHub Actions runner VM, dedicated subnet, NSG, static NAT Gateway, and egress IP. |
| `Ingress-Setup/` | AKS managed Gateway API setup, sample HTTP application, and public Gateway/HTTPRoute manifests. |
| `helm/spring-boot-devops-demo/` | Helm chart for the Spring Boot demo image, health probes, ClusterIP Service, and Gateway API HTTPRoute. |
| `.github/workflows/terraform-deploy.yml` | Plans, uploads/downloads a saved plan, applies it, or destroys Project C's selected environment. |
| `.github/workflows/deploy-project-c-spring-app.yml` | Manually deploys a public Docker Hub image to the selected Project C AKS cluster with Helm. |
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

Each environment starts its Linux user node pool at one node and enables the
AKS cluster autoscaler with a minimum of one and maximum of two nodes. The
system node pool remains fixed at one Ubuntu Linux node. Dev uses
`Standard_D2s_v4`; stage and prod use `Standard_D2s_v5`. Scaling can increase
compute cost and requires available regional VM-family quota; the earlier
stage/prod DSv5 quota limitation still applies. The API endpoint is public but restricted to
`68.201.190.123/32` for administrator access. Microsoft Entra ID is enabled with Azure RBAC, and the
principal configured by object ID
`da45dc58-166f-4dde-a109-775375cf65c3` receives the **Azure Kubernetes Service
Cluster User** and **Azure Kubernetes Service RBAC Cluster Admin** roles on
every cluster. The Cluster User role permits `az aks get-credentials`; the
Cluster Admin role provides full Kubernetes authorization. From that laptop, use
`az aks get-credentials`, `kubelogin convert-kubeconfig -l azurecli`, then
`kubectl`. Update the API CIDR if the laptop's public IP changes.

### Private GitHub Actions deployment runner

GitHub-hosted runners cannot connect to the AKS API because it is restricted to
approved IP ranges. Project C uses one private Ubuntu runner VM in the dev VNet
for deployments to all three AKS environments. It has no public IP; its
dedicated subnet uses a static NAT Gateway egress IP. Terraform adds that
static IP to the public API allowlist of dev, stage, and prod. The runner
workflow uses the `self-hosted`, `linux`, `x64`, and `project-c-aks` labels.

The VM, NAT Gateway, and Standard public IP incur ongoing Azure charges.
Review and approve the Terraform plan before applying. The runner is
persistent: allow only trusted workflows and do not run untrusted pull-request
code on it.

1. Generate an SSH key locally. Keep the private key on your computer; only
   publish the `.pub` key:

   ```bash
   mkdir -p "$HOME/.ssh"
   ssh-keygen -t ed25519 -C project-c-github-runner \
     -f "$HOME/.ssh/project-c-github-runner"
   ```

2. In **modules-devops-demo → Settings → Environments → dev → Environment
   variables**, add `RUNNER_SSH_PUBLIC_KEY` with the contents of
   `~/.ssh/project-c-github-runner.pub`. Do not add the private key to GitHub
   or the repository.

3. From an authorized checkout, create and review a new dev Terraform plan:

   ```bash
   gh workflow run terraform-deploy.yml \
     --repo ansarifaheem1986/modules-devops-demo \
     --ref project-c \
     -f application=project-c \
     -f environment=dev \
     -f action=plan
   ```

   Review the plan for one private runner VM, a dedicated subnet, a NAT
   Gateway, a static public IP, and the dev AKS API allowlist change. The
   `project-c` GitHub Environment's Azure secrets must be configured for this
   Terraform workflow.

4. Apply the exact reviewed plan using its successful plan run ID:

   ```bash
   read -r -p "Successful Project C dev plan run ID: " PLAN_RUN_ID
   gh workflow run terraform-deploy.yml \
     --repo ansarifaheem1986/modules-devops-demo \
     --ref project-c \
     -f application=project-c \
     -f environment=dev \
     -f action=apply \
     -f plan_run_id="$PLAN_RUN_ID"
   ```

   The workflow summary prints the runner's private IP and static NAT egress
   IP. Wait for cloud-init to finish before registering the runner.

5. Add the same static egress IP to stage and prod AKS by creating and applying
   a fresh Terraform plan for each environment. Their `project-c.json` runner
   settings look up the dev NAT public IP and include it in each API allowlist.
   Do this before using the shared runner for stage or prod deployments.

6. In GitHub, open **Settings → Actions → Runners → New self-hosted runner**,
   select Linux x64, and create a repository registration token. It is
   short-lived; use it immediately. From a terminal where `gh` and `az` are
   authenticated, register the private VM through Azure Run Command:

   ```bash
   az account set --subscription \
     "$(jq -r '.environments.dev.subscription_id' apps/project-c/project-c.json)"
   RUNNER_TOKEN="$(gh api --method POST \
     repos/ansarifaheem1986/modules-devops-demo/actions/runners/registration-token \
     --jq .token)"
   trap 'unset RUNNER_TOKEN' EXIT

   az vm run-command invoke \
     --resource-group IACC-ProjectC-dev-rg-01 \
     --name projectc-gh-runner-01 \
     --command-id RunShellScript \
     --scripts @modules/azure-github-runner/register-runner.sh \
     --parameters "$RUNNER_TOKEN"
   ```

   The script installs the runner as a service with label `project-c-aks`.
   Check **Settings → Actions → Runners** and wait for it to show **Idle**.
   Do not paste the short-lived token into source files or commit it.

7. Push the deployment workflow revision that targets the self-hosted labels,
   then dispatch the Spring Boot deployment. The deployment job will wait for
   the runner if it is offline or not registered.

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
- To remove the Helm-managed Spring Boot app but keep its Gateway and namespace:

  ```bash
  helm uninstall spring-boot-demo-dev --namespace ingress-demo
  ```

- `sample-app.yaml` creates the `ingress-demo` namespace. Deleting that
  manifest also deletes the namespace and every resource in it, including the
  Gateway and any Helm release, so do not use it as an app-only cleanup step.
- Do not run Terraform `destroy` unless you intend to delete the selected
  environment's infrastructure and have reviewed that destroy plan.



## Deploying the Spring Boot demo application

The source application is
[spring-boot-devops-demo](https://github.com/ansarifaheem1986/spring-boot-devops-demo).
Its CI workflow builds Docker images tagged `latest` and with the source
commit SHA, then pushes them to Docker Hub. This repository contains the Helm
chart and a GitHub Actions workflow that can be manually dispatched or called
reusably to deploy one of those tags to Project C AKS. The chart installs a
two-replica Deployment, ClusterIP Service,
health probes, and a Gateway API `HTTPRoute` in the existing `ingress-demo`
namespace.

### GitHub settings to configure

In the **spring-boot-devops-demo** source repository, configure these Actions
secrets because its existing CI workflow needs them to publish images:

| Secret | Value |
|---|---|
| `DOCKERHUB_USERNAME` | Docker Hub account that owns the public image repository. |
| `DOCKERHUB_TOKEN` | Docker Hub access token with permission to push the image. |

In the **modules-devops-demo** deployment repository, configure:

**Repository variable**

| Variable | Example value |
|---|---|
| `SPRING_BOOT_IMAGE_REPOSITORY` | `<dockerhub-username>/spring-boot-devops-demo` (repository name only; no tag). It must match the Docker Hub username/repository used by the source CI workflow and be public for anonymous pulls. |

**GitHub Environment variables** (Settings → Environments). Create `dev`,
`stage`, and `prod` environments as needed:

| Environment | `AKS_RESOURCE_GROUP` | `AKS_CLUSTER_NAME` |
|---|---|---|
| `dev` | `IACC-ProjectC-dev-rg-01` | `projectc-dev-aks-01` |
| `stage` | `IACC-ProjectC-stage-rg-01` | `projectc-stage-aks-01` |
| `prod` | `IACC-ProjectC-prod-rg-01` | `projectc-prod-aks-01` |

Add these **Actions secrets** to each environment used for deployment (or as
repository secrets if using the same service principal in all environments):

| Secret | Value |
|---|---|
| `AZURE_CREDENTIALS` | Service-principal JSON expected by `azure/login@v2`, containing `clientId`, `clientSecret`, `subscriptionId`, and `tenantId`. |
| `AZURE_CLIENT_ID` | Azure service principal application/client ID. |
| `AZURE_CLIENT_SECRET` | Secret credential for that service principal. |
| `AZURE_TENANT_ID` | Microsoft Entra tenant ID. |
| `AZURE_SUBSCRIPTION_ID` | Project C subscription ID. |

`AZURE_CREDENTIALS` is required by `azure/login@v2`; the separate client ID
and secret are also used by `kubelogin`. Keep the JSON secret formatted like
this, substituting the same values stored in the separate secrets:

```json
{
  "clientId": "<AZURE_CLIENT_ID>",
  "clientSecret": "<AZURE_CLIENT_SECRET>",
  "subscriptionId": "<AZURE_SUBSCRIPTION_ID>",
  "tenantId": "<AZURE_TENANT_ID>"
}
```

The service principal must also be authorized to access Kubernetes. A
subscription/resource-group Contributor role by itself does not grant
Kubernetes RBAC. An Azure administrator can grant AKS Cluster User and AKS
RBAC Cluster Admin on the selected cluster. In an administrator's shell, set
`AZURE_CLIENT_ID` to the same application/client ID saved in the GitHub secret,
then run:

```bash
SUBSCRIPTION_ID="ca96aa9c-57ea-4595-972b-15cf344b72e3"
RESOURCE_GROUP="IACC-ProjectC-dev-rg-01"
CLUSTER_NAME="projectc-dev-aks-01"
AZURE_CLIENT_ID="<GitHub AZURE_CLIENT_ID value>"
DEPLOYMENT_SP_OBJECT_ID="$(az ad sp show --id "$AZURE_CLIENT_ID" --query id --output tsv)"
CLUSTER_ID="$(az aks show \
  --subscription "$SUBSCRIPTION_ID" \
  --resource-group "$RESOURCE_GROUP" \
  --name "$CLUSTER_NAME" \
  --query id --output tsv)"

az role assignment create \
  --assignee-object-id "$DEPLOYMENT_SP_OBJECT_ID" \
  --assignee-principal-type ServicePrincipal \
  --role "Azure Kubernetes Service Cluster User Role" \
  --scope "$CLUSTER_ID"

az role assignment create \
  --assignee-object-id "$DEPLOYMENT_SP_OBJECT_ID" \
  --assignee-principal-type ServicePrincipal \
  --role "Azure Kubernetes Service RBAC Cluster Admin" \
  --scope "$CLUSTER_ID"
```

Repeat with the stage/prod cluster IDs if deploying to those environments.
The deployment workflow uses service-principal authentication through
`kubelogin`; no Docker Hub login secret is needed by the deploy workflow when
the image is public.

### Build the image, then deploy it

1. Push or merge the application source to `main`, or manually run its
   **Spring Boot CI/CD** workflow in the source repository. Wait for the
   workflow to finish successfully; it must publish both `latest` and the
   source commit SHA image tags.
2. Resolve the full source commit SHA. For the latest commit on `main`:

   ```bash
   IMAGE_TAG="$(gh api repos/ansarifaheem1986/spring-boot-devops-demo/commits/main --jq .sha)"
   printf 'Image tag: %s\n' "$IMAGE_TAG"
   ```

3. Before deploying, ensure the ingress Gateway exists in the `ingress-demo`
   namespace. If it has not been installed yet, follow
   [Ingress-Setup](./Ingress-Setup/README.md) and run its `setup.sh dev` step.
   The deploy workflow will remove only the old `sample-web` Deployment,
   Service, and HTTPRoute; it preserves the namespace and Gateway.
4. From this repository's `project-c` branch, dispatch the
   **Deploy Spring Boot app to Project C AKS** workflow. Choose `dev` and enter
   the full image tag (prefer the source commit SHA; `latest` is mutable):

   ```bash
   gh workflow run deploy-project-c-spring-app.yml \
     --repo ansarifaheem1986/modules-devops-demo \
     --ref project-c \
     -f environment=dev \
     -f version="$IMAGE_TAG"
   gh run list \
     --repo ansarifaheem1986/modules-devops-demo \
     --workflow deploy-project-c-spring-app.yml \
     --branch project-c \
     --limit 5
   ```

5. Watch the run and confirm image preflight, AKS authentication, Helm upgrade,
   and rollout verification succeed. The workflow outputs the Gateway
   endpoint. Verify the app directly:

   ```bash
   kubectl get deployment,service,httproute --namespace ingress-demo
   kubectl rollout status deployment/spring-boot-demo-dev-spring-boot-devops-demo \
     --namespace ingress-demo
   curl -i http://<gateway-address>/
   curl -i "http://<gateway-address>/welcome?name=ProjectC"
   ```

The deployment workflow can be manually triggered and uses GitHub Environment
protection/approval rules if configured. A caller of the reusable workflow
must grant `contents: read` and `deployments: write`, pass the four Azure
secrets above, and provide matching repository/environment variables. The
source image must be anonymously
pullable: the workflow checks `docker manifest inspect` before changing the
cluster and stops with an error if the repository/tag is private or missing.
The source repo's existing Kubernetes manifest names
`tausifaa/spring-boot-devops-demo`, but its CI uses the `DOCKERHUB_USERNAME`
secret to construct the actual pushed repository. Set the deployment
`SPRING_BOOT_IMAGE_REPOSITORY` variable to that actual repository; verify it is
public in Docker Hub before running the deployment. An anonymous pull check of
the manifest's current `tausifaa/spring-boot-devops-demo` name returned 401, so
that candidate image may be private or may not match the repository actually
pushed by CI. The workflow intentionally fails its public-image preflight
until the correct public image repository and tag are configured.

The workflow supports stage and prod by selecting their GitHub environments
and AKS variables. Those AKS clusters must already exist and be healthy, the
deployment identity must have the cluster roles above, and VM quota must be
available. Stage and prod are still configured for `Standard_D2s_v5`, for
which East US quota was previously observed as zero.


===============================================================================

## Appended deployment command notes

These are the operator commands supplied during the Project C dev deployment,
reformatted into separate shell blocks so they can be run safely. Start at the
repository root. Provider registration and role assignment require an Azure
administrator with the corresponding subscription/RBAC permissions.

### Select and verify the Project C subscription

```bash
SUBSCRIPTION_ID="ca96aa9c-57ea-4595-972b-15cf344b72e3"
DEV_RESOURCE_GROUP="IACC-ProjectC-dev-rg-01"
DEPLOYMENT_SP_OBJECT_ID="d3375ec1-05f4-472c-bdfa-e86a3777099a"
SCOPE="/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/${DEV_RESOURCE_GROUP}"

az account set --subscription "$SUBSCRIPTION_ID"
az account show --query '{subscription:id,name:name}' --output table
```

### Check required Azure resource providers

```bash
az provider show \
  --namespace Microsoft.ManagedIdentity \
  --query registrationState \
  --output tsv

az provider show \
  --namespace Microsoft.ContainerService \
  --query registrationState \
  --output tsv
```

If either reports `NotRegistered`, have an authorized subscription
administrator register it once:

```bash
az provider register --namespace Microsoft.ManagedIdentity
az provider register --namespace Microsoft.ContainerService
```

Registration is asynchronous. Check each namespace again and proceed only when
both report `Registered`:

```bash
az provider show \
  --namespace Microsoft.ManagedIdentity \
  --query registrationState \
  --output tsv

az provider show \
  --namespace Microsoft.ContainerService \
  --query registrationState \
  --output tsv
```

### Verify the deployment service principal role grant

The dev resource group must exist before granting a role at this scope. An
authorized Azure administrator can verify the service principal and assign
Role Based Access Control Administrator if required:

```bash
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

Wait for Azure RBAC propagation. If Terraform still returns
`Microsoft.Authorization/roleAssignments/write`, have an Azure administrator
inspect the authorization event and confirm the workflow uses this principal.

### Plan and apply Project C dev

Create a new plan after any configuration or permission change. Review the
plan and verify the resources and resource group before applying:

```bash
gh auth status
gh workflow run terraform-deploy.yml \
  --repo ansarifaheem1986/modules-devops-demo \
  --ref project-c \
  -f application=project-c \
  -f environment=dev \
  -f action=plan

gh run list \
  --repo ansarifaheem1986/modules-devops-demo \
  --workflow terraform-deploy.yml \
  --branch project-c \
  --limit 5
```

Record the successful plan run ID, review that exact plan in GitHub, and apply
it without changing the branch/commit:

```bash
read -r -p "Successful Project C dev plan run ID: " PLAN_RUN_ID
gh workflow run terraform-deploy.yml \
  --repo ansarifaheem1986/modules-devops-demo \
  --ref project-c \
  -f application=project-c \
  -f environment=dev \
  -f action=apply \
  -f plan_run_id="$PLAN_RUN_ID"
```

### Connect to AKS and install the sample ingress

The local managed Gateway API setup requires Azure CLI 2.86.0 or later,
`kubectl`, and `kubelogin`.

```bash
az version --query '"azure-cli"' --output tsv
az login
az account set --subscription "$SUBSCRIPTION_ID"
az account show --query '{subscription:id,name:name}' --output table

az aks get-credentials \
  --resource-group "$DEV_RESOURCE_GROUP" \
  --name projectc-dev-aks-01 \
  --overwrite-existing

kubelogin convert-kubeconfig -l azurecli
kubectl get nodes -o wide
kubectl get pods --all-namespaces
```

From the repository root, enable the managed Gateway API and install the
sample workload and route:

```bash
bash apps/project-c/Ingress-Setup/setup.sh dev
kubectl get gatewayclass approuting-istio
kubectl get gateway project-c-gateway --namespace ingress-demo --watch
```

When the Gateway has an address, stop the watch with `Ctrl+C` and test the
HTTP endpoint:

```bash
curl -i http://<gateway-address>/
```

### Deploy the Spring Boot application

After confirming the source CI has published the selected public Docker Hub
image, set the tag to the source commit SHA:

```bash
IMAGE_TAG="$(gh api repos/ansarifaheem1986/spring-boot-devops-demo/commits/main --jq .sha)"
printf 'Deploying image tag: %s\n' "$IMAGE_TAG"

gh workflow run deploy-project-c-spring-app.yml \
  --repo ansarifaheem1986/modules-devops-demo \
  --ref project-c \
  -f environment=dev \
  -f version="$IMAGE_TAG"
```

Check the GitHub Actions run and verify the Helm rollout. Then test the app
routes:

```bash
kubectl get deployment,service,httproute --namespace ingress-demo
kubectl rollout status deployment/spring-boot-demo-dev-spring-boot-devops-demo \
  --namespace ingress-demo
curl -i http://<gateway-address>/
curl -i "http://<gateway-address>/welcome?name=ProjectC"
```

## Destroy Project C infrastructure

> **Warning:** Terraform destroy deletes the selected environment's
> Terraform-managed resources, including the AKS cluster, virtual network,
> subnet, network security group, and resource group. This also removes
> Kubernetes workloads hosted on that cluster, including the Spring Boot app
> and ingress components. Back up anything that must be kept and verify the
> selected Azure subscription and environment before starting. This operation
> is not reversible.

The Terraform destroy action does **not** use a plan artifact or an artifact
ID. The successful apply workflow run ID `47672033466` is a workflow run ID,
not an artifact ID; that run has no attached artifacts. Plan artifacts are
created by separate successful `action=plan` runs for use by `action=apply`.
The destroy workflow runs `terraform destroy` against the configured remote
state directly, so do not provide `plan_run_id`.

The Project C destroy job temporarily disables the resource-group and subnet
`prevent_destroy` safeguards only in its disposable GitHub runner checkout,
and only when `application=project-c` and `action=destroy`. It first checks
that each expected safeguard appears exactly once and stops if the check
fails. The committed module files retain `prevent_destroy = true`, so normal
plans and applies keep the safeguards. Commit and push the workflow change to
the `project-c` branch before dispatching the workflow.

### Confirm the target

For the deployed dev environment, first check the active Azure subscription
and resource group:

```bash
az account show --query '{subscription:id,name:name}' --output table
az group show \
  --name IACC-ProjectC-dev-rg-01 \
  --query '{name:name,location:location,id:id}' \
  --output table
```

Confirm the subscription is
`ca96aa9c-57ea-4595-972b-15cf344b72e3` and the group is
`IACC-ProjectC-dev-rg-01`. If not, stop and select the intended subscription
before continuing. Check the `project-c` GitHub Environment and its required
reviewers/approvals as well.

### Run Terraform destroy from GitHub CLI

From a checkout of `ansarifaheem1986/modules-devops-demo` with `gh` logged in
and access to the repository, dispatch the workflow:

```bash
gh workflow run terraform-deploy.yml \
  --repo ansarifaheem1986/modules-devops-demo \
  --ref project-c \
  -f application=project-c \
  -f environment=dev \
  -f action=destroy
```

Do not pass `-f plan_run_id=...`: it is only required for `action=apply`.
Find and monitor the destroy workflow run:

```bash
gh run list \
  --repo ansarifaheem1986/modules-devops-demo \
  --workflow terraform-deploy.yml \
  --branch project-c \
  --limit 5

# Substitute the ID of the new run shown above.
gh run view <DESTROY_WORKFLOW_RUN_ID> \
  --repo ansarifaheem1986/modules-devops-demo \
  --log
```

Alternatively, open the repository's **Actions → Terraform Deploy → Run
workflow** page, select branch `project-c`, and choose `project-c`, `dev`, and
`destroy`. Leave **plan_run_id** empty. Review the displayed inputs carefully
and approve any GitHub Environment review request.

Wait for the run to finish successfully before assuming deletion completed.
Then verify that the resource group no longer exists:

```bash
az group exists --name IACC-ProjectC-dev-rg-01
```

Expected output is `false`. If the workflow fails, inspect its logs and Azure
state before retrying; do not delete the Terraform backend or state file as a
cleanup step.

### Remove only the Spring Boot Helm release

If the intent is only to remove the Spring Boot application while keeping AKS
and the Azure infrastructure, do **not** run Terraform destroy. Use the same
cluster context used for deployment and uninstall the Helm release instead:

```bash
helm uninstall spring-boot-demo-dev --namespace ingress-demo
kubectl get deployments,services,httproutes --namespace ingress-demo
```
