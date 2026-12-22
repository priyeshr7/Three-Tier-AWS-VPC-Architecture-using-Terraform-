# Three-tier AWS VPC with Terraform

I built this demo to show how a public load balancer can serve a PHP application while keeping the EC2 instances and MySQL database in private subnets. The home page checks whether the application can open a TCP connection to RDS. It does not log in or run SQL.

```mermaid
flowchart TD
    Client[Browser] -->|HTTP 80| ALB[Public Application Load Balancer]
    ALB -->|HTTP 80| App[Private EC2 Auto Scaling group]
    App -->|TCP 3306| DB[(Private RDS MySQL)]
    App -->|Outbound package downloads| NAT[One public NAT gateway]
    NAT --> IGW[Internet gateway]
```

## How I implemented it

I configured the AWS provider in [main.tf](main.tf) to read the region from [terraform.tfvars](terraform.tfvars). I used the Terraform AWS community modules and pinned their versions in each module block. The provider versions are recorded in [.terraform.lock.hcl](.terraform.lock.hcl).

### 1. Separate the network into three tiers

In [vpc.tf](vpc.tf), I created a `10.0.0.0/16` VPC with DNS enabled and one subnet per tier in each Availability Zone.

| Tier | us-east-1a | us-east-1b | us-east-1c |
| --- | --- | --- | --- |
| Public | 10.0.1.0/24 | 10.0.2.0/24 | 10.0.3.0/24 |
| Application | 10.0.11.0/24 | 10.0.12.0/24 | 10.0.13.0/24 |
| Database | 10.0.21.0/24 | 10.0.22.0/24 | 10.0.23.0/24 |

The public subnets route to an internet gateway. The application subnets share a NAT gateway for outbound traffic. The database subnets use a separate route table with no internet or NAT default route.

### 2. Route requests to healthy instances

In [alb.tf](alb.tf), I placed the Application Load Balancer in the public subnets. Its HTTP listener forwards requests to an instance target group. The load balancer checks `/health.php` every 30 seconds and expects HTTP 200. This endpoint checks the web tier independently so a database outage won't trigger replacement of otherwise healthy web servers.

### 3. Launch the application

In [asg.tf](asg.tf), I configured a launch template and an Auto Scaling group across the private application subnets. The demo requests two `t3.micro` instances with a minimum of zero and a maximum of two. The group replaces unhealthy instances. There is no demand-based scaling policy.

I used the [Amazon Linux 2023 public SSM parameter](https://docs.aws.amazon.com/linux/al2023/ug/ec2.html) to select a regional x86-64 image. [bootstrap.sh.tftpl](bootstrap.sh.tftpl) installs Apache and PHP, writes the two pages and starts the services. The application security group accepts web traffic only from the load balancer security group. The instance role supports Systems Manager access without opening SSH.

### 4. Connect the database tier

In [rds.tf](rds.tf), I assigned an encrypted, single-AZ MySQL 8.4 instance to the VPC's database subnet group. Only the application security group can reach its MySQL port. RDS manages the master password in Secrets Manager. [outputs.tf](outputs.tf) exposes the secret ARN, and the application receives only the database hostname and port.

## Run the project

Use Terraform 1.10 or later. For a deployment, configure AWS credentials and permissions for the resources above, IAM, SSM, CloudWatch Logs and Secrets Manager. The commands below use the AWS CLI to check the account.

**Before deploying**, review [terraform.tfvars](terraform.tfvars). The demo allows public HTTP from `0.0.0.0/0`. Limit `alb_sg_ingress_cidr_blocks` to your public IP with a `/32` prefix for personal testing. If you change regions, update `vpc_azs` and check [RDS instance class support](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Concepts.DBInstanceClass.Support.html). AWS charges can accrue while resources exist, including the NAT gateway, ALB, EC2 and RDS.

### Choose where to store state

New demos use local state. Keep the state file private and backed up. **If you already deployed this project, reconnect to the original state before planning.** A new empty state can lead Terraform to propose duplicate resources. Review any replacements and database upgrades carefully.

For a new S3 backend, use an existing bucket you control with versioning enabled. Copy the example before initialization and substitute your own values.

```sh
cp backend.tf.example backend.tf
terraform init -backend-config="bucket=YOUR_BUCKET" \
  -backend-config="key=three-tier/terraform.tfstate" \
  -backend-config="region=us-east-1"
```

The example enables S3 lock files. For an existing deployment, preserve the actual bucket, key, region, workspace and locking configuration. Coordinate any locking changes with other state users.

### Check the configuration

For local state, run `terraform init` first. The tests use mocked providers and plan only. They check the network layout, instance count, target group and custom application and database ports.

```sh
terraform fmt -check -recursive
terraform validate
terraform test
```

### Deploy and verify

```sh
aws sts get-caller-identity
terraform plan -out=tfplan
terraform show tfplan
# Continue only after reviewing the saved plan.
terraform apply tfplan
```

With the default listener port, run the following once the load balancer DNS name resolves.

```sh
host=$(terraform output -raw lb_dns_name)
curl -fsS "http://$host/health.php"
curl -fsS "http://$host/"
```

Expect `OK` from the health check and `Database port reachable.` on the home page. If the ALB returns 503, inspect target health and check `/var/log/cloud-init-output.log` on an instance through Session Manager. If only the database check fails, check RDS status, the configured port and the database security group.

## Clean up

**The demo disables automated backups and deletion protection and skips the final RDS snapshot.** Save any data you need before destroying the stack. Review the proposed deletions when prompted.

```sh
terraform destroy
```

For a production deployment, add HTTPS, enable backups and deletion protection, and evaluate Multi-AZ RDS and a NAT gateway per Availability Zone. The demo's single NAT gateway and single-AZ database are availability risks.
