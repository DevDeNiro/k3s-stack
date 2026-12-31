# Credentials of the "identity" stack on Keycloak
resource "random_password" "keycloak" {
  length  = 48
  special = false
}

resource "vault_kv_secret_v2" "keycloak" {
  mount     = vault_mount.platform.path
  name      = "keycloak"
  data_json = jsonencode({ client_secret = random_password.keycloak.result })
}
