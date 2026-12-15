# Drift vs orphan

Terraform state is the source of truth for resources this stack manages. When live AWS and that picture disagree, it is usually one of two problems: **drift** or an **orphan**.

## Drift

The resource is **in state** and **in AWS**, but someone (or something) changed AWS outside Terraform. The next `plan` shows update, replace, or delete to push AWS back toward the `.tf` config.

### Simple example (ShopSphere VPC)

- State and code say the VPC Name tag is `dev-shopsphere`.
- Someone renames it in the console to `dev-shopsphere-temp`.
- Next plan: **update in-place** on the Name tag.

That mismatch is drift.

### How teams handle drift

1. Run `terraform plan` (PR, scheduled pipeline, or Terraform Cloud / Spacelift drift run).
2. Decide which side is correct:
   - **AWS is right** (intentional hotfix) → change `.tf` / tfvars to match → plan again until **no changes**.
   - **Terraform is right** (accident / policy violation) → **apply** via the approved pipeline → AWS matches git again.
3. Do not blindly apply if the live change must be kept; apply would wipe the hotfix.

### Interview framing

“In our platform, state is the source of truth for what we manage. We detect drift with plan on PRs and on a schedule. If plan shows changes we did not commit, we decide: codify the live change in Terraform, or apply to enforce git. Production changes go through PR plan and approved apply so drift stays rare.”

---

## Orphan

The resource is **in AWS** but **not in state**. Terraform tries to **create** it and AWS returns “already exists,” or Terraform never manages it at all. That is **not** drift.

### Simple example (ShopSphere EKS lab)

- A failed Apply created CloudWatch log group `/aws/eks/dev-shopsphere/cluster` (or left a KMS key) before state recorded it cleanly.
- Next apply: `ResourceAlreadyExistsException` on the log group, or a second key/alias conflict.
- Fix: **delete** the orphan, or **import** it into state, then plan/apply.

### Drift vs orphan (one line)

| | In state? | In AWS? | Typical plan/apply signal |
|---|---|---|---|
| Drift | Yes | Yes (but different) | Update / replace to match config |
| Orphan | No | Yes | Create fails with already exists |

---

## Common enterprise drift scenarios

1. **Console / ClickOps** — security group rule, instance type, or tag edited in the AWS UI.
2. **Incident hotfix** — ASG/node desired count raised in console and not put in git yet.
3. **Second tool** — old CloudFormation, another pipeline, or a script touching the same resource.
4. **AWS / addon defaults** — EKS addon version or a service-managed setting moved under you.
5. **IAM / SSO** — permission set or trust policy changed in Identity Center outside the repo.
6. **Taggers** — FinOps or org tag policies rewrite `Owner` / `CostCenter`.
7. **Secrets / parameters** — value changed in Secrets Manager or SSM; code still has the old shape.
8. **Deleted in console** — resource gone in AWS but still in state; plan wants recreate (related cleanup).

Prevention: PR-only changes for shared envs, scheduled plans, and no production ClickOps.

---

## Scenarios to explain in interviews

### 1. Security group opened in the console

**What:** During an outage someone added an inbound rule on an SG in the console. Next pipeline plan showed a change on that rule.

**Handle:** Confirmed it was temporary. Did not update Terraform. Approved **apply** so the rule was removed and AWS matched git. Called out that shared-env changes must go through PR.

**Line:** “Unauthorized ClickOps; we enforced IaC as source of truth.”

### 2. Hotfix that must stay

**What:** Node group desired size was raised in the console for load. Plan wanted to scale it back.

**Handle:** Treated AWS as correct for the moment. Updated `desired_size` in tfvars, PR → plan clean → merge/apply so state matched the hotfix. Tuned properly later.

**Line:** “We codified intentional drift so the next apply would not undo production.”

### 3. Tag / naming drift

**What:** Another team’s tagger changed `Environment` or `Name`. Plan showed tag updates.

**Handle:** If tags were wrong, apply to restore. If FinOps tags were required, added them to `default_tags` in Terraform and planned clean.

**Line:** “We either reverted rogue tags or absorbed required tags into the module.”

### 4. Orphan mistaken for drift

**What:** A CloudWatch log group or KMS key existed in AWS but not in state; apply failed with already exists.

**Handle:** Named it an **orphan**, not drift. Deleted or **imported**, then apply.

**Line:** “I separate drift (in state, config differs) from orphans (not in state).”

### Closing line

“We detect with frequent plans, decide code versus AWS, either update Terraform or apply to remediate, and prevent repeats with PR-only changes in shared environments.”
