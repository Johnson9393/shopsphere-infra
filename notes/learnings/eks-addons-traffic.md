# EKS addons, IPs, and service-to-service traffic

How a pod on Dev EKS gets an IP, how another pod finds it by name, and what kubelet, VPC CNI, kube-proxy, and CoreDNS each do. This is **east-west** traffic: pod to pod inside the cluster. It is not browser-to-app (that needs a LoadBalancer or Ingress later).

Example used throughout: **user-service** must call **product-service**. Each is pods plus a ClusterIP Service in namespace `default`.

---

## Two kinds of IP

| Kind | Example | Who allocates it | Where it lives |
|---|---|---|---|
| Node IP | `10.10.11.131` | AWS, at EC2 launch | Primary ENI, VPC subnet |
| Pod IP | `10.10.11.20` | VPC CNI | Extra IPs / extra ENIs, same VPC |
| Service ClusterIP | `172.20.34.20` | Kubernetes API server | Service CIDR on the control plane, **not** the VPC |

Pod IPs are real VPC addresses. ClusterIPs are virtual. AWS does not route ClusterIPs. kube-proxy makes them work on each node.

---

## 1. ENI and the node IP

An **ENI** (elastic network interface) is a virtual network card in the VPC. It has a MAC, one or more private IPs, and security groups.

When the managed node group launches an EC2 instance, **AWS** attaches the **primary ENI** in a **private subnet**. The first IP on that ENI is the **node IP**. The instance is “in” that subnet because that ENI is in that subnet.

VPC CNI does **not** assign the node IP. The node exists even if the CNI addon is missing.

---

## 2. VPC CNI (`aws-node`) — pod IPs

### What it is

EKS addon `vpc-cni` deploys a DaemonSet named **`aws-node`** in `kube-system`. One pod per node. There is no pod named `vpc-cni`.

### Why we need it

A pod needs its **own** VPC IP so AWS can route to it and so security groups can apply. It cannot borrow the node IP. Without CNI, app pods stay in `ContainerCreating` with no IP.

### How it gets pod IPs

The `aws-node` pod runs **ipamd**. It keeps a pool of IPs on **that** node.

1. It first asks AWS for **secondary IPs on the primary ENI** (slots left after the node’s own IP).
2. Each ENI has a **fixed** number of IPv4 slots from the **instance type**. On `t3.small`: 3 ENIs, 4 IPs per ENI. When the primary ENI is full, CNI attaches **another ENI** and uses IPs on that card.
3. Hard stop: instance ENI/IP limit, or the subnet has no free IPs. kubelet also has **max-pods** so Kubernetes will not schedule a pod that cannot get an IP.
4. By default CNI keeps a **warm pool** of IPs so a new pod does not wait on the EC2 API.

On the node, CNI creates the veth, puts the pod IP in the pod namespace, and adds host routes so local packets enter the right pod. Across nodes, the pod IP sits on an ENI, so the **VPC** routes to whichever node owns that IP.

### Why Terraform creates VPC CNI before the node group

The node does **not** need CNI to get a node IP. The addon is first so that when kubelet starts, CNI is already on the cluster, `aws-node` can run at once, and **pods** get IPs immediately.

In `aws-eks-module`, the node group `depends_on` `aws_eks_addon.vpc_cni`. kube-proxy and CoreDNS `depends_on` the node group (those addons are pods that need a node). Reversing VPC CNI and the node group would cycle.

---

## 3. Service ClusterIP — stable virtual IP

You do not pick this IP in the Service manifest (usually). You create a Service. The **API server** allocates an unused address from the cluster **Service CIDR** and stores it as `spec.clusterIP`.

On EKS the default Service CIDR is **`172.20.0.0/16`**. It is a control-plane setting (`kubernetes_network_config.service_ipv4_cidr`). It is **not** a VPC subnet. You may set your own CIDR **only at cluster create**. It must not overlap the VPC (`10.10.0.0/16` here). You cannot grow it later.

Each Service object gets its **own** ClusterIP. Two exceptions: headless (`clusterIP: None`) and ExternalName. If the CIDR is exhausted, **new** Services fail to create; existing ones keep their IPs.

The first Service is `kubernetes.default` (the API), often `172.20.0.1`.

---

## 4. kube-proxy — Service networking

### What it is

EKS addon `kube-proxy`. DaemonSet: one pod per node. Userspace process that **writes kernel rules**. It does not assign IPs and is not a hop on the packet path.

### Why we need it

A ClusterIP is virtual. Nothing listens on it. kube-proxy programs **iptables/netfilter DNAT** (or IPVS) on **that node**:

```text
packet to Service ClusterIP:port  →  rewrite destination to a ready pod IP:port
```

Without it you can still reach a pod by its VPC IP. You cannot use ClusterIP or names that resolve to ClusterIP.

These are **not** VPC route-table routes. The **kernel** applies DNAT. kube-proxy only keeps the rules in sync.

### How it knows which pod IPs

1. Service + **selector** → which pods belong to the Service.
2. The **EndpointSlice controller** (control plane) watches pods and Services and writes **EndpointSlices** (current pod IPs).
3. kube-proxy watches EndpointSlices and Services, then updates iptables.
4. When a pod is replaced, the EndpointSlice changes; kube-proxy rewrites the rules. The ClusterIP stays the same.

kube-proxy does **not** wait for a DNS lookup. The rules are already there before user-service sends a packet.

---

## 5. CoreDNS — name to ClusterIP

### What it is

EKS addon `coredns`. A **Deployment** (default **2** replicas) plus a Service named **`kube-dns`** in `kube-system` (ClusterIP, often `172.20.0.10`).

