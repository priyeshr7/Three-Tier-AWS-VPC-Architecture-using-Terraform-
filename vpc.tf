# Virtual private cloud (VPC)

module "vpc" {
  source                             = "terraform-aws-modules/vpc/aws"
  version                            = "5.21.0"
  name                               = var.vpc_name
  cidr                               = var.vpc_cidr
  azs                                = var.vpc_azs
  private_subnets                    = var.vpc_private_subnets
  public_subnets                     = var.vpc_public_subnets
  database_subnets                   = var.vpc_database_subnets
  database_subnet_group_tags         = var.rds_db_subnet_group_tags
  create_database_subnet_group       = true
  create_database_subnet_route_table = true
  enable_dns_hostnames               = true
  enable_dns_support                 = true
  enable_nat_gateway                 = true
  single_nat_gateway                 = true
  tags                               = var.vpc_tags
}

data "aws_db_subnet_group" "database" {
  name = module.vpc.database_subnet_group_name
}
