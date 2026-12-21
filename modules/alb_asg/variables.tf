variable "project" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "instance_type" {
  type = string
}

variable "instance_profile_name" {
  type = string
}

variable "web_security_group_id" {
  type = string
}

variable "ecr_repository_url" {
  type = string
}

variable "db_endpoint" {
  type = string
}

variable "db_name" {
  type = string
}

variable "db_secret_arn" {
  type = string
}

variable "api_key_secret_arn" {
  type = string
}

variable "min_size" {
  type    = number
  default = 2
}

variable "max_size" {
  type    = number
  default = 3
}

variable "desired_capacity" {
  type    = number
  default = 2
}

variable "image_tag" {
  type        = string
  default     = "latest"
  description = "Image tag to run. Pass a commit SHA when applying."
}