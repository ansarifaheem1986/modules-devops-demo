# Project C AKS and Spring Boot Deployment Runbook

This runbook deploys the Project C **dev** infrastructure with Terraform, checks
the AKS cluster, enables its managed Gateway API, deploys the Spring Boot demo
application, and tests the public application URL. Follow the sections in
order. Repeat the Terraform and environment-specific steps carefully before
using stage or prod. The high-level workflow and shared service-principal
authentication path are shown in the [Project C architecture diagram](./architecture.md).

> **Public endpoint warning:** Project C currently has a public AKS API endpoint
> without authorized-IP-range restrictions so GitHub-hosted runners can connect.
> This permits connection attempts to the API from any internet IP; Azure
> authentication and Kubernetes RBAC still control access. The test Gateway
> also exposes HTTP publicly. Do not treat this configuration as a production
> network design. NSG rules do not control access to the AKS-managed API
> endpoint.

## 1. Clone the repository and prepare tools

You can clone the public upstream repository directly; forking is optional.
Run GitHub Actions dispatch commands as an account that can access the
deployment repository and its configured environments.

Clone upstream:

```bash
git clone --branch project-c --single-branch \
  https://github.com/ansarifaheem1986/modules-devops-demo.git
cd modules-devops-demo
git status --short --branch
gh auth status
```

Or fork the repository on GitHub, then clone the branch from your fork:

```bash
git clone --branch project-c --single-branch \
  https://github.com/<YOUR_GITHUB_USERNAME>/modules-devops-demo.git
cd modules-devops-demo
git status --short --branch
gh auth status
```

For an existing checkout:

```bash
git switch project-c
git pull --ff-only origin project-c
git status --short --branch
```

For local AKS access and Gateway setup, install Azure CLI **2.86.0 or later**,
`kubectl`, `kubelogin`, `jq`, `gh`, and `curl`. Terraform plan/apply runs on the
GitHub-hosted runner; local Terraform is only needed for the optional local
checks in the [Project C README](./README.md).

## 2. Configure GitHub Actions and Azure access

In the deployment repository, configure **Settings → Environments → dev**:

| Type | Name | Value / purpose |
|---|---|---|
| Secret | `AZURE_CLIENT_ID` | Azure service principal application/client ID. |
| Secret | `AZURE_CLIENT_SECRET` | Credential for that service principal. |
| Secret | `AZURE_TENANT_ID` | Microsoft Entra tenant ID. |
| Secret | `AZURE_SUBSCRIPTION_ID` | Project C Azure subscription ID. |
| Secret | `AZURE_CREDENTIALS` | Service-principal JSON for `azure/login@v2`; use the same identity and subscription as the other secrets. |
| Variable | `AKS_RESOURCE_GROUP` | `IACC-ProjectC-dev-rg-01`. |
| Variable | `AKS_CLUSTER_NAME` | `projectc-dev-aks-01`. |

The `AZURE_CREDENTIALS` secret must have this JSON shape, populated with the
same values as the individual secrets:

```json
{
  "clientId": "<AZURE_CLIENT_ID>",
  "clientSecret": "<AZURE_CLIENT_SECRET>",
  "subscriptionId": "<AZURE_SUBSCRIPTION_ID>",
  "tenantId": "<AZURE_TENANT_ID>"
}
```

Keep all credentials in GitHub Actions secrets. Do not add them to
`project-c.json`, shell scripts, or committed files.

The Terraform service principal needs permissions to create the configured
resources and role assignments. A subscription/resource-group Contributor
grant alone does not grant Kubernetes access. The relevant Azure administrator
must ensure the Terraform principal can assign the AKS control-plane identity's
subnet role and the AKS roles configured by Terraform. If a run fails with
`Microsoft.Authorization/roleAssignments/write`, have an Azure administrator
review the authorization error, the caller's service principal object ID, and
its role-assignment permissions. Use the **service principal object ID**, not
its client/application ID, when following an Azure authorization error.

Confirm these resource providers are registered in the Project C subscription.
Provider registration is subscription-wide and may require an authorized
subscription administrator:

