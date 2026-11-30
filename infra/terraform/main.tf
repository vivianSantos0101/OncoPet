# OncoPet do zero na AWS: rede (Security Group), chave SSH, instância EC2 e IP fixo.
# A própria instância, no primeiro boot, instala Docker e OpenVPN e sobe o OncoPet
# (cloud-init.sh.tftpl). O site abre só pela VPN: http://10.8.0.1
#
# Uso: docs/TERRAFORM.md

# ─── Imagem: Ubuntu 24.04 LTS oficial (Canonical) ───
# So procura se ami_id estiver vazio. No AWS Academy (Learner Lab) a busca nao
# encontra as imagens da Canonical: informe o ami_id no terraform.tfvars.
data "aws_ami" "ubuntu" {
  count       = var.ami_id == "" ? 1 : 0
  most_recent = true
  owners      = ["099720112685"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  ami_id = var.ami_id != "" ? var.ami_id : data.aws_ami.ubuntu[0].id
}

# Rede padrão da conta (toda conta AWS já vem com uma)
data "aws_vpc" "default" {
  default = true
}

# ─── Firewall: só SSH e VPN abertos para a internet ───
# Não tem porta do site (80/443): ele só é acessível de dentro da VPN.
resource "aws_security_group" "oncopet" {
  name_prefix = "${var.name}-"
  description = "OncoPet: SSH e OpenVPN"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_allowed_cidr]
  }

  ingress {
    description = "OpenVPN"
    from_port   = 1194
    to_port     = 1194
    protocol    = "udp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Saida liberada (apt, GitHub, Docker Hub, e-mail)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  lifecycle {
    create_before_destroy = true
  }

  tags = { Name = var.name }
}

# ─── Chave SSH: a pública do seu computador ───
resource "aws_key_pair" "oncopet" {
  key_name_prefix = "${var.name}-"
  public_key      = file(pathexpand(var.ssh_public_key_path))
}

# ─── IP fixo (Elastic IP) ───
# Criado antes da instância para o endereço já ir dentro do arquivo .ovpn
resource "aws_eip" "oncopet" {
  domain = "vpc"
  tags   = { Name = var.name }
}

# ─── Instância ───
resource "aws_instance" "oncopet" {
  ami                    = local.ami_id
  instance_type          = var.instance_type
  key_name               = aws_key_pair.oncopet.key_name
  vpc_security_group_ids = [aws_security_group.oncopet.id]

  root_block_device {
    volume_size = var.disk_gb
    volume_type = "gp3"
  }

  # Exige token para ler os metadados da instância (IMDSv2, mais seguro)
  metadata_options {
    http_tokens = "required"
  }

  # Script do primeiro boot: instala e sobe tudo
  user_data = templatefile("${path.module}/cloud-init.sh.tftpl", {
    public_ip   = aws_eip.oncopet.public_ip
    repo_url    = var.repo_url
    repo_branch = var.repo_branch
    run_seed    = var.run_seed
  })
  user_data_replace_on_change = true

  tags = { Name = var.name }
}

resource "aws_eip_association" "oncopet" {
  instance_id   = aws_instance.oncopet.id
  allocation_id = aws_eip.oncopet.id
}
