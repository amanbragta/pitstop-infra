provider "aws" {
  region  = "us-east-1"
  profile = "receipt"

  default_tags {
    tags = {
      Project   = "receipt-tracker"
      ManagedBy = "terraform"
      Repo      = "amanbragta/receipt-infra"
    }
  }
}
