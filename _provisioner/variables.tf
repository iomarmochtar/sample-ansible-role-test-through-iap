variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "gh_repo" {
  type = string
}

variable "resource_prefix" {
  type    = string
  default = "ansible-lab-"
}

variable "vpc_range" {
  type    = string
  default = "192.168.1.0/24"
}
