#!/usr/bin/env bash
# =============================================================================
#  Live Call - instalacao do servidor (VPS Ubuntu 24.04 LTS)
#
#  Instala na VPS:
#    - Pagina do convidado (VDO.Ninja auto-hospedado)  -> https://call.SEUDOMINIO
#    - Servidor de sinalizacao (websocket)             -> wss://wss.SEUDOMINIO
#    - Servidor TURN (coturn)                          -> turn.SEUDOMINIO:3478 / 5349
#    - Certificados HTTPS gratuitos (Let's Encrypt) com renovacao automatica
#    - Firewall (ufw) com as portas necessarias
#
#  ANTES de rodar, crie no DNS do seu dominio tres registros do tipo A
#  apontando para o IP desta VPS:
#    call.SEUDOMINIO   wss.SEUDOMINIO   turn.SEUDOMINIO
#
#  Uso (como root):
#    bash instalar-vps.sh SEUDOMINIO SEU-EMAIL ["NOME DA EMISSORA"]
#  Exemplo:
#    bash instalar-vps.sh radioconquista.com.br tecnico@radioconquista.com.br "Radio Conquista"
# =============================================================================
set -euo pipefail

DOMINIO="${1:-}"
EMAIL="${2:-}"
EMISSORA="${3:-Live Call}"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
if [[ -z "$DOMINIO" || -z "$EMAIL" ]]; then
	echo "Uso: bash $0 SEUDOMINIO SEU-EMAIL"
	echo "Exemplo: bash $0 radioconquista.com.br tecnico@radioconquista.com.br"
	exit 1
fi
if [[ $EUID -ne 0 ]]; then
	echo "Rode como root (ou com sudo)."
	exit 1
fi

CALL_HOST="call.${DOMINIO}"
WSS_HOST="wss.${DOMINIO}"
TURN_HOST="turn.${DOMINIO}"
WEB_DIR="/var/www/livecall"
SIG_DIR="/opt/livecall-signaling"
CRED_FILE="/root/livecall-credenciais.txt"
SIG_PORT=8443 # porta interna; o acesso externo passa pelo nginx na 443

log() { echo -e "\n\033[1;32m==> $*\033[0m"; }
erro() { echo -e "\n\033[1;31mERRO: $*\033[0m"; exit 1; }

# -----------------------------------------------------------------------------
log "Verificando o DNS dos tres enderecos"
IP_VPS="$(ip -4 route get 1.1.1.1 | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}')"
[[ -n "$IP_VPS" ]] || erro "Nao consegui descobrir o IP desta VPS."
echo "IP desta VPS: $IP_VPS"
apt-get update -qq
apt-get install -y -qq dnsutils >/dev/null
for h in "$CALL_HOST" "$WSS_HOST" "$TURN_HOST"; do
	r="$(dig +short A "$h" @1.1.1.1 | tail -n1)"
	if [[ "$r" != "$IP_VPS" ]]; then
		erro "$h aponta para '${r:-nada}', mas deveria apontar para $IP_VPS.
Crie/corrija o registro A no DNS, espere alguns minutos e rode o script de novo."
	fi
	echo "OK  $h -> $r"
done

# -----------------------------------------------------------------------------
log "Instalando pacotes do sistema"
DEBIAN_FRONTEND=noninteractive apt-get upgrade -y -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
	nginx certbot python3-certbot-nginx coturn git ufw ca-certificates curl gnupg openssl

# Node.js 22 LTS (o servidor de sinalizacao exige Node 22 ou mais novo)
if ! command -v node >/dev/null || [[ "$(node -v | cut -d. -f1 | tr -d v)" -lt 22 ]]; then
	log "Instalando Node.js 22 LTS (repositorio oficial NodeSource)"
	install -d -m 0755 /etc/apt/keyrings
	curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key |
		gpg --dearmor --yes -o /etc/apt/keyrings/nodesource.gpg
	echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_22.x nodistro main" \
		>/etc/apt/sources.list.d/nodesource.list
	apt-get update -qq
	DEBIAN_FRONTEND=noninteractive apt-get install -y -qq nodejs
