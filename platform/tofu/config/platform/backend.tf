terraform {
  backend "kubernetes" {
    secret_suffix     = "platform"
    namespace         = "tofu"
    in_cluster_config = true
  }
}
