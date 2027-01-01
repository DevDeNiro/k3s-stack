terraform {
  required_providers {
    vault  = { source = "hashicorp/vault", version = "~> 5.0" }
    gitlab = { source = "gitlabhq/gitlab", version = "~> 19.7" }
  }
}
