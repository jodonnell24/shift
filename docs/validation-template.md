# Phase 2 Validation Proof Template

Use this when publishing a sanitized proof summary. Do not include live public IPs, kubeconfig content, tokens, or account identifiers.

## Environment

- AWS region: `us-west-2`
- Nodes: 1 control plane, 2 workers across 2 Availability Zones
- Instance type: `t3.medium`
- Kubernetes: `1.35.5`
- CNI: Calico `v3.32.0`

## Commands

```bash
terraform apply
./scripts/run-ansible.sh
./scripts/validate.sh
./scripts/test-failover.sh
./scripts/destroy.sh
```

## Expected Evidence

```text
kubectl get nodes -L topology.kubernetes.io/zone
NAME             STATUS   ROLES           AGE   VERSION   ZONE
k8s-control-01   Ready    control-plane   ...   v1.35.5   us-west-2a
k8s-worker-01    Ready    worker          ...   v1.35.5   us-west-2a
k8s-worker-02    Ready    worker          ...   v1.35.5   us-west-2b
```

```text
kubectl get pods -l app=nginx-demo -o wide
NAME              READY   STATUS    NODE
nginx-demo-...    1/1     Running   k8s-worker-01
nginx-demo-...    1/1     Running   k8s-worker-02
```

```text
aws elbv2 describe-target-health ...
TARGET          STATE
<worker-01>     healthy
<worker-02>     healthy

curl http://<nlb-dns-name>
HTTP/1.1 200 OK
```

```text
drain k8s-worker-01
<worker-01>     unhealthy
<worker-02>     healthy

curl http://<same-nlb-dns-name>
HTTP/1.1 200 OK

uncordon k8s-worker-01
<worker-01>     healthy
<worker-02>     healthy
```
