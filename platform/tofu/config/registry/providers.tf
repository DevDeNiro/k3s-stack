terraform {
  required_providers {
    vault  = { source = "hashicorp/vault", version = "~> 5.0" }
    random = { source = "hashicorp/random", version = "~> 3.7" }
    harbor = { source = "goharbor/harbor", version = "~> 3.13" }
  }
}

data "vault_kv_secret_v2" "harbor" {
  mount = "platform"
  name  = "harbor"
}

data "vault_kv_secret_v2" "oidc" {
  mount = "platform"
  name  = "oidc/harbor"
}

provider "harbor" {
  url      = "http://harbor.harbor.svc"
  username = "admin"
  password = data.vault_kv_secret_v2.harbor.data["HARBOR_ADMIN_PASSWORD"]
}
