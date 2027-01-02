# インターネットへの既定の送信も止めた、完全プライベートなサブネット
resource "azurerm_subnet" "vm" {
  name                            = "private"
  resource_group_name             = azurerm_resource_group.this.name
  virtual_network_name            = azurerm_virtual_network.this.name
  address_prefixes                = [cidrsubnet(var.vnet_cidr, 4, 1)]
  default_outbound_access_enabled = false
}

resource "azurerm_network_security_group" "vm" {
  name                = "${var.name_prefix}-vm-nsg"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location

  dynamic "security_rule" {
    for_each = var.fault == "azure_nsg_blocks" ? {} : {
      SshFromAws  = { priority = 100, protocol = "Tcp", port = "22" }
      IcmpFromAws = { priority = 110, protocol = "Icmp", port = "*" }
    }

    content {
      name                       = security_rule.key
      priority                   = security_rule.value.priority
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = security_rule.value.protocol
      source_port_range          = "*"
      destination_port_range     = security_rule.value.port
      source_address_prefix      = var.aws_vpc_cidr
      destination_address_prefix = "*"
    }
  }

  # 既定の規則 AllowVnetInBound は ExpressRoute の接続先（AWS）も許可するため、
  # 上の許可がなければ通らないように、残りの受信をすべて拒否する
  security_rule {
    name                       = "DenyOtherInbound"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "vm" {
  subnet_id                 = azurerm_subnet.vm.id
  network_security_group_id = azurerm_network_security_group.vm.id
}

# AWS 宛ての経路は ExpressRoute ゲートウェイから自動で伝播する
resource "azurerm_route_table" "vm" {
  name                          = "${var.name_prefix}-vm-rt"
  resource_group_name           = azurerm_resource_group.this.name
  location                      = var.location
  bgp_route_propagation_enabled = var.fault != "azure_route_missing"
}

resource "azurerm_subnet_route_table_association" "vm" {
  subnet_id      = azurerm_subnet.vm.id
  route_table_id = azurerm_route_table.vm.id
}

resource "azurerm_network_interface" "vm" {
  name                = "${var.name_prefix}-vm-nic"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location

  ip_configuration {
    name                          = "default"
    subnet_id                     = azurerm_subnet.vm.id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_linux_virtual_machine" "this" {
  name                  = "${var.name_prefix}-vm"
  resource_group_name   = azurerm_resource_group.this.name
  location              = var.location
  size                  = var.vm_size
  admin_username        = var.admin_username
  network_interface_ids = [azurerm_network_interface.vm.id]

  disk_controller_type = "NVMe" # v6 以降のサイズは NVMe のみ対応

  admin_ssh_key {
    username   = var.admin_username
    public_key = var.ssh_public_key
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server-arm64"
    version   = "latest"
  }

  # ExpressRoute 経由で大きなパケットが落ちないように MTU を下げる
  custom_data = base64encode(<<-EOT
    #cloud-config
    runcmd:
      - ip link set dev eth0 mtu 1400
  EOT
  )
}
