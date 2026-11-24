data "azurerm_client_config" "current_outputs" {}

output "client_id" {
  value       = azurerm_user_assigned_identity.acr_identity.client_id
  description = "Client ID of the user-assigned identity for ACR access."
}
output "subscription_id" {
  value       = data.azurerm_client_config.current_outputs.subscription_id
  description = "Subscription ID of the user-assigned identity for ACR access."
}
output "tenant_id" {
  value       = azurerm_user_assigned_identity.acr_identity.tenant_id
  description = "Tenant ID of the user-assigned identity for ACR access."
}
