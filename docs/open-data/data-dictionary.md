# Dicionário de Dados Abertos — DSM Conecta

Documentação oficial do conjunto de dados abertos e dos indicadores públicos em tempo real do **DSM Conecta** (Curso Superior de Tecnologia em Desenvolvimento de Software Multiplataforma — FATEC Zona Sul), em conformidade com os requisitos `RNF03`, `RN08`, `RNF15`, `RNF16` e `RNF20`.

---

## 1. Visão Geral e Metadados do Conjunto de Dados

### 1.1 Descrição
O conjunto de dados abertos do **DSM Conecta** reúne estatísticas agregadas e anonimizadas sobre a utilização da plataforma multiplataforma (Android, Web e Desktop) e a movimentação em eventos acadêmicos da FATEC Zona Sul (curso DSM), abrangendo:
- interações com telas e conteúdos institucionais;
- leituras agregadas de sensores simulados;
- distribuição agregada de perfis do questionário vocacional;
- check-ins agregados em atividades da programação do evento;
- contagens agregadas de visitantes em estandes.

### 1.2 Licença de Uso
- **Licença:** **CC BY 4.0** — *Creative Commons Atribuição 4.0 Internacional* ([https://creativecommons.org/licenses/by/4.0/deed.pt-br](https://creativecommons.org/licenses/by/4.0/deed.pt-br)).
- **Condições:** É permitido copiar, redistribuir, adaptar e utilizar os dados para qualquer finalidade (inclusive pesquisa acadêmica, ensino e aplicações derivadas), desde que seja atribuído o devido crédito ao projeto **DSM Conecta — FATEC Zona Sul**.

### 1.3 Padrões Técnicos, Codificação e Segurança
- **Codificação de caracteres:** `UTF-8` (`text/csv; charset=utf-8` e `application/json; charset=utf-8`).
- **Formato CSV:** Estruturado conforme **RFC 4180** (delimitador vírgula `,`, aspas duplas `"` para escape quando necessário, cabeçalho na primeira linha e terminador de linha `\n`).
- **Formato JSON:** Estruturado conforme **RFC 8259**.
- **Padrão temporal:** Todos os timestamps são normalizados em **ISO 8601 UTC** (`YYYY-MM-DDTHH:MM:SSZ` na serialização JSON e representação UTC `YYYY-MM-DDTHH:MM:SS+00:00` via `datetime.isoformat()` na exportação CSV).
- **Proteção contra CSV Formula Injection:** Campos textuais exportados em CSV (`category`, `source`, `screen_name`, `event_ref_id` e `quiz_profile`) cujo valor inicie — diretamente ou após espaços à esquerda — com os caracteres `=`, `+`, `-`, `@`, `\t` (tabulação) ou `\r` (retorno de carro) recebem automaticamente o prefixo apóstrofo (`'`) na serialização, neutralizando a execução de fórmulas em planilhas.
- **Limite defensivo de paginação/consulta:** As consultas históricas retornam no máximo **10.000 registros** por requisição (`DEFAULT_MAX_METRIC_ROWS = 10000`), ordenados de forma determinística por `(bucket, category, source, screen_name, event_ref_id, quiz_profile)` ascendente.

### 1.4 Endpoints Públicos

Todos os endpoints listados abaixo são públicos (sem exigência de autenticação JWT nem bloqueio por HTTPS administrativo):

| Endpoint | Protocolo / Método | Finalidade | Parâmetros de Consulta (Query) | Cabeçalho `Content-Disposition` |
|---|---|---|---|---|
| `/api/v1/metrics/public/export` | `GET` (HTTP) | Exportação de dados abertos agregados em CSV ou JSON com anonimização `RN08` (`min_group_size = 10`) | `format` (`"csv"` ou `"json"`, obrigatório); `granularity` (`"hour"` ou `"day"`, opcional, padrão `"day"`); `from` (ISO 8601 UTC, opcional); `to` (ISO 8601 UTC, opcional) | `attachment; filename="dsm-conecta-dados-abertos-<granularity>.<ext>"` |
| `/api/v1/metrics/public` | `GET` (HTTP) | Consulta JSON de métricas históricas agregadas e anonimizadas (`PublicMetricsResponse`) | `granularity` (`"hour"` ou `"day"`, opcional, padrão `"day"`); `from` (ISO 8601 UTC, opcional); `to` (ISO 8601 UTC, opcional) | N/A (resposta JSON inline) |
| `/api/v1/ws/public-metrics?window=5m` | `WS` (WebSocket) | Streaming em tempo real de indicadores públicos agregados (`PublicRealtimeSnapshot`) com supressão `RN08` | `window` (`"1m"`, `"5m"`, `"15m"` ou `"60m"`, opcional, padrão `"5m"`); `top_limit` (inteiro `1..50`, opcional, padrão `10`) | N/A (frames JSON via WebSocket) |

**Regras de intervalo (`from` / `to`) nos endpoints históricos e de exportação:**
- Quando `to` é omitido, assume o instante atual em UTC.
- Quando `from` é omitido, assume `to - 24 horas` para `granularity="hour"` e `to - 30 dias` para `granularity="day"`.
- `from` deve ser estritamente anterior a `to` (`from < to`).
- O intervalo máximo permitido por consulta é de **90 dias** para `granularity="hour"` e de **5 anos** (`365 * 5` dias) para `granularity="day"`. Violações retornam HTTP `422` (`error.code = "validation_error"`).

---

## 2. Dicionário de Campos — Exportação de Dados Abertos (`hour` e `day`)

Os registros tabulares do arquivo CSV e os objetos de `items[]` na exportação JSON compartilham exatamente o mesmo esquema (`HistoricalMetricItem`), derivado das visualizações contínuas `telemetry_hourly` (`granularity="hour"`) e `telemetry_daily` (`granularity="day"`).

### 2.1 Campos dos Registros (`CSV` e `items[]` do JSON)

| Nome | Tipo | Formato | Valores Permitidos | Descrição Semântica | Exemplo |
|---|---|---|---|---|---|
| `bucket` | `datetime` (`string`) | ISO 8601 UTC (`YYYY-MM-DDTHH:MM:SSZ` no JSON; `YYYY-MM-DDTHH:MM:SS+00:00` no CSV) | Timestamp UTC alinhado à janela de `1 hour` ou `1 day` | Início do intervalo temporal de agregação (*time bucket*) em UTC. | `"2026-12-05T18:00:00Z"` |
| `category` | `string` (`EventCategory`) | Texto (`snake_case`) | `interacao_tela`, `leitura_sensor`, `questionario_vocacional`, `presenca_evento`, `contagem_estande` | Categoria funcional dos eventos de telemetria agrupados no registro. | `"interacao_tela"` |
| `source` | `string` (`EventSource`) | Texto (`snake_case`) | `app_mobile`, `app_web`, `app_desktop`, `sensor_simulator` | Plataforma ou origem emissora da telemetria. | `"app_mobile"` |
| `screen_name` | `string` | Texto (rota/tela) ou string vazia `""` | Qualquer identificador de tela válido ou `""` | Nome/rota da tela acessada em eventos `interacao_tela` (`payload->>'screen_name'`); vazio nas demais categorias. | `"/projects"` |
| `event_ref_id` | `string` | UUID v4 ou string vazia `""` | UUID do evento de programação ou `""` | Identificador público do evento de programação (`payload->>'event_id'`) em registros `presenca_evento`; vazio nas demais categorias. Não corresponde ao `event_id` interno da telemetria. | `"550e8400-e29b-41d4-a716-446655440010"` |
| `quiz_profile` | `string` (`QuizProfileKey` ou `""`) | Texto (`snake_case`) ou string vazia `""` | `frontend_mobile`, `backend_dados`, `infra_iot`, `fullstack`, `""` | Perfil vocacional dominante resultante (`payload->>'dominant_profile'`) em eventos `questionario_vocacional`; vazio nas demais categorias. | `"backend_dados"` |
| `event_count` | `integer` | Inteiro não negativo | `>= 10` nos endpoints públicos (`>= 0` no schema base) | Quantidade total de eventos contabilizados na combinação `(bucket, category, source, screen_name, event_ref_id, quiz_profile)`. | `48` |
| `visitor_count_sum` | `integer` | Inteiro não negativo | `>= 0` | Soma das leituras numéricas de `visitor_count` em eventos `contagem_estande`; `0` quando não aplicável. | `35` |
| `avg_duration_seconds` | `number` (`float`) \| `null` | Ponto flutuante (`DOUBLE PRECISION`) ou `null` (JSON) / `""` (CSV) | `>= 0.0`, `null` (JSON) ou `""` (CSV) | Média ponderada da duração em segundos (`duration_seconds`) entre os eventos do grupo que informaram duração válida; `null` (ou célula vazia no CSV) quando ausente. | `4.25` |

### 2.2 Campos de Envelope de Metadados JSON (`ExportMetricsJsonResponse`)

Quando a exportação é solicitada com `format=json`, a resposta é encapsulada no objeto `ExportMetricsJsonResponse`:

| Nome | Tipo | Formato | Valores Permitidos | Descrição Semântica | Exemplo |
|---|---|---|---|---|---|
| `granularity` | `string` | Texto | `"hour"`, `"day"` | Granularidade temporal aplicada na agregação da consulta. | `"day"` |
| `from` | `datetime` (`string`) | ISO 8601 UTC | Timestamp UTC estritamente anterior a `to` | Limite inferior (inclusivo) do intervalo consultado (`bucket >= from`). | `"2026-11-05T18:00:00Z"` |
| `to` | `datetime` (`string`) | ISO 8601 UTC | Timestamp UTC estritamente posterior a `from` | Limite superior (inclusivo) do intervalo consultado (`bucket <= to`). | `"2026-12-05T18:00:00Z"` |
| `public_only` | `boolean` | Booleano JSON | `true` (sempre aplicado na exportação pública; `false` como padrão do schema) | Indica se a exportação aplicou o filtro público de anonimização (`min_group_size = 10`). | `true` |
| `privacy_policy` | `object` (`PrivacyPolicyMetadata`) | Objeto JSON | `{"min_group_size": int, "anonymized": bool}` | Metadados da política de privacidade aplicada ao arquivo exportado. | `{"min_group_size": 10, "anonymized": true}` |
| `privacy_policy.min_group_size` | `integer` | Inteiro | `10` | Limiar mínimo de eventos por grupo exigido pela regra `RN08`. | `10` |
| `privacy_policy.anonymized` | `boolean` | Booleano JSON | `true` (quando `public_only=true`) | Indica que grupos abaixo do limiar mínimo foram suprimidos e não há identificadores pessoais. | `true` |
| `items` | `array<HistoricalMetricItem>` | Lista JSON | Lista de objetos descritos na Seção 2.1 (até `10.000` itens) | Registros agregados ordenados cronologicamente e pelas chaves dimensionais. | `[...]` |

### 2.3 Exemplos Práticos

#### Exemplo CSV (`dsm-conecta-dados-abertos-day.csv`)

```csv
bucket,category,source,screen_name,event_ref_id,quiz_profile,event_count,visitor_count_sum,avg_duration_seconds
2026-12-05T00:00:00+00:00,contagem_estande,sensor_simulator,,,,14,42,
2026-12-05T00:00:00+00:00,interacao_tela,app_mobile,/projects,,,48,0,4.25
2026-12-05T00:00:00+00:00,presenca_evento,app_web,,550e8400-e29b-41d4-a716-446655440010,,12,0,
2026-12-05T00:00:00+00:00,questionario_vocacional,app_web,,,backend_dados,16,0,
```

#### Exemplo JSON (`dsm-conecta-dados-abertos-day.json`)

```json
{
  "granularity": "day",
  "from": "2026-11-05T18:00:00Z",
  "to": "2026-12-05T18:00:00Z",
  "public_only": true,
  "privacy_policy": {
    "min_group_size": 10,
    "anonymized": true
  },
  "items": [
    {
      "bucket": "2026-12-05T00:00:00Z",
      "category": "interacao_tela",
      "source": "app_mobile",
      "screen_name": "/projects",
      "event_ref_id": "",
      "quiz_profile": "",
      "event_count": 48,
      "visitor_count_sum": 0,
      "avg_duration_seconds": 4.25
    },
    {
      "bucket": "2026-12-05T00:00:00Z",
      "category": "questionario_vocacional",
      "source": "app_web",
      "screen_name": "",
      "event_ref_id": "",
      "quiz_profile": "backend_dados",
      "event_count": 16,
      "visitor_count_sum": 0,
      "avg_duration_seconds": null
    }
  ]
}
```

---

## 3. Dicionário de Campos — Indicadores do Painel Público (REST e WebSocket)

### 3.1 Endpoint REST: `GET /api/v1/metrics/public` (`PublicMetricsResponse`)

Retorna séries históricas agregadas das visualizações contínuas (`telemetry_hourly` ou `telemetry_daily`) aplicando obrigatoriamente `HAVING SUM(event_count) >= 10`.

| Nome | Tipo | Formato | Valores Permitidos | Descrição Semântica | Exemplo |
|---|---|---|---|---|---|
| `granularity` | `string` | Texto | `"hour"`, `"day"` | Granularidade temporal da série consultada (padrão `"day"`). | `"day"` |
| `from` | `datetime` (`string`) | ISO 8601 UTC | Timestamp UTC `< to` | Limite inicial do intervalo consultado. | `"2026-11-05T18:00:00Z"` |
| `to` | `datetime` (`string`) | ISO 8601 UTC | Timestamp UTC `> from` | Limite final do intervalo consultado. | `"2026-12-05T18:00:00Z"` |
| `privacy_policy` | `object` (`PrivacyPolicyMetadata`) | Objeto JSON | `{"min_group_size": 10, "anonymized": true}` | Declara o limiar mínimo `RN08` (`10`) e a anonimização ativa (`true`). | `{"min_group_size": 10, "anonymized": true}` |
| `items` | `array<HistoricalMetricItem>` | Lista JSON | Mesmos campos da Seção 2.1, restritos a `event_count >= 10` | Lista de métricas agregadas que atingiram o corte mínimo de privacidade. | `[...]` |

### 3.2 WebSocket em Tempo Real: `WS /api/v1/ws/public-metrics`

#### Envelope dos Frames WebSocket

O servidor envia três tipos de frames para conexões públicas (`is_public = true`):
- **`snapshot`**: enviado imediatamente após o aceite da conexão WebSocket.
- **`metrics_update`**: enviado de forma coalescida (intervalo padrão de `250 ms`) quando novos eventos são ingeridos.
- **`heartbeat`**: enviado periodicamente (padrão a cada `30 s`) contendo apenas `{"type": "heartbeat", "generated_at": "<ISO 8601 UTC>"}`.

*(Nota: Frames do tipo `anomaly_alert` são exclusivos do canal administrativo autenticado e nunca são transmitidos em `/api/v1/ws/public-metrics`.)*

Nos frames `snapshot` e `metrics_update`, o envelope possui:

| Campo do Envelope | Tipo | Descrição |
|---|---|---|
| `type` | `string` | `"snapshot"` ou `"metrics_update"`. |
| `window` | `string` | Janela deslizante configurada na conexão (`"1m"`, `"5m"`, `"15m"` ou `"60m"`). |
| `generated_at` | `datetime` (`string`) | Timestamp UTC de geração do snapshot. |
| `data` | `PublicRealtimeSnapshot` | Carga útil com os indicadores públicos anonimizados descritos abaixo. |

#### Campos de `PublicRealtimeSnapshot` (`data`)

| Nome | Tipo | Formato | Valores Permitidos / Restrições | Descrição Semântica | Exemplo |
|---|---|---|---|---|---|
| `window` | `string` | Texto | `"1m"`, `"5m"`, `"15m"`, `"60m"` | Janela deslizante em segundos (`60`, `300`, `900` ou `3600`) usada no cálculo dos indicadores. | `"5m"` |
| `generated_at` | `datetime` (`string`) | ISO 8601 UTC | Timestamp UTC | Instante de referência do cálculo do snapshot no motor em memória. | `"2026-12-05T18:00:00Z"` |
| `active_visitors` | `integer \| null` | Inteiro ou `null` | `>= 10` ou `null` | Quantidade de sessões distintas ativas na janela; retorna `null` quando inferior a `10`. | `18` |
| `suppressed_below_threshold` | `boolean` | Booleano JSON | `true`, `false` | Indica se o total de visitantes ativos na janela está abaixo do limiar mínimo `RN08` (`active_visitors < 10`). | `false` |
| `total_events` | `integer \| null` | Inteiro ou `null` | `>= 10` ou `null` | Total de eventos válidos recebidos na janela; retorna `null` quando inferior a `10`. | `142` |
| `stand_visitor_count` | `integer \| null` | Inteiro ou `null` | `>= 10` ou `null` | Soma das contagens `visitor_count` de eventos `contagem_estande` na janela; retorna `null` quando inferior a `10`. | `35` |
| `event_checkins` | `object<string, integer>` | Dicionário JSON (`event_ref_id -> count`) | Valores inteiros `>= 10` | Contagem de check-ins (`presenca_evento`) por identificador de evento da programação; entradas `< 10` são omitidas. | `{"550e8400-e29b-41d4-a716-446655440010": 12}` |
| `top_contents` | `array<TopContentItem>` | Lista de objetos `{screen_name, access_count}` | `access_count >= 10`, até `top_limit` itens | Ranking de telas mais acessadas (`interacao_tela`) ordenado por `access_count` descendente e `screen_name` ascendente; telas `< 10` são omitidas. | `[{"screen_name": "/projects", "access_count": 48}]` |
| `top_contents[].screen_name` | `string` | Texto | Identificador de tela não vazio | Nome/rota da tela acessada. | `"/projects"` |
| `top_contents[].access_count` | `integer` | Inteiro | `>= 10` | Total de acessos à tela na janela. | `48` |
| `quiz_distribution` | `object<string, QuizProfileMetric>` | Dicionário JSON (`QuizProfileKey -> {count, percentage}`) | Chaves em `{frontend_mobile, backend_dados, infra_iot, fullstack}` com `count >= 10` | Distribuição dos perfis vocacionais dominantes que atingiram o corte mínimo; percentuais são recalculados sobre a soma dos perfis visíveis. | `{"backend_dados": {"count": 12, "percentage": 54.55}}` |
| `quiz_distribution.<perfil>.count` | `integer` | Inteiro | `>= 10` | Quantidade de submissões com aquele perfil dominante na janela. | `12` |
| `quiz_distribution.<perfil>.percentage` | `number` (`float`) | Ponto flutuante | `0.0` a `100.0` (2 casas decimais) | Participação percentual do perfil sobre o total dos perfis públicos visíveis (`>= 10`). | `54.55` |

#### Exemplos de Frame WebSocket

**Cenário normal (`active_visitors >= 10`):**

```json
{
  "type": "snapshot",
  "window": "5m",
  "generated_at": "2026-12-05T18:00:00Z",
  "data": {
    "window": "5m",
    "generated_at": "2026-12-05T18:00:00Z",
    "active_visitors": 18,
    "suppressed_below_threshold": false,
    "total_events": 142,
    "stand_visitor_count": 35,
    "event_checkins": {
      "550e8400-e29b-41d4-a716-446655440010": 12
    },
    "top_contents": [
      { "screen_name": "/projects", "access_count": 48 }
    ],
    "quiz_distribution": {
      "backend_dados": { "count": 12, "percentage": 54.55 },
      "fullstack": { "count": 10, "percentage": 45.45 }
    }
  }
}
```

**Cenário com supressão por privacidade (`active_visitors < 10`):**

```json
{
  "type": "metrics_update",
  "window": "5m",
  "generated_at": "2026-12-05T18:05:00Z",
  "data": {
    "window": "5m",
    "generated_at": "2026-12-05T18:05:00Z",
    "active_visitors": null,
    "suppressed_below_threshold": true,
    "total_events": null,
    "stand_visitor_count": null,
    "event_checkins": {},
    "top_contents": [],
    "quiz_distribution": {}
  }
}
```

---

## 4. Anonimização, Privacidade e Conformidade LGPD

### 4.1 Limiar Mínimo de Agregação (`RN08` — *k*-Anonimato $\ge 10$)
Para evitar inferência individual ou singularização em janelas com baixo volume de tráfego, todos os canais públicos aplicam o limiar mínimo **RN08** (`PUBLIC_MIN_GROUP_SIZE = 10` / `MIN_PUBLIC_GROUP_SIZE = 10`):
- **Consultas históricas e exportações públicas (`GET /api/v1/metrics/public` e `GET /api/v1/metrics/public/export`):** A consulta SQL sobre as agregações contínuas filtra grupos por `HAVING SUM(event_count) >= 10`. Qualquer agrupamento `(bucket, category, source, screen_name, event_ref_id, quiz_profile)` com menos de 10 eventos é integralmente suprimido do resultado.
- **Painel público em tempo real (`WS /api/v1/ws/public-metrics`):**
  - Se `active_visitors < 10`, o snapshot define `suppressed_below_threshold = true` e `active_visitors = null`.
  - Os contadores `total_events` e `stand_visitor_count` são substituídos por `null` sempre que seu valor individual for inferior a `10`.
  - Entradas individuais de `event_checkins`, `top_contents` e `quiz_distribution` com contagem inferior a `10` são omitidas, e os percentuais em `quiz_distribution` são recalculados apenas sobre os perfis que atingiram o corte mínimo.

### 4.2 Exclusão Estrita de Dados Pessoais e Reidentificáveis (`RNF15`, `RNF16`)
- As visualizações contínuas (`telemetry_hourly`, `telemetry_daily`) e os modelos de saída públicos (`HistoricalMetricItem`, `PublicMetricsResponse`, `ExportMetricsJsonResponse`, `PublicRealtimeSnapshot`) **não contêm e jamais expõem**:
  - `session_id` (identificador anônimo de sessão usado apenas na deduplicação/contagem interna de visitantes ativos);
  - `event_id` da tabela `telemetry_events` (identificador individual do evento de telemetria);
  - endereço IP, cabeçalhos de rede, User-Agent, identificador de dispositivo, nome, e-mail ou qualquer dado pessoal ou passível de reidentificação.
- O campo `event_ref_id` presente nos dados agregados identifica exclusivamente uma atividade pública do catálogo do evento (`events.id`), jamais um usuário ou sessão.

### 4.3 Política de Retenção e Ciclo de Vida dos Dados (`RNF20`)

| Camada / Estrutura | Tipo de Dado | Política de Armazenamento e Retenção | Referência |
|---|---|---|---|
| `telemetry_events` (Hypertable TimescaleDB) | Eventos brutos de telemetria | Particionamento em chunks de **7 dias**, compressão colunar após **14 dias** e expurgo automático após **90 dias** (`drop_after => INTERVAL '90 days'`). | `init-timescaledb.sql` |
| `telemetry_hourly` (Continuous Aggregate) | Agregados horários (`1 hour`) | Atualização automática a cada **15 minutos** e retenção de **5 anos** (`drop_after => INTERVAL '5 years'`); janela máxima de consulta via API de **90 dias**. | `init-aggregates.sql`, `metrics_service.py` |
| `telemetry_daily` (Continuous Aggregate) | Agregados diários (`1 day`) | Atualização automática a cada **1 hora** e retenção de **5 anos** (`drop_after => INTERVAL '5 years'`); janela máxima de consulta via API de **5 anos** (`365 * 5` dias). | `init-aggregates.sql`, `metrics_service.py` |
| `RealtimeAnalyticsEngine` (Memória do Gateway) | Buffer deslizante em tempo real | Retenção em memória volátil limitada a **60 minutos** (`MAX_RETENTION_SECONDS = 3600`). | `analytics/engine.py` |
