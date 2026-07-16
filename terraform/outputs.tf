output "cluster_name" {
  description = "Name of the GKE cluster."
  value       = google_container_cluster.primary.name
}

output "cluster_endpoint" {
  description = "Public endpoint of the GKE control plane."
  value       = google_container_cluster.primary.endpoint
  sensitive   = true
}

output "cluster_location" {
  description = "Zone of the zonal GKE cluster."
  value       = google_container_cluster.primary.location
}

output "cluster_ca_certificate" {
  description = "Base64-encoded cluster CA certificate."
  value       = google_container_cluster.primary.master_auth[0].cluster_ca_certificate
  sensitive   = true
}

output "network_name" {
  description = "Name of the custom VPC."
  value       = google_compute_network.vpc.name
}

output "subnet_name" {
  description = "Name of the GKE subnet."
  value       = google_compute_subnetwork.subnet.name
}
