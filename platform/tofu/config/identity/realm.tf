resource "keycloak_realm" "platform" {
  realm                    = "platform"
  display_name             = "Platform"
  ssl_required             = "all"
  registration_allowed     = false
  reset_password_allowed   = false
  password_policy          = "length(14) and notUsername"
  access_token_lifespan    = "5m"
  sso_session_idle_timeout = "30m"
  sso_session_max_lifespan = "10h"

  security_defenses {
    brute_force_detection {
      max_login_failures       = 5
      wait_increment_seconds   = 60
      max_failure_wait_seconds = 900
    }
  }
}

# Groups carry the rights: Kubernetes (platform/baseline/rbac.yaml), Argo CD...
resource "keycloak_group" "platform" {
  for_each = toset(["platform-admins", "platform-viewers"])
  realm_id = keycloak_realm.platform.id
  name     = each.key
}

resource "keycloak_openid_client_scope" "groups" {
  realm_id               = keycloak_realm.platform.id
  name                   = "groups"
  include_in_token_scope = true
}

resource "keycloak_openid_group_membership_protocol_mapper" "groups" {
  realm_id        = keycloak_realm.platform.id
  client_scope_id = keycloak_openid_client_scope.groups.id
  name            = "groups"
  claim_name      = "groups"
  full_path       = false
}

# Public clients with PKCE: no secret to store on a workstation or in a browser
locals {
  clients = {
    kubernetes = ["http://localhost:8000", "http://localhost:18000"]
    argocd     = ["https://argocd.${var.domain}/auth/callback", "https://argocd.${var.domain}/pkce/verify"]
  }
}

resource "keycloak_openid_client" "public" {
  for_each                   = local.clients
  realm_id                   = keycloak_realm.platform.id
  client_id                  = each.key
  access_type                = "PUBLIC"
  standard_flow_enabled      = true
  valid_redirect_uris        = each.value
  web_origins                = ["+"]
  pkce_code_challenge_method = "S256"
}

resource "keycloak_openid_client_default_scopes" "public" {
  for_each       = local.clients
  realm_id       = keycloak_realm.platform.id
  client_id      = keycloak_openid_client.public[each.key].id
  default_scopes = ["basic", "profile", "email", keycloak_openid_client_scope.groups.name]
}

resource "random_password" "admin" {
  for_each = toset(var.admins)
  length   = 24
  special  = false
}

resource "keycloak_user" "admin" {
  for_each       = toset(var.admins)
  realm_id       = keycloak_realm.platform.id
  username       = each.key
  email          = "${each.key}@${var.domain}"
  email_verified = true
  first_name     = each.key
  last_name      = "admin"
  initial_password {
    value     = random_password.admin[each.key].result
    temporary = false
  }
}

resource "keycloak_user_groups" "admin" {
  for_each  = toset(var.admins)
  realm_id  = keycloak_realm.platform.id
  user_id   = keycloak_user.admin[each.key].id
  group_ids = [keycloak_group.platform["platform-admins"].id]
}

resource "vault_kv_secret_v2" "admin" {
  for_each  = toset(var.admins)
  mount     = "platform"
  name      = "users/${each.key}"
  data_json = jsonencode({ username = each.key, password = random_password.admin[each.key].result })
}
