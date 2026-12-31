# Encrypted like the others. The project tofu-state is created by hand, once.
terraform {
  backend "http" {
    address        = "https://gitlab.com/api/v4/projects/infra-ref%2Ftofu-state/terraform/state/lab"
    lock_address   = "https://gitlab.com/api/v4/projects/infra-ref%2Ftofu-state/terraform/state/lab/lock"
    unlock_address = "https://gitlab.com/api/v4/projects/infra-ref%2Ftofu-state/terraform/state/lab/lock"
    lock_method    = "POST"
    unlock_method  = "DELETE"
    username       = "tofu"
  }
}
