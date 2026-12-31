terraform {
  backend "kubernetes" {
    secret_suffix     = "identity"
    namespace         = "tofu"
    in_cluster_config = true
  }
}
