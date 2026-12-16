variable "region" {
  type = string
  default = "ap-south-1"
}
variable "project" {
  type = string
  default = "image-pipeline"
  validation {
    condition = can(regex("^[a-z][a-z0-9-]{2,19}$", var.project))
    error_message = "Use 3–20 lowercase letters, digits or hyphens, starting with a letter."
  }
}
variable "alert_email" {
  type = string
  default = ""
  description = "Optional email for SNS alerts; subscription requires confirmation."
}
