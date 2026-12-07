---
marp: true
theme: default
paginate: true
title: DSM Conecta — Apresentação Pública Final
description: Plataforma Multiplataforma de Divulgação, Telemetria em Tempo Real e Dados Abertos do Curso DSM — FATEC Zona Sul
---

# DSM Conecta
## Plataforma Multiplataforma de Divulgação, Telemetria em Tempo Real e Dados Abertos

**Curso Superior de Tecnologia em Desenvolvimento de Software Multiplataforma (DSM)**  
**FATEC Zona Sul — Dom Paulo Evaristo Arns (Centro Paula Souza)**  
Laboratório de Desenvolvimento Multiplataforma — Iteração 6 (Entrega Final)

---

## 1. Problema e Propósito Social

- **Desafio:** Ampliar o alcance da divulgação do curso público e gratuito de **DSM na FATEC Zona Sul** junto a estudantes do Ensino Médio e à comunidade local, hoje baseada em materiais estáticos sem visibilidade de engajamento.
- **Oportunidade:** Unir uma experiência interativa de descoberta do curso (matriz, projetos, quiz vocacional e eventos) a uma infraestrutura de telemetria ética e transparente.
- **Impacto Social:**
  - Democratização da informação sobre ensino superior público de qualidade na Zona Sul de São Paulo.
  - **Devolutiva objetiva às escolas parceiras** e publicação de **dados abertos anonimizados (CC BY 4.0)**.

---

## 2. Solução: O Ecossistema DSM Conecta

Um único produto integrando **3 públicos**:

1. **Visitante (App Android, Web e Desktop):**
   - Catálogo institucional (curso, 6 semestres da matriz, projetos, depoimentos, agenda e FAQs) com **operação offline (`RF08`)**.
   - **Questionário de afinidade vocacional** orientativo (`RF09`, `RN06`), **check-in por QR Code e geolocalização (`RF10–RF11`)** e envio de dúvidas (`RF06`).
2. **Coordenação e Editores (Painel Administrativo):**
   - **Dashboard analítico em tempo real (< 3s)** com alertas de anomalia (`RF19–RF22`) e exportação CSV/JSON (`RF24`).
   - **Gestão de conteúdo com workflow editorial `editor` → `coordenador` (`RF23`, `RN07`)**, dúvidas e usuários.
3. **Comunidade e Pesquisadores (Painel Público e Dados Abertos):**
   - Indicadores agregados ao vivo em `/metricas` (`RF25`) e exportação aberta com *k*-anonimato >= 10 (`RN08`, `RNF03`, `RNF16`).

---

## 3. Arquitetura Distribuída em 4 Camadas

```text
[1. Borda]          Flutter (Android / Web / Desktop) + Nó Sensor Simulado (Python)
                                 │  HTTPS/WSS + MQTT QoS 1
[2. Transporte]     Nginx (TLS Let's Encrypt, SPA Web, Proxy) + Eclipse Mosquitto 2 (ACLs)
                                 │  REST/WS + Shared Subscriptions ($share/ingestors)
[3. Processamento]  API Gateway FastAPI (JWT/RBAC, Analytics Tempo Real) + Ingestor Async
                                 │  asyncpg + micro-batch + ON CONFLICT
[4. Persistência]   TimescaleDB / PostgreSQL 16 (Hypertable + Continuous Aggregates + Relacional)
```

- **Orquestração reproduzível:** Docker Compose (dev com hot-reload e produção imutável na **Oracle Cloud Infrastructure — OCI**).
- **Orçamento enxuto de recursos:** toda a stack opera dentro de **~832 MiB** de limite de memória somado.

---

## 4. Privacidade by-Design e Conformidade LGPD

Conformidade integral com a **Lei nº 13.709/2018** (`docs/privacy/termo-de-consentimento.md`):

- **Consentimento explícito, granular e revogável (`RN01`, `RNF14`):** `ConsentDialog` com controle independente para *Telemetria de Navegação* e *Sensores do Dispositivo*; recusar não limita nenhum conteúdo público.
- **Anonimato de sessão (`RN02`, `RNF15`):** identificação exclusiva por `session_id` **UUID v4 aleatório e descartável**, sem vínculo a dados pessoais ou de hardware.
- **Direitos do titular (`RF12`):** consulta ao histórico da sessão e **exclusão coordenada imediata** no servidor + buffer offline local (com transparência quando offline).
- **Retenção automatizada (`RNF20`):** `90 dias` para dados brutos (compressão colunar após 14 dias) e `5 anos` para agregados contínuos.
- **Dados abertos seguros (`RN08`, `RNF16`):** supressão obrigatória de grupos com menos de **10 registros** e exclusão estrita de `session_id`/`event_id`.

---

## 5. Engenharia de Dados: Benchmark de 1 Milhão de Registros

Validação do modelo TimescaleDB vs. tabela relacional plana (`docs/benchmarks/relatorio_benchmark_iteracao3.md`):

| Indicador (1.000.000 eventos / 30 dias) | TimescaleDB Hypertable | PostgreSQL Plano | Ganho |
| :--- | ---: | ---: | ---: |
| `Q1` Janela temporal 7d (`p95`) | **619,26 ms** | 2.961,58 ms | **4,8x mais rápido** |
| `Q2` Ranking de telas 25d (`p95`) | **1.220,47 ms** | 1.739,11 ms | **1,4x mais rápido** |
| `Q3` Sessões únicas 7d (`p95`) | **882,36 ms** | 3.547,63 ms | **4,0x mais rápido** |
| Armazenamento em disco (compressão 14d) | **195,06 MB** | 320,32 MB | **-39,1% disco** |

- **Status `RNF08` (< 2,0 s):** **APROVADO** em todas as consultas analíticas.

