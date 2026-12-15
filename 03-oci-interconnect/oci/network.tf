resource "oci_core_vcn" "this" {
  compartment_id = var.compartment_ocid
  cidr_blocks    = [var.vcn_cidr]
  display_name   = "${var.name_prefix}-vcn"
  dns_label      = "opsagentoci"
}

# Interconnect の仮想回線はこの DRG を指定して作る（コンソールで手作業）
resource "oci_core_drg" "this" {
  compartment_id = var.compartment_ocid
  display_name   = "${var.name_prefix}-drg"
}

resource "oci_core_drg_attachment" "vcn" {
  drg_id       = oci_core_drg.this.id
  display_name = "${var.name_prefix}-drg-vcn"

  network_details {
    id   = oci_core_vcn.this.id
    type = "VCN"
  }
}

resource "oci_core_route_table" "private" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.name_prefix}-private-rt"

  dynamic "route_rules" {
    for_each = var.fault == "oci_route_missing" ? [] : [1]
    content {
      destination       = var.aws_vpc_cidr
      destination_type  = "CIDR_BLOCK"
      network_entity_id = oci_core_drg.this.id
      description       = "To AWS VPC via Interconnect"
    }
  }

  depends_on = [oci_core_drg_attachment.vcn]
}

resource "oci_core_security_list" "private" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.name_prefix}-private-sl"

  egress_security_rules {
    destination = "0.0.0.0/0"
    protocol    = "all"
  }

  # VCN 内の通信
  ingress_security_rules {
    source   = var.vcn_cidr
    protocol = "all"
  }

  dynamic "ingress_security_rules" {
    for_each = var.fault == "oci_security_list_blocks" ? [] : [1]
    content {
      source      = var.aws_vpc_cidr
      protocol    = "all"
      description = "All traffic from AWS VPC"
    }
  }
}

resource "oci_core_subnet" "private" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.this.id
  cidr_block                 = cidrsubnet(var.vcn_cidr, 8, 1)
  display_name               = "${var.name_prefix}-private"
  dns_label                  = "private"
  route_table_id             = oci_core_route_table.private.id
  security_list_ids          = [oci_core_security_list.private.id]
  prohibit_public_ip_on_vnic = true
}
