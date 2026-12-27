terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {}
}

provider "aws" {
  region = "us-west-2"
}

resource "aws_ecr_repository" "app" {
  name                 = "unicycling-registration"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 10
        description  = "Keep last 5 prod deployments (rollback buffer)"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["prod-"]
          countType     = "imageCountMoreThan"
          countNumber   = 5
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 20
        description  = "Keep last 10 images (current staging + recent undeployed builds)"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 10
        }
        action = { type = "expire" }
      },
    ]
  })
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}

# ---- CI IAM user (CircleCI) ----

resource "aws_iam_user" "circleci" {
  name = "circleci-unicycling-registration"
}

resource "aws_iam_access_key" "circleci" {
  user = aws_iam_user.circleci.name
}

resource "aws_iam_policy" "circleci" {
  name = "circleci-unicycling-registration"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ECRAuth"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Sid    = "ECRPush"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
        ]
        Resource = aws_ecr_repository.app.arn
      },
      {
        Sid      = "EC2DescribeSGs"
        Effect   = "Allow"
        Action   = "ec2:DescribeSecurityGroups"
        Resource = "*"
      },
      {
        Sid    = "ECSTaskDefs"
        Effect = "Allow"
        Action = [
          "ecs:DescribeTaskDefinition",
          "ecs:RegisterTaskDefinition",
        ]
        Resource = "*"
      },
      {
        Sid    = "ECSRunTask"
        Effect = "Allow"
        Action = "ecs:RunTask"
        Resource = [
          "arn:aws:ecs:us-west-2:*:task-definition/unicycling-registration-*:*",
          "arn:aws:ecs:us-west-2:*:cluster/unicycling-registration-*",
        ]
      },
      {
        Sid    = "ECSInspect"
        Effect = "Allow"
        Action = [
          "ecs:DescribeTasks",
          "ecs:DescribeServices",
          "ecs:WaitUntilTasksStopped",
        ]
        Resource = "*"
      },
      {
        Sid      = "ECSUpdateService"
        Effect   = "Allow"
        Action   = "ecs:UpdateService"
        Resource = "arn:aws:ecs:us-west-2:*:service/unicycling-registration-*/*"
      },
      {
        Sid      = "PassECSRoles"
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = "arn:aws:iam::*:role/unicycling-registration-*-ecs-*"
      },
    ]
  })
}

resource "aws_iam_user_policy_attachment" "circleci" {
  user       = aws_iam_user.circleci.name
  policy_arn = aws_iam_policy.circleci.arn
}

output "circleci_access_key_id" {
  value = aws_iam_access_key.circleci.id
}

output "circleci_secret_access_key" {
  value     = aws_iam_access_key.circleci.secret
  sensitive = true
}

# ---- CircleCI OIDC roles (replaces the circleci IAM user above once cut over) ----

module "ci_oidc" {
  source = "git::https://github.com/rdunlop/unicycling-infra.git//modules/ci-oidc?ref=v0.5.0"

  app_name            = "unicycling-registration"
  aws_region          = "us-west-2"
  ecr_repository_arn  = aws_ecr_repository.app.arn
  circleci_org_id     = "f3794dc0-d307-4713-9913-4387d709ad86"
  circleci_project_id = "11645995-03b2-4083-8ce9-69089a6396b0"
}

output "ci_push_role_arn" {
  value = module.ci_oidc.push_role_arn
}

output "ci_staging_role_arn" {
  value = module.ci_oidc.staging_role_arn
}

output "ci_prod_role_arn" {
  value = module.ci_oidc.prod_role_arn
}
