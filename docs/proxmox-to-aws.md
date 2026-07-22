# Proxmox To AWS Translation Notes

The original homelab pattern was a self-managed Kubernetes cluster on Proxmox: Terraform created VMs, cloud-init set node identity and networking, and Ansible used kubeadm plus Calico to create the cluster.

## What Changed

- Proxmox provider became the AWS provider.
- VM bridge/VLAN assumptions became a VPC, two public subnets across Availability Zones, a route table, an internet gateway, and security group rules.
- Static homelab IPs became Terraform-discovered EC2 public and private IPs.
- Cloud-init ISO generation became EC2 user data for hostnames.
- Phase 1 used a direct NodePort for a simple external proof. Phase 2 keeps NodePort as the Kubernetes handoff and adds an AWS Network Load Balancer for one stable, health-aware endpoint.
- Phase 2 explicitly maps AWS Availability Zones into Kubernetes topology labels and spreads the nginx replicas across workers and zones.

## What Stayed The Same

- The cluster is still self-managed Kubernetes.
- Ansible still performs the OS baseline, container runtime setup, kubeadm init, Calico install, worker join, and health checks.
- Calico still provides pod networking, configured for VXLAN.
- The lifecycle remains reproducible: create infrastructure, configure nodes, validate workload, destroy infrastructure.

## What Was Intentionally Deferred

- EKS and managed node groups.
- AWS Load Balancer Controller and Kubernetes-managed ELB/NLB integration; Terraform manages the bounded Phase 2 NLB directly.
- Ingress, cert-manager, Flux, Sealed Secrets, and observability.
- Homelab-specific services such as router/VPN/DNS appliances.

The goal remains narrower on purpose: prove that the homelab infrastructure pattern, worker-level workload placement, and health-based failover translate to EC2 before introducing managed Kubernetes or a broader AWS-native platform. Phase 2 improves worker resilience, but its single control plane is not highly available.
