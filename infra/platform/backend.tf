terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.14.0"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.13.0"
    }
  }

  backend "azurerm" {
    resource_group_name  = "rg-cyber-newsletter-tfstate"
    storage_account_name = "stcybernltfstatekrsa"
    container_name       = "tfstate"
    key                  = "development.tfstate"
    use_azuread_auth     = true

  }

}
provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
}

provider "azapi" {}

provider "kubernetes" {
  config_path = "~/.kube/config"
}

resource "kubernetes_namespace_v1" "cyber-newsletter" {
  metadata {
    name = "cyber-newsletter"
  }
}