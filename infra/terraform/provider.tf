terraform {
  required_version = ">= 1.7.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.40"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Remote state in S3 with DynamoDB locking
  backend "s3" {
    bucket         = "routemind-terraform-state"
    key            = "routemind/${var.environment}/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "routemind-terraform-locks"
    # KMS encryption for state file
    kms_key_id     = "alias/routemind-terraform"
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "routemind"
      Environment = var.environment
      ManagedBy   = "terraform"
      Team        = "platform"
    }
  }
}

# Secondary region for disaster recovery (read replica, failover)
provider "aws" {
  alias  = "dr"
  region = var.dr_region

  default_tags {
    tags = {
      Project     = "routemind"
      Environment = var.environment
      ManagedBy   = "terraform"
      Team        = "platform"
      Role        = "dr"
    }
  }
}
