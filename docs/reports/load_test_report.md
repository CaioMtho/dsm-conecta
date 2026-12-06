# Relatório de Teste de Carga e Escala — Issue #52

- **Run ID:** `632d2ab7e97d`
- **Gerado em:** `2026-12-06T23:39:09.237343+00:00`
- **Resultado Geral:** **APROVADO**
- **Parâmetros:** `1000` clientes MQTT simultâneos, `50.0` msg/s, `180` s, QoS `1`
- **Broker MQTT:** `localhost:1883` (`dsm/prod/app/loadtest/interacao`)
- **API HTTP / WebSocket:** `http://localhost` / `ws://localhost/api/v1/ws/metrics?window=5m`

## Ambiente e Topologia

| Atributo | Valor |
| :--- | :--- |
| Sistema Operacional | `Linux 7.3.6-arch1-2 (x86_64)` |
| Python | `3.12.16` |
| CPUs | `12` |
| Memória Total do Host | `11676.3 MiB` |
| Hostname | `arcaio` |
| Topologia | Docker Compose (Nginx + Gateway FastAPI + Ingestor + Mosquitto + TimescaleDB) |

## Resumo de Conformidade com SLAs

| Requisito | Critério Alvo | Medido | Status |
| :--- | :--- | :--- | :--- |
| **RNF04** (HTTP concorrente) | p95 <= 500 ms e 0 erros | p95 = 23.31 ms, erros = 0/15566 | **APROVADO** |
| **RNF05** (MQTT -> WebSocket E2E) | p95 <= 3000 ms (sondas recebidas > 0) | p95 = 156.49 ms (180/180 sondas) | **APROVADO** |
| **RNF06** (Escala e Throughput) | 1000 clientes e >= 50.0 msg/s | 1000 clientes, 50.00 msg/s | **APROVADO** |
| **RNF07** (Confiabilidade e Deduplicação) | 0% perda e 0 duplicatas | perda = 0 (0.0000%), duplicatas = 0 (0.0000%) | **APROVADO** |

## 1. Clientes MQTT, Throughput e Auditoria de Entrega

- **Clientes conectados simultaneamente (pico):** 1000 / 1000 (erros de conexão: 0)
- **Tempo de ramp-up:** 2.15 s
- **Duração sustentada efetiva:** 179.99 s
- **Taxa sustentada média:** 50.00 msg/s (meta: 50.00 msg/s)
- **Mensagens publicadas (PUBACK):** 9000 (erros de publicação: 0)
- **Persistidas no TimescaleDB:** 9000 total / 9000 distintas
- **Tempo de drenagem pós-carga:** 0.02 s
- **Mensagens perdidas:** 0 (0.0000%)
- **Duplicatas persistidas:** 0 (0.0000%)

## 2. Leituras HTTP Concorrentes (RNF04)

- **Total de requisições:** 15566 (concorrência: 10)
- **Erros (status != 200):** 0

| Escopo | Req | Erros | min (ms) | p50 (ms) | p95 (ms) | p99 (ms) | max (ms) |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **Total consolidado** | 15566 | 0 | 3.05 | 13.29 | 23.31 | 31.15 | 65.17 |
| `/api/v1/course` | 5190 | 0 | 3.05 | 12.08 | 21.49 | 29.59 | 64.12 |
| `/api/v1/projects` | 5188 | 0 | 3.76 | 14.43 | 23.98 | 30.93 | 61.37 |
| `/api/v1/metrics/public` | 5188 | 0 | 3.62 | 13.48 | 23.77 | 32.76 | 65.17 |

## 3. Latência Ponta a Ponta MQTT -> WebSocket (RNF05)

- **Sondas enviadas:** 180
- **Sondas recebidas via WebSocket:** 180

| Métrica | Valor (ms) |
| :--- | ---: |
| min | 6.23 |
| p50 | 78.96 |
| p95 | 156.49 |
| p99 | 162.92 |
| max | 169.02 |
| média | 86.47 |

## 4. Consumo de Recursos por Container

| Container | Amostras | CPU Média (%) | CPU Pico (%) | Memória Média (MiB) | Memória Pico (MiB) |
| :--- | ---: | ---: | ---: | ---: | ---: |
| `dsm_broker` | 26 | 2.29 | 7.35 | 13.48 | 14.97 |
| `dsm_db` | 26 | 11.05 | 17.03 | 59.24 | 61.94 |
| `dsm_gateway` | 26 | 39.22 | 58.91 | 93.28 | 96.08 |
| `dsm_ingestor` | 26 | 9.16 | 10.00 | 46.03 | 47.15 |
| `dsm_nginx` | 26 | 5.72 | 11.46 | 47.14 | 50.51 |

## 5. Evidências Visuais

![Latência HTTP e MQTT -> WebSocket](load_test_latency.png)

![Taxa de Publicação vs. Ingestão](load_test_throughput.png)

![Consumo de CPU e Memória por Container](load_test_resources.png)

## 6. Gargalos Identificados e Ajustes Aplicados