```bash
SUBSCRIPTION_ID="$(jq -r '.environments.dev.subscription_id' \
  apps/project-c/project-c.json)"

az login
az account set --subscription "$SUBSCRIPTION_ID"
az account show --query '{subscription:id,name:name}' --output table

az provider show \
  --namespace Microsoft.ManagedIdentity \
  --query registrationState \
  --output tsv
az provider show \
  --namespace Microsoft.ContainerService \
  --query registrationState \
  --output tsv
```

If either reports `NotRegistered`, ask an authorized subscription
administrator to register it, then wait until both report `Registered`:

```bash
az provider register --namespace Microsoft.ManagedIdentity
az provider register --namespace Microsoft.ContainerService
```

Do not continue while either provider is still `Registering`.

## 3. Review and plan Project C dev

Check that the configuration is valid and identify the intended subscription
and resource group:

```bash
jq empty apps/project-c/project-c.json

SUBSCRIPTION_ID="$(jq -r '.environments.dev.subscription_id' \
  apps/project-c/project-c.json)"
DEV_RESOURCE_GROUP="$(jq -r '.environments.dev.resource_groups.default' \
  apps/project-c/project-c.json)"

printf 'Subscription: %s\nResource group: %s\n' \
  "$SUBSCRIPTION_ID" "$DEV_RESOURCE_GROUP"
```

Start a plan from the `project-c` branch:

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

Open the new Actions run and review the Terraform plan. Confirm the plan is for
dev and that the expected resources are placed in
`IACC-ProjectC-dev-rg-01`, including the VNet, subnet, NSG, AKS cluster,
control-plane identity, and required role assignments. Stop if the plan shows
unexpected deletions, replacements, or resource groups. Wait for the plan run
to succeed and note its numeric run ID.

If configuration or permissions change, generate a fresh plan. Never apply an
old plan after changing the source commit.

## 4. Apply the exact reviewed plan

Keep the branch and commit unchanged between plan and apply. Enter the run ID
of the successful plan:

```bash
read -r -p "Successful Project C dev plan run ID: " PLAN_RUN_ID

gh workflow run terraform-deploy.yml \
  --repo ansarifaheem1986/modules-devops-demo \
  --ref project-c \
  -f application=project-c \
  -f environment=dev \
  -f action=apply \
  -f plan_run_id="$PLAN_RUN_ID"

gh run list \
  --repo ansarifaheem1986/modules-devops-demo \
  --workflow terraform-deploy.yml \
  --branch project-c \
  --limit 5
```

The workflow downloads the saved plan and verifies the application,
environment, source commit, and run ID. Confirm the apply run succeeds before
continuing. If plan verification fails, make a new plan on the current commit
and apply that plan instead.

## 5. Verify AKS access and cluster health

Sign in as the Entra identity configured for cluster administration and select
the Project C subscription:

```bash
az login
az account set --subscription "$SUBSCRIPTION_ID"
az account show --query '{subscription:id,name:name}' --output table

az aks show \
  --resource-group "$DEV_RESOURCE_GROUP" \
  --name projectc-dev-aks-01 \
  --query '{name:name,state:provisioningState,resourceGroup:resourceGroup,nodeResourceGroup:nodeResourceGroup,kubernetesVersion:kubernetesVersion}' \
  --output table
```

Get cluster credentials, configure Entra authentication for `kubectl`, and
check the nodes and system pods:

```bash
az aks get-credentials \
  --resource-group "$DEV_RESOURCE_GROUP" \
  --name projectc-dev-aks-01 \
  --overwrite-existing

kubelogin convert-kubeconfig -l azurecli
kubectl cluster-info
kubectl get nodes -o wide
kubectl get pods --all-namespaces
```

If authorization is denied immediately after Terraform succeeds, allow time
for Azure role-assignment propagation and retry. The **interactive Entra
identity** used for these local `az` and `kubectl` commands must have the AKS
Cluster User and AKS RBAC Cluster Admin roles assigned by Project C. The GitHub
Actions service principal uses the separate namespace-scoped permissions
described in section 8.

## 6. Enable the managed Gateway API and verify the test route

The setup script requires Azure CLI **2.86.0 or later**, `kubectl`, and
`kubelogin`. Check the CLI version and upgrade it if necessary:

```bash
az version --query '"azure-cli"' --output tsv
```

