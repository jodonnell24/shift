output "ami_id" {
  description = "Ubuntu 24.04 AMI selected for the EC2 nodes."
  value       = data.aws_ami.ubuntu_noble.id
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

output "nginx_nodeport_urls" {
  description = "Worker URLs used by scripts/validate.sh after the nginx workload is deployed."
  value = {
    for key, instance in aws_instance.node : key => "http://${instance.public_ip}:30080"
    if local.nodes[key].role == "worker"
  }
}
