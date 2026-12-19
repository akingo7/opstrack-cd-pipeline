# ==============================================================================
# OpsTrack Zero-Touch CD Target Host (AWS EC2 + Docker Engine)
# Provisions an Ubuntu 26.04 LTS host ready for automated GitHub Actions deployment
# ==============================================================================

terraform {
  required_version = ">= 1.7.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "OpsTrack-ZeroTouch-CD"
      Environment = "production"
      ManagedBy   = "Terraform"
      Week        = "Week-10"
    }
  }
}

variable "aws_region" {
  type        = string
  description = "Target AWS deployment region"
  default     = "eu-central-1"
}

variable "instance_type" {
  type        = string
  description = "EC2 compute size"
  default     = "t3.micro"
}

variable "ssh_public_key_path" {
  type        = string
  description = "Local path to SSH public key"
  default     = "./keys/ec2-key.pub"
}

# 1. Default VPC lookup
data "aws_vpc" "default" {
  default = true
}

# 2. Latest official Canonical Ubuntu LTS AMI lookup
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-*-26.04-amd64-server-*", "ubuntu/images/hvm-ssd-gp3/ubuntu-noble-*-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# 3. Register SSH Public Key in AWS
resource "aws_key_pair" "deployer_key" {
  key_name   = "opstrack-cd-key"
  public_key = file(pathexpand(var.ssh_public_key_path))
}

# 4. Firewall: Open Port 22 (SSH for CD Runner) and Port 80 (HTTP Web Access)
resource "aws_security_group" "opstrack_cd_sg" {
  name        = "opstrack-cd-target-sg"
  description = "Allow inbound SSH for deployment runner and HTTP for web traffic"
  vpc_id      = data.aws_vpc.default.id

  tags = {
    Name = "opstrack-cd-target-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "allow_ssh" {
  security_group_id = aws_security_group.opstrack_cd_sg.id
  description       = "Inbound SSH for GitHub Actions CD runner"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "allow_http" {
  security_group_id = aws_security_group.opstrack_cd_sg.id
  description       = "Inbound HTTP for public live website traffic"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "allow_all_egress" {
  security_group_id = aws_security_group.opstrack_cd_sg.id
  description       = "Outbound access for Docker image downloads and package updates"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# 5. Production Host EC2 Instance
resource "aws_instance" "opstrack_host" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  key_name               = aws_key_pair.deployer_key.key_name
  vpc_security_group_ids = [aws_security_group.opstrack_cd_sg.id]

  # IMDSv2 Token Enforcement
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_size           = 20
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  # Cloud-Init: Pre-installs Docker and sets up /opt/opstrack directory
  user_data = <<-EOF
              #!/bin/bash
              set -euo pipefail
              apt-get update -y
              apt-get install -y docker.io curl jq
              systemctl enable --now docker
              usermod -aG docker ubuntu
              mkdir -p /opt/opstrack
              chown -R ubuntu:ubuntu /opt/opstrack
              EOF

  tags = {
    Name = "opstrack-cd-production-server"
  }
}

output "ec2_public_ip" {
  description = "Public IPv4 address of the target deployment server"
  value       = aws_instance.opstrack_host.public_ip
}

output "ssh_command" {
  description = "SSH connection command for terminal access"
  value       = "ssh -i ${var.ssh_public_key_path} ubuntu@${aws_instance.opstrack_host.public_ip}"
}

output "app_url" {
  description = "HTTP URL to access the deployed OpsTrack production web application"
  value       = "http://${aws_instance.opstrack_host.public_ip}"
}