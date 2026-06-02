# Proxmox To AWS Translation Notes

The original homelab pattern was a self-managed Kubernetes cluster on Proxmox: Terraform created VMs, cloud-init set node identity and networking, and Ansible used kubeadm plus Calico to create the cluster.

## What Changed

- Proxmox provider became the AWS provider.
- VM bridge/VLAN assumptions became a VPC, public subnet, route table, internet gateway, and security group rules.
- Static homelab IPs became Terraform-discovered EC2 public and private IPs.
- Cloud-init ISO generation became EC2 user data for hostnames.
- Bare-metal LoadBalancer behavior was deferred; Phase 1 uses a NodePort for a simple external proof.

## What Stayed The Same

- The cluster is still self-managed Kubernetes.
- Ansible still performs the OS baseline, container runtime setup, kubeadm init, Calico install, worker join, and health checks.
- Calico still provides pod networking, configured for VXLAN.
- The lifecycle remains reproducible: create infrastructure, configure nodes, validate workload, destroy infrastructure.

## What Was Intentionally Deferred

- EKS and managed node groups.
- AWS Load Balancer Controller and ELB/NLB integration.
- Ingress, cert-manager, Flux, Sealed Secrets, and observability.
- Homelab-specific services such as router/VPN/DNS appliances.

The Phase 1 goal is narrower on purpose: prove that the homelab infrastructure pattern translates to EC2 before introducing managed Kubernetes or AWS-native platform services.

