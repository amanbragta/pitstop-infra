terraform {
  required_version = "~> 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.73"
    }
  }

  backend "s3" {
    bucket       = "receipt-tfstate-015906850296"
    key          = "receipt-infra/terraform.tfstate"
    region       = "us-east-1"
    profile      = "receipt"
    encrypt      = true
    use_lockfile = true
  }
}
