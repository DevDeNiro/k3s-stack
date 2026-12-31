terraform {
  backend "kubernetes" {
    secret_suffix     = "registry"
    namespace         = "tofu"
    in_cluster_config = true
  }
}
