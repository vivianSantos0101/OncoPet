output "ip_publico" {
  description = "IP fixo da instância (SSH e VPN)"
  value       = aws_eip.oncopet.public_ip
}

output "ssh" {
  description = "Entrar na instância"
  value       = "ssh ubuntu@${aws_eip.oncopet.public_ip}"
}

output "acompanhar_instalacao" {
  description = "Ver a instalação acontecendo (leva uns 10 minutos)"
  value       = "ssh ubuntu@${aws_eip.oncopet.public_ip} tail -f /var/log/oncopet-setup.log"
}

output "baixar_vpn" {
  description = "Baixar o perfil da VPN para o seu computador (depois da instalação)"
  value       = "scp ubuntu@${aws_eip.oncopet.public_ip}:client01.ovpn ./oncopet-terraform.ovpn"
}

output "site" {
  description = "Endereço do site, com a VPN ligada"
  value       = "http://10.8.0.1"
}
