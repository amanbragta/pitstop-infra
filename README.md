# pitstop-infra

Terraform for the AWS side of pitstop-tracker: a VPC, one NAT gateway, IAM roles and an
EKS cluster — plus two scripts that start and end a working session.

Terraform stops at the cluster boundary. Everything inside the cluster (ArgoCD, the
gateway, the load balancer controller, the app) comes from `pitstop-config` through
ArgoCD. The one handoff between the two is `scripts/bootstrap-argocd.sh`.

## What it creates (38 resources)

| File | Creates |
|---|---|
| `vpc.tf` | VPC `10.0.0.0/16`; a public and a private `/20` subnet in each of two AZs, tagged for load balancer discovery; internet gateway; route tables; S3 gateway endpoint |
| `nat.tf` | One NAT gateway + Elastic IP in public AZ1; default routes for both private subnets |
| `iam.tf` | Cluster and node roles; Pod Identity roles for the EBS CSI driver and the AWS Load Balancer Controller (policy vendored from upstream v3.6.2) |
| `eks.tf` | EKS 1.36 cluster in the private subnets; five pinned add-ons; node group of 2 × `m7i-flex.large`; Pod Identity association for the load balancer controller |
| `outputs.tf` | Cluster name, kubeconfig command, VPC ID, NAT IP |

## One-time setup (by hand, outside Terraform)

- **State bucket** (name in `versions.tf`), versioning on. It holds this config's state,
  so this config can't create it.
- **AWS CLI profile `receipt`.** There is no default profile on purpose: forgetting the
  profile fails loudly instead of acting as some other identity.
- **AWS Budget:** daily, credits excluded, email at 100%.
- **Read-only deploy key** for `pitstop-config` at `~/.ssh/receipt-config-argocd-ro`.
- Tools: Terraform `~> 1.17`, AWS CLI, kubectl, Helm.

## A session

```bash
terraform init                  # once per machine
terraform apply                 # ~13 min
./scripts/bootstrap-argocd.sh   # ArgoCD + root app; waits until root has synced
# ... work ...
./scripts/teardown.sh           # load balancer first, then terraform destroy
```

The cluster exists only while I'm working. Running, it costs about $0.25–0.30 an hour
(control plane, NAT, two nodes, NLB); left up, about $45 a week.

**Why teardown needs a script:** the cluster creates AWS resources Terraform doesn't know
about. The load balancer controller creates the NLB, its target group and security groups.
If `terraform destroy` runs first, the controller dies with the cluster, the NLB is
orphaned and keeps billing, and the VPC can't be deleted. `teardown.sh` stops ArgoCD,
deletes the Gateway, waits until both Kubernetes and AWS show no load balancer, then runs
`terraform destroy`. It refuses to run if any PVCs exist; EBS volume cleanup arrives with
Postgres.

## Decisions

- **Hand-written resources, not `terraform-aws-modules`.** Each resource matches a step I
  first did by hand in the console. The community VPC and EKS modules are the common
  production choice, but they hide these 38 resources behind inputs I couldn't explain
  line by line.
- **One state, destroyed every session.** The whole lifecycle is one `apply` and one
  `destroy`. Keeping the free VPC in a separate state would add cross-state wiring to save
  nothing.
- **S3 backend with native locking** (`use_lockfile`), no DynamoDB lock table.
- **EKS Pod Identity, not IRSA.** IRSA trust policies contain the cluster's OIDC issuer
  URL, which changes on every rebuild, and this cluster is rebuilt every session. Pod
  Identity roles trust `pods.eks.amazonaws.com` and survive rebuilds; only the
  associations are recreated.
- **Add-ons pinned and ordered around the node group.** `vpc-cni`, `kube-proxy` and the
  Pod Identity agent come before the nodes, which can't become Ready without networking.
  CoreDNS and EBS CSI come after: created earlier, all their replicas land on the first
  node to become Ready. `bootstrap_self_managed_addons = false` stops EKS installing its
  own unmanaged copies alongside.
- **AZ IDs (`use1-az1`, `use1-az2`), not AZ names.** `us-east-1a` points at different
  physical zones in different AWS accounts; IDs don't.
- **One NAT gateway.** One per AZ is the high-availability answer; here it would double
  the most expensive always-on item for an outage a dev cluster can live with.
- **S3 gateway endpoint.** Free, and S3 traffic from the private subnets skips the NAT's
  per-GB charge.
- **`m7i-flex.large` nodes.** The account is on the AWS free plan, which only launches
  free-tier-eligible instance types; `t3.medium` was refused.
- **No Helm or Kubernetes provider.** If Terraform also managed things inside the cluster,
  it would fight ArgoCD: Terraform's state is a snapshot from the last apply, while ArgoCD
  corrects the cluster continuously. It would also make the destroy order unsafe.

## Known limits

- One environment, no modules.
- `vpc-cni` uses the node role's CNI policy (the EKS default); it should get its own
  Pod Identity role.
- The API endpoint is public and not restricted by IP.
- `bootstrap-argocd.sh` pins the ArgoCD chart version itself. Once ArgoCD manages itself
  from `pitstop-config`, the script should read the version from there.
