output "current_fault" {
  value = var.fault
}

output "drg_id" {
  description = "Interconnect の仮想回線を作るときにこの DRG を指定する"
  value       = oci_core_drg.this.id
}

output "vcn_id" {
  value = oci_core_vcn.this.id
}

output "instance_private_ip" {
  description = "AWS 側から ping する宛先"
  value       = oci_core_instance.this.private_ip
}
