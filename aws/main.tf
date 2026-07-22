data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_ami" "ubuntu_noble" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }
}

locals {
  selected_azs = length(var.availability_zones) == 2 ? var.availability_zones : slice(data.aws_availability_zones.available.names, 0, 2)

  public_subnets = {
    primary = {
      availability_zone = local.selected_azs[0]
      cidr_block        = var.public_subnet_cidrs[0]
    }
    secondary = {
      availability_zone = local.selected_azs[1]
      cidr_block        = var.public_subnet_cidrs[1]
    }
  }

  common_tags = merge(var.extra_tags, {
    Project   = var.project_name
    ManagedBy = "terraform"
    Phase     = "phase-2-multi-az-workers"
  })

  nodes = {
    control = {
      name              = "k8s-control-01"
      role              = "control-plane"
      instance_type     = var.control_plane_instance_type
      subnet_key        = "primary"
      availability_zone = local.public_subnets.primary.availability_zone
    }
    worker_1 = {
      name              = "k8s-worker-01"
      role              = "worker"
      instance_type     = var.worker_instance_type
      subnet_key        = "primary"
      availability_zone = local.public_subnets.primary.availability_zone
    }
    worker_2 = {
      name              = "k8s-worker-02"
      role              = "worker"
      instance_type     = var.worker_instance_type
      subnet_key        = "secondary"
      availability_zone = local.public_subnets.secondary.availability_zone
    }
  }
}

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-vpc"
  })
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-igw"
  })
}

resource "aws_subnet" "public" {
  for_each = local.public_subnets

  vpc_id                  = aws_vpc.this.id
  cidr_block              = each.value.cidr_block
  availability_zone       = each.value.availability_zone
  map_public_ip_on_launch = true

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-public-${each.value.availability_zone}"
  })
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-public-rt"
  })
}

resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

resource "aws_security_group" "k8s" {
  name        = "${var.project_name}-nodes"
  description = "Phase 2 multi-AZ kubeadm nodes"
  vpc_id      = aws_vpc.this.id

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-nodes"
  })
}

resource "aws_security_group" "nginx_nlb" {
  name        = "${var.project_name}-nginx-nlb"
  description = "Public nginx Network Load Balancer"
  vpc_id      = aws_vpc.this.id

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-nginx-nlb"
  })
}

resource "aws_vpc_security_group_ingress_rule" "ssh_admin" {
  security_group_id = aws_security_group.k8s.id
  description       = "SSH from admin workstation"
  cidr_ipv4         = var.allowed_admin_cidr
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "nginx_nlb_admin" {
  security_group_id = aws_security_group.nginx_nlb.id
  description       = "nginx NLB HTTP from admin workstation"
  cidr_ipv4         = var.allowed_admin_cidr
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "nginx_nlb_to_nodeport" {
  security_group_id            = aws_security_group.nginx_nlb.id
  description                  = "NLB traffic and health checks to worker NodePorts"
  referenced_security_group_id = aws_security_group.k8s.id
  from_port                    = 30080
  to_port                      = 30080
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "nginx_nodeport_nlb" {
  security_group_id            = aws_security_group.k8s.id
  description                  = "nginx NodePort from the NLB only"
  referenced_security_group_id = aws_security_group.nginx_nlb.id
  from_port                    = 30080
  to_port                      = 30080
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "cluster_internal" {
  security_group_id            = aws_security_group.k8s.id
  description                  = "All node-to-node cluster traffic"
  referenced_security_group_id = aws_security_group.k8s.id
  ip_protocol                  = "-1"
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.k8s.id
  description       = "Allow all outbound traffic"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_key_pair" "admin" {
  key_name   = var.key_pair_name
  public_key = file(pathexpand(var.ssh_public_key_path))

  tags = merge(local.common_tags, {
    Name = var.key_pair_name
  })
}

resource "aws_instance" "node" {
  for_each = local.nodes

  ami                         = data.aws_ami.ubuntu_noble.id
  instance_type               = each.value.instance_type
  subnet_id                   = aws_subnet.public[each.value.subnet_key].id
  vpc_security_group_ids      = [aws_security_group.k8s.id]
  key_name                    = aws_key_pair.admin.key_name
  associate_public_ip_address = true
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    volume_size = var.root_volume_size_gb
    volume_type = "gp3"
    encrypted   = true

    tags = merge(local.common_tags, {
      Name = each.value.name
    })
  }

  user_data = <<-EOT
    #cloud-config
    preserve_hostname: false
    hostname: ${each.value.name}
    fqdn: ${each.value.name}.local
    manage_etc_hosts: true
    package_update: false
  EOT

  tags = merge(local.common_tags, {
    Name = each.value.name
    Role = each.value.role
  })
}

resource "aws_lb" "nginx" {
  name                             = "${var.project_name}-nginx"
  internal                         = false
  load_balancer_type               = "network"
  subnets                          = [for key in sort(keys(aws_subnet.public)) : aws_subnet.public[key].id]
  security_groups                  = [aws_security_group.nginx_nlb.id]
  enable_cross_zone_load_balancing = true

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-nginx"
  })
}

resource "aws_lb_target_group" "nginx" {
  name                 = "${var.project_name}-nginx"
  port                 = 30080
  protocol             = "TCP"
  target_type          = "instance"
  vpc_id               = aws_vpc.this.id
  deregistration_delay = 15

  health_check {
    enabled             = true
    healthy_threshold   = 2
    unhealthy_threshold = 2
    interval            = 10
    matcher             = "200-399"
    path                = "/"
    port                = "traffic-port"
    protocol            = "HTTP"
    timeout             = 6
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-nginx"
  })
}

resource "aws_lb_target_group_attachment" "nginx_workers" {
  for_each = {
    for key, node in local.nodes : key => node
    if node.role == "worker"
  }

  target_group_arn = aws_lb_target_group.nginx.arn
  target_id        = aws_instance.node[each.key].id
  port             = 30080
}

resource "aws_lb_listener" "nginx" {
  load_balancer_arn = aws_lb.nginx.arn
  port              = 80
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.nginx.arn
  }
}

resource "local_file" "ansible_inventory" {
  filename             = "${path.module}/../ansible/inventory.ini"
  file_permission      = "0644"
  directory_permission = "0755"
  content = templatefile("${path.module}/templates/inventory.ini.tftpl", {
    nodes                = local.nodes
    public_ips           = { for key, instance in aws_instance.node : key => instance.public_ip }
    private_ips          = { for key, instance in aws_instance.node : key => instance.private_ip }
    ansible_user         = "ubuntu"
    ssh_private_key_path = pathexpand(var.ssh_private_key_path)
  })
}

resource "local_file" "ansible_aws_vars" {
  filename             = "${path.module}/../ansible/group_vars/aws.yml"
  file_permission      = "0644"
  directory_permission = "0755"
  content              = <<-EOT
    ---
    aws_region: ${var.aws_region}
    cluster_name: ${var.project_name}
    nginx_nodeport: 30080
  EOT
}
