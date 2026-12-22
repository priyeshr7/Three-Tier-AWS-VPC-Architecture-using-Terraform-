mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }
  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }
}
mock_provider "random" {}

run "three_tiers" {
  command = plan

  assert {
    condition     = length(module.vpc.public_subnets) == 3 && length(module.vpc.private_subnets) == 3 && length(module.vpc.database_subnets) == 3
    error_message = "Expected three subnets in each tier."
  }

  assert {
    condition     = length(module.vpc.natgw_ids) == 1 && length(module.vpc.database_nat_gateway_route_ids) == 0
    error_message = "Expected one shared NAT gateway with no database NAT routes."
  }

  assert {
    condition     = length(module.alb.target_group_arns) == 1 && module.asg.autoscaling_group_desired_capacity == 2
    error_message = "Expected one target group and two application instances."
  }
}

run "custom_ports" {
  command = plan

  variables {
    alb_http_tcp_listeners_port    = 8080
    alb_target_groups_backend_port = 8081
    rds_port                       = 3307
  }

  override_module {
    target = module.rds
    outputs = {
      db_instance_address = "db.example.test"
    }
  }

  assert {
    condition     = strcontains(local.user_data, "Listen 8081/") && strcontains(local.user_data, "fsockopen('db.example.test', 3307,")
    error_message = "Apache and the database check must use the configured backend ports."
  }
}
