# Validation Proof Template

Use this when publishing a sanitized proof summary. Do not include live public IPs, kubeconfig content, tokens, or account identifiers.

## Environment

- AWS region: `us-west-2`
- Nodes: 1 control plane, 1 worker
- Instance type: `t3.medium`
- Kubernetes: `1.35.5`
- CNI: Calico `v3.32.0`

## Commands

```bash
terraform apply
./scripts/run-ansible.sh
./scripts/validate.sh
./scripts/destroy.sh
```

## Expected Evidence

```text
kubectl get nodes
NAME             STATUS   ROLES           AGE   VERSION
k8s-control-01   Ready    control-plane   ...   v1.35.5
k8s-worker-01    Ready    <none>          ...   v1.35.5
```

```text
curl http://<worker-public-ip>:30080
HTTP/1.1 200 OK
```

