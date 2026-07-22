# Phase 2 Validation

Phase 2 was validated with a live AWS run on July 21, 2026 Pacific time. The run provisioned the three-node kubeadm cluster and NLB, configured Kubernetes with Ansible, demonstrated worker failover and recovery through one stable URL, and then destroyed the environment.

Temporary account identifiers, instance identifiers, public addresses, and the generated NLB hostname are omitted below.

## Baseline

The three nodes were Ready and carried topology labels derived from their actual AWS placement:

```text
NAME             STATUS   ROLES           REGION      ZONE
k8s-control-01   Ready    control-plane   us-west-2   us-west-2a
k8s-worker-01    Ready    worker          us-west-2   us-west-2a
k8s-worker-02    Ready    worker          us-west-2   us-west-2b
```

Strict topology spreading placed one Ready nginx replica on each worker:

```text
NAME             READY   STATUS    NODE
nginx-demo-...   1/1     Running   k8s-worker-01
nginx-demo-...   1/1     Running   k8s-worker-02
```

The disruption budget and NLB health checks agreed that the service could lose one worker:

```text
PodDisruptionBudget: minAvailable=1, allowedDisruptions=1
NLB worker target 1: healthy
NLB worker target 2: healthy
Stable NLB endpoint: HTTP/1.1 200 OK
```

## Automated Failure Experiment

`scripts/test-failover.sh` selected `k8s-worker-01`, cordoned it, and drained its nginx pod. Because the workload requires two distinct workers and zones, Kubernetes left the replacement Pending instead of placing both replicas on the surviving worker.

The observable failure state was:

```text
nginx replica on k8s-worker-02: Ready
replacement replica: Pending
NLB target for k8s-worker-01: unhealthy (failed health checks)
NLB target for k8s-worker-02: healthy
```

Five consecutive requests through the same NLB URL returned the nginx content while worker 1 was drained:

```text
Failover request 1: HTTP content verified
Failover request 2: HTTP content verified
Failover request 3: HTTP content verified
Failover request 4: HTTP content verified
Failover request 5: HTTP content verified
```

The script then uncordoned worker 1. Kubernetes scheduled the second replica there, both replicas became Ready, and both NLB targets returned to `healthy`. The same stable endpoint still returned nginx content after recovery.

## Live-Run Corrections

The run caught three automation-boundary issues, all corrected in the repository:

1. A generated file named `group_vars/aws.yml` did not define variables for the Kubernetes hosts because `aws` was not an inventory group. Terraform now writes each node's region directly into the generated inventory, and Ansible reads it from `hostvars`.
2. An escaped `kubectl custom-columns` label expression produced `<none>` during topology validation. The check now reads node JSON with `jq`, which correctly handles the slash and dots in the standard label key.
3. The validation runner's HTTP proxy rotated its outbound address. Instead of widening NLB ingress, the run kept a `/32` rule and used the explicitly allowed control plane as a remote HTTP test client. The scripts retain local testing as the default and expose this behavior only through `HTTP_TEST_FROM_CONTROL_PLANE=true`.

These were validation and access-path problems rather than workload failures: throughout the final run, the expected pods were Ready and AWS reported the worker targets healthy.

## Teardown Check

Terraform reported:

```text
Destroy complete! Resources: 25 destroyed.
```

The Terraform state was empty afterward. Follow-up AWS service checks found no active project instances, EBS volumes, or VPC, and the named Network Load Balancer was not found. Raw proof remains local and ignored because it contains ephemeral infrastructure identifiers.