### Why we need it

Pods call other apps by **name**, not by ClusterIP or pod IP. CoreDNS turns the name into the **Service ClusterIP** (or into pod IPs for a headless Service). It does not pick which pod and does not program iptables.

### Why two replicas

DNS is on almost every service call. If the only CoreDNS pod dies, name lookups fail cluster-wide. Two replicas keep DNS up across a restart. On a **one-node** lab both pods sit on the same node, so that is process HA, not node HA.

### Where the DNS name comes from

You do not create the FQDN as a separate object. It is built from the Service:

```text
<service-name>.<namespace>.svc.cluster.local
```

Service `product-service` in `default` is automatically `product-service.default.svc.cluster.local`. CoreDNS serves it as soon as the Service exists.

CoreDNS maps **name → that Service’s ClusterIP**. It does **not** map one Service IP to another Service IP.

---

## 6. `/etc/resolv.conf` — how a pod finds CoreDNS

This file is **inside each pod**. It is **not** a catalog of Services. It does not store `product-service` or its ClusterIP.

Typical contents (kubelet writes this; `dnsPolicy: ClusterFirst`):

```text
nameserver 172.20.0.10
search default.svc.cluster.local svc.cluster.local cluster.local
```

| Field | Meaning |
|---|---|
| `nameserver` | Where to send DNS queries: the **kube-dns** ClusterIP (CoreDNS behind it). Same address for almost every app pod. |
| `search` | Suffixes so `product-service` becomes `product-service.default.svc.cluster.local`. Includes **that pod’s namespace**. |

The **user pod’s OS** reads this file, not CoreDNS. Without it, the app would not know to query CoreDNS.

---

## 7. kubelet — node agent

**kubelet** is the agent on **every node**. It is **not** a DaemonSet. It is a **systemd process on the EKS node AMI**. It starts with the EC2 instance, **before** any pod. If kubelet were a DaemonSet, nothing could start the first pod.

It:

- registers the node with the API
- starts/stops containers (via containerd)
- mounts volumes
- writes `/etc/resolv.conf`
- reports Ready / NotReady
- calls the CNI plugin so the pod gets an IP

`aws-node` and `kube-proxy` run as pods **because** kubelet starts them.

Order on a node: EC2 boots → kubelet starts → node joins the API → kubelet runs addon pods and app pods.

---

## 8. Who does what (short)

| Component | Purpose | If it is missing |
|---|---|---|
| Primary ENI (AWS) | Node is on the private subnet; node IP | Instance has no VPC network |
| VPC CNI (`aws-node`) | Pod VPC IPs and on-node wiring | App pods stuck without IPs |
| API server + Service CIDR | Allocates ClusterIPs | No stable Service VIP |
| EndpointSlice controller | Pod IPs for each Service | kube-proxy has no backends |
| kube-proxy | iptables DNAT ClusterIP → pod IP | Name/VIP do not reach pods |
| CoreDNS | Name → ClusterIP | Service names do not resolve |
| `/etc/resolv.conf` | Pod knows which DNS server to ask | Pod never queries CoreDNS |
| kubelet | Runs the node and the pods | Instance never joins / never runs pods |

---

## 9. Full example: user-service calls product-service

**product-service**

- Pods: `10.10.11.30` (VPC CNI)
- Service ClusterIP: `172.20.34.20` (API server)
- DNS: `product-service.default.svc.cluster.local` (from Service name + namespace)

**user-service** pod must talk to product-service.

1. The user pod’s process looks up `product-service` (or the FQDN).
2. The OS reads `/etc/resolv.conf`, uses `nameserver 172.20.0.10` and search `default.svc.cluster.local`.
3. The DNS query goes to the kube-dns ClusterIP. kube-proxy DNATs that to a **CoreDNS pod IP**. VPC CNI delivers it.
4. CoreDNS reads the **product-service** object and returns **`172.20.34.20`**. It does not return `10.10.11.30`.
5. The user pod opens a connection to `172.20.34.20`.
6. On that node, **kernel iptables** (installed earlier by kube-proxy from EndpointSlices) DNAT `172.20.34.20` → `10.10.11.30`.
7. VPC CNI / VPC deliver the packet to the product pod.

If the product pod is replaced and gets `10.10.11.40`, CoreDNS still returns `172.20.34.20`. The EndpointSlice updates; kube-proxy updates iptables. The name and Service IP stay stable.

Same in reverse for `user-service.default.svc.cluster.local`.

```text
user pod
  → resolv.conf (ask 172.20.0.10)
  → CoreDNS (name → 172.20.34.20)
  → connect to ClusterIP
  → kube-proxy iptables (172.20.34.20 → 10.10.11.30)
  → VPC CNI (packet to product pod)
```

---

## 10. Addon create order in this module

```text
cluster
  → vpc-cni addon
  → node group (depends on vpc-cni)
  → kube-proxy addon (depends on node group)
  → CoreDNS addon (depends on node group)
```

VPC CNI before nodes: pod networking ready as soon as a node joins. kube-proxy and CoreDNS after nodes: they must schedule onto a node; CoreDNS also needs a pod IP from CNI.

---

## 11. What this note is not

- **North-south** (laptop or internet → app): ClusterIP is not reachable from outside. LoadBalancer / Ingress later.
- **Scheduler**: picks which node a pod runs on. CNI and kube-proxy do not place pods.
- **NodePort / LoadBalancer**: extra Service types; inside the cluster they still use kube-proxy.

API server is the source of truth. CoreDNS, kube-proxy, and kubelet **watch** it. EndpointSlices are written on the control plane, not by CoreDNS.
