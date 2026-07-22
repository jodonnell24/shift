# Homelab Kubernetes Lift-And-Shift To AWS

This repo takes the shape of a self-managed Proxmox homelab Kubernetes cluster and proves it can run on AWS EC2 with reproducible infrastructure.

Phase 1 proved the basic two-node migration path. Phase 2 adds a second worker in another Availability Zone, explicit Kubernetes topology labels, replica spreading, health probes, a PodDisruptionBudget, and validation that checks both placement and HTTP reachability. The project still avoids EKS, load balancers, ingress, GitOps, and observability so the infrastructure translation remains isolated.

## Architecture

- AWS region: `us-west-2`
- Network: one VPC `10.42.0.0/16` and two public subnets across two Availability Zones
- Compute: one kubeadm control plane and two workers, all `t3.medium`
- OS: latest official Ubuntu 24.04 LTS AMI from Canonical
- Kubernetes: kubeadm with containerd, Kubernetes `1.35.5`, Calico `v3.32.0`
- Workload: two nginx replicas required to run on separate workers and Availability Zones
- Validation: NodePort `30080` is tested through both worker public IPs

This improves worker and workload resilience, but the single control plane is still not highly available. The public subnets and NodePort remain bounded portfolio-test choices rather than a production exposure model.

## Quick Start

Prerequisites on the workstation:

- Terraform
- Ansible
- jq
- AWS CLI profile named `lift-shift`
- kubectl
- SSH key at `~/.ssh/id_ed25519` and `~/.ssh/id_ed25519.pub`

Create a Terraform variable file:

```bash
cd aws
cp terraform.tfvars.example terraform.tfvars
```

Set `allowed_admin_cidr` to your current public IP as a `/32`:

```bash
../scripts/get-admin-cidr.sh
```

Provision AWS infrastructure:

```bash
terraform init
terraform plan
terraform apply
```

Configure Kubernetes:

```bash
cd ..
./scripts/run-ansible.sh
```

Deploy and validate nginx:

```bash
./scripts/validate.sh
```

Tear it down:

```bash
./scripts/destroy.sh
```

## Safety Notes

- `terraform.tfvars`, Terraform state, generated inventory, proof output, kubeconfigs, and keys are intentionally ignored.
- The AWS provider uses the normal credential chain for profile `lift-shift`; no credentials belong in this repo.
- Run `./scripts/static-checks.sh` before publishing changes.

See [docs/runbook.md](docs/runbook.md) for the full live-run checklist and [docs/proxmox-to-aws.md](docs/proxmox-to-aws.md) for the comparison story.

The original live Phase 1 run is preserved in [docs/phase1-validation.md](docs/phase1-validation.md).
