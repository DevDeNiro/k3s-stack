# Signature of the images: the private key never leaves OpenBao
resource "vault_mount" "transit" {
  path = "transit"
  type = "transit"
}

resource "vault_transit_secret_backend_key" "cosign" {
  backend = vault_mount.transit.path
  name    = "cosign"
  type    = "ecdsa-p256"
}

# Read by Kyverno
resource "vault_kv_secret_v2" "cosign" {
  mount     = vault_mount.platform.path
  name      = "signing/cosign"
  data_json = jsonencode({ public_key = vault_transit_secret_backend_key.cosign.keys[0].public_key })
}

# Identity of the GitLab jobs: a token signed by gitlab.com, no secret stored in GitLab
resource "vault_jwt_auth_backend" "gitlab" {
  path               = "gitlab"
  type               = "jwt"
  oidc_discovery_url = "https://gitlab.com"
  bound_issuer       = "https://gitlab.com"
}

resource "vault_policy" "ci" {
  name   = "ci"
  policy = <<-EOT
    path "platform/data/registry/ci" { capabilities = ["read"] }
    path "transit/keys/cosign" { capabilities = ["read"] }
    path "transit/sign/cosign/*" { capabilities = ["update"] }
  EOT
}

# Protected branches of the group only: nobody publishes from an unreviewed branch
resource "vault_jwt_auth_backend_role" "ci" {
  backend         = vault_jwt_auth_backend.gitlab.path
  role_name       = "ci"
  role_type       = "jwt"
  user_claim      = "project_path"
  bound_audiences = ["https://openbao.openbao.svc:8200"]
  bound_claims = {
    namespace_path = "infra-ref"
    ref_protected  = "true"
  }
  token_policies = [vault_policy.ci.name]
  token_ttl      = 600
  token_max_ttl  = 600
}
