terraform {
  required_version = ">= 1.12.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "shopsphere-tfstate-nonprod-use1"
    key          = "bootstrap/nonprod/github-oidc/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-1"
}

locals {
  account_id  = "071138597726"
  github_oidc = "arn:aws:iam::071138597726:oidc-provider/token.actions.githubusercontent.com"

  image_repos = [
    "shopsphere-frontend",
    "shopsphere-product-service",
    "shopsphere-user-service",
    "shopsphere-cart-service",
    "shopsphere-order-service",
    "shopsphere-payment-service",
    "shopsphere-notification-service",
  ]

  ecr_subjects = [for repo in local.image_repos : "repo:Johnson9393/${repo}:*"]

  tags = {
    Project   = "shopsphere"
    Stack     = "bootstrap-github-oidc"
    ManagedBy = "Terraform"
  }
}

# import {
#   to = aws_iam_openid_connect_provider.github
#   id = "arn:aws:iam::071138597726:oidc-provider/token.actions.githubusercontent.com"
# }

resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["ab9d0263244dd0326eb67015705a667e79cfe998"]

  tags = merge(local.tags, {
    Name = "shopsphere-github-oidc"
  })
}

# import {
#   to = aws_iam_role.terraform_dev
#   id = "shopsphere-github-terraform-dev"
# }

resource "aws_iam_role" "terraform_dev" {
  name = "shopsphere-github-terraform-dev"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = local.github_oidc
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "repo:Johnson9393@52963222/shopsphere-infra@1449673316:environment:dev"
        }
      }
    }]
  })

  tags = local.tags
}

resource "aws_iam_policy" "terraform_dev" {
  name = "shopsphere-github-terraform-dev"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ListBuckets"
        Effect   = "Allow"
        Action   = ["s3:ListAllMyBuckets"]
        Resource = "*"
      },
      {
        Sid      = "DevStateList"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = "arn:aws:s3:::shopsphere-tfstate-nonprod-use1"
        Condition = {
          StringLike = {
            "s3:prefix" = ["core-infra/dev/*", "app-infra/dev/*"]
          }
        }
      },
      {
        Sid    = "DevStateBucketRead"
        Effect = "Allow"
        Action = [
          "s3:GetBucketLocation",
          "s3:GetBucketVersioning",
          "s3:GetEncryptionConfiguration"
        ]
        Resource = "arn:aws:s3:::shopsphere-tfstate-nonprod-use1"
      },
      {
        Sid    = "DevStateObjects"
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = [
          "arn:aws:s3:::shopsphere-tfstate-nonprod-use1/core-infra/dev/*",
          "arn:aws:s3:::shopsphere-tfstate-nonprod-use1/app-infra/dev/*"
        ]
      },
      {
        Sid    = "FlowLogBuckets"
        Effect = "Allow"
        Action = [
          "s3:CreateBucket",
          "s3:DeleteBucket",
          "s3:ListBucket",
          "s3:GetBucketLocation",
          "s3:GetBucketVersioning",
          "s3:PutBucketVersioning",
          "s3:GetEncryptionConfiguration",
          "s3:PutEncryptionConfiguration",
          "s3:GetBucketPolicy",
          "s3:PutBucketPolicy",
          "s3:DeleteBucketPolicy",
          "s3:GetBucketPublicAccessBlock",
          "s3:PutBucketPublicAccessBlock",
          "s3:GetBucketOwnershipControls",
          "s3:PutBucketOwnershipControls",
          "s3:GetLifecycleConfiguration",
          "s3:PutLifecycleConfiguration",
          "s3:GetBucketTagging",
          "s3:PutBucketTagging",
          "s3:GetBucketAcl",
          "s3:GetObject",
          "s3:DeleteObject",
          "s3:Get*",
          "s3:ListBucketVersions",
          "s3:DeleteObjectVersion",
        ]
        Resource = [
          "arn:aws:s3:::*-flow-logs-${local.account_id}",
          "arn:aws:s3:::*-flow-logs-${local.account_id}/*"
        ]
      },
      {
        Sid    = "Network"
        Effect = "Allow"
        Action = [
          "ec2:Describe*",
          "ec2:CreateVpc",
          "ec2:DeleteVpc",
          "ec2:ModifyVpcAttribute",
          "ec2:CreateSubnet",
          "ec2:DeleteSubnet",
          "ec2:ModifySubnetAttribute",
          "ec2:CreateRouteTable",
          "ec2:DeleteRouteTable",
          "ec2:AssociateRouteTable",
          "ec2:DisassociateRouteTable",
          "ec2:CreateRoute",
          "ec2:DeleteRoute",
          "ec2:ReplaceRoute",
          "ec2:CreateInternetGateway",
          "ec2:DeleteInternetGateway",
          "ec2:AttachInternetGateway",
          "ec2:DetachInternetGateway",
          "ec2:AllocateAddress",
          "ec2:ReleaseAddress",
          "ec2:CreateNatGateway",
          "ec2:DeleteNatGateway",
          "ec2:CreateSecurityGroup",
          "ec2:DeleteSecurityGroup",
          "ec2:AuthorizeSecurityGroupIngress",
          "ec2:AuthorizeSecurityGroupEgress",
          "ec2:RevokeSecurityGroupIngress",
          "ec2:RevokeSecurityGroupEgress",
          "ec2:DisassociateAddress",
          "ec2:CreateFlowLogs",
          "ec2:DeleteFlowLogs",
          "ec2:CreateTags",
          "ec2:DeleteTags",
          "logs:CreateLogDelivery",
          "logs:DeleteLogDelivery",
          "logs:GetLogDelivery",
          "logs:ListLogDeliveries"
        ]
        Resource = "*"
      },
      {
        Sid    = "Eks"
        Effect = "Allow"
        Action = [
          "eks:Describe*",
          "eks:List*",
          "eks:CreateCluster",
          "eks:DeleteCluster",
          "eks:UpdateClusterConfig",
          "eks:UpdateClusterVersion",
          "eks:CreateNodegroup",
          "eks:DeleteNodegroup",
          "eks:UpdateNodegroupConfig",
          "eks:UpdateNodegroupVersion",
          "eks:CreateAddon",
          "eks:DeleteAddon",
          "eks:UpdateAddon",
          "eks:CreateAccessEntry",
          "eks:DeleteAccessEntry",
          "eks:AssociateAccessPolicy",
          "eks:DisassociateAccessPolicy",
          "eks:TagResource",
          "eks:UntagResource"
        ]
        Resource = "*"
      },
      {
        Sid    = "Aurora"
        Effect = "Allow"
        Action = [
          "rds:Describe*",
          "rds:List*",
          "rds:CreateDBCluster",
          "rds:DeleteDBCluster",
          "rds:ModifyDBCluster",
          "rds:CreateDBInstance",
          "rds:DeleteDBInstance",
          "rds:ModifyDBInstance",
          "rds:CreateDBSubnetGroup",
          "rds:DeleteDBSubnetGroup",
          "rds:ModifyDBSubnetGroup",
          "rds:AddTagsToResource",
          "rds:RemoveTagsFromResource",
          "rds:CreateDBClusterSnapshot",
          "rds:DeleteDBClusterSnapshot"
        ]
        Resource = "*"
      },
      {
        Sid      = "DescribeLogGroups"
        Effect   = "Allow"
        Action   = ["logs:DescribeLogGroups"]
        Resource = "*"
      },
      {
        Sid    = "Logs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:DeleteLogGroup",
          "logs:PutRetentionPolicy",
          "logs:ListTagsForResource",
          "logs:TagResource",
          "logs:UntagResource"
        ]
        Resource = [
          "arn:aws:logs:us-east-1:${local.account_id}:log-group:/aws/eks/*",
          "arn:aws:logs:us-east-1:${local.account_id}:log-group:/aws/rds/*"
        ]
      }
    ]
  })
}

