variable "region" {
  description = "Região da AWS"
  type        = string
  default     = "us-east-1"
}

variable "name" {
  description = "Nome da instância e prefixo dos recursos"
  type        = string
  default     = "oncopet-terraform"
}

variable "ami_id" {
  description = "ID de uma imagem Ubuntu (ex.: a mesma da vivian-prova). Vazio = procura o Ubuntu 24.04 oficial da Canonical"
  type        = string
  default     = ""
}

variable "instance_type" {
  description = "Tipo da instância (t3.micro: 2 vCPU, 1 GB de RAM)"
  type        = string
  default     = "t3.micro"
}

variable "disk_gb" {
  description = "Tamanho do disco em GB"
  type        = number
  default     = 20
}

variable "ssh_public_key_path" {
  description = "Chave pública SSH do seu computador (gerada com ssh-keygen)"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "ssh_allowed_cidr" {
  description = "Quem pode entrar por SSH (porta 22). Ex.: \"200.100.50.25/32\" para só o seu IP"
  type        = string
  default     = "0.0.0.0/0"
}

variable "repo_url" {
  description = "Repositório do OncoPet que a instância clona"
  type        = string
  default     = "https://github.com/vivianSantos0101/OncoPet.git"
}

variable "repo_branch" {
  description = "Branch que a instância usa"
  type        = string
  default     = "main"
}

variable "run_seed" {
  description = "Popular o banco com os dados de demonstração (senhas públicas: só para apresentação)"
  type        = bool
  default     = true
}
