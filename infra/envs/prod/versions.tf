terraform {
  required_version = ">= 1.7.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "local" {
    path = "terraform.tfstate"
  }

  # Real production would use a remote backend instead of "local", so state is
  # shared safely across a team and locked during concurrent runs, e.g.:
  #
  # backend "s3" {
  #   bucket         = "my-company-terraform-state"
  #   key            = "devops-assessment/prod/terraform.tfstate"
  #   region         = "us-east-1"
  #   dynamodb_table = "terraform-locks"
  #   encrypt        = true
  # }
}