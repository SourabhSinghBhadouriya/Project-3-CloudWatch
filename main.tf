data "aws_availability_zones" "available" {}



data "aws_ami" "aws_linux2_x86" {

  most_recent = true

  owners = ["amazon"]

  filter {

    name = "name"

    values = ["amzn2-ami-hvm-*-x86_64-gp2"]

  }

  filter {

    name = "root-device-type"

    values = ["ebs"]

  }

  filter {

    name = "virtualization-type"

    values = ["hvm"]

  }

  filter {

    name = "architecture"

    values = ["x86_64"]

  }

}



resource "aws_vpc" "vpc" {

  cidr_block = var.network_address_space

  enable_dns_support = true

  enable_dns_hostnames = true

  tags = { Name = "tf-web-vpc" }

}



resource "aws_internet_gateway" "igw" {

  vpc_id = aws_vpc.vpc.id

  tags = { Name = "tf-web-igw" }

}



resource "aws_subnet" "subnet" {

  count = var.subnet_count

  vpc_id = aws_vpc.vpc.id

  cidr_block = cidrsubnet(var.network_address_space, 8, count.index)

  map_public_ip_on_launch = true

  availability_zone = data.aws_availability_zones.available.names[count.index]

  tags = { Name = "tf-web-subnet-${count.index}" }

}



resource "aws_route_table" "rtb" {

  vpc_id = aws_vpc.vpc.id

  route {

    cidr_block = "0.0.0.0/0"

    gateway_id = aws_internet_gateway.igw.id

  }

  tags = { Name = "tf-web-public-rt" }

}



resource "aws_route_table_association" "rta-subnet" {

  count = var.subnet_count

  subnet_id = aws_subnet.subnet[count.index].id

  route_table_id = aws_route_table.rtb.id

}



resource "aws_security_group" "web_sg" {

  name = "web-sg-"

  description = "Allow SSH and HTTP"

  vpc_id = aws_vpc.vpc.id

  ingress {

    from_port = 22

    to_port = 22

    protocol = "tcp"

    cidr_blocks = ["223.186.153.90/32"]

  }

  ingress {

    from_port = 80

    to_port = 80

    protocol = "tcp"

    cidr_blocks = ["0.0.0.0/0"]

  }

  egress {

    from_port = 0

    to_port = 0

    protocol = "-1"

    cidr_blocks = ["0.0.0.0/0"]

  }

  tags = { Name = "web-sg" }

}



resource "aws_instance" "myinstance" {

  count = var.instance_count

  ami = data.aws_ami.aws_linux2_x86.id

  instance_type = "t2.micro"

  subnet_id = aws_subnet.subnet[count.index % var.subnet_count].id

  vpc_security_group_ids = [aws_security_group.web_sg.id]

  key_name = var.key_name

  root_block_device {

    encrypted = true

    volume_size = 8

  }

  user_data = <<-EOF

  #!/bin/bash

  amazon-linux-extras install epel -y

  yum update -y

  yum install stress -y

  stress --cpu 1 --timeout 600 &

  EOF

  tags = {

    Name = "Terraform-${count.index + 1}"

    Role = "web"

    ManagedBy = "terraform"

  }

}



resource "aws_cloudwatch_metric_alarm" "cpu_high_alarm" {

  alarm_name = "High-CPU-alarm-project_3"

  comparison_operator = "GreaterThanThreshold"

  evaluation_periods = "1"

  metric_name = "CPUUtilization"

  namespace = "AWS/EC2"

  period = "60"

  statistic = "Average"

  threshold = "60"

  alarm_description = "Alarm when server CPU exceeds 60%"

  dimensions = { InstanceId = aws_instance.myinstance[0].id }

}



output "aws_host_ip" {

  value = aws_instance.myinstance[*].private_ip

}



output "aws_public_dns" {

  value = aws_instance.myinstance[*].public_dns

}



output "web_instance_public_ips" {

  value = aws_instance.myinstance[*].public_ip

}



output "web_urls" {

  value = [for ip in aws_instance.myinstance[*].public_ip : "http://${ip}"]

}