fi
echo "Node: $(node -v)"

# -----------------------------------------------------------------------------
log "Configurando o firewall (ufw)"
ufw allow 22/tcp >/dev/null
ufw allow 80/tcp >/dev/null
ufw allow 443/tcp >/dev/null
ufw allow 3478 >/dev/null          # TURN (udp e tcp)
ufw allow 5349 >/dev/null          # TURN com TLS (udp e tcp)
ufw allow 49152:65535/udp >/dev/null # faixa de retransmissao do TURN
ufw --force enable >/dev/null
ufw status | sed 's/^/   /'

# -----------------------------------------------------------------------------
log "Gerando certificados HTTPS (Let's Encrypt)"
systemctl enable --now nginx >/dev/null
certbot certonly --nginx --non-interactive --agree-tos -m "$EMAIL" \
	--cert-name livecall -d "$CALL_HOST" -d "$WSS_HOST" -d "$TURN_HOST"
CERT_DIR="/etc/letsencrypt/live/livecall"

# -----------------------------------------------------------------------------
log "Baixando a pagina do convidado (VDO.Ninja)"
if [[ -d "$WEB_DIR/.git" ]]; then
	git -C "$WEB_DIR" fetch -q --depth 1 origin && git -C "$WEB_DIR" reset -q --hard origin/HEAD
else
	rm -rf "$WEB_DIR"
	git clone -q --depth 1 https://github.com/steveseguin/vdo.ninja "$WEB_DIR"
fi

# Credenciais (geradas uma vez e reaproveitadas)
if [[ -f "$CRED_FILE" ]]; then
	# shellcheck disable=SC1090
	source "$CRED_FILE"
else
	TURN_USER="livecall"
	TURN_PASS="$(openssl rand -hex 16)"
	cat >"$CRED_FILE" <<EOF
TURN_USER="$TURN_USER"
TURN_PASS="$TURN_PASS"
EOF
	chmod 600 "$CRED_FILE"
fi

log "Apontando a pagina para o servidor da emissora (sinalizacao + TURN)"
# Bloco de configuracao injetado logo antes do fechamento do <script> de
# configuracao do VDO.Ninja (o mesmo ponto onde ficam session.wss/customWSS).
python3 - "$WEB_DIR/index.html" "$WSS_HOST" "$TURN_HOST" "$TURN_USER" "$TURN_PASS" <<'PY'
import sys, re
path, wss, turn, user, pw = sys.argv[1:6]
html = open(path, encoding="utf-8").read()
marker = "// session.customWSS = true;"
if marker not in html:
    sys.exit("Nao encontrei o ponto de configuracao no index.html do VDO.Ninja")
block = f'''// session.customWSS = true;
			// ===== LIVE CALL: servidores da emissora (gerado por instalar-vps.sh) =====
			session.wss = "wss://{wss}:443";
			session.customWSS = true;
			session.configuration = {{ iceServers: session.stunServers.slice(), sdpSemantics: session.sdpSemantics }};
			session.configuration.iceServers.push({{
				username: "{user}",
				credential: "{pw}",
				urls: ["turn:{turn}:3478?transport=udp", "turn:{turn}:3478?transport=tcp", "turns:{turn}:5349?transport=tcp"]
			}});
			// ===== FIM LIVE CALL ====='''
html = re.sub(r"// session\.customWSS = true;", lambda m: block, html, count=1)
open(path, "w", encoding="utf-8").write(html)
PY
grep -q "LIVE CALL: servidores da emissora" "$WEB_DIR/index.html" || erro "Falha ao configurar o index.html"

