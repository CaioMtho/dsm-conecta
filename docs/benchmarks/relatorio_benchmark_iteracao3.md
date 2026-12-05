# Relatório de Benchmark Comparativo — Iteração 3 (Issue #24)

- Massa de dados: 1,000,000 registros (janela de 30 dias)
- Iterações por consulta: 25
- Tempo de ingestão (Hypertable): 453.00 s
- Tempo de ingestão (Tabela Controle): 480.24 s
- Status RNF08 (< 2.0s na Hypertable): APROVADO

## 1. Latência Analítica e Uso de CPU

| Query | Abordagem | p50 (ms) | p95 (ms) | p99 (ms) | CPU Média (%) |
| :--- | :--- | ---: | ---: | ---: | ---: |
| `Q1_janela_temporal_7d` | TimescaleDB Hypertable | 431.08 | 619.26 | 840.50 | 25.3% |
| `Q1_janela_temporal_7d` | PostgreSQL Plano Controle | 2684.59 | 2961.58 | 5314.88 | 22.0% |
| `Q2_ranking_telas_25d` | TimescaleDB Hypertable | 973.14 | 1220.47 | 1246.87 | 53.2% |
| `Q2_ranking_telas_25d` | PostgreSQL Plano Controle | 1123.47 | 1739.11 | 1913.04 | 50.9% |
| `Q3_sessoes_unicas_7d` | TimescaleDB Hypertable | 734.89 | 882.36 | 967.27 | 61.9% |
| `Q3_sessoes_unicas_7d` | PostgreSQL Plano Controle | 2874.39 | 3547.63 | 3633.24 | 31.5% |

## 2. Uso de Disco e Política de Compressão (14 dias)

- **Hypertable (`telemetry_events`):** 195.06 MB (Dados: 93.58 MB | Índices: 80.55 MB)
- **Tabela Controle (`telemetry_events_control`):** 320.32 MB (Dados: 168.31 MB | Índices: 151.93 MB)
- **Redução total de armazenamento:** 39.1%

### Justificativa da Política de Compressão de 14 Dias

