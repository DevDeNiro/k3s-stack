# Repositories of the applications, and the one holding their deployments
locals {
  projects = {
    demo-app             = "Example of the golden path"
    platform-deployments = "Desired state of the applications, one directory per environment"
  }
}

data "gitlab_group" "main" {
  full_path = "infra-ref"
}

resource "gitlab_project" "this" {
  for_each                         = local.projects
  name                             = each.key
  description                      = each.value
  namespace_id                     = data.gitlab_group.main.id
  visibility_level                 = "private"
  default_branch                   = "main"
  merge_method                     = "ff"
  squash_option                    = "default_on"
  remove_source_branch_after_merge = true
  # Only the runner of the cluster: it alone reaches OpenBao and Harbor
  shared_runners_enabled = false
}

# Jobs run in the cluster. The runner is shared by the projects of the group.
resource "gitlab_user_runner" "lab" {
  runner_type     = "group_type"
  group_id        = data.gitlab_group.main.id
  description     = "k3s-stack lab"
  untagged        = true
  maximum_timeout = 1800
}

resource "vault_kv_secret_v2" "runner" {
  mount     = "platform"
  name      = "gitlab/runner"
  data_json = jsonencode({ token = gitlab_user_runner.lab.token })
}
