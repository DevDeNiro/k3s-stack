terraform {
  required_version = "~> 1.13.0"

  required_providers {
    vault = {
      source  = "hashicorp/vault"
      version = "~> 5.0"
    }
  }

  backend "kubernetes" {
    secret_suffix     = "platform"
    namespace         = "tofu"
    in_cluster_config = true
  }

  encryption {
    key_provider "pbkdf2" "passphrase" {
      passphrase = var.state_passphrase
    }
    method "aes_gcm" "default" {
      keys = key_provider.pbkdf2.passphrase
    }
    state {
      method   = method.aes_gcm.default
      enforced = true
    }
    plan {
      method   = method.aes_gcm.default
      enforced = true
    }
  }
}

variable "state_passphrase" {
  description = "Encrypts the state, from secret-zero"
  type        = string
  sensitive   = true
}

provider "vault" {
  address          = "https://openbao.openbao.svc:8200"
  ca_cert_file     = "/etc/internal-ca/ca.crt"
  skip_child_token = true

  auth_login {
    path = "auth/kubernetes/login"
    parameters = {
      role = "tofu"
      jwt  = file("/var/run/secrets/openbao/token")
    }
  }
}
