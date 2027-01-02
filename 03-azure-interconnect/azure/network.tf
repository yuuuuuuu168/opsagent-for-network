resource "azurerm_virtual_network" "this" {
  name                = "${var.name_prefix}-vnet"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
  address_space       = [var.vnet_cidr]
}

# ゲートウェイ用サブネット。名前は GatewaySubnet で固定
resource "azurerm_subnet" "gateway" {
  name                 = "GatewaySubnet"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [cidrsubnet(var.vnet_cidr, 7, 0)]
}

# Interconnect の接続先（AWS でいう VGW の役割）。作成に 20〜30 分かかり、費用の大半を占める
resource "azurerm_virtual_network_gateway" "this" {
  name                = "${var.name_prefix}-ergw"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
  type                = "ExpressRoute"
  sku                 = "Standard"

  ip_configuration {
    name                          = "default"
    subnet_id                     = azurerm_subnet.gateway.id
    private_ip_address_allocation = "Dynamic"
  }

  timeouts {
    create = "90m"
    delete = "60m"
  }
}
