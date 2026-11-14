resource "azurerm_resource_group" "dev" {
  name     = "rg-cyber-newsletter-dev"
  location = var.location

  tags = {
    environment = "dev"
    managed_by  = "terraform"
  }
}