resource "aws_iam_policy" "terraform_dev_platform" {
  name = "shopsphere-github-terraform-dev-platform"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "Keys"
        Effect = "Allow"
        Action = [
          "kms:CreateKey",
          "kms:ListKeys",
          "kms:ListAliases",
          "kms:DescribeKey",
          "kms:GetKeyPolicy",
          "kms:GetKeyRotationStatus",
          "kms:EnableKeyRotation",
          "kms:PutKeyPolicy",
          "kms:ScheduleKeyDeletion",
          "kms:CancelKeyDeletion",
          "kms:TagResource",
          "kms:UntagResource",
          "kms:CreateGrant",
          "kms:ListGrants",
          "kms:RevokeGrant",
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:CreateAlias",
          "kms:DeleteAlias",
          "kms:UpdateAlias",
          "kms:ListResourceTags"
        ]
        Resource = "*"
      },
      {
        Sid    = "DbPassword"
        Effect = "Allow"
        Action = [
          "secretsmanager:CreateSecret",
          "secretsmanager:DeleteSecret",
          "secretsmanager:DescribeSecret",
          "secretsmanager:GetSecretValue",
          "secretsmanager:PutSecretValue",
          "secretsmanager:UpdateSecret",
          "secretsmanager:TagResource",
          "secretsmanager:GetResourcePolicy",
          "secretsmanager:PutResourcePolicy",
          "secretsmanager:RotateSecret"
        ]
        Resource = "arn:aws:secretsmanager:us-east-1:${local.account_id}:secret:rds!*"
      },
      {
        Sid      = "ListSecrets"
        Effect   = "Allow"
        Action   = ["secretsmanager:ListSecrets"]
        Resource = "*"
      },
      {
        Sid    = "DevIam"
        Effect = "Allow"
        Action = [
          "iam:ListInstanceProfilesForRole",
          "iam:GetRole",
          "iam:CreateRole",
          "iam:DeleteRole",
          "iam:UpdateAssumeRolePolicy",
          "iam:TagRole",
          "iam:UntagRole",
          "iam:ListRoleTags",
          "iam:ListAttachedRolePolicies",
          "iam:ListRolePolicies",
          "iam:AttachRolePolicy",
          "iam:DetachRolePolicy",
          "iam:GetPolicy",
          "iam:GetPolicyVersion",
          "iam:ListPolicyVersions"
        ]
        Resource = [
          "arn:aws:iam::${local.account_id}:role/dev-shopsphere-*",
          "arn:aws:iam::aws:policy/AmazonEKS*",
          "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
        ]
      },
      {
        Sid      = "PassDevRolesToEks"
        Effect   = "Allow"
        Action   = ["iam:PassRole"]
        Resource = "arn:aws:iam::${local.account_id}:role/dev-shopsphere-*"
        Condition = {
          StringEquals = {
            "iam:PassedToService" = ["eks.amazonaws.com", "ec2.amazonaws.com"]
          }
        }
      },
      {
        Sid    = "EksOidcProvider"
        Effect = "Allow"
        Action = [
          "iam:DeleteOpenIDConnectProvider",
          "iam:GetOpenIDConnectProvider",
          "iam:TagOpenIDConnectProvider",
          "iam:UpdateOpenIDConnectProviderThumbprint",
          "iam:ListOpenIDConnectProviders"
        ]
        Resource = "arn:aws:iam::${local.account_id}:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/*"
      },
      {
        Sid      = "CreateEksOidcProvider"
        Effect   = "Allow"
        Action   = ["iam:CreateOpenIDConnectProvider"]
        Resource = "*"
      },
      {
        Sid      = "ServiceLinkedRoles"
        Effect   = "Allow"
        Action   = ["iam:CreateServiceLinkedRole"]
        Resource = "arn:aws:iam::${local.account_id}:role/aws-service-role/*"
        Condition = {
          StringEquals = {
            "iam:AWSServiceName" = [
              "eks.amazonaws.com",
              "eks-nodegroup.amazonaws.com",
              "rds.amazonaws.com"
            ]
          }
        }
      },
      {
        Sid      = "GetServiceLinkedRoles"
        Effect   = "Allow"
        Action   = ["iam:GetRole"]
        Resource = "arn:aws:iam::${local.account_id}:role/aws-service-role/*"
      },
      {
        Sid    = "DenyPipelineRoles"
        Effect = "Deny"
        Action = ["iam:*"]
        Resource = [
          "arn:aws:iam::${local.account_id}:role/shopsphere-github-*",
          "arn:aws:iam::${local.account_id}:policy/shopsphere-github-*",
          "arn:aws:iam::${local.account_id}:oidc-provider/token.actions.githubusercontent.com"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "terraform_dev" {
  role       = aws_iam_role.terraform_dev.name
  policy_arn = aws_iam_policy.terraform_dev.arn
}

resource "aws_iam_role_policy_attachment" "terraform_dev_platform" {
  role       = aws_iam_role.terraform_dev.name
  policy_arn = aws_iam_policy.terraform_dev_platform.arn
}

resource "aws_iam_role" "terraform_dev_plan" {
  name = "shopsphere-github-terraform-dev-plan"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = local.github_oidc
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "repo:Johnson9393@52963222/shopsphere-infra@1449673316:environment:dev-plan"
        }
      }
    }]
  })

  tags = local.tags
}

