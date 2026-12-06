# Relatório de Benchmark de Latência — Iteração 4 (Issue #39)

- Gerado em: `2026-12-05T23:37:58.383880+00:00`
- Alvo HTTP/WS: `http://127.0.0.1:80` / `ws://127.0.0.1:80`
- Broker MQTT: `127.0.0.1:1883` (`dsm/prod/totem/presenca/evento`)
- Resultado Geral: **APROVADO**

## 1. Streaming WebSocket em Tempo Real (RNF05: p95 <= 3000 ms, max <= 3000 ms)

- Eventos publicados: **100** (intervalo de 50.0 ms)
- Eventos recebidos via WebSocket: **100**
- Status RNF05: **APROVADO**

| Métrica | Valor (ms) |
| :--- | ---: |
| min | 4.544 |
| p50 | 129.869 |
| p95 | 241.841 |
| p99 | 250.386 |
| max | 254.291 |
| média | 129.100 |

## 2. Requisições HTTP Concorrentes (RNF04: p95 <= 500 ms)

- Total de requisições: **200** (concorrência **20**)
- Erros (status != 200): **0**
- Status RNF04: **APROVADO**

| Escopo | Req | Erros | min (ms) | p50 (ms) | p95 (ms) | p99 (ms) | max (ms) |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **Total consolidado** | 200 | 0 | 29.899 | 146.585 | 341.880 | 401.695 | 456.271 |
| `/api/v1/course` | 67 | 0 | 29.899 | 116.006 | 279.443 | 287.772 | 297.584 |
| `/api/v1/projects` | 67 | 0 | 85.663 | 146.662 | 350.805 | 376.941 | 388.533 |
| `/api/v1/admin/metrics/realtime` | 66 | 0 | 87.710 | 166.306 | 387.149 | 444.778 | 456.271 |
