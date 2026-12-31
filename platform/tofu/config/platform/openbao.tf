# Secrets of the platform components
resource "vault_mount" "platform" {
  path        = "platform"
  type        = "kv"
  options     = { version = "2" }
  description = "Secrets of the platform components"
}

# External Secrets reads them, and nothing else
resource "vault_policy" "external_secrets" {
  name   = "external-secrets"
  policy = <<-EOT
    path "${vault_mount.platform.path}/data/*" { capabilities = ["read"] }
    path "${vault_mount.platform.path}/metadata/*" { capabilities = ["read", "list"] }
  EOT
}

resource "vault_kubernetes_auth_backend_role" "external_secrets" {
  backend                          = "kubernetes"
  role_name                        = "external-secrets"
  bound_service_account_names      = ["openbao-platform"]
  bound_service_account_namespaces = ["external-secrets"]
  audience                         = "openbao"
  token_policies                   = [vault_policy.external_secrets.name]
  token_ttl                        = 900
  token_max_ttl                    = 900
}
