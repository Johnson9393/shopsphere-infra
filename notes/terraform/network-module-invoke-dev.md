# Dev network module invocation

`core-infra/network` is the live Terraform root that calls `aws-vpc-module`. One codebase serves every environment. Dev values live in `environments/dev/`. QA, preprod, and prod will add their own folder under `environments/` with a matching `backend.hcl` and tfvars file. The `.tf` files stay shared.

## Layout

| File | Role |
|---|---|
| `versions.tf` | Terraform `>= 1.12.0`, AWS provider `~> 6.0`, empty `backend "s3" {}` |
| `variables.tf` | Inputs with no defaults: region, environment, CIDR, NAT flags, flow-log retention, subnet lists |
| `locals.tf` | `name = "${var.environment}-shopsphere"`, common tags |
| `providers.tf` | AWS provider uses `var.aws_region` only (no profile; CI assumes the role) |
| `main.tf` | Module call only |
| `outputs.tf` | VPC id, public/private/RDS subnet ids, flow-log bucket name |
| `environments/dev/backend.hcl` | Partial backend config for Dev state |
| `environments/dev/dev.tfvars` | Dev network values |

State address cannot use variables inside the backend block, so init takes `-backend-config=environments/dev/backend.hcl`. Plan and apply take `-var-file=environments/dev/dev.tfvars`.

## Module call

`main.tf` calls the VPC module by git tag, not by commit SHA:

```hcl
source = "git::https://github.com/Johnson9393/aws-vpc-module.git?ref=v1.2.0"
```

Arguments come from locals and variables:

- `vpc_name` ← `local.name` (`dev-shopsphere` when `environment = "dev"`)
- `vpc_cidr`, `aws_region`, `need_ngw`, `need_single_ngw`, `flow_log_retention_days`
- `public_subnets`, `private_subnets`, `rds_subnets`
- `default_tags` ← `local.tags`

Outputs forward the module outputs so later stacks (EKS, Aurora) can read the network.

## Dev values

`environments/dev/backend.hcl`:

- Bucket: `shopsphere-tfstate-nonprod-use1`
- Key: `core-infra/dev/network/terraform.tfstate`
- Region: `us-east-1`
- `encrypt = true`, `use_lockfile = true`

`environments/dev/dev.tfvars`:

- Region `us-east-1`, environment `dev`, CIDR `10.10.0.0/16`
- `need_ngw = true`, `need_single_ngw = true` (one NAT for Dev cost)
- `flow_log_retention_days = 1`
- Two AZs (`us-east-1a`, `us-east-1b`)
- Public: `10.10.0.0/24`, `10.10.1.0/24`
- Private: `10.10.10.0/24`, `10.10.11.0/24`
- RDS: `10.10.20.0/24`, `10.10.21.0/24`

## Workflow updates

`.github/workflows/terraform-dev.yaml` was pointed at this root.

Path filters changed from `core-infra/dev/**` to `core-infra/network/**` (plus `app-infra/dev/**` and the workflow file itself).

The root list became:

- `core-infra/network`

Plan and Apply now pass:

```text
terraform init  -backend-config=environments/dev/backend.hcl
terraform plan  -var-file=environments/dev/dev.tfvars
```

Apply still uses `-out=tfplan` then `terraform apply tfplan`.

A `workflow_dispatch` job was added for manual Dev apply or destroy from `main`, with inputs `environment` (`dev` only for now) and `action` (`apply` | `destroy`). That job uses the same backend and tfvars paths, driven by the chosen environment name. Destroy walks the root list in reverse so dependents can be added later without changing the pattern.