Embora o Documento de Visão (§6.4) mencione compressão após 30 dias, a política foi ajustada para **14 dias** (PR #30 / Issue #21) devido à restrição de memória da instância alvo (VM de 1 GB RAM / container DB limitado a 256 MB). Com chunks de 7 dias, manter apenas os 2 chunks mais recentes descomprimidos reduz o working set em memória sem penalizar consultas operacionais da última semana.

## 3. Análise de Índices (`EXPLAIN ANALYZE`)

### Índice Atual: `(timestamp DESC, category)`
```text
Finalize Aggregate  (cost=16161.75..16161.76 rows=1 width=8) (actual time=2006.466..2012.210 rows=1 loops=1)
  Buffers: shared hit=65 read=11724
  ->  Gather  (cost=1053.50..16161.73 rows=10 width=8) (actual time=1014.751..2012.201 rows=7 loops=1)
        Workers Planned: 2
        Workers Launched: 2
        Buffers: shared hit=65 read=11724
        ->  Parallel Append  (cost=53.50..15160.73 rows=5 width=8) (actual time=622.599..1861.726 rows=2 loops=3)
              Buffers: shared hit=65 read=11724
              ->  Custom Scan (VectorAgg)  (cost=53.50..53.51 rows=1 width=8) (actual time=820.270..820.273 rows=1 loops=1)
                    Buffers: shared hit=65 read=14
                    ->  Custom Scan (ColumnarScan) on _hyper_1_13_chunk  (cost=15.55..46.10 rows=2961 width=0) (actual time=0.000..0.001 rows=4766 loops=1)
                          Vectorized Filter: (("timestamp" >= '2026-11-10 04:32:00.038353+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-05 04:32:00.038353+00'::timestamp with time zone))
                          Rows Removed by Filter: 234
                          ->  Parallel Index Scan using _hyper_1_13_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_13_chunk_compressed  (cost=0.27..16.49 rows=3 width=68) (actual time=24.113..29.142 rows=5 loops=1)
                                Index Cond: (((category)::text = 'questionario_vocacional'::text) AND (_ts_meta_v2_first_timestamp >= '2026-11-10 04:32:00.038353+00'::timestamp with time zone) AND (_ts_meta_v2_last_timestamp <= '2026-12-05 04:32:00.038353+00'::timestamp with time zone))
                                Buffers: shared read=5
              ->  Partial Aggregate  (cost=180.09..180.10 rows=1 width=8) (actual time=34.663..34.664 rows=1 loops=1)
                    Buffers: shared read=10
                    ->  Custom Scan (ColumnarIndexScan) on _hyper_1_10_chunk telemetry_events  (cost=14.14..152.85 rows=10895 width=0) (actual time=27.556..34.649 rows=19 loops=1)
                          Buffers: shared read=10
                          ->  Parallel Index Scan using _hyper_1_10_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_10_chunk_compressed  (cost=0.27..43.90 rows=11 width=20) (actual time=27.553..34.640 rows=19 loops=1)
                                Index Cond: ((category)::text = 'questionario_vocacional'::text)
                                Buffers: shared read=10
              ->  Partial Aggregate  (cost=6319.44..6319.45 rows=1 width=8) (actual time=1727.075..1727.075 rows=1 loops=1)
                    Buffers: shared read=5084
                    ->  Parallel Seq Scan on _hyper_1_9_chunk  (cost=0.00..6300.27 rows=7668 width=0) (actual time=2.017..1725.119 rows=18759 loops=1)
                          Filter: ((category)::text = 'questionario_vocacional'::text)
                          Rows Removed by Filter: 214764
                          Buffers: shared read=5084
              ->  Partial Aggregate  (cost=6271.06..6271.07 rows=1 width=8) (actual time=663.427..663.428 rows=1 loops=3)
                    Buffers: shared read=5040
                    ->  Parallel Seq Scan on _hyper_1_12_chunk  (cost=0.00..6251.40 rows=7863 width=0) (actual time=4.261..662.259 rows=6240 loops=3)
                          Filter: ((category)::text = 'questionario_vocacional'::text)
                          Rows Removed by Filter: 71290
                          Buffers: shared read=5040
              ->  Partial Aggregate  (cost=2336.57..2336.58 rows=1 width=8) (actual time=1012.861..1012.861 rows=1 loops=1)
                    Buffers: shared read=1576
                    ->  Parallel Seq Scan on _hyper_1_11_chunk  (cost=0.00..2328.06 rows=3404 width=0) (actual time=4.127..1011.906 rows=5802 loops=1)
                          Filter: (("timestamp" >= '2026-11-10 04:32:00.038353+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-05 04:32:00.038353+00'::timestamp with time zone) AND ((category)::text = 'questionario_vocacional'::text))
                          Rows Removed by Filter: 67255
                          Buffers: shared read=1576
Planning:
  Buffers: shared hit=39 read=17
Planning Time: 22.303 ms
Execution Time: 2013.750 ms
```

### Índice Alternativo (§6.4): `(category, timestamp DESC)`
```text
Finalize Aggregate  (cost=11550.13..11550.14 rows=1 width=8) (actual time=644.687..644.692 rows=1 loops=1)
  Buffers: shared hit=6861 read=2044
  ->  Append  (cost=4881.73..11550.12 rows=5 width=8) (actual time=309.970..644.684 rows=5 loops=1)
        Buffers: shared hit=6861 read=2044
        ->  Partial Aggregate  (cost=4881.73..4881.74 rows=1 width=8) (actual time=309.969..309.970 rows=1 loops=1)
              Buffers: shared hit=2768 read=1066
              ->  Index Only Scan using _hyper_1_9_chunk_idx_bench_category_timestamp on _hyper_1_9_chunk  (cost=0.42..4834.62 rows=18845 width=0) (actual time=1.295..308.197 rows=18759 loops=1)
                    Index Cond: (category = 'questionario_vocacional'::text)
                    Heap Fetches: 3723
                    Buffers: shared hit=2768 read=1066
        ->  Partial Aggregate  (cost=279.21..279.22 rows=1 width=8) (actual time=0.060..0.062 rows=1 loops=1)
              Buffers: shared hit=9
              ->  Custom Scan (ColumnarIndexScan) on _hyper_1_10_chunk telemetry_events  (cost=12.47..232.16 rows=18819 width=0) (actual time=0.047..0.057 rows=19 loops=1)
                    Buffers: shared hit=9
                    ->  Index Scan using _hyper_1_10_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_10_chunk_compressed  (cost=0.27..43.98 rows=19 width=20) (actual time=0.045..0.054 rows=19 loops=1)
                          Index Cond: ((category)::text = 'questionario_vocacional'::text)
                          Buffers: shared hit=9
        ->  Partial Aggregate  (cost=1527.71..1527.72 rows=1 width=8) (actual time=27.475..27.475 rows=1 loops=1)
              Buffers: shared hit=1229 read=37
              ->  Index Only Scan using _hyper_1_11_chunk_idx_bench_category_timestamp on _hyper_1_11_chunk  (cost=0.42..1513.11 rows=5837 width=0) (actual time=23.714..27.153 rows=5802 loops=1)
                    Index Cond: ((category = 'questionario_vocacional'::text) AND ("timestamp" >= '2026-11-10 04:32:00.038353+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-05 04:32:00.038353+00'::timestamp with time zone))
                    Heap Fetches: 1232
                    Buffers: shared hit=1229 read=37
        ->  Partial Aggregate  (cost=4783.20..4783.21 rows=1 width=8) (actual time=306.874..306.874 rows=1 loops=1)
              Buffers: shared hit=2835 read=941
              ->  Index Only Scan using _hyper_1_12_chunk_idx_bench_category_timestamp on _hyper_1_12_chunk  (cost=0.42..4735.77 rows=18972 width=0) (actual time=26.270..305.206 rows=18720 loops=1)
                    Index Cond: (category = 'questionario_vocacional'::text)
                    Heap Fetches: 3667
                    Buffers: shared hit=2835 read=941
        ->  Custom Scan (VectorAgg)  (cost=78.20..78.21 rows=1 width=8) (actual time=0.296..0.296 rows=1 loops=1)
              Buffers: shared hit=20
              ->  Custom Scan (ColumnarScan) on _hyper_1_13_chunk  (cost=13.39..65.86 rows=4936 width=0) (actual time=0.000..0.000 rows=4766 loops=1)
                    Vectorized Filter: (("timestamp" >= '2026-11-10 04:32:00.038353+00'::timestamp with time zone) AND ("timestamp" <= '2026-12-05 04:32:00.038353+00'::timestamp with time zone))
                    Rows Removed by Filter: 234
                    ->  Index Scan using _hyper_1_13_chunk_compressed_category__ts_meta_v2_first_tim_idx on _hyper_1_13_chunk_compressed  (cost=0.27..16.51 rows=5 width=68) (actual time=0.046..0.049 rows=5 loops=1)
                          Index Cond: (((category)::text = 'questionario_vocacional'::text) AND (_ts_meta_v2_first_timestamp >= '2026-11-10 04:32:00.038353+00'::timestamp with time zone) AND (_ts_meta_v2_last_timestamp <= '2026-12-05 04:32:00.038353+00'::timestamp with time zone))
                          Buffers: shared hit=4
Planning:
  Buffers: shared hit=153 read=5
Planning Time: 9.300 ms
Execution Time: 644.953 ms
```

## 4. Evidências Visuais

![Comparativo de Latência](latencia_comparativa.png)

![Consumo de Armazenamento em Disco](armazenamento_comparativo.png)