log "Instalando a pagina simplificada do convidado (/entrar)"
install -d "$WEB_DIR/entrar"
install -m 0644 "$SCRIPT_DIR/convidado/index.html" "$WEB_DIR/entrar/index.html"
python3 - "$WEB_DIR/entrar/index.html" "$EMISSORA" <<'PY'
import sys, json
path, nome = sys.argv[1:3]
html = open(path, encoding="utf-8").read()
html = html.replace('emissora: "Live Call",', 'emissora: ' + json.dumps(nome, ensure_ascii=False) + ',', 1)
html = html.replace('vdoBase: "https://vdo.ninja/",', 'vdoBase: "",', 1)  # usa o VDO.Ninja desta VPS
open(path, "w", encoding="utf-8").write(html)
PY
for f in logo.png icone.png; do
	[[ -f "$SCRIPT_DIR/convidado/$f" ]] && install -m 0644 "$SCRIPT_DIR/convidado/$f" "$WEB_DIR/entrar/$f"
done

# -----------------------------------------------------------------------------
log "Instalando o servidor de sinalizacao"
if [[ -d "$SIG_DIR/.git" ]]; then
	git -C "$SIG_DIR" fetch -q --depth 1 origin && git -C "$SIG_DIR" reset -q --hard origin/HEAD
else
	rm -rf "$SIG_DIR"
	git clone -q --depth 1 https://github.com/steveseguin/websocket_server "$SIG_DIR"
fi
(cd "$SIG_DIR" && npm install --omit=dev --no-audit --no-fund --silent)

cat >/etc/systemd/system/livecall-signaling.service <<EOF
[Unit]
Description=Live Call - servidor de sinalizacao (VDO.Ninja websocket)
After=network-online.target
Wants=network-online.target

[Service]
WorkingDirectory=$SIG_DIR
Environment=CERT_PATH=$CERT_DIR/fullchain.pem
Environment=KEY_PATH=$CERT_DIR/privkey.pem
Environment=PORT=$SIG_PORT
ExecStart=/usr/bin/node vdoninja.js
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now livecall-signaling >/dev/null
systemctl restart livecall-signaling

