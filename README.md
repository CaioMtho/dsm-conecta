# DSM Conecta

Aplicativo multiplataforma para divulgação e captura de telemetria do curso de Desenvolvimento de Software Multiplataforma (DSM).

---

## 🛠️ Pré-requisitos

- [Docker](https://docs.docker.com/engine/install/) e Docker Compose
- [uv](https://docs.astral.sh/uv/) (gerenciador de dependências e ambientes Python)
- [FVM](https://fvm.app/) (Flutter Version Management)

Para instalar as dependências do workspace e do cliente:

```bash
make install
```

---

## 🚀 Ambiente de Desenvolvimento e Backend

O projeto disponibiliza diferentes modos de execução para paridade e produtividade no desenvolvimento local.

### 1. Configuração de Variáveis de Ambiente

Copie o arquivo de exemplo para inicializar as credenciais locais:

```bash
cp .env.example .env
```

As variáveis controlam:
- Banco de dados TimescaleDB (`POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`).
- Credenciais de autenticação no broker MQTT Mosquitto (`MQTT_*`).

O banco de dados é inicializado automaticamente em ordem alfabética pelos scripts em `deployments/docker/`:
- `01-init-timescaledb.sql` (`init-timescaledb.sql`): habilita a extensão TimescaleDB e cria a hypertable `telemetry_events` (chunks de 7 dias, compressão colunar após 14 dias e retenção de 90 dias).
- `02-init-aggregates.sql` (`init-aggregates.sql`): cria as agregações contínuas `telemetry_hourly` e `telemetry_daily` com políticas de refresh automático e retenção de 5 anos.
- `03-init-relational.sql` (`init-relational.sql`): habilita `pgcrypto` e cria as 12 tabelas relacionais (conteúdo, eventos, quiz vocacional, usuários administrativos, dúvidas e check-ins) com seus índices e constraints.

O PostgreSQL só executa scripts de inicialização quando o volume `db_data` está vazio. Como os três scripts são idempotentes, eles podem ser reaplicados em ordem em um banco já existente:

```bash
docker compose -f deployments/docker-compose.yml exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < deployments/docker/init-timescaledb.sql
docker compose -f deployments/docker-compose.yml exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < deployments/docker/init-aggregates.sql
docker compose -f deployments/docker-compose.yml exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < deployments/docker/init-relational.sql
```

### 2. Modos de Inicialização do Docker Compose

- **Modo Desenvolvimento com Hot-Reload (`make up-dev`)**:
  Aplica a sobreposição `deployments/docker-compose.dev.yml`, montando o código fonte (`apps/gateway`, `apps/ingestor`, `packages/schemas`) via volumes no container e habilitando o `--reload` no Uvicorn (Gateway) e o watcher de reload no Ingestor (`deployments/docker/reload-ingestor.py`). Alterações salvas no código são refletidas instantaneamente sem necessidade de rebuild.
  ```bash
  make up-dev
  ```

  Para popular o banco com massa mínima idempotente de desenvolvimento e revisão de UI (`deployments/docker/seed-dev.sql`):
  ```bash
  make seed-dev
  ```
  Usuários administrativos criados para ambiente local de desenvolvimento:
  - Coordenador: `coordenacao@fatec.sp.gov.br` / `Admin@DSM2026`
  - Editor: `editor.dev@fatec.sp.gov.br` / `Editor@DSM2026`

- **Modo Infraestrutura Isolada (`make up-infra`)**:
  Inicia unicamente os serviços base (`db`, `broker`, `nginx`) sem disparar o build das aplicações Python. Recomendado quando o desenvolvedor deseja executar o Gateway ou Ingestor nativamente no host com `uv run`.
  ```bash
  make up-infra
  ```

- **Modo Produção / Paridade OCI (`make up-all`)**:
  Inicia a stack completa utilizando as imagens e configurações imutáveis do `deployments/docker-compose.yml`, idêntico ao deploy realizado na Oracle Cloud Infrastructure (OCI).
  ```bash
  make up-all
  ```

Para desligar os containers:

```bash
docker compose -f deployments/docker-compose.yml down
```

---

## 📱 Execução do Aplicativo Flutter (`apps/client`)

> [!IMPORTANT]
> Todos os comandos Flutter devem ser executados através do `fvm` (ex.: `fvm flutter run`, `fvm flutter test`).

O cliente Flutter oferece configurações pré-definidas para alternar entre ambientes via `--dart-define-from-file`.

### 1. Apontamento Local (Docker / Emulador)

Para executar o app apontando para a infraestrutura local:

```bash
make run-client-dev
```

Para executar especificamente no Chrome com porta determinística (`--web-port=8080`, alinhada ao CORS dev do Gateway):

```bash
make run-client-web
```

Este comando utiliza o arquivo de configuração `apps/client/config/dev.json`. O app resolve o host de desenvolvimento automaticamente:
- **Emulador Android**: conecta em `10.0.2.2`.
- **Desktop (Linux/macOS/Windows) e Web**: conecta em `localhost`.
- **Credenciais**: `app_user` / `app_pass_dev`.

### 2. Apontamento Remoto (VM na OCI)

Para executar o app apontando para o servidor de produção/homologação na Oracle Cloud Infrastructure:

1. Abra `apps/client/config/remote.json`.
2. Substitua o valor de `MQTT_HOST` pelo endereço IP ou DNS da VM na OCI:
   ```json
   {
     "MQTT_HOST": "<IP_OU_HOST_DA_VM_OCI>",
     "MQTT_TCP_PORT": "1883",
     "MQTT_WS_PORT": "80",
     "MQTT_WS_PATH": "/mqtt",
     "MQTT_USERNAME": "app_user",
     "MQTT_PASSWORD": "app_pass_dev",
     "MQTT_CLIENT_PREFIX": "client_app_remote_"
   }
   ```
3. Execute:
   ```bash
   make run-client-remote
   ```

No Flutter Web, a conexão utiliza a rota WebSocket `/mqtt` na porta HTTP 80 por meio do proxy reverso Nginx, mantendo total paridade com as regras de exposição de produção.

---

## 🔒 Operação em Produção (OCI) com HTTPS/TLS (DuckDNS + Let's Encrypt)

Em desenvolvimento local, o Nginx sobe em modo HTTP (`TLS_ENABLED=false`) sem exigir certificado. Na VM da Oracle Cloud Infrastructure (OCI), o tráfego administrativo e WebSocket (`RNF12`) deve operar com TLS válido via DuckDNS + Let's Encrypt:

### 1. Liberar Porta `443` na Security List da OCI

1. Acesse o Console da OCI: **Networking > Virtual Cloud Networks > `<sua-vcn>` > Security Lists > Default Security List**.
2. Em **Ingress Rules**, adicione uma regra liberando tráfego TCP na porta `443` (origem `0.0.0.0/0`, protocolo `TCP`, Destination Port Range `443`).
3. Garanta também no firewall do SO da VM (ex.: `iptables` / `ufw`) que a porta `443/tcp` esteja aberta junto à porta `80/tcp`.

### 2. Configurar Variáveis no `.env` da VM

Em `~/dsm-conecta/deployments/.env`, configure inicialmente com `TLS_ENABLED=false` para permitir a validação ACME HTTP-01 na porta 80, e após a emissão do certificado ative o modo TLS:

```env
TLS_ENABLED=true
DUCKDNS_DOMAIN=<subdominio>.duckdns.org
REQUIRE_HTTPS_ADMIN=true
```

> **Importante:** Com `REQUIRE_HTTPS_ADMIN=true`, o gateway exige `ENVIRONMENT=production` (ou senha/JWT hardened) e aceita apenas requisições administrativas com `X-Forwarded-Proto: https`.

### 3. Emitir Certificado e Agendar Renovação (`setup-tls-duckdns.sh`)

Com os containers em execução na VM em modo HTTP (`TLS_ENABLED=false`), execute o script idempotente uma única vez:

```bash
cd ~/dsm-conecta/deployments
export DUCKDNS_SUBDOMAIN="<subdominio>"
export DUCKDNS_TOKEN="<seu-token-duckdns>"
export CERTBOT_EMAIL="<seu-email@fatec.sp.gov.br>"
sudo -E ./docker/setup-tls-duckdns.sh
```

O script atualiza o IP no DuckDNS, emite o certificado Let's Encrypt em `/etc/letsencrypt` via container efêmero `certbot/certbot` (sem daemon em RAM) e registra no `crontab` a atualização do DuckDNS a cada 15 minutos e a renovação diária às 03h com reload do `dsm_nginx`.

Após a emissão, ajuste `TLS_ENABLED=true`, `DUCKDNS_DOMAIN=<subdominio>.duckdns.org` e `REQUIRE_HTTPS_ADMIN=true` no `.env` e reinicie a stack:

```bash
docker compose up -d
```

---

## 🧪 Testes e Qualidade de Código

### Executar Testes Unitários e de Integração

```bash
make test
```

Para atualizar snapshots de golden tests em `apps/client` quando houver mudança intencional de interface:

```bash
cd apps/client && fvm flutter test --update-goldens
```

### Executar Linters e Análise Estática

```bash
make lint
```

---

## 🤝 Contribuição

Para padrões de commits, fluxo de Test-Driven Development (TDD), regras de revisão de Pull Requests e governança do repositório, consulte o guia completo em [CONTRIBUTING.md](CONTRIBUTING.md).

