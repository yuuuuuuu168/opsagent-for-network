data "terraform_remote_state" "aws" {
  backend = "local"
  config  = { path = "${path.module}/../aws/terraform.tfstate" }
}

data "terraform_remote_state" "azure" {
  backend = "local"
  config  = { path = "${path.module}/../azure/terraform.tfstate" }
}

locals {
  aws   = data.terraform_remote_state.aws.outputs
  azure = data.terraform_remote_state.azure.outputs

  # activationKey は 2025-09-01 より古いバージョンでは返ってこない
  circuit_type = "Microsoft.Network/expressRouteCircuits@2025-09-01"
}

# 1. Azure 側で回線を作る。指定した AWS アカウントだけが使える鍵が発行される
resource "azapi_resource" "circuit" {
  type      = local.circuit_type
  name      = var.name
  parent_id = local.azure.resource_group_id
  location  = local.azure.location

  # MultiCloud は azapi 内蔵のスキーマにない場合があるため、検証を Azure 側に任せる
  schema_validation_enabled = false

  body = {
    sku = {
      name   = "MultiCloud_MeteredData"
      tier   = "MultiCloud"
      family = "MeteredData"
    }
    properties = {
      allowClassicOperations = false
      partnerAccountId       = local.aws.account_id
      serviceProviderProperties = {
        serviceProviderName = "AWS"
        peeringLocation     = var.peering_location
        bandwidthInMbps     = 500 # 両クラウドとも無料枠の帯域
      }
    }
  }

  # ポータルで Multicloud Interconnect として表示させるためのタグ
  tags = {
    MultiCloudCircuit  = "true"
    MultiCloudProvider = "AWS"
    MultiCloudRegion   = var.peering_location
  }

  response_export_values = ["properties.activationKey"]

  timeouts {
    create = "60m"
    delete = "60m"
  }
}

# 削除時だけ待つ。AWS 側を消したあと、Azure 側の切り離しが終わるまで 30 秒ごとに確認する（最長 40 分）
resource "terraform_data" "deprovision" {
  input = azapi_resource.circuit.id

  provisioner "local-exec" {
    when        = destroy
    command     = <<-EOT
      for i in $(seq 80); do
        state=$(az network express-route show --ids "$CIRCUIT_ID" --query serviceProviderProvisioningState -o tsv)
        echo "回線の状態: $state"
        [ "$state" = "DeProvisioned" ] && exit 0
        sleep 30
      done
      echo "切り離しが終わりませんでした" >&2
      exit 1
    EOT
    environment = { CIRCUIT_ID = self.output }
  }
}

# 2. 発行された鍵を AWS 側で承認する
resource "awscc_interconnect_connection" "this" {
  activation_key = azapi_resource.circuit.output.properties.activationKey
  description    = var.name

  attach_point = {
    direct_connect_gateway = local.aws.dx_gateway_id
  }

  depends_on = [terraform_data.deprovision]
}

# 3. 両クラウドの間で回線が開通するまで 30 秒ごとに確認する（10〜15 分ほど、最長 40 分）
resource "terraform_data" "provision" {
  triggers_replace = awscc_interconnect_connection.this.connection_id

  provisioner "local-exec" {
    command     = <<-EOT
      for i in $(seq 80); do
        state=$(az network express-route show --ids "$CIRCUIT_ID" --query serviceProviderProvisioningState -o tsv)
        echo "回線の状態: $state"
        [ "$state" = "Provisioned" ] && exit 0
        sleep 30
      done
      echo "回線が開通しませんでした" >&2
      exit 1
    EOT
    environment = { CIRCUIT_ID = azapi_resource.circuit.id }
  }
}

data "azapi_resource" "circuit" {
  type                   = local.circuit_type
  resource_id            = azapi_resource.circuit.id
  response_export_values = ["properties.serviceProviderProvisioningState"]

  depends_on = [terraform_data.provision]
}

# 4. 開通した回線を ExpressRoute ゲートウェイにつなぐ
resource "azurerm_virtual_network_gateway_connection" "this" {
  name                       = "${var.name}-connection"
  resource_group_name        = local.azure.resource_group_name
  location                   = local.azure.location
  type                       = "ExpressRoute"
  virtual_network_gateway_id = local.azure.gateway_id
  express_route_circuit_id   = azapi_resource.circuit.id

  timeouts {
    create = "60m"
    delete = "60m"
  }

  lifecycle {
    precondition {
      condition     = data.azapi_resource.circuit.output.properties.serviceProviderProvisioningState == "Provisioned"
      error_message = "回線がまだ開通していません。数分待ってから、もう一度 apply してください。"
    }
  }
}
