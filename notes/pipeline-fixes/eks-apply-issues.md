# Dev EKS apply issues

Issues hit while applying the Dev EKS stack through GitHub Actions, and how each one was fixed. Bootstrap IAM changes are applied from the laptop with `AWS_PROFILE=nonprod-admin`. Dev EKS itself is never applied from the laptop.

The apply role is `shopsphere-github-terraform-dev`. IAM for that role lives in `bootstrap/nonprod/github-oidc/main.tf`.

Terraform core (the CLI) compares `.tf` with state and tells the AWS provider what to create, update, or delete. The provider calls AWS and returns attributes. Core writes those attributes into state. Core never talks to AWS directly.

---

## 1. Apply failed: `logs:DescribeLogGroups` on a blank log-group ARN

### Error

```text
Error: reading CloudWatch Logs Log Group (/aws/eks/dev-shopsphere/cluster): listing CloudWatch Logs Log Groups:
operation error CloudWatch Logs: DescribeLogGroups, https response error StatusCode: 400,
AccessDeniedException: User: arn:aws:sts::071138597726:assumed-role/shopsphere-github-terraform-dev/GitHubActions
is not authorized to perform: logs:DescribeLogGroups
on resource: arn:aws:logs:us-east-1:071138597726:log-group::log-stream:
because no identity-based policy allows the logs:DescribeLogGroups action

  with module.eks.aws_cloudwatch_log_group.cluster[0]
```

The module creates `/aws/eks/dev-shopsphere/cluster` so control-plane logs have retention. Terraform is not inventorying the account. After create (and on every plan), the provider **reads that one group** so core can store ARN, retention, and tags in state. CloudWatch has no GetLogGroup API that IAM treats as the named group. The read is `DescribeLogGroups`, a **list** call.

### Why it failed

`logs:DescribeLogGroups` was already on the apply role. It was **not** a missing action. It was attached only to:

```text
arn:aws:logs:us-east-1:071138597726:log-group:/aws/eks/*
arn:aws:logs:us-east-1:071138597726:log-group:/aws/rds/*
```

IAM matches action **and** resource. Create, delete, and retention use the real group name, so `/aws/eks/*` matches and `CreateLogGroup` succeeded.

`DescribeLogGroups` does not target one group. CloudWatch still sends IAM a resource ARN, with the **name left blank**:

```text
arn:aws:logs:us-east-1:071138597726:log-group::log-stream:
```

`/aws/eks/*` does not match an empty name, so IAM denied it. The plan role already had `DescribeLogGroups` on `Resource = "*"`, which is why plan could work and apply could not.

KMS finished in the same run (`aws_kms_key.eks` and `alias/dev-shopsphere-eks`). Those create-and-read calls succeeded, so they belong in Dev state. Leave them.

### Fix

In `bootstrap/nonprod/github-oidc/main.tf`, apply policy `aws_iam_policy.terraform_dev`, split the old `Sid = "Logs"` into two statements:

```hcl
{
  Sid      = "DescribeLogGroups"
  Effect   = "Allow"
  Action   = ["logs:DescribeLogGroups"]
  Resource = "*"
},
{
  Sid    = "Logs"
  Effect = "Allow"
  Action = [
    "logs:CreateLogGroup",
    "logs:DeleteLogGroup",
    "logs:PutRetentionPolicy",
    "logs:ListTagsForResource",
    "logs:TagResource",
    "logs:UntagResource"
  ]
  Resource = [
    "arn:aws:logs:us-east-1:${local.account_id}:log-group:/aws/eks/*",
    "arn:aws:logs:us-east-1:${local.account_id}:log-group:/aws/rds/*"
  ]
}
```

`Resource = "*"` is required because the **list API** is authorized with a blank ARN. It does not let the role create other groups or read log events. Create, delete, retention, and tags stay on EKS and RDS groups only.

### Apply the IAM change (laptop)

```bash
cd bootstrap/nonprod/github-oidc
export AWS_PROFILE=nonprod-admin
terraform init
terraform plan
terraform apply
```

The GitHub apply role cannot change its own policy. The plan should update `aws_iam_policy.terraform_dev` only.

---

## 2. Orphan: log group created in AWS, missing from state

### What was in AWS

After the failed apply:

```bash
aws logs describe-log-groups \
  --log-group-name-prefix /aws/eks/dev-shopsphere/cluster \
  --region us-east-1
```

`/aws/eks/dev-shopsphere/cluster` existed (retention 1 day, empty). The laptop IAM apply does **not** remove it. That stack owns GitHub roles, not EKS.

### Why it is an orphan, not drift

| | In state? | In AWS? |
|---|---|---|
| Drift | Yes | Yes (but different) |
| Orphan | No | Yes |