# -----------------------------------------------------------------------------
log "Configurando o nginx (pagina + proxy da sinalizacao)"
cat >/etc/nginx/sites-available/livecall <<EOF
server {
	listen 80;
	server_name $CALL_HOST $WSS_HOST $TURN_HOST;
	location /.well-known/acme-challenge/ { root /var/www/html; }
	location / { return 301 https://\$host\$request_uri; }
}

server {
	listen 443 ssl;
	http2 on;
	server_name $CALL_HOST;
	ssl_certificate     $CERT_DIR/fullchain.pem;
	ssl_certificate_key $CERT_DIR/privkey.pem;
	root $WEB_DIR;
	index index.html;
	# Links do VDO.Ninja sem a extensao .html (ex.: /director)
	location / { try_files \$uri \$uri.html \$uri/ /index.html; }
	location ~ /\.git { deny all; }
	add_header Permissions-Policy "camera=(self), microphone=(self), display-capture=(self)" always;
}

server {
	listen 443 ssl;
	server_name $WSS_HOST;
	ssl_certificate     $CERT_DIR/fullchain.pem;
	ssl_certificate_key $CERT_DIR/privkey.pem;
	location / {
		proxy_pass https://127.0.0.1:$SIG_PORT;
		proxy_ssl_verify off;
		proxy_http_version 1.1;
		proxy_set_header Upgrade \$http_upgrade;
		proxy_set_header Connection "upgrade";
		proxy_set_header Host \$host;
		proxy_read_timeout 1h;
		proxy_send_timeout 1h;
	}
}
EOF
ln -sf /etc/nginx/sites-available/livecall /etc/nginx/sites-enabled/livecall
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl reload nginx

# -----------------------------------------------------------------------------
log "Configurando o TURN (coturn)"
install -d -o turnserver -g turnserver -m 0750 /etc/coturn/certs
install -o turnserver -g turnserver -m 0640 "$CERT_DIR/fullchain.pem" /etc/coturn/certs/fullchain.pem
install -o turnserver -g turnserver -m 0640 "$CERT_DIR/privkey.pem" /etc/coturn/certs/privkey.pem

cat >/etc/turnserver.conf <<EOF
# Live Call - coturn (gerado por instalar-vps.sh)
listening-port=3478
tls-listening-port=5349
listening-ip=$IP_VPS
external-ip=$IP_VPS
relay-ip=$IP_VPS
min-port=49152
max-port=65535
realm=$TURN_HOST
server-name=$TURN_HOST
fingerprint
lt-cred-mech
user=$TURN_USER:$TURN_PASS
cert=/etc/coturn/certs/fullchain.pem
pkey=/etc/coturn/certs/privkey.pem
no-cli
no-multicast-peers
no-tlsv1
no-tlsv1_1
# Impede o uso do TURN para alcancar a rede interna da VPS
denied-peer-ip=0.0.0.0-0.255.255.255
denied-peer-ip=10.0.0.0-10.255.255.255
denied-peer-ip=100.64.0.0-100.127.255.255
denied-peer-ip=127.0.0.0-127.255.255.255
denied-peer-ip=169.254.0.0-169.254.255.255
denied-peer-ip=172.16.0.0-172.31.255.255
denied-peer-ip=192.168.0.0-192.168.255.255
log-file=/var/log/turnserver.log
simple-log
EOF
sed -i 's/^#\?TURNSERVER_ENABLED=.*/TURNSERVER_ENABLED=1/' /etc/default/coturn 2>/dev/null || true
systemctl enable coturn >/dev/null
systemctl restart coturn

# Renovacao do certificado: recarrega nginx, sinalizacao e TURN automaticamente
cat >/etc/letsencrypt/renewal-hooks/deploy/livecall.sh <<EOF
#!/bin/sh
install -o turnserver -g turnserver -m 0640 $CERT_DIR/fullchain.pem /etc/coturn/certs/fullchain.pem
install -o turnserver -g turnserver -m 0640 $CERT_DIR/privkey.pem /etc/coturn/certs/privkey.pem
systemctl reload nginx
systemctl restart livecall-signaling coturn
EOF
chmod +x /etc/letsencrypt/renewal-hooks/deploy/livecall.sh

# -----------------------------------------------------------------------------
log "Conferindo os servicos"
sleep 2
falhou=0
for s in nginx livecall-signaling coturn; do
	if systemctl is-active --quiet "$s"; then echo "OK      $s"; else echo "FALHOU  $s"; falhou=1; fi
done
if curl -fsS -o /dev/null "https://$CALL_HOST/"; then echo "OK      https://$CALL_HOST"; else echo "FALHOU  https://$CALL_HOST"; falhou=1; fi
code="$(curl -s -o /dev/null -w '%{http_code}' "https://$WSS_HOST/" || true)"
if [[ "$code" =~ ^(200|400|404|426)$ ]]; then echo "OK      wss://$WSS_HOST (HTTP $code)"; else echo "FALHOU  wss://$WSS_HOST (HTTP $code)"; falhou=1; fi

cat <<EOF

=============================================================================
 Live Call - servidor instalado
=============================================================================
 Pagina do convidado : https://$CALL_HOST/entrar/
 VDO.Ninja completo  : https://$CALL_HOST
 Sinalizacao (OBS)   : wss://$WSS_HOST:443
 TURN                : turn:$TURN_HOST:3478  /  turns:$TURN_HOST:5349
 Usuario TURN        : $TURN_USER
 Senha TURN          : $TURN_PASS
 (credenciais salvas em $CRED_FILE)

 Teste rapido: abra https://$CALL_HOST/entrar/ no celular e siga os
 passos ate ver a camera (sem codigo de entrada ela fica em modo demonstracao).

 Logs: journalctl -u livecall-signaling -f   |   tail -f /var/log/turnserver.log
=============================================================================
EOF
exit $falhou
