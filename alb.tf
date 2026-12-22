# Supporting Resources

module "alb_http_sg" {
  source  = "terraform-aws-modules/security-group/aws"
  version = "5.3.0"

  name        = var.alb_sg_name
  vpc_id      = module.vpc.vpc_id
  description = var.alb_sg_description

  ingress_with_cidr_blocks = [{
    from_port   = var.alb_http_tcp_listeners_port
    to_port     = var.alb_http_tcp_listeners_port
    protocol    = "tcp"
    cidr_blocks = join(",", var.alb_sg_ingress_cidr_blocks)
  }]
  egress_rules = ["all-all"]
  tags         = var.alb_sg_tags
}

# Application load balancer (ALB)

module "alb" {
  source                = "terraform-aws-modules/alb/aws"
  version               = "8.7.0"
  name                  = var.alb_name
  vpc_id                = module.vpc.vpc_id
  subnets               = module.vpc.public_subnets
  create_security_group = false
  security_groups       = [module.alb_http_sg.security_group_id]

  http_tcp_listeners = [
    {
      port               = var.alb_http_tcp_listeners_port
      protocol           = "HTTP"
      target_group_index = 0
    }
  ]

  target_groups = [
    {
      name             = var.alb_target_group_name
      backend_protocol = "HTTP"
      backend_port     = var.alb_target_groups_backend_port
      target_type      = "instance"
      stickiness       = { "enabled" = true, "type" = "lb_cookie" }
      health_check = {
        enabled             = true
        interval            = 30
        path                = "/health.php"
        port                = "traffic-port"
        healthy_threshold   = 3
        unhealthy_threshold = 3
        timeout             = 6
        protocol            = "HTTP"
        matcher             = "200"
      }
    },
  ]

  tags = var.alb_tags
}
