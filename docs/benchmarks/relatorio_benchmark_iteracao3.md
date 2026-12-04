# Relatório de Benchmark Comparativo — Iteração 3 (Issue #24)

- Massa de dados: 1,000,000 registros (janela de 30 dias)
- Iterações por consulta: 25
- Tempo de ingestão (Hypertable): 443.87 s
- Tempo de ingestão (Tabela Controle): 440.09 s
- Status RNF08 (< 2.0s na Hypertable): REPROVADO

## 1. Latência Analítica e Uso de CPU

| Query | Abordagem | p50 (ms) | p95 (ms) | p99 (ms) | CPU Média (%) |
| :--- | :--- | ---: | ---: | ---: | ---: |
| Q1_janela_temporal_7d | TimescaleDB Hypertable | 324.43 | 394.88 | 574.49 | 0.6% |
| Q1_janela_temporal_7d | PostgreSQL Plano Controle | 2451.49 | 2797.11 | 5293.50 | 0.3% |

## 2. Uso de Disco e Política de Compressão (14 dias)

- **Hypertable (`telemetry_events`):** 187.92 MB (Dados: 86.73 MB | Índices: 79.63 MB)
- **Tabela Controle (`telemetry_events_control`):** 312.31 MB (Dados: 160.19 MB | Índices: 152.05 MB)
- **Redução total de armazenamento:** 39.8%

### Justificativa da Política de Compressão de 14 Dias

