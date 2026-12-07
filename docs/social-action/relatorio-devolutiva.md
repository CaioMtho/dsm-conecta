# Relatório de Devolutiva — Ação de Divulgação DSM Conecta

**Projeto:** DSM Conecta — Plataforma Multiplataforma de Divulgação e Telemetria do Curso DSM  
**Instituição:** FATEC Zona Sul (Dom Paulo Evaristo Arns) — Centro Paula Souza  
**Versão da Plataforma:** `v1.0.0`  
**Conformidade LGPD e Dados Abertos:** `RN01`, `RN02`, `RN08`, `RNF03`, `RNF14`, `RNF15`, `RNF16`  
**Conjunto de Dados Associado:** [`docs/open-data/datasets/`](../open-data/datasets/README.md)  
**Dicionário de Dados:** [`docs/open-data/data-dictionary.md`](../open-data/data-dictionary.md)  
**Termo de Consentimento LGPD:** [`docs/privacy/termo-de-consentimento.md`](../privacy/termo-de-consentimento.md)

---

## 1. Identificação e Escopo da Devolutiva

| Campo | Registro |
| :--- | :--- |
| **Instituição Promotora** | FATEC Zona Sul — Coordenação e Estudantes do Curso Superior de Tecnologia em DSM |
| **Data da Coleta Auditada (Homologação `v1.0.0`)** | `2026-12-06` (janela consolidada `2026-11-07` a `2026-12-07` UTC) |
| **Local / Ambiente** | Stack completa DSM Conecta (Android, Web via Nginx, Desktop, API FastAPI, Mosquitto MQTT e TimescaleDB) |
| **Público-Alvo da Ação** | Estudantes do Ensino Médio de escolas públicas parceiras da Zona Sul de São Paulo e visitantes do campus FATEC Zona Sul |
| **Status do Registro Presencial** | Pipeline técnico, catálogo institucional, privacidade LGPD e dados abertos **validados e publicados na release `v1.0.0`**; campos de escola parceira e registro fotográfico preparados para complementação pós-evento presencial |

---

## 2. Descrição da Dinâmica de Divulgação

A dinâmica estruturada para aplicação com o aplicativo **DSM Conecta** (Android APK, Web em navegador sem instalação e Desktop) compreende quatro momentos:

1. **Abertura Institucional (10 min):** Apresentação da FATEC Zona Sul, do ensino superior público e gratuito (Centro Paula Souza), das formas de ingresso (Vestibular FATEC e Provão Paulista Seriado) e do perfil profissional do egresso de DSM (`RF01–RF02`).
2. **Exploração Guiada no Aplicativo (15 min):**
   - Exibição obrigatória do termo de consentimento granular LGPD (`ConsentDialog` — `RN01`, `RNF14`), deixando claro que a recusa não restringe nenhum conteúdo;
   - Navegação pela matriz curricular dos 6 semestres (40 disciplinas), vitrine de projetos de estudantes, depoimentos e perguntas frequentes — com demonstração de resiliência offline (`RF08`);
   - Realização do **Questionário de Afinidade Vocacional** orientativo (`RF09`, `RN06`) e registro de presença no evento via **QR Code** ou **geolocalização** (`RF10–RF11`, `RN03–RN05`).
3. **Acompanhamento em Tempo Real e Transparência (10 min):**
   - Visualização ao vivo no painel analítico administrativo (`/admin/dashboard`, atualização `< 3s` — `RNF05`) e no painel público anonimizado (`/metricas` — `RF25`, `RN08`);
   - Demonstração do direito do titular na tela de Privacidade (`/privacidade`): consulta ao histórico da sessão e exclusão imediata (`RF12`).
4. **Encerramento e Devolutiva Aberta (5 min):** Compartilhamento do link do portal Web, divulgação das datas do Vestibular FATEC e entrega dos indicadores agregados anonimizados à gestão da escola parceira.

---

## 3. Indicadores Agregados de Alcance (Auditados — `RN08` e `RNF16`)

Os indicadores abaixo foram extraídos diretamente dos arquivos CSV e JSON exportados por `GET /api/v1/metrics/public/export` e versionados em [`docs/open-data/datasets/`](../open-data/datasets/README.md) (SHA-256 registrado em [`manifest.json`](../open-data/datasets/manifest.json)).

### 3.1 Resumo Consolidado da Exportação Pública

