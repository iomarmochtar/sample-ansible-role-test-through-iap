provider "google" {
  project = var.project_id
  region  = var.region
}

resource "google_project_service" "apis" {
  for_each = toset([
    "compute.googleapis.com",              # GCE, VPC, Firewalls
    "iap.googleapis.com",                  # IAP for TCP tunneling
    "iam.googleapis.com",                  # Service Accounts & IAM
    "cloudresourcemanager.googleapis.com", # Project-level IAM bindings
    "oslogin.googleapis.com",              # Required for IAM-based SSH
    "iamcredentials.googleapis.com"        # Required for WIF
  ])

  service            = each.key
  disable_on_destroy = false
}

resource "google_compute_network" "vpc" {
  name                    = "${var.resource_prefix}vpc"
  auto_create_subnetworks = false
  depends_on = [
    google_project_service.apis
  ]
}

resource "google_compute_subnetwork" "subnet" {
  name          = "${var.resource_prefix}subnet"
  ip_cidr_range = var.vpc_range
  region        = var.region
  network       = google_compute_network.vpc.id
}

resource "google_compute_firewall" "allow_iap_ssh" {
  name    = "${var.resource_prefix}allow-iap-tunnel-ssh"
  network = google_compute_network.vpc.name

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = ["35.235.240.0/20"] # IAP tunnel segments

  # Target the instance's service account directly
  target_service_accounts = [google_service_account.instance_sa.email]

  depends_on = [
    google_service_account.instance_sa
  ]
}

resource "google_compute_router" "router" {
  name    = "${var.resource_prefix}router"
  network = google_compute_network.vpc.self_link
  region  = var.region
}

resource "google_compute_router_nat" "nat" {
  name                               = "${var.resource_prefix}cloud-nat"
  router                             = google_compute_router.router.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"   # auto allocate NAT IPs
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

resource "google_compute_firewall" "allow_egress" {
  name      = "${var.resource_prefix}allow-egress-http"
  network   = google_compute_network.vpc.name
  direction = "EGRESS"

  allow {
    protocol = "tcp"
    ports    = [80, 443]
  }

  destination_ranges = ["0.0.0.0/0"]
}

resource "google_service_account" "instance_sa" {
  account_id   = "${var.resource_prefix}instance-sa"
  display_name = "Service account attached on GCE as the target test"
  depends_on = [
    google_project_service.apis
  ]
}

resource "google_service_account" "cicd_sa" {
  account_id   = "${var.resource_prefix}cicd-sa"
  display_name = "Service account as pipeline test executor"
  depends_on = [
    google_project_service.apis
  ]
}

resource "google_iam_workload_identity_pool" "identity_pool" {
  workload_identity_pool_id = "${var.resource_prefix}cicd-pool"
  depends_on = [
    google_project_service.apis
  ]
}

resource "google_iam_workload_identity_pool_provider" "github_provider" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.identity_pool.workload_identity_pool_id
  workload_identity_pool_provider_id = "${var.resource_prefix}github-provider"
  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.actor"      = "assertion.actor"
    "attribute.aud"        = "assertion.aud"
    "attribute.repository" = "assertion.repository"
  }

  attribute_condition = "attribute.repository == '${var.gh_repo}'"

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account_iam_member" "cicd_wif_binding" {
  service_account_id = google_service_account.cicd_sa.name
  role               = "roles/iam.workloadIdentityUser"

  member = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.identity_pool.name}/attribute.repository/${var.gh_repo}"
}

resource "google_project_iam_member" "cicd_sa" {
  for_each = toset([
    "roles/iap.tunnelResourceAccessor",
    "roles/compute.osLogin",
    "roles/compute.admin",
    "roles/iam.serviceAccountUser"
  ])

  project = var.project_id
  role    = each.key
  member  = google_service_account.cicd_sa.member
}

resource "google_project_iam_member" "instance_sa" {
  for_each = toset([
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter"
  ])

  project = var.project_id
  role    = each.key
  member  = google_service_account.instance_sa.member
}