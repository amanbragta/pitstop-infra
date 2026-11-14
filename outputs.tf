output "cluster_name" {
  description = "EKS cluster name."
  value       = aws_eks_cluster.main.name
}

output "kubeconfig_command" {
  description = "Run after apply to point kubectl at the new cluster."
  value       = "aws eks update-kubeconfig --name ${aws_eks_cluster.main.name} --region us-east-1 --profile receipt --alias receipt-eks"
}

output "vpc_id" {
  description = "The Terraform-managed VPC. Changes on every rebuild."
  value       = aws_vpc.main.id
}

output "nat_public_ip" {
  description = "The address all outbound traffic from the nodes comes from."
  value       = aws_eip.nat.public_ip
}
