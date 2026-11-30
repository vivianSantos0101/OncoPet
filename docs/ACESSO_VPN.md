# Acesso só pela VPN

O OncoPet continua na mesma instância da AWS, mas o site só abre para quem está conectado na VPN (OpenVPN).
Pelo endereço público (`https://<ip>.sslip.io`) ele não responde mais.

## Sumário

1. [Como fica](#1-como-fica)
2. [Ligar o modo VPN](#2-ligar-o-modo-vpn)
3. [Testar](#3-testar)
4. [Voltar ao acesso público](#4-voltar-ao-acesso-público)
5. [Problemas comuns](#5-problemas-comuns)

---

## 1. Como fica

```mermaid
flowchart LR
    F[Fora da VPN] -. porta 80/443 fechada .-x SG
    U[Com a VPN ligada] -->|UDP 1194| SG[Security Group da AWS]
    SG --> V[OpenVPN<br/>10.8.0.1]
    V -->|http://10.8.0.1| C[Caddy] --> B[3 backends]
```

São duas proteções, uma por fora e outra por dentro da máquina:

| Camada | O que faz |
|---|---|
| **Security Group da AWS** | Fecha as portas 80 e 443 para a internet. Ficam abertas só a 22 (SSH) e a 1194/UDP (VPN) |
| **Caddy só no IP da VPN** | O contêiner `web` escuta só em `10.8.0.1`, o endereço da instância dentro da VPN (`BIND_IP`) |

O site passa a ser `http://10.8.0.1`. É HTTP e não HTTPS porque o Let's Encrypt precisa da porta 80 aberta para a internet para emitir o certificado. Mesmo assim o tráfego vai protegido, porque a VPN já criptografa tudo entre o computador e a AWS.

## 2. Ligar o modo VPN

Todos os comandos rodam **na instância** (`ssh ubuntu@3.228.54.7`), na pasta `~/OncoPet`.

**1. Conferir que a VPN está no ar e tem o IP 10.8.0.1**
```bash
sudo systemctl is-active openvpn-server@server
```
Tem que responder `active`.
```bash
ip -4 addr show tun0
```
Tem que aparecer `inet 10.8.0.1/27`.

**2. Docker sobe depois da VPN quando a máquina reinicia**

O contêiner `web` usa o IP `10.8.0.1`, que só existe com a VPN ligada. Este ajuste faz o Docker esperar a VPN subir quando a instância reinicia:
```bash
sudo mkdir -p /etc/systemd/system/docker.service.d
```
```bash
printf '[Unit]\nAfter=openvpn-server@server.service\nWants=openvpn-server@server.service\n' | sudo tee /etc/systemd/system/docker.service.d/depois-da-vpn.conf
```
```bash
sudo systemctl daemon-reload
```

**3. Ligar o modo VPN no `.env.prod`**
```bash
nano .env.prod
```
Acrescente no final:
```
BIND_IP=10.8.0.1
SITE_ADDRESS=:80
APP_URL=http://10.8.0.1
COOKIE_SECURE=false
```
Salve com **Ctrl+O**, **Enter**, e saia com **Ctrl+X**.

| Variável | Para quê |
|---|---|
| `BIND_IP` | o site abre só no IP da VPN |
| `SITE_ADDRESS` | o Caddy atende em HTTP, sem pedir certificado |
| `APP_URL` | o link do e-mail de "esqueci minha senha" aponta para o endereço da VPN |
| `COOKIE_SECURE` | o cookie de login funciona em HTTP |

**4. Aplicar**
```bash
dc up -d
```
O Compose recria só o que mudou (o `web` e as 3 cópias do backend). Os bancos e os dados continuam iguais.

**5. Conferir em qual endereço o site está escutando**
```bash
sudo ss -tlnp | grep -E ':(80|443) '
```
Tem que aparecer `10.8.0.1:80` e `10.8.0.1:443`, e **não** `0.0.0.0:80`.

**6. Fechar as portas no Security Group (console da AWS)**

1. EC2 → **Instâncias** → `vivian-prova` → aba **Segurança** → clique no **Security Group**.
2. **Editar regras de entrada**.
3. **Exclua** as regras das portas **80** (HTTP) e **443** (HTTPS).
4. Deixe só:

| Tipo | Porta | Origem |
|---|---|---|
| SSH | 22 | o seu IP (ou 0.0.0.0/0) |
| UDP personalizado | 1194 | 0.0.0.0/0 |

5. **Salvar regras**.

## 3. Testar

| Teste | Esperado |
|---|---|
| VPN **desligada**, abrir `https://3-228-54-7.sslip.io` | não abre (fica carregando até dar erro) |
| VPN **desligada**, abrir `http://10.8.0.1` | não abre |
| VPN **ligada**, abrir `http://10.8.0.1` | abre a tela de login |
| VPN **ligada**, abrir `http://10.8.0.1/docs` | abre o Swagger |

Pelo terminal do notebook, com a VPN ligada:
```bash
curl http://10.8.0.1/api/health
```
Responde `{"status":"ok","instance":"backend1"}` (ou backend2, backend3: o load balancer continua funcionando).

Para outra pessoa testar (por exemplo, o professor), ela precisa de um perfil `.ovpn` **só dela**. Não compartilhe o `client01.ovpn`, que tem a sua chave.

## 4. Voltar ao acesso público

1. No `.env.prod`, apague (ou comente com `#`) as 4 linhas do passo 3.
2. `dc up -d`
3. No Security Group, crie de novo as regras **80** e **443** com origem `0.0.0.0/0`.

O Caddy volta a pedir o certificado HTTPS sozinho.

## 5. Problemas comuns

| Sintoma | Causa provável | Solução |
|---|---|---|
| `dc up -d` dá erro `cannot assign requested address` | A VPN está parada, então o IP 10.8.0.1 não existe | `sudo systemctl start openvpn-server@server` e `dc up -d` de novo |
| Depois de reiniciar a instância o site não abre | O Docker subiu antes da VPN | Confira o passo 2 e rode `dc up -d` |
| Com a VPN ligada, `http://10.8.0.1` não abre | O `.env.prod` não foi aplicado | `dc up -d` e confira o passo 5 |
| Abre a tela, mas o login volta para a tela de entrada | `COOKIE_SECURE` continua `true` | Confira o `.env.prod` e rode `dc up -d` |
| O link do e-mail aponta para o endereço antigo | `APP_URL` não foi trocado | Confira o `.env.prod` e rode `dc up -d` |
| O navegador troca `http://10.8.0.1` por `https://` | Endereço digitado com `https` ou preenchido pelo histórico | Digite `http://10.8.0.1` inteiro |
