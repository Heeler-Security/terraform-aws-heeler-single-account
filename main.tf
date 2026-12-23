resource "aws_iam_policy" "heeler_read_only_policy" {
  description = "Heeler policy that denies access to certain actions and allows Lambda GetFunction and SSM SendCommand"
  name        = var.heeler_policy_name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Deny"
        Resource = "*"
        Action = [
          # Stored customer payload and credentials: reads ReadOnlyAccess grants and Heeler never performs (ENG-22425). Sorted.
          "cassandra:Select",
          "chime:GetChannelMessage",
          "chime:ListChannelMessages",
          "cloudformation:GetTemplate",
          "cognito-identity:GetCredentialsForIdentity",
          "cognito-identity:GetOpenIdToken",
          "cognito-identity:GetOpenIdTokenForDeveloperIdentity",
          "connect:GetContactAttributes",
          "connect:ListDataTableValues",
          "connect:ListRealtimeContactAnalysisSegments",
          "dax:BatchGetItem",
          "dax:GetItem",
          "dax:Query",
          "dax:Scan",
          "dynamodb:BatchGetItem",
          "dynamodb:GetItem",
          "dynamodb:GetRecords",
          "dynamodb:PartiQLSelect",
          "dynamodb:Query",
          "dynamodb:ReadDataForReplication",
          "dynamodb:Scan",
          "dynamodb:SearchVectors",
          "ec2:GetConsoleOutput",
          "ec2:GetConsoleScreenshot",
          "ec2:GetPasswordData",
          "glacier:GetJobOutput",
          "healthlake:ReadResource",
          "healthlake:SearchWithGet",
          "healthlake:SearchWithPost",
          "kinesis:GetRecords",
          "kinesis:GetShardIterator",
          "kinesisvideo:GetClip",
          "kinesisvideo:GetDASHStreamingSessionURL",
          "kinesisvideo:GetHLSStreamingSessionURL",
          "kinesisvideo:GetImages",
          "kinesisvideo:GetMedia",
          "kinesisvideo:GetMediaForFragmentList",
          "lex:GetSession",
          "lex:GetUtterancesView",
          "logs:GetLogEvents",
          "mediapackagev2:GetObject",
          "mediastore:GetObject",
          "omics:GetReadSet",
          "omics:GetReference",
          "qldb:GetBlock",
          "qldb:GetRevision",
          "s3:GetObject",
          "s3:GetObjectTorrent",
          "s3:GetObjectVersion",
          "s3:GetObjectVersionForReplication",
          "s3:GetObjectVersionTorrent",
          "s3-object-lambda:GetObject",
          "s3-object-lambda:GetObjectVersion",
          "s3-outposts:GetObject",
          "s3-outposts:GetObjectVersion",
          "s3-outposts:GetObjectVersionForReplication",
          "s3tables:GetTableData",
          "s3vectors:GetVectors",
          "s3vectors:ListVectors",
          "s3vectors:QueryVectors",
          "sdb:GetAttributes",
          "sdb:Select*",
          "ses:GetArchiveMessage",
          "ses:GetArchiveMessageContent",
          "ses:GetArchiveSearchResults",
          "ses:GetMessageInsights",
          "sqs:ReceiveMessage",
          "support:DescribeAttachment",
          "support:DescribeCommunication",
          "support:DescribeCommunications"
        ]
      },
      {
        Effect   = "Allow"
        Resource = "*"
        Action = [
          "elasticloadbalancing:GetLoadBalancerWebACL",
          "lambda:GetFunction",
          "ssm:SendCommand" # optional: EC2 workload analysis only; omit if the account runs no EC2 instances
        ]
      }
    ]
  })
}

resource "aws_iam_policy" "heeler_eks_policy" {
  # Not created on the customer-managed RBAC path: with no access entry to create and no
  # policy to associate, every statement below is unused, and leaving them granted would
  # keep Heeler able to widen its own cluster access.
  count = var.customer_managed_k8s_rbac ? 0 : 1

  name        = var.heeler_eks_policy
  description = "Heeler policy that allows configuring API access to EKS clusters"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Resource = "*"
        Action = [
          "eks:ListAssociatedAccessPolicies",
          "eks:TagResource"
        ]
      },
      {
        Effect   = "Allow"
        Resource = "*"
        Action = [
          "eks:CreateAccessEntry"
        ]
        Condition = {
          ArnEquals = {
            "eks:principalArn" = aws_iam_role.heeler.arn
          }
        }
      },
      {
        Effect   = "Allow"
        Resource = "*"
        Action = [
          "eks:AssociateAccessPolicy"
        ]
        Condition = {
          ArnEquals = {
            "eks:policyArn" = [
              "arn:aws:eks::aws:cluster-access-policy/AmazonEKSAdminViewPolicy",
              "arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy",
            ]
          }
        }
      }
    ]
  })
}


resource "aws_iam_role" "heeler" {
  name                 = var.role_name
  description          = "Access for Heeler to fetch resources from account and allow API access to EKS clusters"
  max_session_duration = 28800
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          AWS = var.heeler_security_role_arn
        }
        Action = [
          "sts:AssumeRole",
        ]
        Condition = {
          StringEquals = {
            "sts:ExternalId" = var.external_id
          }
        }
      },
      {
        Effect = "Allow"
        Principal = {
          AWS = var.heeler_security_role_arn
        }
        Action = "sts:TagSession"
      }
    ]
  })

  # Older module versions managed two attachments through the deprecated
  # managed_policy_arns argument. Ignore that legacy state while the dedicated
  # attachment resources below take ownership, avoiding a detach/reattach
  # window during upgrade.
  lifecycle {
    ignore_changes = [managed_policy_arns]
  }
}

removed {
  from = aws_iam_policy_attachment.heeler_eks_policy_attachment

  lifecycle {
    destroy = false
  }
}

resource "aws_iam_role_policy_attachment" "read_only" {
  role       = aws_iam_role.heeler.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role_policy_attachment" "heeler_read_only" {
  role       = aws_iam_role.heeler.name
  policy_arn = aws_iam_policy.heeler_read_only_policy.arn
}

resource "aws_iam_role_policy_attachment" "heeler_eks" {
  count = var.customer_managed_k8s_rbac ? 0 : 1

  role       = aws_iam_role.heeler.name
  policy_arn = aws_iam_policy.heeler_eks_policy[0].arn
}

moved {
  from = aws_iam_policy.heeler_eks_policy
  to   = aws_iam_policy.heeler_eks_policy[0]
}

moved {
  from = aws_iam_role_policy_attachment.heeler_eks
  to   = aws_iam_role_policy_attachment.heeler_eks[0]
}
