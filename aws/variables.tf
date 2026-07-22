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
  description = "Public CIDR allowed to SSH to the nodes."
  type        = string

  validation {
    condition     = can(cidrhost(var.allowed_admin_cidr, 0))
    error_message = "allowed_admin_cidr must be a valid CIDR, for example 203.0.113.10/32."
  }
}

variable "allowed_http_cidr" {
  description = "Public CIDR allowed to reach the nginx NLB over HTTP. This is often the same as allowed_admin_cidr, but explicit proxies may use a different egress address."
  type        = string

  validation {
    condition     = can(cidrhost(var.allowed_http_cidr, 0))
    error_message = "allowed_http_cidr must be a valid CIDR, for example 203.0.113.10/32."
  }
}

variable "vpc_cidr" {
  description = "CIDR block for the demo VPC."
  type        = string
  default     = "10.42.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for the two public Kubernetes subnets."
  type        = list(string)
  default     = ["10.42.1.0/24", "10.42.2.0/24"]

  validation {
    condition = (
      length(var.public_subnet_cidrs) == 2 &&
      alltrue([for cidr in var.public_subnet_cidrs : can(cidrhost(cidr, 0))])
    )
    error_message = "public_subnet_cidrs must contain exactly two valid CIDR blocks."
  }
}

variable "availability_zones" {
  description = "Optional two availability zones. Defaults to the first two available zones in aws_region."
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.availability_zones) == 0 || length(var.availability_zones) == 2
    error_message = "availability_zones must be empty or contain exactly two availability zones."
  }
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
  description = "EC2 instance type for each of the two worker nodes."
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
