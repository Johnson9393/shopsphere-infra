# EKS module

The EKS module is one Kubernetes cluster for one environment. The same module is called once per environment, in that environment's account. Cluster name, Kubernetes version, and node size are inputs, so dev and prod stay separate.

Creating the cluster and using the cluster are different permissions.

- The GitHub OIDC role is allowed, by its IAM policy, to call AWS and create the cluster, the node group, and the access entries. It is not a Kubernetes admin.
- People and deploy jobs get in through EKS access entries. A platform SSO role gets cluster admin. A deploy role can be limited to edit inside one namespace. Developers can be limited to view.

The module builds the control plane, the cluster IAM role (`eks.amazonaws.com` trusts it and receives `AmazonEKSClusterPolicy`), managed node groups in the private subnets, the node role, the three required addons (VPC CNI, kube-proxy, CoreDNS), and the OIDC provider so a pod can assume an IAM role later.

## What changed

**Access.** `authentication_mode` is `API`, so only access entries can call the Kubernetes API. `bootstrap_cluster_creator_admin_permissions` defaults to `false`, so the role that runs Terraform does not become a permanent cluster admin. `access_entries` replaces the old admin-only list. Each entry has a principal ARN, an EKS policy (`AmazonEKSClusterAdminPolicy`, `AmazonEKSAdminPolicy`, `AmazonEKSEditPolicy`, or `AmazonEKSViewPolicy`), and a scope of `cluster` or `namespace`.

**API endpoint.** Public access defaults to `false`, so the API is reachable from the VPC. If a caller turns public access on, `public_access_cidrs` must contain at least one CIDR. That check is a `lifecycle` precondition, so `plan` fails before AWS is called.

**Secret encryption.** Encryption stays on. `cluster_encryption_key_arn` is required while encryption is enabled. The module does not create the KMS key. The environment folder passes the ARN of a key in that account. The precondition is an OR: if encryption is off the check passes; if encryption is on, the key ARN must be set or plan fails and the error is shown.

**Cluster security group.** The module outputs `cluster_security_group_id`. Aurora will allow Postgres only from this group.

**Control-plane logs.** All five log types go to CloudWatch. The module creates `/aws/eks/<cluster-name>/cluster` first and sets `cluster_log_retention_days` (default 90). The cluster depends on that log group so EKS does not create a group that never expires. CloudWatch accepts values such as 1, 7, 30, and 90. It does not accept 2. The lab can pass `1`.

**Addons.** kube-proxy and CoreDNS depend on the node group, because both run as pods. VPC CNI stays before the node group. The node group already depends on it, and reversing that would cycle.

## What we learned

- An IAM role has a trust policy and a permissions policy. The cluster role's trust policy lets `eks.amazonaws.com` call `sts:AssumeRole`. STS then returns temporary credentials. That is a service trust, not federation.
- Identity-based policies are AWS managed, customer managed, or inline. `AmazonEKSClusterPolicy` is AWS managed. This project uses identity-based policies and resource-based policies (role trust, S3 bucket policy). Permission boundaries, session policies, and IAM ACLs are unused. Service control policies belong later, in the management account only.
- A pod is not an IAM user. EKS issues it an OIDC token. The IAM OIDC provider is what AWS trusts. The role's trust policy names one service account, and the role's permissions policy decides which AWS APIs the pod can call. The module outputs the provider ARN, the issuer host, and the issuer URL for that trust policy.
- `!enabled || key_is_set` passes when encryption is off, or when encryption is on and the key is present. The error is shown only when the whole condition is false.
