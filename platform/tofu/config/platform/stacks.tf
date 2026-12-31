# What each other stack may read and write among the secrets of the platform
locals {
  stacks = {
    identity = { read = ["keycloak"], write = ["users/*", "oidc/*"] }
    registry = { read = ["harbor", "oidc/harbor"], write = ["registry/*"] }
    gitlab   = { read = [], write = ["gitlab/*"] }
  }
}

resource "vault_policy" "stack" {
  for_each = local.stacks
  name     = "tofu-${each.key}"
  policy = join("\n", concat(
    [for path in each.value.read : "path \"platform/data/${path}\" { capabilities = [\"read\"] }"],
    [for path in each.value.write : "path \"platform/data/${path}\" { capabilities = [\"create\", \"read\", \"update\", \"delete\"] }"],
    [for path in each.value.write : "path \"platform/metadata/${path}\" { capabilities = [\"read\", \"list\", \"delete\"] }"],
  ))
}

resource "vault_kubernetes_auth_backend_role" "stack" {
  for_each                         = local.stacks
  backend                          = "kubernetes"
  role_name                        = "tofu-${each.key}"
  bound_service_account_names      = ["tofu-${each.key}"]
  bound_service_account_namespaces = ["tofu"]
  audience                         = "openbao"
  token_policies                   = [vault_policy.stack[each.key].name]
  token_ttl                        = 900
  token_max_ttl                    = 900
}
