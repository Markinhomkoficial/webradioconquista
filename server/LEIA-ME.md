# Servidor do Live Call (VPS)

Este guia instala na VPS a página do convidado, a sinalização e o TURN com um único script.

## 1. Antes de começar

- VPS com **Ubuntu 24.04 LTS** e IPv4 público (ex.: Contabo Cloud VPS).
- No painel DNS do seu domínio, crie três registros **A** apontando para o IP da VPS:

| Nome | Tipo | Valor |
|---|---|---|
| `call` | A | IP da VPS |
| `wss` | A | IP da VPS |
| `turn` | A | IP da VPS |

Espere alguns minutos para o DNS propagar.

- Se o provedor tiver firewall no painel, libere: TCP 22, 80, 443; TCP+UDP 3478 e 5349; UDP 49152–65535.

## 2. Instalar

Conecte por SSH na VPS como root e rode:

```bash
apt-get update && apt-get install -y git
git clone --branch live-call --depth 1 https://github.com/Markinhomkoficial/webradioconquista.git /opt/live-call
bash /opt/live-call/server/instalar-vps.sh SEUDOMINIO SEU-EMAIL "NOME DA EMISSORA"
```

Exemplo: `bash /opt/live-call/server/instalar-vps.sh radioconquista.com.br tecnico@radioconquista.com.br "Rádio Conquista"`

Para usar o logo da emissora na página do convidado, coloque um arquivo `logo.png` em `server/convidado/` antes de rodar.

O script verifica o DNS antes de instalar qualquer coisa. Se algum registro estiver errado, ele para e diz qual é.

## 3. Resultado

No final, o script mostra:

- **Página do convidado:** `https://call.SEUDOMINIO/entrar/`
- **Sinalização** (para configurar no plugin): `wss://wss.SEUDOMINIO:443`
- **Usuário e senha do TURN**, salvos em `/root/livecall-credenciais.txt`

Para testar, abra `https://call.SEUDOMINIO/entrar/` no celular e siga os passos até ver a câmera.

## Manutenção

- **Atualizar:** rode o mesmo comando de novo. É seguro repetir, e as credenciais são mantidas.
- **Certificados:** renovam sozinhos. Os serviços reiniciam automaticamente após a renovação.
- **Logs:** `journalctl -u livecall-signaling -f` e `tail -f /var/log/turnserver.log`

## Observação de licença

A página é o VDO.Ninja (AGPL-3.0) com uma única alteração de configuração, que aponta para os servidores da emissora. O script que aplica essa alteração está neste repositório público, o que cumpre a exigência da AGPL de disponibilizar o código modificado.
