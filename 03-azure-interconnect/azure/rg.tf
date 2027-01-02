resource "azurerm_resource_group" "this" {
  name     = "${var.name_prefix}-rg"
  location = var.location

  # 障害名はタグに入れない（AWS 側と同じ理由）
  tags = {
    Project  = "opsagent-for-network"
    Scenario = "03-azure-interconnect"
  }
}
