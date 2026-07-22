output "ami_id" {
  description = "Ubuntu 24.04 AMI selected for the EC2 nodes."
  value       = data.aws_ami.ubuntu_noble.id
}

output "aws_region" {
  description = "AWS region used by validation and failover scripts."
  value       = var.aws_region
}

output "aws_profile" {
  description = "AWS CLI profile used by validation and failover scripts."
  value       = var.aws_profile
}

output "control_public_ip" {
  description = "Public IPv4 address of the kubeadm control plane."
  value       = aws_instance.node["control"].public_ip
}

output "worker_public_ips" {
  description = "Public IPv4 addresses of the worker nodes."
  value = {
    for key, instance in aws_instance.node : key => instance.public_ip
    if local.nodes[key].role == "worker"
  }
}

output "control_private_ip" {
  description = "Private IPv4 address of the kubeadm control plane."
  value       = aws_instance.node["control"].private_ip
}

output "worker_private_ips" {
  description = "Private IPv4 addresses of the worker nodes."
  value = {
    for key, instance in aws_instance.node : key => instance.private_ip
    if local.nodes[key].role == "worker"
  }
}

output "ansible_inventory_path" {
  description = "Generated Ansible inventory path."
  value       = local_file.ansible_inventory.filename
}

output "ssh_control" {
  description = "Convenience SSH command for the control-plane node."
  value       = "ssh -i ${pathexpand(var.ssh_private_key_path)} ubuntu@${aws_instance.node["control"].public_ip}"
}

output "ssh_workers" {
  description = "Convenience SSH commands for the worker nodes."
  value = {
    for key, instance in aws_instance.node : key => "ssh -i ${pathexpand(var.ssh_private_key_path)} ubuntu@${instance.public_ip}"
    if local.nodes[key].role == "worker"
  }
}

output "worker_node_names" {
  description = "Kubernetes node names used by the failover demonstration."
  value = sort([
    for key, node in local.nodes : node.name
    if node.role == "worker"
  ])
}

output "worker_targets" {
  description = "Worker node names and EC2 instance IDs used by the failover demonstration."
  value = {
    for key, node in local.nodes : key => {
      node_name   = node.name
      instance_id = aws_instance.node[key].id
    }
    if node.role == "worker"
  }
}

output "nginx_nlb_dns_name" {
  description = "Public DNS name of the nginx Network Load Balancer."
  value       = aws_lb.nginx.dns_name
}

output "nginx_url" {
  description = "Stable nginx URL used by validation and failover scripts."
  value       = "http://${aws_lb.nginx.dns_name}"
}

output "nginx_target_group_arn" {
  description = "Target group inspected by validation and failover scripts."
  value       = aws_lb_target_group.nginx.arn
}
