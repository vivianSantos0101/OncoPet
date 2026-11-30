# OncoPet do zero com Terraform

Um `terraform apply` cria na AWS uma instância nova com tudo pronto: Docker, VPN (OpenVPN) e o OncoPet com os 3 backends e o load balancer. O site abre só pela VPN, igual à `vivian-prova`.
A `vivian-prova` não é mexida: o Terraform cria e apaga só os recursos dele.

## Sumário

1. [O que o Terraform cria](#1-o-que-o-terraform-cria)
2. [Preparar o computador (uma vez)](#2-preparar-o-computador-uma-vez)
3. [Subir](#3-subir)
4. [Usar](#4-usar)
5. [Apagar tudo](#5-apagar-tudo)
6. [Arquivos](#6-arquivos)
7. [Problemas comuns](#7-problemas-comuns)

---

## 1. O que o Terraform cria

```mermaid
flowchart LR
    TF[terraform apply<br/>no notebook] --> SG[Security Group<br/>22 e 1194/UDP]
    TF --> KP[Chave SSH]
    TF --> EIP[IP fixo]
    TF --> EC2[EC2 t3.micro<br/>Ubuntu 24.04]
    EC2 -->|1º boot| S[cloud-init.sh.tftpl]
    S --> D[Docker + OncoPet]
    S --> V[OpenVPN + client01.ovpn]
```

| Recurso | Para quê |
|---|---|
| `aws_security_group` | Firewall: abre só a 22 (SSH) e a 1194/UDP (VPN). Não tem porta do site |
| `aws_key_pair` | A sua chave SSH pública, para entrar na instância |
| `aws_eip` | IP fixo (Elastic IP); já vai dentro do arquivo `.ovpn` |
| `aws_instance` | A EC2 com Ubuntu 24.04 e disco de 20 GB |

O que roda **dentro** da instância no primeiro boot está em `infra/terraform/cloud-init.sh.tftpl`:

1. instala git, OpenVPN e easy-rsa
2. clona o repositório (branch `main`)
3. cria a swap e instala o Docker (`deploy/preparar-ubuntu.sh`)
4. monta a VPN: autoridade certificadora, certificado do servidor e do cliente, `server.conf` e o perfil `client01.ovpn`
5. cria o `.env.prod` com senhas aleatórias, já no modo VPN ([ACESSO_VPN.md](ACESSO_VPN.md))
6. sobe os contêineres e roda o seed de demonstração

## 2. Preparar o computador (uma vez)

**Terraform**
```bash
sudo snap install terraform --classic
```
```bash
terraform -version
```
Sem snap: siga https://developer.hashicorp.com/terraform/install

**AWS CLI**
```bash
sudo snap install aws-cli --classic
```

**Chave de acesso da AWS** (o Terraform usa para criar os recursos em seu nome)

1. Console da AWS → **IAM** → **Usuários** → **Criar usuário** → nome `terraform`.
2. **Anexar políticas diretamente** → marque **AmazonEC2FullAccess** → criar.
3. Abra o usuário → aba **Credenciais de segurança** → **Criar chave de acesso** → **CLI**.
4. Copie o **Access key ID** e a **Secret access key** (a secreta só aparece uma vez).

```bash
aws configure
```
Cole as duas chaves; região `us-east-1`; formato `json`.

Conferir:
```bash
aws sts get-caller-identity
```
Tem que aparecer o número da sua conta.

> A chave de acesso é uma senha: nunca no GitHub, nunca na tela projetada.

**Chave SSH** (se ainda não tiver)
```bash
ls ~/.ssh/id_ed25519.pub
```
Se disser que não existe:
```bash
ssh-keygen -t ed25519
```
Aperte Enter em tudo.

## 3. Subir

```bash
cd infra/terraform
```

**AWS Academy (Learner Lab):** a busca automática da imagem do Ubuntu não encontra nada nessas contas. Use a mesma imagem da `vivian-prova`:
```bash
aws ec2 describe-instances --filters "Name=tag:Name,Values=vivian-prova" --query "Reservations[].Instances[].ImageId" --output text
```
E grave o ID no `terraform.tfvars` (troque pelo ID que apareceu):
```bash
echo 'ami_id = "ami-0f8a61b66d1accaee"' >> terraform.tfvars
```

**1. Baixar o "plugin" da AWS** (só na primeira vez)
```bash
terraform init
```

**2. Ver o que vai ser criado**
```bash
terraform plan
```
Mostra os recursos com `+` (criar). Nada é criado ainda.

**3. Criar**
```bash
terraform apply
```
Digite `yes`. Em 1 a 2 minutos aparece no final:
```
acompanhar_instalacao = "ssh ubuntu@54.x.x.x tail -f /var/log/oncopet-setup.log"
baixar_vpn            = "scp ubuntu@54.x.x.x:client01.ovpn ./oncopet-terraform.ovpn"
ip_publico            = "54.x.x.x"
site                  = "http://10.8.0.1"
ssh                   = "ssh ubuntu@54.x.x.x"
```
Para ver de novo depois: `terraform output`.

**4. Esperar a instalação (uns 10 a 15 minutos)**

A instância ainda está instalando tudo sozinha. Para acompanhar, rode o comando de `acompanhar_instalacao` (na primeira vez o SSH pergunta se confia no servidor: `yes`).
Terminou quando aparecer `PRONTO em ...`. Saia com **Ctrl+C**.

## 4. Usar

**1. Baixar o perfil da VPN** (o comando de `baixar_vpn`)
```bash
scp ubuntu@54.x.x.x:client01.ovpn ./oncopet-terraform.ovpn
```

**2. Ligar a VPN**

Desligue antes a VPN da `vivian-prova`, se estiver ligada: as duas usam o mesmo endereço 10.8.0.1.
```bash
sudo openvpn --config oncopet-terraform.ovpn
```
Espere `Initialization Sequence Completed` e deixe o terminal aberto.

**3. Abrir o site**: `http://10.8.0.1` (logins do seed, senha `oncopet123`).

Pelo terminal:
```bash
curl http://10.8.0.1/api/health
```

Dentro da instância vale o mesmo atalho da `vivian-prova`: `dc ps`, `dc logs -f backend1`...

## 5. Apagar tudo

```bash
terraform destroy
```
Digite `yes`. Apaga a instância, o IP, o Security Group e a chave, com todos os dados dessa instância. A `vivian-prova` continua como está.

Enquanto estiver ligada, a instância custa por hora (a EC2 e o IP público). Apague quando terminar de usar.

## 6. Arquivos

| Arquivo | O que tem |
|---|---|
| `infra/terraform/versions.tf` | versão do Terraform e o provedor da AWS |
| `infra/terraform/variables.tf` | o que dá para mudar: região, tipo da instância, branch, quem pode usar o SSH... |
| `infra/terraform/main.tf` | os recursos: Security Group, chave, IP e instância |
| `infra/terraform/outputs.tf` | o que aparece no final do `apply` |
| `infra/terraform/cloud-init.sh.tftpl` | o script do primeiro boot |
| `infra/terraform/terraform.tfvars.example` | exemplo para mudar as variáveis (copie para `terraform.tfvars`) |

O Terraform guarda o que criou no `terraform.tfstate` (pasta `infra/terraform`). Ele fica **só no seu computador**: não vai para o git e não deve ser apagado enquanto a instância existir, senão o `destroy` não sabe o que apagar. O `.terraform.lock.hcl`, criado no `init`, pode ir para o git.

Recomendado: SSH só do seu IP. Crie o `terraform.tfvars` com:
```
ssh_allowed_cidr = "SEU.IP.AQUI/32"
```
(seu IP: https://checkip.amazonaws.com) e rode `terraform apply` de novo.

## 7. Problemas comuns

| Sintoma | Causa provável | Solução |
|---|---|---|
| `No valid credential sources found` | Falta o `aws configure` | Seção 2 |
| `Your query returned no results` (no `data.aws_ami`) | Conta AWS Academy: a busca do Ubuntu não acha a imagem | Informe o `ami_id` no `terraform.tfvars` (seção 3) |
| `UnauthorizedOperation` | O usuário IAM não tem permissão | Anexe **AmazonEC2FullAccess** ao usuário |
| `no such file ... id_ed25519.pub` | Não tem chave SSH | `ssh-keygen -t ed25519` |
| `scp` diz que o `client01.ovpn` não existe | A instalação ainda não chegou na VPN | Espere e acompanhe o log |
| VPN conecta, mas o site não abre | Os contêineres ainda estão subindo | Espere o `PRONTO` no log; `ssh ...` e `dc ps` |
| VPN não conecta | A VPN da `vivian-prova` está ligada junto | Desligue a outra (Ctrl+C) e conecte de novo |
| `Permission denied (publickey)` no SSH | Outra chave SSH | `ssh -i ~/.ssh/id_ed25519 ubuntu@IP` |
