# VPC module

The VPC module is the network for one environment. The same module is called once per environment, in whichever account that environment lives in. Dev and prod pass different names and CIDRs. Nothing in the module is fixed to an account.

Enterprise layout we kept:

- Public subnets hold the load balancer and the NAT gateways.
- Private subnets hold the EKS nodes. They reach the internet only through NAT.
- Database subnets hold Aurora. They have no path to the internet.
- Security groups, not custom network ACLs, decide which resource may talk to which. NACLs stay at the AWS default.
- Production passes subnets in two Availability Zones and sets `need_single_ngw` to `false`, so one NAT failure does not cut off the private subnets. Lower environments may use one NAT.

## What changed

**Database route table.** The database subnets had no route table of their own, so they used the VPC main table. That table only has the local route today, but any route added to it later would be inherited by the database. Each database subnet is now associated with `aws_route_table.rds_rt`. That table has no `0.0.0.0/0` route. AWS still adds the local route, so pods in the private subnets can reach Aurora on port 5432, and Aurora has no route out.

**VPC flow logs.** The module now records accepted and rejected traffic for the VPC and writes it to a private S3 bucket in the same account. The bucket blocks public access, enforces bucket-owner ownership, encrypts with the S3-managed key, and expires objects after `flow_log_retention_days`. The default in the module is 1 day for this lab. A later production call passes a longer value, such as 90. `max_aggregation_interval` is 600, so Amazon combines one conversation for up to ten minutes before writing one record. `60` is the only finer option.

## What we learned

- A flow log is metadata, not the request body: source, destination, port, accept or reject, and bytes.
- Retention controls how long objects stay in S3. The aggregation interval controls how finely each conversation is split. Only 60 and 600 are valid.
- Traffic from a pod to Aurora stays inside the VPC. DNS resolves the Aurora name to a private IP, TCP 5432 is allowed by the Aurora security group, and the database route table's local route delivers the packet. No NAT and no internet gateway are involved.
- The flow-log bucket is created by the module, once per VPC call, so each environment keeps its own logs.
