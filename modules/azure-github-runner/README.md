# Private GitHub Actions Runner

Creates one Ubuntu VM for a repository-scoped GitHub Actions runner in an
existing VNet. The VM has no public IP. Its dedicated subnet uses a Standard
NAT Gateway with a static public IP for outbound access. Use that IP in the
AKS API-server authorized ranges for every cluster this shared runner deploys
to.

The module does not store a GitHub runner registration token or private SSH
key in Terraform state. Pass only an SSH public key. After provisioning,
register the runner using a short-lived repository registration token and
install it as a system service.

## Inputs

| Input | Type | Default |
|---|---|---|
| `name` | string | required |
| `resource_group_name` | string | required |
| `location` | string | required |
| `virtual_network_name` | string | required |
| `subnet_address_prefix` | IPv4 CIDR | required |
| `vm_size` | string | required |
| `admin_username` | string | required |
| `admin_ssh_public_key` | OpenSSH public key | required |
| `tags` | map(string) | `{}` |

The VM bootstrap installs Azure CLI, `kubectl`, `kubelogin`, Docker, Git, and
the runner's basic archive/download tools. Inbound traffic to the runner
subnet is denied. The VM can reach GitHub, Azure, Docker Hub, and the AKS API
over outbound HTTPS.

## Security and cost

The NAT Gateway and its Standard public IP incur ongoing Azure charges, as
does the VM and its managed disk. Review Azure pricing and the Terraform plan
before applying. This is a persistent self-hosted runner; only run trusted
workflows on it, do not accept untrusted pull-request code, and keep the OS and
runner software updated.
