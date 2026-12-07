# DSM Conecta

Plataforma multiplataforma (Android, Web e Desktop) orientada a eventos para divulgação institucional, captura de telemetria com conformidade LGPD, análise em tempo real e publicação de dados abertos do curso de **Desenvolvimento de Software Multiplataforma (DSM)** da **FATEC Zona Sul (Dom Paulo Evaristo Arns)**.

---

## 🏛️ Visão Arquitetural (4 Camadas)

O sistema é organizado em monorepo com arquitetura distribuída orientada a eventos (*event-driven*) dividida em **4 camadas**:

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│ 1. CAMADA DE BORDA (Clientes e Sensores)                                     │
│  • App Flutter Multiplataforma (Android, Web, Linux/Windows Desktop)         │
│    - Offline-first (Hive), Design System (Ds*), Acessibilidade WCAG 2.1 AA   │
│    - Consentimento LGPD granular (RN01/RNF14), UUID v4 anônimo (RN02/RNF15)  │
│  • Nó Sensor Simulado & Gerador de Carga (apps/simulator — Python/MQTT)      │
└───────────────────────────────┬──────────────────────────┬───────────────────┘
                                │ HTTPS/HTTP + WebSocket   │ MQTT TCP (1883) / WS (/mqtt)
┌───────────────────────────────▼──────────────────────────▼───────────────────┐
│ 2. CAMADA DE TRANSPORTE (Proxy Reverso e Mensageria)                         │
│  • Nginx (dsm_nginx): TLS Let's Encrypt/DuckDNS, SPA Flutter Web (/),        │
│    proxy REST (/api), WebSocket (/api/v1/ws/*) e MQTT-over-WS (/mqtt)        │
│  • Eclipse Mosquitto 2 (dsm_broker): autenticação individual por serviço,    │
│    ACLs estritas por tópico (dsm/prod/#), QoS 1 e Shared Subscriptions       │
└───────────────────────────────┬──────────────────────────┬───────────────────┘
                                │ REST/WS + MQTT Consumer  │ MQTT $share/ingestors
┌───────────────────────────────▼──────────────────────────▼───────────────────┐
│ 3. CAMADA DE PROCESSAMENTO (API Gateway e Ingestão Assíncrona)               │
│  • API Gateway FastAPI (apps/gateway): JWT + RBAC (editor/coordenador RN07), │
│    OpenAPI 3 (/docs), motor de análise em tempo real (janelas 1m–60m +       │
│    detecção de anomalias), WebSockets admin/público e exportação CSV/JSON    │
│  • Ingestor Assíncrono (apps/ingestor): validação Pydantic (packages/schemas)│
│    cache LRU+TTL de deduplicação, backpressure (asyncio.Queue) e micro-batch │
└───────────────────────────────┬──────────────────────────┬───────────────────┘
                                │ asyncpg                  │ asyncpg (COPY/batch)
┌───────────────────────────────▼──────────────────────────▼───────────────────┐
│ 4. CAMADA DE PERSISTÊNCIA (Séries Temporais e Relacional)                    │
│  • TimescaleDB / PostgreSQL 16 (dsm_db):                                     │
│    - Hypertable telemetry_events (chunks 7d, compressão 14d, retenção 90d)   │
│    - Continuous Aggregates telemetry_hourly e telemetry_daily (retenção 5a)  │
│    - 12 tabelas relacionais (conteúdo, eventos, quiz, check-ins, RBAC)       │
└──────────────────────────────────────────────────────────────────────────────┘
```

### Estrutura do Monorepo

- `apps/client/` — Aplicativo Flutter (Android, Web, Linux, Windows) gerenciado via FVM.
- `apps/gateway/` — API REST/WebSocket em FastAPI + motor de analytics em tempo real.
- `apps/ingestor/` — Serviço Python assíncrono de ingestão MQTT (`$share/ingestors/dsm/prod/#`).
- `apps/simulator/` — Nó sensor simulado (QoS 1 / LWT), verificador MQTT, benchmark de 1M de registros e ensaio de carga distribuído (1.000 clientes).
- `packages/schemas/` — Contratos compartilhados de eventos Pydantic (`TelemetryEvent`).
- `deployments/` — Docker Compose (produção e dev), scripts SQL idempotentes (`init-*.sql`, `seed-content.sql`, `seed-dev.sql`), Nginx e TLS DuckDNS/Let's Encrypt.
- `docs/` — Documentação técnica, Design System, Termo LGPD, Dicionário de Dados Abertos, Relatórios de Benchmark/Carga e Apresentação Pública.
- `tests/` — Testes de contrato, infraestrutura, segurança do broker, schema TimescaleDB e idempotência de seeds.

---

## 📚 Documentação, Contratos e Relatórios

| Documento | Caminho / Link | Descrição |
| :--- | :--- | :--- |
| **Documentação OpenAPI 3 (Swagger UI)** | [`/docs`](http://localhost/docs) (local) / `https://<dominio>/docs` (OCI) | Contratos interativos de todos os endpoints REST públicos, de interação e administrativos (`/openapi.json`). |
| **Termo de Consentimento e Privacidade LGPD** | [docs/privacy/termo-de-consentimento.md](docs/privacy/termo-de-consentimento.md) | Política LGPD (Lei nº 13.709/2018), alinhada ao `ConsentDialog` e `SettingsScreen` (`RN01`, `RN02`, `RF12`, `RNF14–RNF16`, `RNF20`). |
| **Dicionário de Dados Abertos** | [docs/open-data/data-dictionary.md](docs/open-data/data-dictionary.md) | Esquema CSV/JSON (CC BY 4.0), regra de anonimização `RN08` (*k*-anonimato >= 10) e endpoints públicos (`RF25`, `RNF03`, `RNF16`). |
| **Conjunto de Dados Abertos Auditados** | [docs/open-data/datasets/README.md](docs/open-data/datasets/README.md) | Datasets CSV/JSON exportados de `/api/v1/metrics/public/export` com auditoria `RN08`/`RNF16` e checksums SHA-256 (`make export-open-data`). |
| **Relatório de Devolutiva (Ação Social)** | [docs/social-action/relatorio-devolutiva.md](docs/social-action/relatorio-devolutiva.md) | Indicadores agregados de alcance, conformidade ética LGPD e estrutura de devolutiva às escolas parceiras. |
| **Changelog Consolidado (v0.1.0 → v1.0.0)** | [CHANGELOG.md](CHANGELOG.md) | Histórico consolidado de entregas das Iterações 0 a 6. |
| **Design System Institucional** | [docs/design-system.md](docs/design-system.md) | Tokens, temas claro/escuro, componentes `Ds*` e diretrizes de acessibilidade WCAG 2.1 AA (`RNF19`). |
| **Benchmark de 1 Milhão de Registros (Iteração 3)** | [docs/benchmarks/relatorio_benchmark_iteracao3.md](docs/benchmarks/relatorio_benchmark_iteracao3.md) | Comparativo TimescaleDB Hypertable vs. tabela plana (`-39,1%` de disco; consultas `< 2s` — `RNF08`). |
| **Benchmark de Latência HTTP/WebSocket (Iteração 4)** | [docs/reports/latency_benchmark_report.md](docs/reports/latency_benchmark_report.md) | Medição ponta a ponta MQTT → WebSocket (`p95 = 241,84 ms`) e leituras HTTP concorrentes (`p95 = 341,88 ms`). |
| **Relatório de Carga e Escala — 1.000 Clientes (Iteração 6)** | [docs/reports/load_test_report.md](docs/reports/load_test_report.md) | Ensaio distribuído com `1.000` clientes MQTT, `50 msg/s` QoS 1 por `180 s`, `0%` de perda/duplicatas, HTTP `p95 = 23,31 ms`, WS `p95 = 156,49 ms` (`RNF04–RNF07`). |
| **Roteiro de Demonstração ao Vivo** | [docs/presentation/roteiro-demonstracao.md](docs/presentation/roteiro-demonstracao.md) | Passo a passo reproduzível da demonstração multiplataforma, LGPD, tempo real, RN07 e dados abertos. |
| **Material da Apresentação Pública** | [docs/presentation/apresentacao-final.md](docs/presentation/apresentacao-final.md) | Roteiro de slides consolidado do projeto para apresentação final. |
| **Wiki do Projeto** | [Wiki GitHub](https://github.com/CaioMtho/dsm-conecta/wiki) | Catálogo de requisitos e relatórios das Iterações 0 a 6. |

---

## 🛠️ Pré-requisitos

- [Docker](https://docs.docker.com/engine/install/) e Docker Compose v2
- [uv](https://docs.astral.sh/uv/) (Python 3.12+ e workspaces)
- [FVM](https://fvm.app/) (Flutter Version Management — versão fixada em `apps/client/.fvmrc`)

Instale todas as dependências do workspace Python e do cliente Flutter com:

```bash
make install
```

---

## 🚀 Roteiro Completo de Execução Local (do Zero)

### 1. Configurar Variáveis de Ambiente

```bash
cp .env.example .env
```

O banco TimescaleDB inicializa automaticamente na primeira subida (volume `db_data` vazio) executando em ordem os scripts idempotentes em `deployments/docker/`:
- `01-init-timescaledb.sql` (`init-timescaledb.sql`): hypertable `telemetry_events` (chunks de 7 dias, compressão após 14 dias, retenção de 90 dias).
- `02-init-aggregates.sql` (`init-aggregates.sql`): agregações contínuas `telemetry_hourly` e `telemetry_daily` (retenção de 5 anos).
- `03-init-relational.sql` (`init-relational.sql`): extensão `pgcrypto`, 12 tabelas relacionais, índices e constraints.

### 2. Subir a Stack em Modo Desenvolvimento (`make up-dev`)

```bash
make up-dev
```

O modo dev aplica `deployments/docker-compose.dev.yml` com hot-reload automático no Gateway (`uvicorn --reload`) e no Ingestor (`deployments/docker/reload-ingestor.py`).

Outros modos disponíveis:
- `make up-infra` — sobe apenas `db`, `broker` e `nginx` (para rodar Gateway/Ingestor no host via `uv run`).
- `make up-all` — sobe a stack completa com imagens imutáveis (paridade OCI).
- `docker compose -f deployments/docker-compose.yml down` — encerra os containers.

### 3. Popular o Banco com Conteúdo Institucional (`make seed-content`)

Para popular de forma idempotente os dados institucionais oficiais publicados do curso DSM FATEC Zona Sul (informações do curso, matriz curricular dos 6 semestres, projetos, depoimentos, agenda de eventos, FAQs e questionário vocacional balanceado):

```bash
make seed-content
```

> **Dica para desenvolvimento / revisão de workflow editorial (`RN07`):** caso queira também massa extra com itens em `rascunho`, `pendente_aprovacao`, mensagens de contato e eventos de telemetria de exemplo, execute `make seed-dev`.

Credenciais administrativas iniciais no ambiente local:
- **Coordenador:** `coordenacao@fatec.sp.gov.br` / `Admin@DSM2026`
- **Editor (após `make seed-dev`):** `editor.dev@fatec.sp.gov.br` / `Editor@DSM2026`

Verificação rápida da API e documentação OpenAPI local:
- Saúde: `curl -fsS http://localhost/health`
- Conteúdo do curso: `curl -fsS http://localhost/api/v1/course`
- Swagger UI: `http://localhost/docs`

### 4. Executar o Aplicativo Flutter (`apps/client`)

> [!IMPORTANT]
> Todos os comandos Flutter devem ser executados via `fvm` (`fvm flutter ...`) ou pelos alvos do `Makefile`.

- **Execução local padrão (dispositivo/emulador ou desktop):**
  ```bash
  make run-client-dev
  ```
- **Execução no Chrome com porta determinística (`8080`, alinhada ao CORS dev):**
  ```bash
  make run-client-web
  ```
- **Execução apontando para a VM na OCI (`apps/client/config/remote.json`):**
  ```bash
  make run-client-remote
  ```

Em modo dev (`apps/client/config/dev.json`), o host é resolvido automaticamente (`10.0.2.2` no emulador Android e `localhost` no Web/Desktop).

### 5. Executar o Nó Sensor Simulado e Verificar MQTT

```bash
make run-simulator
```

Para validar o fluxo completo de publicação, ACLs e ingestão MQTT:

```bash
make verify-mqtt
```

---

## 📦 Geração e Instalação dos Artefatos Multiplataforma (Android, Web e Desktop)

O repositório disponibiliza builds locais via `Makefile` e empacotamento automatizado na pipeline [`.github/workflows/build-client.yml`](.github/workflows/build-client.yml) (executada em push na `main`, tags `v*` ou sob demanda via *workflow_dispatch*).

### 1. Android (APK Release)

- **Gerar localmente:**
  ```bash
  make build-client-apk
  ```
  Saída: `apps/client/build/app/outputs/flutter-apk/app-release.apk`.
- **Instalar em dispositivo/emulador Android:**
  ```bash
  adb install -r apps/client/build/app/outputs/flutter-apk/app-release.apk
  ```
- **CI Artifact:** `dsm-conecta-android-apk` no GitHub Actions.

### 2. Web (Bundle SPA servido pelo Nginx)

- **Gerar localmente e copiar para `deployments/docker/web/`:**
  ```bash
  make build-client-web
  ```
  Com os containers ativos (`make up-dev` ou `make up-all`), o aplicativo Web fica disponível diretamente em `http://localhost/` (ou `https://<subdominio>.duckdns.org/` em produção), servindo o SPA com fallback `index.html` sem conflitar com `/api`, `/docs`, `/health` e `/mqtt`.
- **CI Artifact:** `dsm-conecta-web` no GitHub Actions (e deploy automático na OCI via `.github/workflows/deploy.yml`).

### 3. Desktop (Linux e Windows)

- **Linux — gerar localmente:**
  Requer bibliotecas GTK3 (`clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libsecret-1-dev libjsoncpp-dev`).
  ```bash
  make build-client-linux
  ```
  Saída: `apps/client/build/linux/x64/release/bundle/`. Para executar:
  ```bash
  ./apps/client/build/linux/x64/release/bundle/client
  ```
  **CI Artifact:** `dsm-conecta-linux` (`dsm-conecta-linux.tar.gz` — extrair com `tar -xzf dsm-conecta-linux.tar.gz` e executar `./client`).
- **Windows:**
  Gerado pelo job `build-windows` em `.github/workflows/build-client.yml` (ou localmente no Windows com `fvm flutter build windows --release --dart-define-from-file=config/dev.json`).
  **CI Artifact:** `dsm-conecta-windows` (extrair a pasta `Release/` e executar `client.exe`).

> **Apontamento de produção:** No CI (`build-client.yml` e `deploy.yml`), quando o secret `DUCKDNS_DOMAIN` está configurado, os artefatos são compilados automaticamente com `API_BASE_URL=https://${DUCKDNS_DOMAIN}`, `MQTT_HOST=${DUCKDNS_DOMAIN}`, `MQTT_WS_PORT=443` e `MQTT_WS_SCHEME=wss`.

---

## 🔒 Operação em Produção (OCI) com HTTPS/TLS e Deploy Web

Em produção na Oracle Cloud Infrastructure (OCI), o workflow [`.github/workflows/deploy.yml`](.github/workflows/deploy.yml) publica as imagens `gateway` e `ingestor` no GHCR, compila o Flutter Web, transfere o bundle para `~/dsm-conecta/deployments/docker/web` na VM, reaplica os scripts SQL idempotentes (`init-timescaledb.sql`, `init-aggregates.sql`, `init-relational.sql`) e sobe a stack.

### 1. Liberar Portas na OCI (Security List e Firewall da VM)

Libere o tráfego TCP de entrada nas portas `80` (ACME HTTP-01 + redirecionamento), `443` (HTTPS, Flutter Web, REST e WebSockets) e `1883` (MQTT TCP) na Security List da VCN e no firewall do sistema operacional.

### 2. Emitir Certificado Let's Encrypt com DuckDNS (`setup-tls-duckdns.sh`)

Com a stack em execução inicialmente com `TLS_ENABLED=false` em `~/dsm-conecta/deployments/.env`:

```bash
cd ~/dsm-conecta/deployments
export DUCKDNS_SUBDOMAIN="<subdominio>"
export DUCKDNS_TOKEN="<seu-token-duckdns>"
export CERTBOT_EMAIL="<seu-email@fatec.sp.gov.br>"
sudo -E ./docker/setup-tls-duckdns.sh
```

O script atualiza o DNS no DuckDNS, emite o certificado via container efêmero `certbot/certbot` em `/etc/letsencrypt` e agenda via `crontab` a renovação diária às 03h com reload do `dsm_nginx`.

### 3. Ativar TLS e Aplicar Seed Institucional em Produção

Atualize `~/dsm-conecta/deployments/.env`:

```env
TLS_ENABLED=true
DUCKDNS_DOMAIN=<subdominio>.duckdns.org
REQUIRE_HTTPS_ADMIN=true
ENVIRONMENT=production
```

Reinicie a stack e aplique o seed institucional idempotente na VM OCI (o arquivo `docker/seed-content.sql` é copiado automaticamente pelo workflow `deploy.yml`):

```bash
cd ~/dsm-conecta/deployments
docker compose up -d
docker compose exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < docker/seed-content.sql
```

---

## 🧪 Testes, Benchmarks e Qualidade de Código

- **Suíte unitária + cobertura (>= 70% Ingestor e Gateway) + testes Flutter:**
  ```bash
  make test
  ```
- **Testes de integração (TimescaleDB, Mosquitto ACLs, seeds idempotentes e MQTT):**
  ```bash
  make test-integration
  ```
- **Linters e análise estática (`ruff` + `fvm flutter analyze`):**
  ```bash
  make lint
  ```
- **Benchmarks, carga e exportação de dados abertos:**
  - Carga sintética de 1M de registros (TimescaleDB vs. tabela plana): `make benchmark-load`
  - Latência ponta a ponta MQTT → WebSocket + HTTP concorrente: `make benchmark-latency`
  - Ensaio de carga distribuído (1.000 clientes MQTT, 50 msg/s QoS 1): `make load-test-scale`
  - Exportação e auditoria automática de dados abertos (`RNF03`, `RN08 >= 10`, `RNF16`): `make export-open-data`

---

## 🤝 Contribuição

Para padrões de Conventional Commits, fluxo TDD (Red-Green-Refactor), revisão de Pull Requests e diretrizes do Design System, consulte [CONTRIBUTING.md](CONTRIBUTING.md) e [AGENTS.md](AGENTS.md).
