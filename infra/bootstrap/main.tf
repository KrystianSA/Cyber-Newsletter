data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "tfstate" {
  name     = "rg-cyber-newsletter-tfstate"
  location = var.location
}

resource "azurerm_storage_account" "tfstate" {
  name                     = "stcybernltfstate${var.storage_account_suffix}"
  resource_group_name      = azurerm_resource_group.tfstate.name
  location                 = azurerm_resource_group.tfstate.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  account_kind             = "StorageV2"

  allow_nested_items_to_be_public = false
  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true

  shared_access_key_enabled       = false
  default_to_oauth_authentication = true

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 30
    }

    container_delete_retention_policy {
      days = 30
    }
  }
}

resource "azurerm_storage_container" "tfstate" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.tfstate.id
  container_access_type = "private"
}

resource "azurerm_role_assignment" "tfstate_blob_contributor" {
  scope                = azurerm_storage_account.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_management_lock" "tfstate_rg" {
  name       = "lock-tfstate-rg"
  scope      = azurerm_resource_group.tfstate.id
  lock_level = "CanNotDelete"

  depends_on = [
    azurerm_storage_container.tfstate,
    azurerm_role_assignment.tfstate_blob_contributor,
  ]
}

resource "azurerm_user_assigned_identity" "acr_identity" {
  location            = azurerm_resource_group.tfstate.location
  name                = "acr-cyber-newsletter-dev-identity"
  resource_group_name = azurerm_resource_group.tfstate.name
}


resource "azurerm_federated_identity_credential" "github_actions_to_acr_identity" {
  name                      = "github-actions-to-acr-identity"
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = "https://token.actions.githubusercontent.com"
  user_assigned_identity_id = azurerm_user_assigned_identity.acr_identity.id
  subject                   = "repo:krystiansa@122701689/Cyber-Newsletter@1386232064:environment:dev"
}
