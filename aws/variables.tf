variable "aws_region" {
  description = "AWS region for the lift-and-shift cluster."
  type        = string
  default     = "us-west-2"
}

variable "aws_profile" {
  description = "AWS CLI profile used by the AWS provider."
  type        = string
  default     = "lift-shift"
}

variable "project_name" {
  description = "Project name used for resource names and tags."
  type        = string
  default     = "lift-shift-k8s"
}

variable "allowed_admin_cidr" {
  description = "Public CIDR allowed to SSH, reach the Kubernetes API, and test the nginx NodePort."
  type        = string

  validation {
    condition     = can(cidrhost(var.allowed_admin_cidr, 0))
    error_message = "allowed_admin_cidr must be a valid CIDR, for example 203.0.113.10/32."
  }
}

variable "vpc_cidr" {
  description = "CIDR block for the demo VPC."
  type        = string
  default     = "10.42.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public Kubernetes subnet."
  type        = string
  default     = "10.42.1.0/24"
}

variable "availability_zone" {
  description = "Optional explicit availability zone. Defaults to the first available zone in aws_region."
  type        = string
  default     = null
}

variable "ssh_public_key_path" {
  description = "Path to the public SSH key Terraform imports into EC2."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "ssh_private_key_path" {
  description = "Path to the matching private SSH key used by generated Ansible inventory and scripts."
  type        = string
  default     = "~/.ssh/id_ed25519"
}

variable "key_pair_name" {
  description = "Name for the imported EC2 key pair."
  type        = string
  default     = "lift-shift-k8s"
}

variable "control_plane_instance_type" {
  description = "EC2 instance type for the single kubeadm control plane."
  type        = string
  default     = "t3.medium"
}

variable "worker_instance_type" {
  description = "EC2 instance type for the single worker node."
  type        = string
  default     = "t3.medium"
}

variable "root_volume_size_gb" {
  description = "Root EBS volume size for each node."
  type        = number
  default     = 30
}

variable "extra_tags" {
  description = "Additional tags to apply to AWS resources."
  type        = map(string)
  default     = {}
}