`CreateLogGroup` was allowed, so AWS created the group. The following `DescribeLogGroups` failed, so the provider could not return attributes and core did not write the resource into Dev state. Next apply would try to create the same name and fail with already exists. See also `notes/learnings/drift-orphan.md`.

The KMS key from the same run is not this problem: its read succeeded, so it is in state. Do not delete it.

### Fix

Delete only the orphan group, then confirm it is gone:

```bash
aws logs delete-log-group \
  --log-group-name /aws/eks/dev-shopsphere/cluster \
  --region us-east-1

aws logs describe-log-groups \
  --log-group-name-prefix /aws/eks/dev-shopsphere/cluster \
  --region us-east-1
```

`logGroups` must be `[]`.

### Resume the Dev apply (GitHub)

**Actions** → failed **Terraform Dev** run on `main` → **Re-run failed jobs** → **Review deployments** → **Approve and deploy**.

Do not apply Dev EKS from the laptop.

---

## 3. Apply failed: `iam:GetRole` on the EKS node-group service-linked role

### Error

Cluster, VPC CNI, cluster OIDC provider, and the nonprod admin access entry had already been created:

```text
module.eks.aws_eks_cluster.main: Creation complete after 12m38s [id=dev-shopsphere]
...
Error: creating EKS Node Group (dev-shopsphere:dev-shopsphere-application):
operation error EKS: CreateNodegroup,
InvalidRequestException: Failed to validate if SLR: AWSServiceRoleForAmazonEKSNodegroup
already exists due to missing permissions for 'iam:GetRole'

  with module.eks.aws_eks_node_group.main["application"]
```

Leave those completed resources. They are in AWS and in state.

### Why it failed

Three roles are involved:

| Role | Who assumes it | Purpose |
|---|---|---|
| `shopsphere-github-terraform-dev` | GitHub Actions | Terraform plan/apply |
| `dev-shopsphere-*` | EKS / EC2 | Cluster role and node instance role |
| `AWSServiceRoleForAmazonEKSNodegroup` | EKS nodegroup service | AWS-owned plumbing: EC2, ENIs, managed node groups |

EKS is not checking whether **the node group** already exists. Before `CreateNodegroup` proceeds, it checks whether the **service-linked role** exists. That check is `iam:GetRole` on:

```text
arn:aws:iam::071138597726:role/aws-service-role/eks-nodegroup.amazonaws.com/AWSServiceRoleForAmazonEKSNodegroup
```

The caller is still the GitHub apply role. `eks:CreateNodegroup` was already allowed. `iam:GetRole` was already allowed, but only on `dev-shopsphere-*` (`Sid = "DevIam"`). That covers the cluster and node instance roles Terraform created. It does not match `role/aws-service-role/...`.

`iam:CreateServiceLinkedRole` was already allowed for `eks-nodegroup.amazonaws.com`. Create is not the same as read. Without `GetRole` on the SLR, EKS cannot tell whether the SLR exists, so it refuses the node group.

This change does **not** PassRole the SLR to EKS and does **not** give `GetRole` to EKS. EKS already assumes that SLR. It gives the **apply role** permission to **read** AWS service-linked roles.

### Fix

In `bootstrap/nonprod/github-oidc/main.tf`, apply policy `aws_iam_policy.terraform_dev_platform`, add this statement after `Sid = "ServiceLinkedRoles"` and before `Sid = "DenyPipelineRoles"`:

```hcl
{
  Sid      = "GetServiceLinkedRoles"
  Effect   = "Allow"
  Action   = ["iam:GetRole"]
  Resource = "arn:aws:iam::${local.account_id}:role/aws-service-role/*"
},
```

Read-only on AWS-owned SLRs (EKS, node groups, RDS). It does not create or delete those roles, and `DenyPipelineRoles` still blocks `shopsphere-github-*`.

Do not add `aws-service-role/*` to `Sid = "DevIam"`. That statement also has `CreateRole` / `DeleteRole`.

### Apply and resume

```bash
cd bootstrap/nonprod/github-oidc
export AWS_PROFILE=nonprod-admin
terraform plan
terraform apply
```

Then **Actions** → **Re-run failed jobs** → approve.

---

## Pattern

Both IAM failures were the same shape: **the action was already in the policy; the resource ARN on the request was not.**

| Call | What Terraform/EKS wanted | What IAM saw | Policy had | Needed |
|---|---|---|---|---|
| Read the EKS log group | `/aws/eks/dev-shopsphere/cluster` | blank `log-group:` | `/aws/eks/*`, `/aws/rds/*` | `DescribeLogGroups` on `*` |
| Create node group | check SLR exists | `role/aws-service-role/.../AWSServiceRoleForAmazonEKSNodegroup` | `GetRole` on `dev-shopsphere-*` | `GetRole` on `role/aws-service-role/*` |

Create/delete stay scoped. List/read APIs that AWS authorizes on a different ARN need a matching resource (often `*` or `aws-service-role/*`).
