output "ami_id" {
  description = "Ubuntu 24.04 AMI selected for the EC2 nodes."
  value       = data.aws_ami.ubuntu_noble.id
}

output "control_public_ip" {
  description = "Public IPv4 address of the kubeadm control plane."
  value       = aws_instance.node["control"].public_ip
}

output "worker_public_ip" {
  description = "Public IPv4 address of the worker node."
  value       = aws_instance.node["worker"].public_ip
}

output "control_private_ip" {
  description = "Private IPv4 address of the kubeadm control plane."
  value       = aws_instance.node["control"].private_ip
}

output "worker_private_ip" {
  description = "Private IPv4 address of the worker node."
  value       = aws_instance.node["worker"].private_ip
}

output "ansible_inventory_path" {
  description = "Generated Ansible inventory path."
  value       = local_file.ansible_inventory.filename
}

output "ssh_control" {
  description = "Convenience SSH command for the control-plane node."
  value       = "ssh -i ${pathexpand(var.ssh_private_key_path)} ubuntu@${aws_instance.node["control"].public_ip}"
}

output "ssh_worker" {
  description = "Convenience SSH command for the worker node."
  value       = "ssh -i ${pathexpand(var.ssh_private_key_path)} ubuntu@${aws_instance.node["worker"].public_ip}"
}

output "nginx_nodeport_url" {
  description = "URL used by scripts/validate.sh after the nginx workload is deployed."
  value       = "http://${aws_instance.node["worker"].public_ip}:30080"
}

