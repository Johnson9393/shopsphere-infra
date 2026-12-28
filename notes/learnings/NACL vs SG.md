# NACL vs security group

ShopSphere uses **security groups** as the network control. **Do not add custom NACLs.** The VPC keeps the **default NACL** (allow all). This note is why, and what a custom NACL would look like if you ever needed one.

---

## Where they sit

| | Security group | Network ACL (NACL) |
|---|---|---|
| Attached to | **ENI** (EC2, EKS node, Aurora, extra CNI ENIs) | **Subnet** |
| Scope | That resource | Every ENI in the subnet |
| Default | **Deny** all until you add allow rules | Default NACL **allows all** in and out |
| Rules | **Allow** only | **Allow and deny** |
| State | **Stateful** | **Stateless** |
| Evaluation | All matching allows apply | **Rule number**, first match wins |

**Stateful:** allow inbound 5432 on the Aurora SG. The **reply** is allowed without an outbound rule.

**Stateless:** allow inbound 5432 on a NACL. You must **also** allow outbound ephemeral ports (typically TCP 1024–65535), or the client never gets the response.

---

## How ShopSphere actually filters

Dev VPC `10.10.0.0/16`:

- Public: `10.10.0.0/24`, `10.10.1.0/24`
- Private (EKS): `10.10.10.0/24`, `10.10.11.0/24`
- RDS: `10.10.20.0/24`, `10.10.21.0/24`

Aurora SG `dev-shopsphere-rds`: inbound **TCP 5432** from the **EKS cluster security group** only. Not `0.0.0.0/0`. Not a CIDR of the whole private subnet if we can use the cluster SG.

The subnet NACL stays default allow. If the SG were missing, the default NACL would **not** stop Postgres from the internet-facing path; public/private routing and SGs would. Custom NACLs are not the control we rely on.

---

## Example: same intent with a NACL (do not add this)

If someone put a custom NACL on the **RDS subnets** only, “Postgres only from EKS private subnets” would look like this. This is teaching, not code to paste into `aws-vpc-module`.

```hcl
resource "aws_network_acl" "rds" {
  vpc_id     = aws_vpc.main.id
  subnet_ids = aws_subnet.rds_subnets[*].id

  tags = {
    Name = "dev-shopsphere-rds"
  }
}

# Inbound Postgres from EKS private subnets (10.10.10.0/24 + 10.10.11.0/24)
resource "aws_network_acl_rule" "rds_in_5432" {
  network_acl_id = aws_network_acl.rds.id
  rule_number    = 100
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = "10.10.10.0/23"
  from_port      = 5432
  to_port        = 5432
}

# Return path — required because NACLs are stateless
resource "aws_network_acl_rule" "rds_out_ephemeral" {
  network_acl_id = aws_network_acl.rds.id
  rule_number    = 100
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = "10.10.10.0/23"
  from_port      = 1024
  to_port        = 65535
}
```

Miss `rds_out_ephemeral` and pods can “reach” 5432 but never complete a query. The SG version of this intent is one inbound rule; return is implied.

`rule_number` is order. Lower number is evaluated first. After explicit allows, unmatched traffic is denied.

---

## Same packet, both layers

User-service pod (private subnet, SG A) → Aurora (RDS subnet, SG B).

1. **SG A** must allow outbound 5432 (or all outbound, which nodes often have).
2. **SG B** must allow inbound 5432 from SG A (cluster SG in our module).
3. **NACL** on the private subnet must allow that outbound (default does).
4. **NACL** on the RDS subnet must allow inbound 5432 and outbound ephemeral (default does).

If both default NACLs allow all, **only 1 and 2 matter**. That is this platform.

---

## When enterprises still use a custom NACL

Rare. Examples: deny a bad CIDR at the **subnet** so every ENI is covered even if someone opens an SG; isolate a “data” subnet from public subnets as a belt-and-suspenders control.

Cost: stateless rules, ephemeral ports, rule numbers, and a second place that can black-hole traffic. SGs stay the day-to-day control. Custom NACLs stay out of ShopSphere.

---

## One-line interview

“SGs are stateful and on the ENI; NACLs are stateless and on the subnet. We use SGs for least privilege (Aurora 5432 from the EKS cluster SG) and leave the default NACL in place. We do not maintain custom NACLs.”
