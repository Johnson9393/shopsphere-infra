# Terraform import

Import puts an existing AWS resource into a Terraform state file. It does not create or change the resource. After a clean import, `terraform plan` says no changes.

We imported the non-prod state bucket `shopsphere-tfstate-nonprod-use1` and its versioning, encryption, public access block, and ownership controls. The real configuration stays in `bootstrap/nonprod/state/main.tf`.

Three ways do the same job. Pick one based on how many resources you already understand.

## 1. One command per resource

Use this for a handful of resources when you are learning the import id.

```bash
export AWS_PROFILE=nonprod-admin
terraform import aws_s3_bucket.this shopsphere-tfstate-nonprod-use1
terraform import aws_s3_bucket_versioning.this shopsphere-tfstate-nonprod-use1
terraform import aws_s3_bucket_server_side_encryption_configuration.this shopsphere-tfstate-nonprod-use1
terraform import aws_s3_bucket_public_access_block.this shopsphere-tfstate-nonprod-use1
terraform import aws_s3_bucket_ownership_controls.this shopsphere-tfstate-nonprod-use1
terraform plan
```

The resource block must already be in the configuration. The last argument is the AWS id. For these five bucket resources, that id is the bucket name.

This is what we ran the first time. It does not belong in a pull request, so a reviewer cannot see the import. Fine for five resources. Not how a team imports more than that.

## 2. Import blocks, one apply

Use this in real work. The import is reviewed in a pull request.

Put each block directly above the resource it adopts:

```hcl
import {
  to = aws_s3_bucket.this
  id = "shopsphere-tfstate-nonprod-use1"
}

resource "aws_s3_bucket" "this" {
  bucket = "shopsphere-tfstate-nonprod-use1"
}
```

`to` is the resource address. `id` is the same AWS id you would pass to `terraform import`.

```bash
terraform plan
terraform apply
```

A correct plan says `5 to import, 0 to add, 0 to change, 0 to destroy`. If it says `to add`, the import blocks are missing and Terraform wants to create the bucket. Do not apply that plan.

After the apply, delete the `import` blocks and leave the `resource` blocks. Run `terraform plan` again. It should say no changes.

In the pipeline, a pull request runs the plan, merge runs the apply, and a second pull request removes the blocks. The blocks are the instruction for that one apply. They are not kept.

To practice this again on a resource that is already in state, remove it from the state file only. This does not delete it in AWS.

```bash
terraform state rm aws_s3_bucket.this
```

## 3. Generate the resource file

Use this when the resource exists and you do not want to write the `resource` block by hand. You write only the `import` blocks. Terraform writes the resources.

```bash
terraform plan -generate-config-out=generated.tf
```

The output file must not already exist. The plan says `config will be generated`. Generation is still marked experimental.

The generated file is a dump. Terraform then rejects lines it wrote, because they are values the provider sets itself. On this bucket that was `arn`, `bucket_domain_name`, `bucket_region`, `hosted_zone_id`, `id`, `region`, an empty `bucket_prefix` next to `bucket`, and the deprecated `grant` block. Encryption and versioning were also nested inside `aws_s3_bucket` even though they are separate resources.

Clean `generated.tf`, then plan again without `-generate-config-out`. That flag will not overwrite a file that is already there.

```bash
terraform plan
```

Apply only after that plan is imports only. Then delete the `import` blocks.

We practiced this in `bootstrap/nonprod/import-lab` and did not apply. That folder had its own local state. Applying there would have put the same bucket in a second state. The lab folder can be deleted. The real state stays in `bootstrap/nonprod/state`.

## Which one to use

| Situation | Way |
|---|---|
| A few known resources, learning the id | `terraform import` |
| A reviewed change, any number you can name | `import` blocks and one apply |
| You know the ids but not the arguments | `import` blocks plus `-generate-config-out` |

For a whole account, a `list` query can write both the `import` blocks and the `resource` blocks: `terraform query -generate-config-out=generated.tf`. You still review the file, apply once, and remove the import blocks. Import one layer at a time, not the whole account into one state.
