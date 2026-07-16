variable "project_id" {
  description = "GCP project ID where GKE and networking resources are created."
  type        = string
  default     = "projectgcp11"
}

variable "region" {
  description = "GCP region for the subnet and related regional resources."
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "GCP zone for the zonal GKE cluster and Spot node pool."
  type        = string
  default     = "us-central1-a"
}

variable "cluster_name" {
  description = "Name of the GKE cluster."
  type        = string
  default     = "jfrog-gke"
}

variable "network_name" {
  description = "Name of the custom VPC network."
  type        = string
  default     = "jfrog-vpc"
}

variable "subnet_name" {
  description = "Name of the subnet for GKE nodes."
  type        = string
  default     = "jfrog-subnet"
}

variable "subnet_cidr" {
  description = "CIDR range for the GKE node subnet."
  type        = string
  default     = "10.10.0.0/24"
}

variable "pods_cidr" {
  description = "Secondary CIDR range for GKE pods."
  type        = string
  default     = "10.20.0.0/16"
}

variable "services_cidr" {
  description = "Secondary CIDR range for GKE services."
  type        = string
  default     = "10.30.0.0/20"
}

variable "master_cidr" {
  description = "Private CIDR range for the GKE control plane."
  type        = string
  default     = "172.16.0.0/28"
}

variable "machine_type" {
  description = "Machine type for the Spot node pool."
  type        = string
  default     = "e2-standard-4"
}

variable "node_count_min" {
  description = "Minimum number of nodes in the Spot node pool."
  type        = number
  default     = 1
}

variable "node_count_max" {
  description = "Maximum number of nodes in the Spot node pool."
  type        = number
  default     = 3
}

variable "disk_size_gb" {
  description = "Boot disk size (GB) for each node."
  type        = number
  default     = 50
}