resource "aws_iam_policy" "terraform_dev_plan" {
  name = "shopsphere-github-terraform-dev-plan"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadInfrastructure"
        Effect = "Allow"
        Action = [
          "ec2:Describe*",
          "eks:Describe*",
          "eks:List*",
          "rds:Describe*",
          "rds:List*",
          "logs:DescribeLogGroups",
          "logs:ListTagsForResource",
          "kms:Describe*",
          "kms:Get*",
          "kms:List*",
          "secretsmanager:Describe*",
          "secretsmanager:List*",
          "secretsmanager:GetResourcePolicy",
          "iam:GetRole",
          "iam:GetPolicy",
          "iam:GetPolicyVersion",
          "iam:GetOpenIDConnectProvider",
          "iam:ListAttachedRolePolicies",
          "iam:ListRolePolicies",
          "iam:ListPolicyVersions",
          "iam:ListOpenIDConnectProviders",
          "iam:ListRoleTags",
          "ecr:Describe*",
          "ecr:List*",
          "ecr:GetRepositoryPolicy"
        ]
        Resource = "*"
      },
      {
        Sid      = "ListBuckets"
        Effect   = "Allow"
        Action   = ["s3:ListAllMyBuckets"]
        Resource = "*"
      },
      {
        Sid      = "DevStateList"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = "arn:aws:s3:::shopsphere-tfstate-nonprod-use1"
        Condition = {
          StringLike = {
            "s3:prefix" = ["core-infra/dev/*", "app-infra/dev/*"]
          }
        }
      },
      {
        Sid    = "ReadStateAndFlowLogs"
        Effect = "Allow"
        Action = [
          "s3:ListBucket",
          "s3:GetBucketLocation",
          "s3:GetBucketVersioning",
          "s3:GetEncryptionConfiguration",
          "s3:GetBucketPolicy",
          "s3:GetBucketPublicAccessBlock",
          "s3:GetBucketOwnershipControls",
          "s3:GetLifecycleConfiguration",
          "s3:GetBucketTagging",
          "s3:Get*"
        ]
        Resource = [
          "arn:aws:s3:::shopsphere-tfstate-nonprod-use1",
          "arn:aws:s3:::*-flow-logs-${local.account_id}"
        ]
      },
      {
        Sid    = "ReadDevState"
        Effect = "Allow"
        Action = ["s3:GetObject"]
        Resource = [
          "arn:aws:s3:::shopsphere-tfstate-nonprod-use1/core-infra/dev/*",
          "arn:aws:s3:::shopsphere-tfstate-nonprod-use1/app-infra/dev/*"
        ]
      },
      {
        Sid    = "WriteDevLockOnly"
        Effect = "Allow"
        Action = ["s3:PutObject", "s3:DeleteObject"]
        Resource = [
          "arn:aws:s3:::shopsphere-tfstate-nonprod-use1/core-infra/dev/*.tflock",
          "arn:aws:s3:::shopsphere-tfstate-nonprod-use1/app-infra/dev/*.tflock"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "terraform_dev_plan" {
  role       = aws_iam_role.terraform_dev_plan.name
  policy_arn = aws_iam_policy.terraform_dev_plan.arn
}

# import {
#   to = aws_iam_role.ecr_dev
#   id = "shopsphere-github-ecr-dev"
# }

resource "aws_iam_role" "ecr_dev" {
  name = "shopsphere-github-ecr-dev"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = local.github_oidc
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
        StringLike = {
          "token.actions.githubusercontent.com:sub" = local.ecr_subjects
        }
      }
    }]
  })

  tags = local.tags
}

