# Harbor keeps its client secret on the server side
resource "keycloak_openid_client" "harbor" {
  realm_id              = keycloak_realm.platform.id
  client_id             = "harbor"
  access_type           = "CONFIDENTIAL"
  standard_flow_enabled = true
  valid_redirect_uris   = ["https://harbor.${var.domain}/c/oidc/callback"]
}

resource "keycloak_openid_client_default_scopes" "harbor" {
  realm_id       = keycloak_realm.platform.id
  client_id      = keycloak_openid_client.harbor.id
  default_scopes = ["basic", "profile", "email", keycloak_openid_client_scope.groups.name]
}

resource "vault_kv_secret_v2" "harbor" {
  mount = "platform"
  name  = "oidc/harbor"
  data_json = jsonencode({
    client_id     = keycloak_openid_client.harbor.client_id
    client_secret = keycloak_openid_client.harbor.client_secret
  })
}
