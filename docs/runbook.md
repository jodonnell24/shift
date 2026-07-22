# Phase 2 Multi-AZ Worker Runbook

This runbook takes the repo from empty AWS account context to validated nginx on a three-node kubeadm cluster, then destroys the stack.

## 1. Confirm Local Tools

```bash
terraform version
ansible --version
aws --version
kubectl version --client=true
jq --version
```

The expected AWS profile name is `lift-shift`.

```bash
aws configure list --profile lift-shift
```

If credentials are missing, configure them through your preferred flow:

```bash
aws configure --profile lift-shift
# or
aws configure sso --profile lift-shift
```

## 2. Prepare Terraform Variables

```bash
cd aws
cp terraform.tfvars.example terraform.tfvars
```

Set both restricted source CIDRs:

```bash
../scripts/get-admin-cidr.sh
```

`allowed_admin_cidr` controls SSH and `allowed_http_cidr` controls access to the public NLB. They are normally identical, but an explicit HTTP proxy can produce a different egress address. Keep both as `/32`s unless you intentionally need wider source ranges.

## 3. Provision EC2 Infrastructure

```bash
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan
terraform apply
```

Terraform writes `ansible/inventory.ini` after apply, including each node's public IP, private IP, AWS region, and Availability Zone. The generated runtime file is not committed.

## 4. Build Kubernetes With Ansible

```bash
cd ..
./scripts/run-ansible.sh
```

The playbook installs containerd, kubelet, kubeadm, kubectl, and cri-tools on all three nodes; initializes the control plane on its private EC2 IP; applies Calico VXLAN; joins both workers; labels every node with its AWS region and Availability Zone; then waits for all nodes and CoreDNS to become healthy.

## 5. Validate nginx

```bash
./scripts/validate.sh
```

The validation script applies `workloads/nginx-nodeport.yaml`, waits for rollout, proves the two replicas are on different workers in different Availability Zones, waits for both NLB targets to become healthy, curls the stable NLB endpoint, checks the PodDisruptionBudget, and writes proof under `proof/`.

By default, HTTP validation runs from the workstation. If that client has unstable or proxied HTTP egress, set `allowed_http_cidr` to the control plane's public `/32`, apply that rule update, and run validation from that explicitly allowed test client:

```bash
HTTP_TEST_FROM_CONTROL_PLANE=true ./scripts/validate.sh
```

Useful manual checks:

```bash
terraform -chdir=aws output
ssh -i ~/.ssh/id_ed25519 ubuntu@$(terraform -chdir=aws output -raw control_public_ip)
kubectl get nodes -o wide -L topology.kubernetes.io/region,topology.kubernetes.io/zone
kubectl get pods -A -o wide
```

## 6. Demonstrate Failover And Recovery

```bash
./scripts/test-failover.sh
```

The script verifies the two-target baseline, drains one worker, waits for its NLB target to become unhealthy, confirms the same NLB URL continues responding through the remaining worker, uncordons the drained worker, and waits for both the Deployment and NLB target group to recover. An exit trap attempts to uncordon the selected worker if the test stops early.

Use the same `HTTP_TEST_FROM_CONTROL_PLANE=true` prefix here when validation used the control plane as the restricted HTTP test client.

## 7. Debug If Needed

```bash
./scripts/collect-debug.sh
```

The debug bundle captures Terraform outputs, node status, kube-system pods, Calico daemonset details, NLB target health, the stable HTTP endpoint, `crictl ps -a`, and kubelet journals from the control plane and both workers.

## 8. Destroy

```bash
./scripts/destroy.sh
```

Cleanup is complete when Terraform reports destroy success and no `Project=lift-shift-k8s` EC2 instances, EBS volumes, load balancers, target groups, VPCs, or security groups remain.