### Gargalos Identificados na Fase de Baseline (Stack Sem Ajustes)

Foram conduzidas sondas diagnósticas contra a stack original (`deployments/docker-compose.yml`, `deployments/docker/mosquitto.conf` e templates Nginx) antes de qualquer ajuste:

1. **Teto crítico de descritores de arquivo no Mosquitto (`Max open files = 1024`)**:
   - Na sonda de baseline com 1.000 clientes por 15 s (Run `c6019f0dc03f`), a stack atingiu 1.000 conexões e 750/750 eventos persistidos (HTTP p95 = `20,53 ms`, WS E2E p95 = `32,51 ms`), porém operando a **98,5% do limite de file descriptors** (`~1.009 / 1.024` FDs).
   - Ao elevar a sonda diagnóstica para 1.030 clientes simultâneos, o `dsm_broker` atingiu imediatamente o limite do kernel em **1.013 clientes conectados** (`17` falhas de conexão), emitindo repetidamente nos logs: `Unable to accept new connection, system socket count has been exceeded. Try increasing "ulimit -n" or equivalent.` — impactando inclusive as sondas periódicas de healthcheck (`nc -z` a cada 5 s).
2. **Saturação de conexões no Nginx (`worker_connections 1024` e `nofile = 1024`)**:
   - Cada cliente MQTT TCP proxiado pelo bloco `stream` do Nginx consome **2 conexões/sockets** (cliente → Nginx e Nginx → `broker:1883`), totalizando `>= 2.000` sockets para 1.000 clientes simultâneos, além das leituras HTTP concorrentes e conexões WebSocket.
   - Em hosts com muitos núcleos (12 vCPUs locais), `worker_processes auto` mascara o limite ao distribuir conexões entre 12 workers. Em VMs com recursos restritos (ex.: OCI VM com 1–2 vCPUs), `worker_connections 1024` esgota a tabela de conexões antes de atingir 1.000 clientes simultâneos.
3. **Overhead de logs verbosos no broker (`log_type information`)**:
   - Durante apenas 15 s de carga na sonda de baseline, o Mosquitto emitiu **3.090 linhas de log** (conexões, desconexões e healthchecks a cada 5 s), gerando pressão desnecessária de I/O em stdout sob carga sustentada.
4. **Margem operacional estreita de memória, filas e cache de deduplicação**:
   - O container `dsm_broker` estava limitado a `64M` de RAM sem limites explícitos de fila/inflight (`max_connections`, `max_inflight_messages`, `max_queued_messages`, `max_packet_size`).
   - O `dsm_ingestor` operava com defaults conservadores (`INGESTOR_QUEUE_MAX_SIZE=1000`, `MQTT_MAX_QUEUED_MESSAGES=1000`, `INGESTOR_DEDUP_CACHE_MAX_SIZE=10000`, `DB_POOL_MAX_SIZE=5`, limite `128M`), oferecendo margem reduzida diante de rajadas ou checkpoints do TimescaleDB em execuções sustentadas de 180 s (`>= 9.000` eventos).

### Ajustes de Tuning Aplicados

1. **`deployments/docker/mosquitto.conf`**:
   - Definidos explicitamente `max_connections 2048`, `max_inflight_messages 100`, `max_queued_messages 10000` e `max_packet_size 65536`.
   - Removido `log_type information` (mantidos `error`, `warning` e `notice`), eliminando ruído de I/O por conexão sem perder diagnósticos operacionais.
2. **`deployments/docker/nginx/http.conf.template` e `deployments/docker/nginx/https.conf.template`**:
   - Adicionado `worker_rlimit_nofile 8192;` e elevado `worker_connections` de `1024` para `4096`, garantindo folga para 1.000+ clientes MQTT simultâneos (`2.000+` sockets) + HTTP/WS concorrentes mesmo em ambientes single-worker (OCI VM).
3. **`deployments/docker-compose.yml`**:
   - **`broker`**: adicionado `ulimits.nofile` (`soft: 8192`, `hard: 16384`) e ajustado limite de memória de `64M` para `128M`.
   - **`nginx`**: adicionado `ulimits.nofile` (`soft: 8192`, `hard: 16384`) alinhado ao `worker_rlimit_nofile`.
   - **`ingestor`**: configuradas variáveis explícitas de backpressure, deduplicação e pool de banco (`MQTT_MAX_QUEUED_MESSAGES=5000`, `INGESTOR_QUEUE_MAX_SIZE=5000`, `INGESTOR_BATCH_SIZE=100`, `INGESTOR_BATCH_FLUSH_INTERVAL_SECONDS=0.1`, `INGESTOR_DEDUP_CACHE_MAX_SIZE=20000`, `DB_POOL_MIN_SIZE=2`, `DB_POOL_MAX_SIZE=8`) e ajustado limite de memória de `128M` para `192M`.
   - O somatório de limites de memória da stack permanece enxuto (`832 MiB` somando DB, Broker, Gateway e Ingestor), mantendo plena compatibilidade com a VM OCI de produção.