# import {
#   to = aws_iam_policy.ecr_dev
#   id = "arn:aws:iam::071138597726:policy/shopsphere-github-ecr-dev"
# }

resource "aws_iam_policy" "ecr_dev" {
  name = "shopsphere-github-ecr-dev"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchCheckLayerAvailability",
          "ecr:PutImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload"
        ]
        Resource = "arn:aws:ecr:us-east-1:${local.account_id}:repository/dev-shopsphere-*"
      }
    ]
  })
}

# import {
#   to = aws_iam_role_policy_attachment.ecr_dev
#   id = "shopsphere-github-ecr-dev/arn:aws:iam::071138597726:policy/shopsphere-github-ecr-dev"
# }

resource "aws_iam_role_policy_attachment" "ecr_dev" {
  role       = aws_iam_role.ecr_dev.name
  policy_arn = aws_iam_policy.ecr_dev.arn
}

# import {
#   to = aws_iam_role.ecr_qa
#   id = "shopsphere-github-ecr-qa"
# }

resource "aws_iam_role" "ecr_qa" {
  name = "shopsphere-github-ecr-qa"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = local.github_oidc
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
        StringLike = {
          "token.actions.githubusercontent.com:sub" = local.ecr_subjects
        }
      }
    }]
  })

  tags = local.tags
}

# import {
#   to = aws_iam_policy.ecr_qa
#   id = "arn:aws:iam::071138597726:policy/shopsphere-github-ecr-qa"
# }

resource "aws_iam_policy" "ecr_qa" {
  name = "shopsphere-github-ecr-qa"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchCheckLayerAvailability",
          "ecr:PutImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload"
        ]
        Resource = "arn:aws:ecr:us-east-1:${local.account_id}:repository/qa-shopsphere-*"
      }
    ]
  })
}

# import {
#   to = aws_iam_role_policy_attachment.ecr_qa
#   id = "shopsphere-github-ecr-qa/arn:aws:iam::071138597726:policy/shopsphere-github-ecr-qa"
# }

resource "aws_iam_role_policy_attachment" "ecr_qa" {
  role       = aws_iam_role.ecr_qa.name
  policy_arn = aws_iam_policy.ecr_qa.arn
}
