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

resource "vault_policy" "tofu_identity" {
  name   = "tofu-identity"
  policy = <<-EOT
    path "platform/data/keycloak" { capabilities = ["read"] }
    path "platform/data/users/*" { capabilities = ["create", "read", "update", "delete"] }
    path "platform/metadata/users/*" { capabilities = ["read", "list", "delete"] }
  EOT
}

resource "vault_kubernetes_auth_backend_role" "tofu_identity" {
  backend                          = "kubernetes"
  role_name                        = "tofu-identity"
  bound_service_account_names      = ["tofu-identity"]
  bound_service_account_namespaces = ["tofu"]
  audience                         = "openbao"
  token_policies                   = [vault_policy.tofu_identity.name]
  token_ttl                        = 900
  token_max_ttl                    = 900
}
