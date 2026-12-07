# Changelog — DSM Conecta

Todas as entregas relevantes do projeto **DSM Conecta** (FATEC Zona Sul — Curso Superior de Tecnologia em Desenvolvimento de Software Multiplataforma), consolidadas das **Iterações 0 a 6**.

---

## [v1.0.0] — 2026-12-06

Entrega final consolidada do produto multiplataforma (Android, Web e Desktop), infraestrutura distribuída orientada a eventos, conformidade LGPD, relatórios de escala e publicação de dados abertos.

### Iteração 6 — Escala, Entrega, Dados Abertos e Ação Social
- **Ensaio de Carga Distribuído e Tuning (`#52` / PR `#72`):**
  - Validação sustentada por 180 s com **1.000 clientes MQTT simultâneos** e **50,00 msg/s** (QoS 1), `9.000/9.000` mensagens persistidas, **0% perda** e **0% duplicatas** (`RNF06`, `RNF07`).
  - Leituras HTTP concorrentes (`15.566` reqs, `0` erros): **`p95 = 23,31 ms`** (`RNF04 <= 500 ms`).
  - Latência ponta a ponta MQTT → WebSocket (`180/180` sondas): **`p95 = 156,49 ms`** (`RNF05 <= 3.000 ms`).
  - Tuning de `ulimits.nofile` (`8192/16384`), `worker_connections 4096` no Nginx, limites do Mosquitto e filas/pool do Ingestor mantendo a stack total em ~832 MiB ([`docs/reports/load_test_report.md`](docs/reports/load_test_report.md)).
- **Painel Público, Dados Abertos e Dicionário de Dados (`#56` / PR `#69`):**
  - Endpoints públicos anonimizados (`GET /api/v1/metrics/public`, `GET /api/v1/metrics/public/export?format=csv|json` e `WS /api/v1/ws/public-metrics`) com *k*-anonimato `>= 10` (`RN08`) e zero PII (`RNF16`).
  - Tela pública `/metricas` no cliente Flutter e publicação do [Dicionário de Dados Abertos](docs/open-data/data-dictionary.md) sob licença **CC BY 4.0** (`RNF03`).
- **Seed Institucional, Termo LGPD e Documentação Consolidada (`#59` / PR `#73`):**
  - Script SQL idempotente [`deployments/docker/seed-content.sql`](deployments/docker/seed-content.sql) (`make seed-content`) com conteúdo oficial do curso DSM FATEC Zona Sul (6 semestres / 40 disciplinas, 6 projetos, 6 depoimentos, 5 eventos, 8 FAQs e quiz vocacional balanceado `40/40/40/40`), com testes de idempotência.
  - Publicação formal do [Termo de Consentimento e Política de Privacidade LGPD](docs/privacy/termo-de-consentimento.md) (`RNF14`).
  - Consolidação do `README.md`, roteiro/material de demonstração (`docs/presentation/`) e Wiki completa das Iterações 0–6 com ADRs.
- **Publicação de Dados Abertos Auditados, Devolutiva, Fix Build Windows e Release `v1.0.0` (`#60`):**
  - Auditor/exportador automatizado [`scripts/export_open_data.py`](scripts/export_open_data.py) (`make export-open-data`) validando `RNF03`, `RN08 >= 10` e `RNF16` antes do versionamento.
  - Datasets abertos CSV e JSON auditados publicados em [`docs/open-data/datasets/`](docs/open-data/datasets/README.md) com checksums SHA-256 (`manifest.json`).
  - Publicação de [`docs/social-action/relatorio-devolutiva.md`](docs/social-action/relatorio-devolutiva.md).
  - Correção do build Windows Desktop (versionamento de `apps/client/windows/runner/runner.exe.manifest` e branding `"DSM Conecta"`) e adição de bootstrap idempotente do seed + smoke check pós-deploy (`/health`, `/api/v1/course`, `/api/v1/metrics/public` e Flutter Web) no `.github/workflows/deploy.yml`.

### Iteração 5 — Aplicações Multiplataforma (`apps/client`)
- **Design System Institucional (`#20` / PR `#63`):** tokens centralizados, temas claro/escuro e componentes `Ds*` ([`docs/design-system.md`](docs/design-system.md)).
- **Rede, Cache Offline e Navegação Responsiva (`#51` / PR `#64`):** cache Hive offline-first (`RF08`) e layout adaptativo Mobile/Web/Desktop.
- **Telas Públicas (`#53` / PR `#66`):** curso, matriz curricular, projetos, depoimentos, eventos, FAQs/dúvidas e compartilhamento (`RF01–RF08`).
- **Interações do Visitante e LGPD (`#54` / PR `#68`):** quiz vocacional (`RF09`, `RN06`), check-in por QR Code e geolocalização (`RF10–RF11`, `RN03–RN05`) e histórico/exclusão coordenada de sessão (`RF12`).
- **Dashboard Administrativo em Tempo Real (`#55` / PR `#65`):** login JWT, WebSocket em tempo real, alertas de anomalia e exportação CSV/JSON (`RF19–RF22`, `RF24`).
- **Gestão Editorial e Usuários (`#57` / PR `#67`):** CRUD completo com workflow `editor` → `coordenador` (`RF23`, `RN07`), triagem de dúvidas e administração de contas.
- **Empacotamento Multiplataforma, Deploy Web no Nginx e Acessibilidade (`#58` / PR `#70`):** workflow `build-client.yml` (Android APK, Web, Linux e Windows), deploy contínuo do Flutter Web no Nginx e auditoria WCAG 2.1 AA (`RNF19`) com **371 testes Flutter** passando.
- **Ambiente Dev e Paridade CI (`#61` / PR `#62`):** hot-reload do ingestor, `seed-dev.sql` e harness de golden tests.

