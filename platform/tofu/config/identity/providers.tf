terraform {
  required_providers {
    vault    = { source = "hashicorp/vault", version = "~> 5.0" }
    random   = { source = "hashicorp/random", version = "~> 3.7" }
    keycloak = { source = "keycloak/keycloak", version = "~> 5.0" }
  }
}

data "vault_kv_secret_v2" "keycloak" {
  mount = "platform"
  name  = "keycloak"
}

provider "keycloak" {
  url           = "http://keycloak.keycloak.svc:8080"
  client_id     = "tofu"
  client_secret = data.vault_kv_secret_v2.keycloak.data["client_secret"]
}
