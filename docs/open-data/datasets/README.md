# Conjunto de Dados Abertos — DSM Conecta

Conjunto de dados abertos agregados e anonimizados exportados diretamente pelo endpoint público `GET /api/v1/metrics/public/export` do **DSM Conecta** (FATEC Zona Sul — Curso Superior de Tecnologia em Desenvolvimento de Software Multiplataforma).

- **Dicionário de Dados oficial:** [data-dictionary.md](../data-dictionary.md)
- **Termo de Consentimento e Privacidade LGPD:** [termo-de-consentimento.md](../../privacy/termo-de-consentimento.md)
- **Licença:** **CC BY 4.0** — *Creative Commons Atribuição 4.0 Internacional* ([https://creativecommons.org/licenses/by/4.0/deed.pt-br](https://creativecommons.org/licenses/by/4.0/deed.pt-br))

---

## Arquivos Versionados

| Arquivo | Formato | Granularidade | Grupos (`>= 10`) | Total de Eventos | Menor Grupo (`RN08`) |
| :--- | :---: | :---: | ---: | ---: | ---: |
| [`dsm-conecta-dados-abertos-day.csv`](dsm-conecta-dados-abertos-day.csv) | CSV (RFC 4180, UTF-8) | Diária (`day`) | 15 | 9.702 | 594 |
| [`dsm-conecta-dados-abertos-day.json`](dsm-conecta-dados-abertos-day.json) | JSON (RFC 8259, UTF-8) | Diária (`day`) | 15 | 9.702 | 594 |
| [`dsm-conecta-dados-abertos-hour.csv`](dsm-conecta-dados-abertos-hour.csv) | CSV (RFC 4180, UTF-8) | Horária (`hour`) | 15 | 9.702 | 594 |
| [`dsm-conecta-dados-abertos-hour.json`](dsm-conecta-dados-abertos-hour.json) | JSON (RFC 8259, UTF-8) | Horária (`hour`) | 15 | 9.702 | 594 |
| [`manifest.json`](manifest.json) | JSON | Metadados + SHA-256 | — | — | — |

---

## Auditoria de Conformidade (`RNF03`, `RN08`, `RNF16`)

Todos os arquivos acima foram exportados e auditados automaticamente por [`scripts/export_open_data.py`](../../../scripts/export_open_data.py) e validados na suíte [`tests/test_open_data_release.py`](../../../tests/test_open_data_release.py):

1. **Formatos abertos não proprietários (`RNF03`):** CSV (RFC 4180) e JSON (RFC 8259) em UTF-8, aderentes campo a campo ao [Dicionário de Dados](../data-dictionary.md).
2. **Limiar mínimo de agregação (`RN08` — *k*-anonimato >= 10):** 100% dos grupos exportados possuem `event_count >= 10` (menor grupo publicado: `594`). Registros de categorias com contagem por grupo inferior a `10` presentes no banco durante a homologação (`contagem_estande`, `questionario_vocacional`, `leitura_sensor` e `presenca_evento` segmentado) foram **automaticamente suprimidos** pelo filtro `HAVING SUM(event_count) >= 10`.
3. **Ausência de dados pessoais e reidentificáveis (`RNF16`):** Nenhuma coluna ou chave contendo `session_id`, `event_id`, IP, e-mail, nome ou identificador de dispositivo existe nos arquivos exportados.

---

## Proveniência e Reexecução

Os arquivos versionados nesta entrega `v1.0.0` correspondem à exportação auditada do ciclo de validação/homologação (`2026-12-06`). Após novas ações presenciais em escolas parceiras ou feiras na FATEC Zona Sul, o conjunto pode ser atualizado e reauditado com um único comando:

```bash
# Ambiente local
make export-open-data

# Produção (OCI)
OPEN_DATA_BASE_URL="https://<subdominio>.duckdns.org" make export-open-data
```
