data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_security_group" "alb" {
  name        = "${var.project}-alb-sg"
  description = "Allow HTTP to the load balancer"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTP from the internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project}-alb-sg" }
}

resource "aws_lb" "this" {
  name                       = "${var.project}-alb"
  load_balancer_type         = "application"
  internal                   = false
  security_groups            = [aws_security_group.alb.id]
  subnets                    = var.public_subnet_ids
  drop_invalid_header_fields = true
  enable_deletion_protection = false
}

resource "aws_lb_target_group" "this" {
  name                 = "${var.project}-tg"
  port                 = 80
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  deregistration_delay = 30

  health_check {
    path                = "/"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }
}

resource "aws_launch_template" "web" {
  name_prefix            = "${var.project}-web-"
  image_id               = data.aws_ssm_parameter.al2023.value
  instance_type          = var.instance_type
  vpc_security_group_ids = [var.web_security_group_id]

  iam_instance_profile {
    name = var.instance_profile_name
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      encrypted   = true
      volume_size = 8
      volume_type = "gp3"
    }
  }

  user_data = base64encode(<<-EOF
    #!/bin/bash
    set -eo pipefail
    dnf install -y docker jq
    systemctl enable --now docker

    REGION=ap-south-1
    IMAGE=${var.ecr_repository_url}:${var.image_tag}
    REGISTRY=$(echo "$IMAGE" | cut -d/ -f1)
    aws ecr get-login-password --region $REGION | docker login --username AWS --password-stdin $REGISTRY

    DB_SECRET=$(aws secretsmanager get-secret-value --region $REGION --secret-id ${var.db_secret_arn} --query SecretString --output text)
    DB_USER=$(echo "$DB_SECRET" | jq -r .username)
    DB_PASS=$(echo "$DB_SECRET" | jq -r '.password | @uri')
    API_KEY=$(aws secretsmanager get-secret-value --region $REGION --secret-id ${var.api_key_secret_arn} --query SecretString --output text)

    DATABASE_URL="postgresql://$DB_USER:$DB_PASS@${var.db_endpoint}/${var.db_name}?sslmode=require"

    docker pull $IMAGE
    docker run --rm -e DATABASE_URL="$DATABASE_URL" -e API_KEY="$API_KEY" $IMAGE python create_tables.py || true
    docker run -d --name incident-tracker --restart unless-stopped -p 80:8000 \
      -e DATABASE_URL="$DATABASE_URL" -e API_KEY="$API_KEY" $IMAGE
  EOF
  )

  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "${var.project}-asg-web" }
  }
}

resource "aws_autoscaling_group" "web" {
  name                      = "${var.project}-asg"
  min_size                  = var.min_size
  max_size                  = var.max_size
  desired_capacity          = var.desired_capacity
  vpc_zone_identifier       = var.public_subnet_ids
  target_group_arns         = [aws_lb_target_group.this.arn]
  health_check_type         = "ELB"
  health_check_grace_period = 300

  launch_template {
    id      = aws_launch_template.web.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "${var.project}-asg-web"
    propagate_at_launch = true
  }
}

resource "aws_autoscaling_policy" "cpu" {
  name                   = "${var.project}-cpu-target"
  autoscaling_group_name = aws_autoscaling_group.web.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 50
  }
}