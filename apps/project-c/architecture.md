# Project C AKS Deployment Architecture

This high-level diagram shows the dev delivery path: Terraform provisions Azure
networking and AKS, then GitHub Actions uses the same Azure service principal
for infrastructure operations and Kubernetes deployment. Configure the
Terraform `ARM_*` secrets and deployment `AZURE_*` secrets to identify the
same service principal if using the shared-identity design shown here. Never
put secret values in this diagram or source control.

```mermaid
flowchart LR
    Dev["Operator<br/>GitHub CLI / Azure CLI"]

    subgraph GitHub["GitHub"]
        TerraformWF["Terraform Deploy workflow<br/>ubuntu-latest<br/>plan → review → apply"]
        AppWF["Spring Boot deploy workflow<br/>ubuntu-latest<br/>Azure login → kubelogin → Helm"]
        SourceRepo["spring-boot-devops-demo<br/>Actions: Maven test/package"]
        DeployRepo["modules-devops-demo<br/>Project C Terraform, Helm, workflows"]
    end

    SharedSP["Shared Azure service principal<br/>client ID + client secret<br/>no credential values in repo"]
    State["Azure Storage backend<br/>Terraform state<br/>project-c-dev.tfstate"]

    subgraph Azure["Azure subscription · eastus"]
        RG["IACC-ProjectC-dev-rg-01"]
        VNet["VNet + subnet + NSG"]
        AKS["AKS: projectc-dev-aks-01<br/>system + autoscaling user pool<br/>Entra ID + Azure RBAC"]
        GatewayCtrl["AKS managed Gateway API<br/>approuting-istio"]
        PublicIP["Public Gateway IP<br/>172.171.40.187<br/>HTTP :80"]
    end

    DockerHub["Docker Hub<br/>tausifplanomasjid/spring-boot-devops-demo<br/>public image: latest + commit SHA"]
    Browser["Client / curl"]

    Dev -->|dispatch plan/apply and deployment| TerraformWF
    Dev -->|az login, kubectl checks, Gateway setup| SharedSP
    DeployRepo --> TerraformWF
    DeployRepo --> AppWF
    SourceRepo -->|successful CI builds and pushes image| DockerHub
    TerraformWF -->|ARM_* credentials| SharedSP
    AppWF -->|AZURE_CREDENTIALS and AZURE_* credentials| SharedSP
    TerraformWF -->|remote state| State
    SharedSP -->|Azure Resource Manager: create RG/network/AKS| RG
    RG --> VNet
    VNet --> AKS
    SharedSP -->|AKS user permissions + Kubernetes Azure RBAC| AKS
    AKS --> GatewayCtrl
    GatewayCtrl --> PublicIP
    AppWF -->|pull image tag| DockerHub
    AppWF -->|kubelogin + Helm deploy into ingress-demo| AKS
    PublicIP -->|Gateway HTTPRoute to ClusterIP Service:8080| AKS
    Browser -->|GET /, /welcome, /actuator/health| PublicIP
```

## Trust and access boundaries

- **Terraform authentication:** the Terraform workflow maps GitHub environment
  secrets to `ARM_CLIENT_ID`, `ARM_CLIENT_SECRET`, `ARM_TENANT_ID`, and
  `ARM_SUBSCRIPTION_ID`; Terraform manages the Azure resources and remote state.
- **Application deployment authentication:** the deploy workflow signs in with
  `AZURE_CREDENTIALS`, obtains AKS credentials, converts kubeconfig with
  `kubelogin`, and runs Helm. For the shared-principal design, this JSON and the
  individual `AZURE_CLIENT_ID`, `AZURE_CLIENT_SECRET`, `AZURE_TENANT_ID`, and
  `AZURE_SUBSCRIPTION_ID` secrets must refer to the same principal as Terraform.
- **Kubernetes authorization:** the workflow service principal is distinct from
  the human `admin_principal_object_id` unless explicitly configured otherwise.
  The dev workflow identity observed in deployment logs has object ID
  `d3375ec1-05f4-472c-bdfa-e86a3777099a`. The deployment requires access to the
  `ingress-demo` namespace and Gateway API custom resources. See
  [runbook_aks_deployment.md](./runbook_aks_deployment.md#8-deploy-the-spring-boot-application-to-aks)
  for the recorded role setup and troubleshooting.
- **Image flow:** the source repository builds the container and publishes it
  to Docker Hub. AKS pulls the public image; the GitHub deployment runner uses
  Helm to configure the workload and does not build the image itself.
- **Public endpoints:** the AKS API currently has no authorized-IP restriction
  so GitHub-hosted runners can connect. The Gateway public IP serves HTTP for
  the test app. Review these exposures before production use.

## Recorded dev deployment

The operator verified the dev deployment at `http://172.171.40.187`:

- Gateway LoadBalancer service: `172.171.40.187`, port 80.
- Spring Boot deployment: 2 of 2 replicas ready and available.
- Both Spring Boot pods: `Running`, 1/1 ready, 0 restarts.
- Helm-created HTTPRoute: `spring-boot-demo-dev-spring-boot-devops-demo`.
- Application root, welcome, health, liveness, and readiness endpoints all
  returned HTTP 200; health responses reported `UP`.

The reproducible commands and captured output are in the
[AKS deployment runbook](./runbook_aks_deployment.md#10-recorded-successful-dev-deployment).