If Azure CLI was installed with Homebrew, upgrade with `brew upgrade azure-cli`;
otherwise use `az upgrade`. Verify the version is at least 2.86.0, then run
the setup script from the repository root:

```bash
bash apps/project-c/Ingress-Setup/setup.sh dev
```

The script enables AKS managed Gateway API, retrieves cluster credentials,
applies the sample service and Gateway resources, waits for the Gateway
address, and prints its HTTP URL. Check Gateway API readiness:

```bash
kubectl api-versions | grep '^gateway.networking.k8s.io/'
kubectl get gatewayclass approuting-istio
kubectl get gateway project-c-gateway --namespace ingress-demo
kubectl get httproute --namespace ingress-demo
```

Read the Gateway address and test the sample nginx route:

```bash
GATEWAY_IP="$(kubectl get gateway project-c-gateway \
  --namespace ingress-demo \
  --output 'jsonpath={.status.addresses[0].value}')"
printf 'Gateway IP: %s\n' "$GATEWAY_IP"
curl -i "http://${GATEWAY_IP}/"
```

The sample route should return an HTTP success response. If the Gateway address
is empty, inspect its conditions and wait for the managed controller to
provision the public address:

```bash
kubectl get gateway project-c-gateway \
  --namespace ingress-demo \
  --output yaml
```

The Gateway's public IP is controller-managed and may be in the AKS-managed
`MC_*` node resource group rather than the Project C resource group:

```bash
AKS_NODE_RESOURCE_GROUP="$(az aks show \
  --resource-group "$DEV_RESOURCE_GROUP" \
  --name projectc-dev-aks-01 \
  --query nodeResourceGroup \
  --output tsv)"

az network public-ip list \
  --resource-group "$AKS_NODE_RESOURCE_GROUP" \
  --query '[].{name:name,ipAddress:ipAddress,state:provisioningState}' \
  --output table
```

## 7. Confirm a successful Spring Boot image build