Embora o Documento de Visão (§6.4) mencione compressão após 30 dias, a política foi ajustada para **14 dias** (PR #30 / Issue #21) devido à restrição de memória da instância alvo (VM de 1 GB RAM / container DB limitado a 256 MB). Com chunks de 7 dias, manter apenas os 2 chunks mais recentes descomprimidos reduz o working set em memória sem penalizar consultas operacionais da última semana.

## 3. Análise de Índices (`EXPLAIN ANALYZE`)

### Índice Atual: (timestamp DESC, category)
text
Finalize Aggregate  (cost=15150.79..15150.80 rows=1 width=8) (actual time=1468.039..1588.061 rows=1 loops=1)
  Buffers: shared hit=1918 read=8991
  ->  Gather  (cost=1068.24..15150.76 rows=10 width=8) (actual time=12.268..1588.049 rows=7 loops=1)
        Workers Planned: 2
        Workers Launched: 2
        Buffers: shared hit=1918 read=8991
        ->  Parallel Append  (cost=68.24..14149.76 rows=5 width=8) (actual time=17.667..523.401 rows=2 loops=3)
              Buffers: shared hit=1918 read=8991
              ->  Custom Scan (VectorAgg)  (cost=68.24..68.25 rows=1 width=8) (actual time=26.648..26.651 rows=1 loops=1)
                    Buffers: shared hit=82 read=1
                    ->  Custom Scan (ColumnarScan) on _hyper_1_28_chunk  (cost=14.79..58.35 rows=3953 width=0) (actual time=0.000..0.001 rows=5946 loops=1)
                          Vectorized Filter: (("timestamp" >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                          Rows Removed by Filter: 54
                          ->  Parallel Index Scan using _hyper_1_28_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_28_chunk_compressed  (cost=0.27..18.82 rows=4 width=68) (actual time=2.791..2.807 rows=6 loops=1)
                                Index Cond: (((category)::text = 'questionario_vocacional'::text) AND (_ts_meta_v2_first_timestamp >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND (_ts_meta_v2_last_timestamp <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                                Buffers: shared hit=5 read=1
              ->  Partial Aggregate  (cost=179.93..179.94 rows=1 width=8) (actual time=14.735..14.736 rows=1 loops=1)
                    Buffers: shared hit=7 read=3
                    ->  Custom Scan (ColumnarIndexScan) on _hyper_1_27_chunk telemetry_events  (cost=14.13..152.72 rows=10882 width=0) (actual time=14.696..14.726 rows=19 loops=1)
                          Buffers: shared hit=7 read=3
                          ->  Parallel Index Scan using _hyper_1_27_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_27_chunk_compressed  (cost=0.27..43.90 rows=11 width=20) (actual time=14.692..14.719 rows=19 loops=1)
                                Index Cond: ((category)::text = 'questionario_vocacional'::text)
                                Buffers: shared hit=7 read=3
              ->  Partial Aggregate  (cost=6036.30..6036.31 rows=1 width=8) (actual time=189.484..189.484 rows=1 loops=3)
                    Buffers: shared hit=261 read=4539
                    ->  Parallel Seq Scan on _hyper_1_29_chunk  (cost=0.00..6017.40 rows=7561 width=0) (actual time=2.115..188.543 rows=6199 loops=3)
                          Filter: ((category)::text = 'questionario_vocacional'::text)
                          Rows Removed by Filter: 71715
                          Buffers: shared hit=261 read=4539
              ->  Partial Aggregate  (cost=6032.42..6032.43 rows=1 width=8) (actual time=948.720..948.721 rows=1 loops=1)
                    Buffers: shared hit=352 read=4448
                    ->  Parallel Seq Scan on _hyper_1_26_chunk  (cost=0.00..6013.66 rows=7505 width=0) (actual time=5.626..946.755 rows=18499 loops=1)
                          Filter: ((category)::text = 'questionario_vocacional'::text)
                          Rows Removed by Filter: 214523
                          Buffers: shared hit=352 read=4448
              ->  Partial Aggregate  (cost=1832.81..1832.82 rows=1 width=8) (actual time=11.614..11.615 rows=1 loops=1)
                    Buffers: shared hit=1216
                    ->  Parallel Seq Scan on _hyper_1_30_chunk  (cost=0.00..1825.88 rows=2773 width=0) (actual time=0.008..11.221 rows=4754 loops=1)
                          Filter: (("timestamp" >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone) AND ((category)::text = 'questionario_vocacional'::text))
                          Rows Removed by Filter: 54491
                          Buffers: shared hit=1216
Planning:
  Buffers: shared hit=54
Planning Time: 1.975 ms
Execution Time: 1588.303 ms


### Índice Alternativo (§6.4): (category, timestamp DESC)
text
Finalize Aggregate  (cost=4701.38..4701.39 rows=1 width=8) (actual time=83.096..83.103 rows=1 loops=1)
  Buffers: shared hit=2041 read=665
  ->  Append  (cost=2723.14..4701.37 rows=5 width=8) (actual time=62.873..83.092 rows=5 loops=1)
        Buffers: shared hit=2041 read=665
        ->  Partial Aggregate  (cost=2723.14..2723.15 rows=1 width=8) (actual time=62.872..62.873 rows=1 loops=1)
              Buffers: shared hit=1449 read=520
              ->  Index Only Scan using _hyper_1_26_chunk_idx_bench_category_timestamp on _hyper_1_26_chunk  (cost=0.42..2677.37 rows=18308 width=0) (actual time=3.397..61.711 rows=18499 loops=1)
                    Index Cond: (category = 'questionario_vocacional'::text)
                    Heap Fetches: 1860
                    Buffers: shared hit=1449 read=520
        ->  Partial Aggregate  (cost=278.94..278.95 rows=1 width=8) (actual time=0.099..0.101 rows=1 loops=1)
              Buffers: shared hit=9
              ->  Custom Scan (ColumnarIndexScan) on _hyper_1_27_chunk telemetry_events  (cost=12.46..231.95 rows=18797 width=0) (actual time=0.081..0.095 rows=19 loops=1)
                    Buffers: shared hit=9
                    ->  Index Scan using _hyper_1_27_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_27_chunk_compressed  (cost=0.27..43.98 rows=19 width=20) (actual time=0.079..0.089 rows=19 loops=1)
                          Index Cond: ((category)::text = 'questionario_vocacional'::text)
                          Buffers: shared hit=9
        ->  Custom Scan (VectorAgg)  (cost=92.97..92.98 rows=1 width=8) (actual time=5.099..5.101 rows=1 loops=1)
              Buffers: shared hit=23
              ->  Custom Scan (ColumnarScan) on _hyper_1_28_chunk  (cost=13.25..78.14 rows=5930 width=0) (actual time=0.000..0.001 rows=5946 loops=1)
                    Vectorized Filter: (("timestamp" >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                    Rows Removed by Filter: 54
                    ->  Index Scan using _hyper_1_28_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_28_chunk_compressed  (cost=0.27..18.84 rows=6 width=68) (actual time=0.041..0.049 rows=6 loops=1)
                          Index Cond: (((category)::text = 'questionario_vocacional'::text) AND (_ts_meta_v2_first_timestamp >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND (_ts_meta_v2_last_timestamp <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                          Buffers: shared hit=5
        ->  Partial Aggregate  (cost=1259.33..1259.34 rows=1 width=8) (actual time=11.047..11.047 rows=1 loops=1)
              Buffers: shared hit=432 read=114
              ->  Index Only Scan using _hyper_1_29_chunk_idx_bench_category_timestamp on _hyper_1_29_chunk  (cost=0.42..1213.44 rows=18356 width=0) (actual time=2.546..9.671 rows=18596 loops=1)
                    Index Cond: (category = 'questionario_vocacional'::text)
                    Heap Fetches: 435
                    Buffers: shared hit=432 read=114
        ->  Partial Aggregate  (cost=346.91..346.92 rows=1 width=8) (actual time=3.961..3.962 rows=1 loops=1)
              Buffers: shared hit=128 read=31
              ->  Index Only Scan using _hyper_1_30_chunk_idx_bench_category_timestamp on _hyper_1_30_chunk  (cost=0.41..335.00 rows=4765 width=0) (actual time=1.849..3.693 rows=4754 loops=1)
                    Index Cond: ((category = 'questionario_vocacional'::text) AND ("timestamp" >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                    Heap Fetches: 130
                    Buffers: shared hit=128 read=31
Planning:
  Buffers: shared hit=156 read=5
Planning Time: 12.295 ms
Execution Time: 86.709 ms


## 4. Evidências Visuais





| Q2_ranking_telas_25d | TimescaleDB Hypertable | 1963.17 | 3872.78 | 4654.29 | 0.0% |
| Q2_ranking_telas_25d | PostgreSQL Plano Controle | 2828.84 | 4819.17 | 5070.91 | 0.0% |

## 2. Uso de Disco e Política de Compressão (14 dias)

- **Hypertable (`telemetry_events`):** 187.92 MB (Dados: 86.73 MB | Índices: 79.63 MB)
- **Tabela Controle (`telemetry_events_control`):** 312.31 MB (Dados: 160.19 MB | Índices: 152.05 MB)
- **Redução total de armazenamento:** 39.8%

### Justificativa da Política de Compressão de 14 Dias

Embora o Documento de Visão (§6.4) mencione compressão após 30 dias, a política foi ajustada para **14 dias** (PR #30 / Issue #21) devido à restrição de memória da instância alvo (VM de 1 GB RAM / container DB limitado a 256 MB). Com chunks de 7 dias, manter apenas os 2 chunks mais recentes descomprimidos reduz o working set em memória sem penalizar consultas operacionais da última semana.

## 3. Análise de Índices (`EXPLAIN ANALYZE`)

### Índice Atual: (timestamp DESC, category)
text
Finalize Aggregate  (cost=15150.79..15150.80 rows=1 width=8) (actual time=1468.039..1588.061 rows=1 loops=1)
  Buffers: shared hit=1918 read=8991
  ->  Gather  (cost=1068.24..15150.76 rows=10 width=8) (actual time=12.268..1588.049 rows=7 loops=1)
        Workers Planned: 2
        Workers Launched: 2
        Buffers: shared hit=1918 read=8991
        ->  Parallel Append  (cost=68.24..14149.76 rows=5 width=8) (actual time=17.667..523.401 rows=2 loops=3)
              Buffers: shared hit=1918 read=8991
              ->  Custom Scan (VectorAgg)  (cost=68.24..68.25 rows=1 width=8) (actual time=26.648..26.651 rows=1 loops=1)
                    Buffers: shared hit=82 read=1
                    ->  Custom Scan (ColumnarScan) on _hyper_1_28_chunk  (cost=14.79..58.35 rows=3953 width=0) (actual time=0.000..0.001 rows=5946 loops=1)
                          Vectorized Filter: (("timestamp" >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                          Rows Removed by Filter: 54
                          ->  Parallel Index Scan using _hyper_1_28_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_28_chunk_compressed  (cost=0.27..18.82 rows=4 width=68) (actual time=2.791..2.807 rows=6 loops=1)
                                Index Cond: (((category)::text = 'questionario_vocacional'::text) AND (_ts_meta_v2_first_timestamp >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND (_ts_meta_v2_last_timestamp <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                                Buffers: shared hit=5 read=1
              ->  Partial Aggregate  (cost=179.93..179.94 rows=1 width=8) (actual time=14.735..14.736 rows=1 loops=1)
                    Buffers: shared hit=7 read=3
                    ->  Custom Scan (ColumnarIndexScan) on _hyper_1_27_chunk telemetry_events  (cost=14.13..152.72 rows=10882 width=0) (actual time=14.696..14.726 rows=19 loops=1)
                          Buffers: shared hit=7 read=3
                          ->  Parallel Index Scan using _hyper_1_27_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_27_chunk_compressed  (cost=0.27..43.90 rows=11 width=20) (actual time=14.692..14.719 rows=19 loops=1)
                                Index Cond: ((category)::text = 'questionario_vocacional'::text)
                                Buffers: shared hit=7 read=3
              ->  Partial Aggregate  (cost=6036.30..6036.31 rows=1 width=8) (actual time=189.484..189.484 rows=1 loops=3)
                    Buffers: shared hit=261 read=4539
                    ->  Parallel Seq Scan on _hyper_1_29_chunk  (cost=0.00..6017.40 rows=7561 width=0) (actual time=2.115..188.543 rows=6199 loops=3)
                          Filter: ((category)::text = 'questionario_vocacional'::text)
                          Rows Removed by Filter: 71715
                          Buffers: shared hit=261 read=4539
              ->  Partial Aggregate  (cost=6032.42..6032.43 rows=1 width=8) (actual time=948.720..948.721 rows=1 loops=1)
                    Buffers: shared hit=352 read=4448
                    ->  Parallel Seq Scan on _hyper_1_26_chunk  (cost=0.00..6013.66 rows=7505 width=0) (actual time=5.626..946.755 rows=18499 loops=1)
                          Filter: ((category)::text = 'questionario_vocacional'::text)
                          Rows Removed by Filter: 214523
                          Buffers: shared hit=352 read=4448
              ->  Partial Aggregate  (cost=1832.81..1832.82 rows=1 width=8) (actual time=11.614..11.615 rows=1 loops=1)
                    Buffers: shared hit=1216
                    ->  Parallel Seq Scan on _hyper_1_30_chunk  (cost=0.00..1825.88 rows=2773 width=0) (actual time=0.008..11.221 rows=4754 loops=1)
                          Filter: (("timestamp" >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone) AND ((category)::text = 'questionario_vocacional'::text))
                          Rows Removed by Filter: 54491
                          Buffers: shared hit=1216
Planning:
  Buffers: shared hit=54
Planning Time: 1.975 ms
Execution Time: 1588.303 ms


### Índice Alternativo (§6.4): (category, timestamp DESC)
text
Finalize Aggregate  (cost=4701.38..4701.39 rows=1 width=8) (actual time=83.096..83.103 rows=1 loops=1)
  Buffers: shared hit=2041 read=665
  ->  Append  (cost=2723.14..4701.37 rows=5 width=8) (actual time=62.873..83.092 rows=5 loops=1)
        Buffers: shared hit=2041 read=665
        ->  Partial Aggregate  (cost=2723.14..2723.15 rows=1 width=8) (actual time=62.872..62.873 rows=1 loops=1)
              Buffers: shared hit=1449 read=520
              ->  Index Only Scan using _hyper_1_26_chunk_idx_bench_category_timestamp on _hyper_1_26_chunk  (cost=0.42..2677.37 rows=18308 width=0) (actual time=3.397..61.711 rows=18499 loops=1)
                    Index Cond: (category = 'questionario_vocacional'::text)
                    Heap Fetches: 1860
                    Buffers: shared hit=1449 read=520
        ->  Partial Aggregate  (cost=278.94..278.95 rows=1 width=8) (actual time=0.099..0.101 rows=1 loops=1)
              Buffers: shared hit=9
              ->  Custom Scan (ColumnarIndexScan) on _hyper_1_27_chunk telemetry_events  (cost=12.46..231.95 rows=18797 width=0) (actual time=0.081..0.095 rows=19 loops=1)
                    Buffers: shared hit=9
                    ->  Index Scan using _hyper_1_27_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_27_chunk_compressed  (cost=0.27..43.98 rows=19 width=20) (actual time=0.079..0.089 rows=19 loops=1)
                          Index Cond: ((category)::text = 'questionario_vocacional'::text)
                          Buffers: shared hit=9
        ->  Custom Scan (VectorAgg)  (cost=92.97..92.98 rows=1 width=8) (actual time=5.099..5.101 rows=1 loops=1)
              Buffers: shared hit=23
              ->  Custom Scan (ColumnarScan) on _hyper_1_28_chunk  (cost=13.25..78.14 rows=5930 width=0) (actual time=0.000..0.001 rows=5946 loops=1)
                    Vectorized Filter: (("timestamp" >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                    Rows Removed by Filter: 54
                    ->  Index Scan using _hyper_1_28_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_28_chunk_compressed  (cost=0.27..18.84 rows=6 width=68) (actual time=0.041..0.049 rows=6 loops=1)
                          Index Cond: (((category)::text = 'questionario_vocacional'::text) AND (_ts_meta_v2_first_timestamp >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND (_ts_meta_v2_last_timestamp <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                          Buffers: shared hit=5
        ->  Partial Aggregate  (cost=1259.33..1259.34 rows=1 width=8) (actual time=11.047..11.047 rows=1 loops=1)
              Buffers: shared hit=432 read=114
              ->  Index Only Scan using _hyper_1_29_chunk_idx_bench_category_timestamp on _hyper_1_29_chunk  (cost=0.42..1213.44 rows=18356 width=0) (actual time=2.546..9.671 rows=18596 loops=1)
                    Index Cond: (category = 'questionario_vocacional'::text)
                    Heap Fetches: 435
                    Buffers: shared hit=432 read=114
        ->  Partial Aggregate  (cost=346.91..346.92 rows=1 width=8) (actual time=3.961..3.962 rows=1 loops=1)
              Buffers: shared hit=128 read=31
              ->  Index Only Scan using _hyper_1_30_chunk_idx_bench_category_timestamp on _hyper_1_30_chunk  (cost=0.41..335.00 rows=4765 width=0) (actual time=1.849..3.693 rows=4754 loops=1)
                    Index Cond: ((category = 'questionario_vocacional'::text) AND ("timestamp" >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                    Heap Fetches: 130
                    Buffers: shared hit=128 read=31
Planning:
  Buffers: shared hit=156 read=5
Planning Time: 12.295 ms
Execution Time: 86.709 ms


## 4. Evidências Visuais





| Q3_sessoes_unicas_25d | TimescaleDB Hypertable | 5330.35 | 7459.22 | 7764.80 | 0.0% |
| Q3_sessoes_unicas_25d | PostgreSQL Plano Controle | 9837.78 | 14899.99 | 15339.42 | 0.0% |

## 2. Uso de Disco e Política de Compressão (14 dias)

- **Hypertable (`telemetry_events`):** 187.92 MB (Dados: 86.73 MB | Índices: 79.63 MB)
- **Tabela Controle (`telemetry_events_control`):** 312.31 MB (Dados: 160.19 MB | Índices: 152.05 MB)
- **Redução total de armazenamento:** 39.8%

### Justificativa da Política de Compressão de 14 Dias

Embora o Documento de Visão (§6.4) mencione compressão após 30 dias, a política foi ajustada para **14 dias** (PR #30 / Issue #21) devido à restrição de memória da instância alvo (VM de 1 GB RAM / container DB limitado a 256 MB). Com chunks de 7 dias, manter apenas os 2 chunks mais recentes descomprimidos reduz o working set em memória sem penalizar consultas operacionais da última semana.

## 3. Análise de Índices (`EXPLAIN ANALYZE`)

### Índice Atual: (timestamp DESC, category)
text
Finalize Aggregate  (cost=15150.79..15150.80 rows=1 width=8) (actual time=1468.039..1588.061 rows=1 loops=1)
  Buffers: shared hit=1918 read=8991
  ->  Gather  (cost=1068.24..15150.76 rows=10 width=8) (actual time=12.268..1588.049 rows=7 loops=1)
        Workers Planned: 2
        Workers Launched: 2
        Buffers: shared hit=1918 read=8991
        ->  Parallel Append  (cost=68.24..14149.76 rows=5 width=8) (actual time=17.667..523.401 rows=2 loops=3)
              Buffers: shared hit=1918 read=8991
              ->  Custom Scan (VectorAgg)  (cost=68.24..68.25 rows=1 width=8) (actual time=26.648..26.651 rows=1 loops=1)
                    Buffers: shared hit=82 read=1
                    ->  Custom Scan (ColumnarScan) on _hyper_1_28_chunk  (cost=14.79..58.35 rows=3953 width=0) (actual time=0.000..0.001 rows=5946 loops=1)
                          Vectorized Filter: (("timestamp" >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                          Rows Removed by Filter: 54
                          ->  Parallel Index Scan using _hyper_1_28_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_28_chunk_compressed  (cost=0.27..18.82 rows=4 width=68) (actual time=2.791..2.807 rows=6 loops=1)
                                Index Cond: (((category)::text = 'questionario_vocacional'::text) AND (_ts_meta_v2_first_timestamp >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND (_ts_meta_v2_last_timestamp <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                                Buffers: shared hit=5 read=1
              ->  Partial Aggregate  (cost=179.93..179.94 rows=1 width=8) (actual time=14.735..14.736 rows=1 loops=1)
                    Buffers: shared hit=7 read=3
                    ->  Custom Scan (ColumnarIndexScan) on _hyper_1_27_chunk telemetry_events  (cost=14.13..152.72 rows=10882 width=0) (actual time=14.696..14.726 rows=19 loops=1)
                          Buffers: shared hit=7 read=3
                          ->  Parallel Index Scan using _hyper_1_27_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_27_chunk_compressed  (cost=0.27..43.90 rows=11 width=20) (actual time=14.692..14.719 rows=19 loops=1)
                                Index Cond: ((category)::text = 'questionario_vocacional'::text)
                                Buffers: shared hit=7 read=3
              ->  Partial Aggregate  (cost=6036.30..6036.31 rows=1 width=8) (actual time=189.484..189.484 rows=1 loops=3)
                    Buffers: shared hit=261 read=4539
                    ->  Parallel Seq Scan on _hyper_1_29_chunk  (cost=0.00..6017.40 rows=7561 width=0) (actual time=2.115..188.543 rows=6199 loops=3)
                          Filter: ((category)::text = 'questionario_vocacional'::text)
                          Rows Removed by Filter: 71715
                          Buffers: shared hit=261 read=4539
              ->  Partial Aggregate  (cost=6032.42..6032.43 rows=1 width=8) (actual time=948.720..948.721 rows=1 loops=1)
                    Buffers: shared hit=352 read=4448
                    ->  Parallel Seq Scan on _hyper_1_26_chunk  (cost=0.00..6013.66 rows=7505 width=0) (actual time=5.626..946.755 rows=18499 loops=1)
                          Filter: ((category)::text = 'questionario_vocacional'::text)
                          Rows Removed by Filter: 214523
                          Buffers: shared hit=352 read=4448
              ->  Partial Aggregate  (cost=1832.81..1832.82 rows=1 width=8) (actual time=11.614..11.615 rows=1 loops=1)
                    Buffers: shared hit=1216
                    ->  Parallel Seq Scan on _hyper_1_30_chunk  (cost=0.00..1825.88 rows=2773 width=0) (actual time=0.008..11.221 rows=4754 loops=1)
                          Filter: (("timestamp" >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone) AND ((category)::text = 'questionario_vocacional'::text))
                          Rows Removed by Filter: 54491
                          Buffers: shared hit=1216
Planning:
  Buffers: shared hit=54
Planning Time: 1.975 ms
Execution Time: 1588.303 ms


### Índice Alternativo (§6.4): (category, timestamp DESC)
text
Finalize Aggregate  (cost=4701.38..4701.39 rows=1 width=8) (actual time=83.096..83.103 rows=1 loops=1)
  Buffers: shared hit=2041 read=665
  ->  Append  (cost=2723.14..4701.37 rows=5 width=8) (actual time=62.873..83.092 rows=5 loops=1)
        Buffers: shared hit=2041 read=665
        ->  Partial Aggregate  (cost=2723.14..2723.15 rows=1 width=8) (actual time=62.872..62.873 rows=1 loops=1)
              Buffers: shared hit=1449 read=520
              ->  Index Only Scan using _hyper_1_26_chunk_idx_bench_category_timestamp on _hyper_1_26_chunk  (cost=0.42..2677.37 rows=18308 width=0) (actual time=3.397..61.711 rows=18499 loops=1)
                    Index Cond: (category = 'questionario_vocacional'::text)
                    Heap Fetches: 1860
                    Buffers: shared hit=1449 read=520
        ->  Partial Aggregate  (cost=278.94..278.95 rows=1 width=8) (actual time=0.099..0.101 rows=1 loops=1)
              Buffers: shared hit=9
              ->  Custom Scan (ColumnarIndexScan) on _hyper_1_27_chunk telemetry_events  (cost=12.46..231.95 rows=18797 width=0) (actual time=0.081..0.095 rows=19 loops=1)
                    Buffers: shared hit=9
                    ->  Index Scan using _hyper_1_27_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_27_chunk_compressed  (cost=0.27..43.98 rows=19 width=20) (actual time=0.079..0.089 rows=19 loops=1)
                          Index Cond: ((category)::text = 'questionario_vocacional'::text)
                          Buffers: shared hit=9
        ->  Custom Scan (VectorAgg)  (cost=92.97..92.98 rows=1 width=8) (actual time=5.099..5.101 rows=1 loops=1)
              Buffers: shared hit=23
              ->  Custom Scan (ColumnarScan) on _hyper_1_28_chunk  (cost=13.25..78.14 rows=5930 width=0) (actual time=0.000..0.001 rows=5946 loops=1)
                    Vectorized Filter: (("timestamp" >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                    Rows Removed by Filter: 54
                    ->  Index Scan using _hyper_1_28_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_28_chunk_compressed  (cost=0.27..18.84 rows=6 width=68) (actual time=0.041..0.049 rows=6 loops=1)
                          Index Cond: (((category)::text = 'questionario_vocacional'::text) AND (_ts_meta_v2_first_timestamp >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND (_ts_meta_v2_last_timestamp <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                          Buffers: shared hit=5
        ->  Partial Aggregate  (cost=1259.33..1259.34 rows=1 width=8) (actual time=11.047..11.047 rows=1 loops=1)
              Buffers: shared hit=432 read=114
              ->  Index Only Scan using _hyper_1_29_chunk_idx_bench_category_timestamp on _hyper_1_29_chunk  (cost=0.42..1213.44 rows=18356 width=0) (actual time=2.546..9.671 rows=18596 loops=1)
                    Index Cond: (category = 'questionario_vocacional'::text)
                    Heap Fetches: 435
                    Buffers: shared hit=432 read=114
        ->  Partial Aggregate  (cost=346.91..346.92 rows=1 width=8) (actual time=3.961..3.962 rows=1 loops=1)
              Buffers: shared hit=128 read=31
              ->  Index Only Scan using _hyper_1_30_chunk_idx_bench_category_timestamp on _hyper_1_30_chunk  (cost=0.41..335.00 rows=4765 width=0) (actual time=1.849..3.693 rows=4754 loops=1)
                    Index Cond: ((category = 'questionario_vocacional'::text) AND ("timestamp" >= '2026-11-09 18:39:33.827316+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-04 18:39:33.827316+00'::timestamp with time zone))
                    Heap Fetches: 130
                    Buffers: shared hit=128 read=31
Planning:
  Buffers: shared hit=156 read=5
Planning Time: 12.295 ms
Execution Time: 86.709 ms


## 4. Evidências Visuais