- **Total de eventos agregados publicados (`event_count >= 10`):** `9.702`
- **Quantidade de grupos publicados:** `15` grupos (100% aderentes a `RN08`; menor grupo = `594`)
- **Plataformas representadas:** `app_mobile` (`3.234`), `app_web` (`3.234`), `app_desktop` (`3.234`)
- **Proteção de privacidade aplicada (`RN08` / `RNF16`):**
  - Grupos com volume inferior a 10 ocorrências (incluindo amostras isoladas de questionário vocacional, sensores e check-ins segmentados abaixo do corte) foram **automaticamente suprimidos** pela camada SQL (`HAVING SUM(event_count) >= 10`).
  - Zero identificadores de sessão (`session_id`), identificadores individuais de evento (`event_id`) ou dados pessoais constam nos arquivos exportados.

### 3.2 Conteúdos Mais Acessados por Tela (Consolidado nas 3 Plataformas)

| Tela / Conteúdo (`screen_name`) | `app_mobile` | `app_web` | `app_desktop` | Total Agregado |
| :--- | ---: | ---: | ---: | ---: |
| `agenda` | 660 | 660 | 660 | **1.980** |
| `mapa_estandes` | 660 | 660 | 660 | **1.980** |
| `projetos` | 660 | 660 | 660 | **1.980** |
| `sobre` | 660 | 660 | 660 | **1.980** |
| `home` | 594 | 594 | 594 | **1.782** |
| **Total** | **3.234** | **3.234** | **3.234** | **9.702** |

### 3.3 Distribuição Agregada de Perfis Vocacionais e Presenças (`RN08`)

- **Perfis vocacionais (`questionario_vocacional`):** Na massa auditada desta exportação, os grupos individuais de perfil vocacional permaneceram abaixo do corte mínimo de `10` submissões por grupo (`RN08`) e foram suprimidos da divulgação pública, comprovando na prática o funcionamento da barreira contra singularização.
- **Presenças em eventos (`presenca_evento`):** Idem — segmentos individuais abaixo de `10` registros por `(bucket, source, event_ref_id)` são omitidos automaticamente até atingirem o limiar mínimo de privacidade.
- Após a aplicação presencial com turmas de escolas parceiras (`>= 10` estudantes por perfil/evento), basta executar `make export-open-data` para atualizar automaticamente os datasets em `docs/open-data/datasets/` e incorporar a distribuição agregada da turma nesta seção.

---

## 4. Conformidade Ética e Privacidade na Ação

1. **Consentimento informado prévio (`RN01`, `RNF14`):** Nenhuma telemetria é transmitida sem aceite explícito no `ConsentDialog`.
2. **Anonimato de sessão (`RN02`, `RNF15`):** Uso exclusivo de `session_id` UUID v4 descartável gerado localmente no dispositivo.
3. **Autonomia do participante (`RF12`):** Consulta ao histórico e exclusão definitiva disponíveis em um toque na tela `/privacidade`.
4. **Caráter estritamente orientativo do quiz (`RN06`):** O resultado do questionário vocacional nunca interfere no processo seletivo da FATEC.
5. **Licença aberta (`RNF03`):** Os conjuntos agregados são publicados sob licença **CC BY 4.0** acompanhados de [`docs/open-data/data-dictionary.md`](../open-data/data-dictionary.md).

---

## 5. Registro Fotográfico e Comprovação da Devolutiva aos Parceiros

> [!NOTE]
> Para manter rigor ético e documental, este repositório não contém imagens sintéticas ou simuladas de ação presencial. Assim que a visita presencial à escola pública parceira for realizada, anexar nesta pasta (`docs/social-action/assets/`):
> - [ ] Registro fotográfico da ação presencial com autorização de uso de imagem (ou anonimização adequada de menores);
> - [ ] Identificação formal da escola parceira, data e número de estudantes participantes;
> - [ ] Comprovante de entrega deste relatório de devolutiva à direção/coordenação pedagógica da escola parceira.

---

## 6. Síntese de Aprendizados Técnicos e Sociais

- **Paridade multiplataforma e inclusão digital:** Disponibilizar o mesmo aplicativo em **Web (via navegador no Nginx)**, **Android APK** e **Desktop (Linux/Windows)** elimina barreiras de acesso em laboratórios escolares com equipamentos heterogêneos e permite operação mesmo sob conectividade instável (`RF08`, `RNF11`).
- **Privacidade verificável por auditoria automatizada:** O auditor `scripts/export_open_data.py` e os testes de `tests/test_open_data_release.py` garantem que nenhuma atualização futura de dados abertos viole `RN08` (`>= 10`) ou `RNF16` (zero PII).
- **Sustentabilidade operacional:** A arquitetura inteira opera dentro de ~832 MiB de RAM na VM da Oracle Cloud Infrastructure (OCI), suportando `1.000` clientes simultâneos e `50 msg/s` sem perda de mensagens (`RNF04–RNF07`), pronta para uso recorrente em futuras edições de feiras e vestibulares da FATEC Zona Sul.
