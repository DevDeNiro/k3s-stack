# People log in with Keycloak. The local admin account only serves OpenTofu.
resource "harbor_config_auth" "oidc" {
  auth_mode          = "oidc_auth"
  primary_auth_mode  = true
  oidc_name          = "Keycloak"
  oidc_endpoint      = "https://auth.${var.domain}/realms/platform"
  oidc_client_id     = data.vault_kv_secret_v2.oidc.data["client_id"]
  oidc_client_secret = data.vault_kv_secret_v2.oidc.data["client_secret"]
  oidc_scope         = "openid,profile,email,groups"
  oidc_verify_cert   = true
  oidc_auto_onboard  = true
  oidc_user_claim    = "preferred_username"
  oidc_groups_claim  = "groups"
  oidc_admin_group   = "platform-admins"
}

# Images and charts of the applications
resource "harbor_project" "apps" {
  name                   = "apps"
  public                 = false
  vulnerability_scanning = true
  storage_quota          = 15
}

# A tag never changes its content. Signatures are added next to the image.
resource "harbor_immutable_tag_rule" "apps" {
  project_id    = harbor_project.apps.id
  repo_matching = "**"
  tag_excluding = "sha256-*"
}

resource "harbor_garbage_collection" "daily" {
  schedule        = "Daily"
  delete_untagged = false
}

# Machine accounts: the CI pushes, the clusters only pull
locals {
  robots = {
    ci   = ["push", "pull"]
    pull = ["pull"]
  }
}

resource "random_password" "robot" {
  for_each    = local.robots
  length      = 40
  special     = false
  min_upper   = 1
  min_lower   = 1
  min_numeric = 1
}

resource "harbor_robot_account" "apps" {
  for_each    = local.robots
  name        = each.key
  description = "Managed by OpenTofu"
  level       = "project"
  secret      = random_password.robot[each.key].result
  permissions {
    kind      = "project"
    namespace = harbor_project.apps.name
    dynamic "access" {
      for_each = each.value
      content {
        resource = "repository"
        action   = access.value
      }
    }
  }
}

resource "vault_kv_secret_v2" "robot" {
  for_each = local.robots
  mount    = "platform"
  name     = "registry/${each.key}"
  data_json = jsonencode({
    host     = "harbor.${var.domain}"
    username = harbor_robot_account.apps[each.key].full_name
    password = random_password.robot[each.key].result
  })
}

# Proxy caches, used by the nodes (clusters/<cluster>/k3s/registries.yaml). Public: they
# only hold copies of public images.
locals {
  caches = {
    docker = { type = "docker-hub", url = "https://hub.docker.com" }
    ghcr   = { type = "docker-registry", url = "https://ghcr.io" }
    quay   = { type = "docker-registry", url = "https://quay.io" }
    k8s    = { type = "docker-registry", url = "https://registry.k8s.io" }
  }
}

resource "harbor_registry" "cache" {
  for_each      = local.caches
  name          = each.key
  provider_name = each.value.type
  endpoint_url  = each.value.url
}

resource "harbor_project" "cache" {
  for_each    = local.caches
  name        = "cache-${each.key}"
  public      = true
  registry_id = harbor_registry.cache[each.key].registry_id
}
