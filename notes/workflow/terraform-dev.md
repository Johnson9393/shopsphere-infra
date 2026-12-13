# Dev Terraform workflow

`.github/workflows/terraform-dev.yaml` is the Dev delivery pipeline. Bootstrap stays a local apply. Every later Dev plan and apply goes through this workflow.

## Approach

One workflow, two jobs, two roles.

| Run | Trigger | GitHub environment | IAM role | What it does |
|---|---|---|---|---|
| Plan | Pull request | `dev-plan` | `shopsphere-github-terraform-dev-plan` | `terraform plan` only |
| Apply | Push to `main` | `dev` | `shopsphere-github-terraform-dev` | `plan -out=tfplan`, then `terraform apply tfplan` |

`dev-plan` has no required reviewers, so a pull request plans on its own. `dev` has required reviewers and allows only `main`, so the apply waits until that run is approved. Administrators cannot bypass the rule.

GitHub sends an immutable OIDC subject for this repository. The plan role trusts `repo:Johnson9393@52963222/shopsphere-infra@1449673316:environment:dev-plan`. The apply role trusts the same prefix with `environment:dev`. The workflow reads `AWS_ROLE_ARN` and `AWS_REGION` from the environment it selects. It does not store AWS keys.

The plan role can read Dev infrastructure and Dev state. It can write only the `.tflock` file. The apply role can change Dev network, EKS, Aurora, flow logs, keys, the database secret, and state under `core-infra/dev/` and `app-infra/dev/`. It cannot change the `shopsphere-github-*` roles or the GitHub OIDC provider.

The workflow permissions are `id-token: write` and `contents: read`. The token permission is what lets the job assume a role. The contents permission is what lets it check out the Terraform.

A pull request uses the lock name `terraform-dev-pr-<number>`. A new commit on that pull request cancels the older plan. A push to `main` uses `terraform-dev-main` and does not cancel an apply that is already running. The next apply waits.

`-out=tfplan` is only on the apply job. Plan and apply are two Terraform commands. The file is how the apply uses the plan just produced instead of calculating a second one.

## Roots

The job walks these directories, in order, and skips any directory that has no `.tf` files:

- `core-infra/dev/network`
- `core-infra/dev/eks`
- `core-infra/dev/aurora`
- `app-infra/dev`

The workflow runs only when a pull request or a push to `main` changes one of those trees, or changes this workflow file. A branch rule on `main` requires the **Plan** check to pass before merge.

## First test

The first pull request added only this workflow. No Dev root existed, so **Plan** assumed the plan role and printed `No Dev Terraform roots yet`.

The first run failed with `Not authorized to perform sts:AssumeRoleWithWebIdentity`. The role trusted the repository name. GitHub sent the immutable subject, including owner id `52963222` and repository id `1449673316`. After the trust matched that subject, the plan was re-run and succeeded.

The pull request was merged. **Apply** waited on the `dev` environment. After approval it assumed the apply role and printed the same empty-root message. No AWS infrastructure was created. That run proved authentication, the approval gate, and both roles.