The Spring Boot source repository is
[spring-boot-devops-demo](https://github.com/ansarifaheem1986/spring-boot-devops-demo).
Its **Spring Boot CI/CD** workflow runs on GitHub-hosted runners, builds and
tests the Java 17/Maven app, and publishes both `latest` and the source commit
SHA as Docker Hub image tags.

In the source repository's **Settings → Secrets and variables → Actions**,
configure:

| Secret | Purpose |
|---|---|
| `DOCKERHUB_USERNAME` | Must be `tausifplanomasjid` for the image repository currently configured by the Project C deploy workflow. |
| `DOCKERHUB_TOKEN` | Docker Hub access token that can push the image. |

The deployment workflow uses
`tausifplanomasjid/spring-boot-devops-demo` and requires it to be public for
anonymous pulls. To find the latest successful CI run and its image tag:

```bash
gh run list \
  --repo ansarifaheem1986/spring-boot-devops-demo \
  --workflow ci.yml \
  --branch main \
  --status success \
  --limit 1 \
  --json databaseId,headSha,url

IMAGE_TAG="$(gh run list \
  --repo ansarifaheem1986/spring-boot-devops-demo \
  --workflow ci.yml \
  --branch main \
  --status success \
  --limit 1 \
  --json headSha \
  --jq '.[0].headSha')"
printf 'Image tag: %s\n' "$IMAGE_TAG"
```

Use the SHA from the most recent **successful** build, rather than the latest
commit if that commit's workflow failed. The known successful run checked while
preparing this guide was [run 47674631402](https://github.com/ansarifaheem1986/spring-boot-devops-demo/actions/runs/47674631402),
which published SHA
`f5ed08df4707e0efb24102e7431bd2471230d4a5`. Prefer checking Actions for a
newer successful run before deploying.

## 8. Deploy the Spring Boot application to AKS

Before deploying, make sure the `project-c-gateway` exists in namespace
`ingress-demo` and has a public address. The deploy workflow uses GitHub
Environment `dev`; the secrets and variables in section 2 must be configured.
It uses `azure/login@v2` with `AZURE_CREDENTIALS`, then `kubelogin` with the
individual Azure secrets. The workflow run that failed was authenticated as
service principal object ID `d3375ec1-05f4-472c-bdfa-e86a3777099a`. The
Terraform config assigns Cluster Admin to a different Entra principal, so that
assignment does not grant access to this workflow identity.

The workflow needs write access to standard Kubernetes resources in the
`ingress-demo` namespace, plus access to Kubernetes custom resources.
Run the following one-time role setup as an Azure administrator after the
namespace exists. This grants the narrower namespace-scoped built-in Writer
role and a custom role for custom resources across this AKS cluster; it does
not grant cluster-wide Cluster Admin to the deployment service principal.
Review that broader CRD scope before using this setup outside dev.

```bash
SUBSCRIPTION_ID="ca96aa9c-57ea-4595-972b-15cf344b72e3"
RESOURCE_GROUP="IACC-ProjectC-dev-rg-01"
CLUSTER_NAME="projectc-dev-aks-01"
DEPLOYMENT_SP_OBJECT_ID="d3375ec1-05f4-472c-bdfa-e86a3777099a"

# Resolve this object ID first to confirm it is a service principal.
az ad sp show \
  --id "$DEPLOYMENT_SP_OBJECT_ID" \
  --query '{objectId:id,clientId:appId,displayName:displayName}' \
  --output table

AKS_ID="$(az aks show \
  --subscription "$SUBSCRIPTION_ID" \
  --resource-group "$RESOURCE_GROUP" \
  --name "$CLUSTER_NAME" \
  --query id \
  --output tsv)"
NAMESPACE_SCOPE="${AKS_ID}/namespaces/ingress-demo"

az role assignment create \
  --assignee-object-id "$DEPLOYMENT_SP_OBJECT_ID" \
  --assignee-principal-type ServicePrincipal \
  --role "Azure Kubernetes Service RBAC Writer" \
  --scope "$NAMESPACE_SCOPE"

ROLE_NAME="Project C Gateway API CRD Writer"
ROLE_ID="$(az role definition list --name "$ROLE_NAME" --query '[0].name' --output tsv)"

if [[ -z "$ROLE_ID" ]]; then
  ROLE_FILE="$(mktemp)"
  trap 'rm -f "$ROLE_FILE"' EXIT

  cat > "$ROLE_FILE" <<EOF
{
  "Name": "${ROLE_NAME}",
  "Description": "Read, create, update, and delete Kubernetes custom resources in the Project C AKS cluster.",
  "Actions": [],
  "NotActions": [],
  "DataActions": [
    "Microsoft.ContainerService/managedClusters/customresources/read",
    "Microsoft.ContainerService/managedClusters/customresources/write",
    "Microsoft.ContainerService/managedClusters/customresources/delete"
  ],
  "NotDataActions": [],
  "assignableScopes": [
    "/subscriptions/${SUBSCRIPTION_ID}"
  ]
}
EOF

  az role definition create --role-definition "@${ROLE_FILE}"
else
  echo "Custom role already exists; using the existing role definition."
fi

az role assignment create \
  --assignee-object-id "$DEPLOYMENT_SP_OBJECT_ID" \
  --assignee-principal-type ServicePrincipal \
  --role "$ROLE_NAME" \
  --scope "$AKS_ID"
```

The administrator needs permission to create custom role definitions and role
assignments. Role definition names must be unique within the subscription; if
this custom role already exists, verify its `DataActions` and assignable scope
and skip role-definition creation. This assignment
intentionally has **no `--condition` or `--condition-version` arguments**.
That avoids the malformed condition and interactive Bash history-expansion
problem (`!` can be interpreted as a history event). Allow several minutes
for role-assignment propagation. A `kubectl` command on an administrator's
laptop tests that laptop's active Kubernetes identity, not automatically the
GitHub service principal. The definitive check is to rerun the deployment
workflow, which authenticates using the GitHub environment credentials:

```bash
az role definition list \
  --name "$ROLE_NAME" \
  --query '[].{role:roleName,id:name,dataActions:permissions[0].dataActions,assignableScopes:assignableScopes}' \
  --output json

az role assignment list \
  --all \
  --assignee "$DEPLOYMENT_SP_OBJECT_ID" \
  --query '[].{role:roleDefinitionName,scope:scope,principal:principalId,condition:condition}' \
  --output table
```

Verify the role definition includes `customresources/read`, `write`, and
`delete`, and that the assignment table contains both:

- `Azure Kubernetes Service RBAC Writer` at
  `${AKS_ID}/namespaces/ingress-demo`
- `Project C Gateway API CRD Writer` at `${AKS_ID}`

Do not rerun Actions until these assignments are present for object ID
`d3375ec1-05f4-472c-bdfa-e86a3777099a`. If either assignment is missing, rerun
only that role's `az role assignment create` command above. If both are
present but the workflow remains forbidden, verify the GitHub environment's
`AZURE_CLIENT_ID` matches the `clientId` (`appId`) returned by
`az ad sp show --id "$DEPLOYMENT_SP_OBJECT_ID"` and check the role definition's
data actions and assignment scopes. Allow at least five minutes for Azure
authorization propagation.

From the deployment repository's `project-c` branch, dispatch the workflow
with the successful image tag:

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

The job runs on `ubuntu-latest`. It checks that the Docker Hub image is
public, gets AKS credentials, checks the Gateway, lints the Helm chart,
removes only the sample-web Deployment/Service/HTTPRoute, installs the
Spring Boot release, and checks the rollout. It preserves the namespace and
Gateway. Wait for the deployment run to complete successfully before testing
the application.

### Recent Forbidden and role-assignment CLI errors

The following errors were observed while fixing the dev deployment. Use this
section if the same messages appear again:

The latest repeat was deployment run
[49010759013](https://github.com/ansarifaheem1986/modules-devops-demo/actions/runs/49010759013).
Azure login and AKS credential retrieval completed, but the workflow principal
was still forbidden from reading the Gateway. This confirms connectivity is
working; verify the role definition and the two exact-scope assignments above
before rerunning. Repeated workflow retries and `az provider register` do not
repair a missing Kubernetes Azure RBAC assignment.

Run
[49011439413](https://github.com/ansarifaheem1986/modules-devops-demo/actions/runs/49011439413)
reported `the server doesn't have a resource type "gateway"` instead of
`Forbidden`. This means the Kubernetes API discovery on that cluster did not
advertise the Gateway kind; it is not evidence that the role assignment failed.
Enable Gateway API and Application Routing Istio with the setup script, verify
`gateway.networking.k8s.io/v1` is listed by `kubectl api-versions`, and only
then rerun the deploy workflow.

| Error | Cause | Correction |
|---|---|---|
| `cannot get resource "gateways"... User "d3375ec1-05f4-472c-bdfa-e86a3777099a" ... does not have access to the resource in Azure` | The GitHub workflow authenticated successfully, but the service principal lacked AKS data-plane permissions. Terraform's configured admin principal is a different identity. | Assign `Azure Kubernetes Service RBAC Writer` at the `ingress-demo` namespace scope, and assign the custom-resource role at the AKS scope as shown above. |
| `Service principal '<AZURE_CLIENT_ID from GitHub dev environment>' doesn't exist` | The example placeholder was entered literally, or an object ID was passed where a client ID was expected. | Use the exact workflow **object ID** `d3375ec1-05f4-472c-bdfa-e86a3777099a` in `--assignee-object-id`. Do not enter placeholder text. |
| `bash: !: event not found` | Interactive Bash treated `!` in the ABAC condition as history expansion. The pasted multiline command was also incomplete; prompts beginning with `>` mean Bash is still waiting for a closing quote/heredoc. | Press `Ctrl+C` to cancel the incomplete command. Do not paste the previous `CRD_CONDITION` command again. The current assignment below has no condition arguments. |
| `When --condition-version is set, --condition must be set as well` or `The given role assignment condition is invalid` | The condition variable was empty, misspelled, or incomplete after the failed paste. Azure rejected the malformed condition. The CLI's preview warning was not the underlying error. | Do not include `--condition` or `--condition-version`. Use the no-condition custom-role assignment shown below, after verifying the role definition. |

If the role definitions and assignments may already have been created, inspect
them before retrying. Do not repeatedly create duplicate assignments:

```bash
az role definition list \
  --name "Project C Gateway API CRD Writer" \
  --query '[].{name:roleName,id:name,actions:permissions[0].actions,dataActions:permissions[0].dataActions,assignableScopes:assignableScopes}' \
  --output json

az role assignment list \
  --assignee "d3375ec1-05f4-472c-bdfa-e86a3777099a" \
  --scope "$AKS_ID" \
  --include-inherited \
  --query '[].{role:roleDefinitionName,scope:scope,condition:condition}' \
  --output table

az role assignment list \
  --assignee "d3375ec1-05f4-472c-bdfa-e86a3777099a" \
  --scope "$NAMESPACE_SCOPE" \
  --include-inherited \
  --query '[].{role:roleDefinitionName,scope:scope}' \
  --output table
```

The Gateway custom-resource role above grants custom-resource read/write/delete
data actions at cluster scope and has no ABAC condition, so it applies to
custom resource kinds beyond Gateway API. This is broader than ideal. Use it
only if that scope is accepted for the dev cluster; for production, have an
Azure administrator validate a supported ABAC condition or implement narrower
Kubernetes authorization before granting access.

## 9. Test the application URL and endpoints

Get the Gateway IP, set the application URL, and test the documented API
endpoints:

```bash
GATEWAY_IP="$(kubectl get gateway project-c-gateway \
  --namespace ingress-demo \
  --output 'jsonpath={.status.addresses[0].value}')"
APP_URL="http://${GATEWAY_IP}"

printf 'Application URL: %s\n' "$APP_URL"
kubectl get deployment,service,httproute --namespace ingress-demo
kubectl rollout status \
  deployment/spring-boot-demo-dev-spring-boot-devops-demo \
  --namespace ingress-demo \
  --timeout=5m

curl -i "$APP_URL/"
curl -i "$APP_URL/welcome?name=ProjectC"
curl -i "$APP_URL/actuator/health"
curl -i "$APP_URL/actuator/health/liveness"
curl -i "$APP_URL/actuator/health/readiness"
```

Expected results:

| Request | Expected result |
|---|---|
| `GET /` | `200 OK`, JSON status `UP`. |
| `GET /welcome?name=ProjectC` | `200 OK`, body `Welcome ProjectC`. |
| `GET /actuator/health` | `200 OK`, JSON status `UP`. |
| `GET /actuator/health/liveness` | `200 OK`, JSON status `UP`. |
| `GET /actuator/health/readiness` | `200 OK`, JSON status `UP`. |

Responses include an `X-Request-Id` header. The app's other documented
endpoints and response details are in the
[Spring Boot repository README](https://github.com/ansarifaheem1986/spring-boot-devops-demo#api-endpoints).

## 10. Recorded successful dev deployment

The following operator output was captured after deploying the Spring Boot
application to Project C dev on **December 6, 2026**. The address and request
IDs are an operational snapshot; the Gateway IP can change if its Gateway or
load balancer is recreated. The high-level flow is shown in the
[Project C architecture diagram](./architecture.md).

### Gateway URL

Command:

```bash
GATEWAY_IP="$(kubectl get gateway project-c-gateway \
  --namespace ingress-demo \
  --output 'jsonpath={.status.addresses[0].value}')"
APP_URL="http://${GATEWAY_IP}"
printf 'Application URL: %s\n' "$APP_URL"
```

Recorded output:

```text
Application URL: http://172.171.40.187
```

### Kubernetes deployment, service, and route

Command:

```bash
kubectl get deployment,service,httproute --namespace ingress-demo
```

Recorded output:

```text
NAME                                                           READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/project-c-gateway-approuting-istio             2/2     2            2           20m
deployment.apps/spring-boot-demo-dev-spring-boot-devops-demo   2/2     2            2           92s

NAME                                                   TYPE           CLUSTER-IP       EXTERNAL-IP      PORT(S)                        AGE
service/project-c-gateway-approuting-istio             LoadBalancer   172.20.70.196    172.171.40.187   15021:30160/TCP,80:30147/TCP   20m
service/spring-boot-demo-dev-spring-boot-devops-demo   ClusterIP      172.20.246.151   <none>           8080/TCP                       92s

NAME                                                                               HOSTNAMES   AGE
httproute.gateway.networking.k8s.io/spring-boot-demo-dev-spring-boot-devops-demo               92s
```

The Spring Boot deployment rollout succeeded:

```bash
kubectl rollout status \
  deployment/spring-boot-demo-dev-spring-boot-devops-demo \
  --namespace ingress-demo \
  --timeout=5m
```

```text
deployment "spring-boot-demo-dev-spring-boot-devops-demo" successfully rolled out
```

The namespace was active:

```bash
kubectl get ns
```

```text
NAME               STATUS   AGE
aks-istio-system   Active   23m
default            Active   32m
ingress-demo       Active   20m
kube-node-lease    Active   32m
kube-public        Active   32m
kube-system        Active   32m
```

The first pod query had a harmless typo (`kubectle`); the corrected command
showed both Gateway controller replicas and both app replicas healthy:

```bash
kubectl get pods -n ingress-demo
```

```text
NAME                                                            READY   STATUS    RESTARTS   AGE
project-c-gateway-approuting-istio-8654ffc474-6ffn2             1/1     Running   0          21m
project-c-gateway-approuting-istio-8654ffc474-wgbc4             1/1     Running   0          20m
spring-boot-demo-dev-spring-boot-devops-demo-6f79fb4c55-97j2v   1/1     Running   0          2m14s
spring-boot-demo-dev-spring-boot-devops-demo-6f79fb4c55-qtzz8   1/1     Running   0          2m14s
```

### HTTP endpoint test results

The operator set `APP_URL` to `http://172.171.40.187`. All five endpoint
requests returned HTTP 200:

```bash
curl -i "$APP_URL/"
curl -i "$APP_URL/welcome?name=ProjectC"
curl -i "$APP_URL/actuator/health"
curl -i "$APP_URL/actuator/health/liveness"
curl -i "$APP_URL/actuator/health/readiness"
```

Captured response summaries:

| Endpoint | Status | Response |
|---|---:|---|
| `/` | `200 OK` | `{"status":"UP","message":"Spring Boot DevOps demo application is running successfully","timestamp":"2026-12-06T21:37:44.554255778Z"}` |
| `/welcome?name=ProjectC` | `200 OK` | `Welcome ProjectC` |
| `/actuator/health` | `200 OK` | `{"status":"UP","groups":["liveness","readiness"]}` |
| `/actuator/health/liveness` | `200 OK` | `{"status":"UP"}` |
| `/actuator/health/readiness` | `200 OK` | `{"status":"UP"}` |

Each response included an `X-Request-Id` and `server: istio-envoy`, confirming
the requests traversed the Gateway data path:

| Endpoint | Recorded `X-Request-Id` |
|---|---|
| `/` | `0f46fc33-7320-486f-b523-6bb25221b75f` |
| `/welcome?name=ProjectC` | `3e1e4e15-fbd0-4a9c-8232-1d416a3d9b1e` |
| `/actuator/health` | `4effd2b8-9faa-46c8-9f01-c26b2ba1743d` |
| `/actuator/health/liveness` | `9d5576af-1185-48f6-b490-dbe35a72db7c` |
| `/actuator/health/readiness` | `1b07e6ae-b666-4131-a52d-850db3b0c4de` |

## Troubleshooting checkpoints

- **Terraform authentication/authorization failure:** verify the selected
  GitHub `dev` environment, Azure secrets, subscription, and role-assignment
  permissions. For role assignment failures, ask an Azure administrator to
  inspect the failed authorization event and ensure the Terraform identity is
  authorized to create the specific role assignments.
- **Provider registration still running:** wait until both
  `Microsoft.ManagedIdentity` and `Microsoft.ContainerService` show
  `Registered` before retrying.
- **AKS connection timeout from the hosted runner:** confirm the AKS public API
  has no authorized-IP restriction in the applied Terraform state and that the
  public endpoint is enabled. Opening the subnet NSG to `0.0.0.0/0` is not a
  fix for access to the AKS-managed API endpoint.
- **`kubectl` authorization denied:** verify the workflow's service principal
  object ID, the namespace-scoped AKS RBAC Writer assignment, and the custom
  Gateway API CRD role assignment above. Allow time for Azure RBAC propagation.
  A local `kubectl` test is conclusive only if kubeconfig is authenticated as
  the deployment service principal; otherwise use the GitHub deployment
  workflow to verify that identity.
- **`the server doesn't have a resource type "gateway"`:** this is different
  from `Forbidden`. Kubernetes discovery does not currently contain the
  Gateway API kind, usually because AKS Gateway API/Application Routing Istio
  is not enabled or its CRDs are not installed yet. From an authorized local
  terminal at the repository root, run
  `bash apps/project-c/Ingress-Setup/setup.sh dev`, wait for it to finish, and
  verify `kubectl api-versions | grep '^gateway.networking.k8s.io/'`. Retry
  deployment only after `gateway.networking.k8s.io/v1` appears. The workflow
  now checks this API group first and reports a CRD setup error separately
  from an Azure RBAC denial.
- **Gateway class or address missing:** check the Azure CLI version, setup
  script output, GatewayClass, and Gateway status/conditions. Wait for
  controller provisioning before deploying the application.
- **Docker manifest check fails:** confirm the CI run succeeded, the SHA tag
  exists, and `tausifplanomasjid/spring-boot-devops-demo` is public. Do not
  switch to `latest` unless you intentionally accept a mutable tag.
- **Helm deployment fails or rolls back:** inspect the deploy Actions log,
  then check `kubectl get pods -n ingress-demo` and
  `kubectl describe deployment spring-boot-demo-dev-spring-boot-devops-demo
  -n ingress-demo`.
- **Gateway URL fails after a successful rollout:** verify the Gateway and
  HTTPRoute are accepted/programmed, check the Gateway IP, and inspect service
  endpoints and pod readiness before retrying `curl`.

### Earlier workflow and CLI errors

These are the other deployment failures reported during setup and their
corresponding fixes:

| Error or symptom | Cause | Fix |
|---|---|---|
| Docker says it cannot anonymously pull an image, or reports an invalid image reference. | The image was supplied as a Docker Hub URL or with the tag embedded in the repository string, or the configured repo/tag was private or missing. | Use repository name `tausifplanomasjid/spring-boot-devops-demo` without `https://` and provide the tag separately. Use the SHA from a successful CI run and keep the repository public. |
| `azure/login@v2` warns that `client-secret` is an unexpected input. | `azure/login@v2` does not accept a `client-secret` input. | The workflow uses `creds: ${{ secrets.AZURE_CREDENTIALS }}`. Configure that JSON secret with `clientId`, `clientSecret`, `subscriptionId`, and `tenantId`. |
| `Failed to fetch federated token` / `ACTIONS_ID_TOKEN_REQUEST_URL` missing. | OIDC login was attempted without GitHub Actions `id-token: write` permission, or the workflow auth mode and credentials were mixed. | This deployment is configured for service-principal JSON (`creds`) rather than OIDC. Keep the `AZURE_CREDENTIALS` secret consistent; only use OIDC if you deliberately switch the workflow to federated credentials and grant `id-token: write`. |
| `kubelogin convert-kubeconfig` reports `--tenant-id is required`. | The service-principal conversion was missing the tenant argument. | Pass `--tenant-id "$AZURE_TENANT_ID"` with `--client-id` and `--client-secret`, as the workflow now does. |
| `kubectl` repeatedly times out connecting to the AKS API endpoint. | The API network allowlist excluded the GitHub-hosted runner's changing egress IP. | The current dev config leaves AKS authorized ranges empty so hosted runners can connect. This exposes the API to connection attempts from any internet IP. NSG `0.0.0.0/0` rules are not the fix; consider fixed trusted egress or private networking for production. |
| `az aks update` or `Ingress-Setup/setup.sh` says Azure CLI 2.86.0 or later is required although a newer CLI is installed. | The shell may resolve an older `az` earlier in `PATH`. | Check `type -a az`, `command -v az`, and `az version`; fix `PATH` or invoke the intended executable, then verify the same shell reports version 2.86.0+. |
| `kubectle: command not found`. | Typo in the command. | Use `kubectl`, for example `kubectl get pods -n ingress-demo`. |

## Stage and prod

The same deployment workflows support `stage` and `prod`, but they require
their own Terraform plan and apply, GitHub Environment configuration, cluster
access roles, and healthy AKS clusters. Confirm regional VM-family quota and
cost before planning: stage and prod are configured for `Standard_D2s_v5`, and
the East US DSv5 quota was previously observed as zero. Review network exposure
and production security before making their public AKS APIs or HTTP Gateway
available.

Do not run Terraform `destroy` as part of deployment. It removes the selected
environment's AKS and network resources and all Kubernetes workloads hosted on
that cluster.
