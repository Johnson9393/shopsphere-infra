# Aurora module

The Aurora module is one PostgreSQL cluster for one call. The same module is used in the non-prod account and the prod account. Nothing in it is tied to one account.

A regional cluster is one database in a single region. The cluster owns the storage. Aurora keeps six copies of that storage across three Availability Zones. Instances are the compute attached to that storage. One instance is the writer. The other is a reader of the same data. Applications use the writer endpoint, which follows the current writer. The reader endpoint spreads reads.

## How it is called

**Lower environments.** Each of dev, qa, and uat calls the module once. `create_global_cluster` stays `false`. The cluster name defaults to `<env>-shopsphere`, so dev is `dev-shopsphere`. High availability is inside the region only: database subnets in two zones, one writer, one reader. A whole-region failure is not covered. That is what the global database is for.

**Prod account.** Preprod and prod use the same module in two calls, both in one account. The primary call sets `create_global_cluster` to `true` and creates the global cluster plus the writer region. The second call, in the other region, sets `is_global_secondary` to `true` and passes `global_cluster_identifier` from the primary output. The secondary has no master password and no database name of its own. Aurora attaches it because of the global cluster id, then replicates the primary, including the `postgres` database.

The security group can take several EKS security groups, so one shared non-prod cluster is possible. This project does not do that. Dev gets its own call.

## What the resources do

**`aws_rds_cluster.this`** is the cluster: storage, endpoints, encryption, backups, and the subnet group. The engine is Aurora PostgreSQL. The master password is created by Aurora and stored in Secrets Manager. Instances are not public. Storage is encrypted. PostgreSQL logs go to CloudWatch. The cluster uses the database subnet group and a security group that allows port 5432 only from the EKS security groups passed in.

**`database_name`** is set on this cluster only for a normal primary:

`local.is_primary && !var.create_global_cluster ? var.database_name : null`

Dev is a normal primary, so both sides are true and the cluster gets `postgres`. A prod primary that creates the global cluster sets `null` here. The name is set on `aws_rds_global_cluster` instead, still `postgres`. A secondary is `null` because `is_primary` is false. The global cluster id, not the database name, is how Aurora finds the secondary.

**`aws_rds_cluster_instance.this`** creates one instance per entry in `var.instances`. The default is `writer` at promotion tier 1 and `reader` at promotion tier 2, both `db.t3.medium`. The instance resource does not set an Availability Zone. It joins the cluster, and the cluster uses the database subnet group. That group contains the two database subnets passed from the VPC module. Aurora places the writer in one zone and the reader in the other. The lowest promotion tier is the writer. If it fails, Aurora promotes the reader and the writer endpoint follows it.

**VPC side of the same design.** The VPC module creates one database subnet per entry in `rds_subnets`, in the zone on that entry. Two zones exist when the caller passes two different zones. Every database subnet is associated with `rds_rt`. That route table has no internet route. The local route carries traffic between the two zones and from the private subnets.

## Lab choice

`deletion_protection` stays `false` and `skip_final_snapshot` stays `true`. A destroy removes the cluster, and Terraform destroys the writer and the reader with it, without keeping a final snapshot. These two settings do not reduce the cost while the cluster is running. The running cost is the two instances. They only matter on delete.

With that lab choice, the rest of the module is production-grade for both accounts.

## What we learned

- `&&` is true only when both sides are true. `||` is true when either side is true. The database-name line is an `&&`, so dev gets `postgres` and a global primary or a secondary gets `null`.
- Private subnets and the Kubernetes service CIDR are different networks. Database subnets are real VPC addresses. The service CIDR is only for Kubernetes Service addresses and is not used by Aurora.
- Deleting the cluster deletes the writer and the reader.