### Iteração 4 — API Gateway e Análise em Tempo Real (`apps/gateway`)
- **Schema Relacional e Agregações Contínuas (`#34` / PR `#41`):** 12 tabelas relacionais (`init-relational.sql`) e continuous aggregates `telemetry_hourly`/`telemetry_daily` com retenção de 5 anos (`init-aggregates.sql`).
- **Fundação FastAPI, JWT, RBAC e OpenAPI 3 (`#35` / PR `#43`):** Argon2id, tokens JWT, RBAC (`editor`/`coordenador`) e Swagger UI (`/docs`).
- **Conteúdo Público, CRUD/RN07 e Interações/LGPD (`#36`, `#37` / PRs `#45`, `#47`, `#48`):** todos os endpoints `RF01–RF12` e `RF23`.
- **Motor de Análise em Tempo Real, WebSocket e Benchmark (`#38`, `#39` / PRs `#46`, `#49`):** consumidor MQTT, janelas `1m–60m`, z-score de anomalias, WebSockets e benchmark aprovado (`HTTP p95 = 341,88 ms`, `WS p95 = 241,84 ms` — [`docs/reports/latency_benchmark_report.md`](docs/reports/latency_benchmark_report.md)).
- **HTTPS/TLS na OCI e Gate de Cobertura (`#40` / PR `#50`):** DuckDNS + Let's Encrypt (`setup-tls-duckdns.sh`), `REQUIRE_HTTPS_ADMIN=true` (`RNF12`) e cobertura **98,26%** no Gateway.

### Iteração 3 — Ingestão Assíncrona e Séries Temporais (`apps/ingestor`, TimescaleDB)
- **Hypertable TimescaleDB (`#21` / PR `#30`):** `telemetry_events` com chunks de 7 dias, compressão após 14 dias, retenção de 90 dias (`RNF20`) e PK `(event_id, timestamp)`.
- **Ingestor Assíncrono e Concorrência (`#22`, `#23`, `#25`, `#31` / PRs `#32`, `#33`, `#44`, `#71`):** MQTT 5 Shared Subscriptions (`$share/ingestors/dsm/prod/#`), validação estrita UUID/UTC, logs JSON (`RF17`), cache LRU+TTL, fila de contrapressão, micro-batching e **92%** de cobertura + testes de integração reais no CI.
- **Benchmark de 1 Milhão de Registros (`#24` / PR `#42`):** redução de **39,1%** em disco e consultas analíticas até **4,8x mais rápidas** (`< 2s`, `RNF08` — [`docs/benchmarks/relatorio_benchmark_iteracao3.md`](docs/benchmarks/relatorio_benchmark_iteracao3.md)).

### Iteração 2 — Mensageria Segura e Captura de Borda
- Broker Eclipse Mosquitto 2 com autenticação, ACLs por tópico e WebSocket `/mqtt` via Nginx + deploy contínuo na OCI (`#3`, `#10` / PRs `#11–#13`).
- Consentimento LGPD granular (`ConsentDialog`), `session_id` UUID v4, rastreamento de telas, sensores do dispositivo, buffer offline Hive (`RNF11`), nó sensor simulado QoS 1/LWT (`apps/simulator`) e verificador de conformidade MQTT (`#4–#9`, `#18` / PRs `#14–#17`, `#19`, `#26`, `#29`).

---

## [v0.1.0] — 2026-08-30

### Iteração 1 — Fundação de Qualidade
- Pipeline CI/CD no GitHub Actions (`ci.yml`), governança de Pull Requests (`CONTRIBUTING.md`, `AGENTS.md`), fixação de versão do Flutter via FVM e primeira suíte TDD do validador de eventos em `packages/schemas` (`#1`, `#27` / PRs `#2`, `#28`).

### Iteração 0 — Iniciação e Arquitetura
- Documento de Visão e Requisitos, contratos preliminares de interface, estrutura de monorepo (`uv` workspaces, `apps/*`, `packages/*`), orquestração `docker-compose.yml` e `Makefile`.
