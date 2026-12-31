# Secrets of Harbor, with the names and the lengths expected by its chart
locals {
  harbor_secrets = {
    HARBOR_ADMIN_PASSWORD = 32
    secretKey             = 16
    secret                = 16
    CSRF_KEY              = 32
    JOBSERVICE_SECRET     = 16
    REGISTRY_HTTP_SECRET  = 16
    REGISTRY_PASSWD       = 32
  }
}

resource "random_password" "harbor" {
  for_each    = local.harbor_secrets
  length      = each.value
  special     = false
  min_upper   = 1
  min_lower   = 1
  min_numeric = 1
}

resource "vault_kv_secret_v2" "harbor" {
  mount = vault_mount.platform.path
  name  = "harbor"
  data_json = jsonencode(merge(
    { for name, password in random_password.harbor : name => password.result },
    { REGISTRY_HTPASSWD = "harbor_registry_user:${random_password.harbor["REGISTRY_PASSWD"].bcrypt_hash}" },
  ))
}