---

## 6. Ensaio de Carga Distribuído: 1.000 Clientes e 50 msg/s

Resultado oficial do ensaio sustentado por **180 segundos** (`docs/reports/load_test_report.md`):

| Requisito | Critério Alvo | Resultado Medido | Status |
| :--- | :--- | :--- | :---: |
| **RNF04** (HTTP concorrente) | `p95 <= 500 ms` e `0` erros | **`p95 = 23,31 ms`** (`0 / 15.566` erros) | **APROVADO** |
| **RNF05** (MQTT → WebSocket) | `p95 <= 3.000 ms` | **`p95 = 156,49 ms`** (`180 / 180` sondas) | **APROVADO** |
| **RNF06** (Escala e vazão) | `1.000` clientes e `>= 50 msg/s` | **`1.000` clientes**, **`50,00 msg/s`** | **APROVADO** |
| **RNF07** (Confiabilidade) | `0%` perda e `0%` duplicatas | **`9.000 / 9.000`**, **0% perda**, **0% duplicatas** | **APROVADO** |

- **Tuning documentado:** `ulimits.nofile` (`8192/16384`), `worker_connections 4096` no Nginx, limites explícitos no Mosquitto (`max_connections 2048`), cache LRU+TTL (`20.000`), fila de backpressure (`5.000`) e micro-batching (`100` eventos / `100 ms`) no Ingestor.

---

## 7. Cliente Multiplataforma, Design System e Acessibilidade

- **Base única Flutter (FVM):**
  - Empacotamento automatizado via GitHub Actions (`.github/workflows/build-client.yml`) para **Android APK**, **Web (servido pelo Nginx)**, **Linux Desktop** e **Windows Desktop**.
- **Design System Institucional (`docs/design-system.md`):**
  - Consumo centralizado de tokens (`AppSpacing`, `AppRadius`, `AppElevation`, `ThemeData`) e componentes `Ds*` (`DsButton`, `DsCard`, `DsTextField`, `DsBadge`, `DsChip`, `DsAppBar`), sem cores ou tipografia hardcoded.
- **Acessibilidade WCAG 2.1 AA (`RNF19`):**
  - Modos claro e escuro, navegação por teclado, estados de hover/foco, `Semantics`, alvos de toque `>= 48x48 dp` e suporte a `TextScaler` sem overflow.

---

## 8. Qualidade, Automação e Governança (CI/CD + TDD)

- **Fluxo TDD (Red-Green-Refactor):**
  - Cobertura automatizada exigida no CI (`>= 70%`) para **Ingestor** e **Gateway** + suíte de testes unitários, widget, acessibilidade e golden tests no **Flutter**.
- **Pipeline de Integração Real (`.github/workflows/ci.yml`):**
  - Sobe `TimescaleDB`, `Mosquitto`, `Gateway` e `Nginx` no GitHub Actions com guarda anti-skip (`CI_REQUIRE_INTEGRATION=1`), validando ACLs MQTT, schema, agregações contínuas e idempotência de seeds (`make seed-content` / `make seed-dev`).
- **Deploy Contínuo na OCI (`.github/workflows/deploy.yml`):**
  - Publicação no GHCR + build Flutter Web + scripts SQL idempotentes + HTTPS/TLS automático com DuckDNS + Let's Encrypt.

---

## 9. Demonstração ao Vivo (5 Etapas)

Seguindo [`docs/presentation/roteiro-demonstracao.md`](roteiro-demonstracao.md):

1. **Multiplataforma & Offline:** Android, Web e Desktop navegando pelo catálogo oficial do curso DSM (inclusive sem rede — `RF08`).
2. **Privacidade LGPD & Interação:** `ConsentDialog`, Quiz Vocacional (`RF09`), Check-in QR/GPS (`RF10–RF11`) e Histórico + Exclusão de Sessão (`RF12`).
3. **Tempo Real & IoT:** App + Nó Sensor Simulado (`make run-simulator`) atualizando o Dashboard Administrativo em `< 3s` com alerta de anomalia (`RF19–RF22`).
4. **Governança Editorial (`RN07`):** Fluxo `editor` (`pendente_aprovacao`) → `coordenador` (`publicado`).
5. **Transparência & Dados Abertos:** Painel Público `/metricas` (`RN08` >= 10), exportação CSV/JSON + Dicionário de Dados (`CC BY 4.0`).

---

## 10. Ação Social, Dados Abertos e Próximo Marco (`v1.0.0`)

- **Catálogo Institucional Pronto:** `make seed-content` popula todas as informações oficiais do curso DSM FATEC Zona Sul (40 disciplinas dos 6 semestres, projetos, depoimentos, eventos, FAQs e quiz balanceado).
- **Documentação Consolidada:** README, OpenAPI `/docs`, Termo LGPD, Dicionário de Dados, Relatórios de Benchmark/Carga e Wiki das Iterações 0–6.
- **Encerramento do Ciclo (Issue `#60`):**
  - Realização da ação presencial de divulgação com uso efetivo do DSM Conecta.
  - Publicação dos datasets CSV/JSON da ação em `docs/open-data/datasets/`.
  - Entrega do Relatório de Devolutiva aos parceiros e publicação da **Release `v1.0.0`** com artefatos Android, Web e Desktop.

---

## Obrigado!

**Repositório:** `https://github.com/CaioMtho/dsm-conecta`  
**Documentação da API:** `/docs` (OpenAPI 3)  
**Dicionário de Dados:** `docs/open-data/data-dictionary.md`  
**Termo LGPD:** `docs/privacy/termo-de-consentimento.md`

*Espaço aberto para perguntas e testes com o aplicativo!*
