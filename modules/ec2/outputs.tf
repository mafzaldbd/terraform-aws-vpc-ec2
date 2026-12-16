output "instance_id" {
  value = aws_instance.web.id
}

output "public_ip" {
  value = aws_instance.web.public_ip
}

output "security_group_id" {
  value = aws_security_group.web.id
}

output "api_key_secret_arn" {
  value = aws_secretsmanager_secret.api_key.arn
}

output "instance_profile_name" {
  value = aws_iam_instance_profile.web.name
}