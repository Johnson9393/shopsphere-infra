# Dev network plan and apply fixes

Issues hit while applying and destroying the Dev network stack through GitHub Actions, and how each one was fixed. Bootstrap IAM changes are applied from the laptop with `AWS_PROFILE=nonprod-admin`. The Dev network itself is never applied from the laptop.

---

## 1. Apply failed: `s3:GetBucketCORS` on the flow-log bucket

### Error

```text
Error: reading S3 Bucket (dev-shopsphere-flow-logs-071138597726) CORS configuration:
api error AccessDenied: User: .../shopsphere-github-terraform-dev/GitHubActions
is not authorized to perform: s3:GetBucketCORS
on resource: "arn:aws:s3:::dev-shopsphere-flow-logs-071138597726"
```

AWS provider 6 refreshes optional bucket attributes (CORS, website, and others) on `aws_s3_bucket`, even when those features are unused. The apply role had create/read for encryption, policy, lifecycle, and tags, but not CORS.

### Fix

In `bootstrap/nonprod/github-oidc/main.tf`, under the apply policy statement `Sid = "FlowLogBuckets"`, allow all S3 Get APIs on the flow-log buckets so the next optional Get does not fail the same way. Do the same on the plan role under `Sid = "ReadStateAndFlowLogs"` so a later PR plan can refresh the same bucket.

Apply policy (`FlowLogBuckets`) — add:

```hcl
"s3:Get*",
```

Plan policy (`ReadStateAndFlowLogs`) — add:

```hcl
"s3:Get*",
```

### Apply the IAM change (laptop)

```bash
cd bootstrap/nonprod/github-oidc
export AWS_PROFILE=nonprod-admin
terraform init
terraform plan
terraform apply
```

### Resume the Dev apply (GitHub)

**Actions** → failed **Terraform Dev** run on `main` → **Re-run failed jobs** → **Review deployments** → **Approve and deploy**.

---

## 2. Apply failed again: `s3:GetBucketWebsite` on the same bucket

### Error

```text
Error: reading S3 Bucket (dev-shopsphere-flow-logs-071138597726) website configuration:
api error AccessDenied: ... is not authorized to perform: s3:GetBucketWebsite
```

Adding only `s3:GetBucketCORS` was not enough. The provider then called `GetBucketWebsite`.

### Fix

Same as issue 1: use `"s3:Get*"` on both `FlowLogBuckets` and `ReadStateAndFlowLogs` instead of listing one Get action at a time. Re-apply the OIDC stack from the laptop, then **Re-run failed jobs** and approve again.

---

## 3. Apply failed: `logs:CreateLogDelivery` when creating the VPC flow log

### Error

```text
Error: creating Flow Log (vpc-...):
api error 400: User: .../shopsphere-github-terraform-dev/GitHubActions
is not authorized to perform: logs:CreateLogDelivery
because no identity-based policy allows the logs:CreateLogDelivery action
```

`ec2:CreateFlowLogs` was already allowed. Delivery of flow logs to S3 also needs the CloudWatch Logs delivery APIs.

### Fix

In `bootstrap/nonprod/github-oidc/main.tf`, apply policy, `Sid = "Network"` (resource `"*"`), add:

```hcl
"logs:CreateLogDelivery",
"logs:DeleteLogDelivery",
"logs:GetLogDelivery",
"logs:ListLogDeliveries",
```

`DeleteLogDelivery` is required so a later destroy can remove the delivery. Plan role does not need these write actions.

### Apply and resume

```bash
cd bootstrap/nonprod/github-oidc
export AWS_PROFILE=nonprod-admin
terraform apply
```

Then **Actions** → **Re-run failed jobs** → approve. Apply completed after this fix.

---

## 4. Destroy failed: flow-log bucket not empty, and `ec2:DisassociateAddress` denied

### Errors

```text
Error: deleting S3 Bucket (dev-shopsphere-flow-logs-071138597726):
api error BucketNotEmpty: The bucket you tried to delete is not empty
```

```text
Error: disassociating EC2 EIP (...):
api error UnauthorizedOperation: ... is not authorized to perform: ec2:DisassociateAddress
```

Flow logs had already written objects. Terraform does not empty an S3 bucket on destroy unless `force_destroy = true`. NAT teardown also disassociates the Elastic IP; the apply role had `AllocateAddress` and `ReleaseAddress` but not `DisassociateAddress`.

### Fix A — IAM (OIDC, apply role)

In `Sid = "Network"`, add:

```hcl
"ec2:DisassociateAddress",
```

```bash
cd bootstrap/nonprod/github-oidc
export AWS_PROFILE=nonprod-admin
terraform apply
```

### Fix B — empty the bucket for the stuck destroy (same day)

**S3** → `dev-shopsphere-flow-logs-071138597726` → delete all objects → **Actions** → destroy run → **Re-run failed jobs** → approve.

### Fix C — module change so the next destroy empties the bucket itself

In `aws-vpc-module` `flow-logs.tf`:

```hcl
resource "aws_s3_bucket" "flow_logs" {
  bucket        = "${lower(var.vpc_name)}-flow-logs-${data.aws_caller_identity.current.account_id}"
  force_destroy = true

  tags = merge(var.default_tags, {
    Name = "${var.vpc_name}-flow-logs"
  })
}
```

Tag and push the module:

```bash
cd /path/to/aws-vpc-module
git checkout main
git pull
git tag -a v1.3.0 -m "Allow flow-log bucket destroy when objects remain."
git push origin v1.3.0
```

Point the Dev root at the new tag in `core-infra/network/main.tf`:

```hcl
source = "git::https://github.com/Johnson9393/aws-vpc-module.git?ref=v1.3.0"
```

PR that change, merge, and approve Apply once so state records `force_destroy`. After that, a manual destroy can delete the bucket even when log objects remain.

### Manual destroy path (GitHub)

**Actions** → **Terraform Dev** → **Run workflow** → branch `main` → environment `dev` → action `destroy` → **Run workflow** → **Review deployments** → **Approve and deploy**.

---

## 5. Bootstrap IAM PR never started Plan

### Symptom

PR that only changed `bootstrap/nonprod/github-oidc/main.tf` showed **Plan** as `Expected — Waiting for status to be reported`. No workflow run appeared under **Actions**.

### Cause

`.github/workflows/terraform-dev.yaml` path filters include `core-infra/network/**`, `app-infra/dev/**`, and the workflow file. They do not include `bootstrap/**`, so the job never starts. The branch ruleset still requires the **Plan** check.

### Fix

**Settings** → **Rules** → Dev Terraform ruleset → enforcement **Disabled** → merge the bootstrap PR → set enforcement **Active** again. Bootstrap remains a local apply; the PR only records the IAM source in git.
