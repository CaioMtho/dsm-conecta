# Roteiro de Demonstração ao Vivo — DSM Conecta

Guia operacional passo a passo para condução da demonstração pública do sistema **DSM Conecta** (FATEC Zona Sul — Curso DSM), cobrindo as 5 frentes exigidas pelos Critérios de Aceitação e pela Rubrica da Iteração 6.

**Duração total estimada:** 15 minutos (com margem de 5 minutos para perguntas).

---

## 0. Preparação Prévia (Antes da Apresentação)

### 0.1 Subir Ambiente e Popular Conteúdo Institucional

Em ambiente local limpo (ou conectado à VM OCI de produção):

```bash
cp .env.example .env
make up-dev
make seed-content
make seed-dev
```

*(Observação: `make seed-content` popula todo o conteúdo institucional publicado do curso DSM FATEC Zona Sul; `make seed-dev` adiciona o usuário `editor.dev@fatec.sp.gov.br` e itens de rascunho/pendentes para agilizar a demonstração do workflow `RN07`.)*

### 0.2 Checklist de Verificação Pré-Demo

1. **Saúde da infraestrutura:**
   ```bash
   curl -fsS http://localhost/health
   curl -fsS http://localhost/api/v1/course | head -c 200
   ```
2. **Cliente Web empacotado no Nginx (ou `make run-client-web`):**
   - `http://localhost/` (Nginx) ou `http://localhost:8080/` (`make run-client-web`)
3. **Cliente Desktop Linux (ou Windows):**
   - `./apps/client/build/linux/x64/release/bundle/client` (ou `make run-client-dev`)
4. **Cliente Android:**
   - APK `app-release.apk` instalado em aparelho físico ou emulador Android.
5. **Documentação e links abertos em abas de apoio:**
   - Swagger UI: `http://localhost/docs`
   - Painel Público: `http://localhost/#/metricas` (ou `/metricas`)
   - Relatório de Carga (1.000 clientes): `docs/reports/load_test_report.md`
   - Dicionário de Dados: `docs/open-data/data-dictionary.md`
   - Termo de Consentimento LGPD: `docs/privacy/termo-de-consentimento.md`

### 0.3 Credenciais de Demonstração (Ambiente Local)

| Papel | E-mail | Senha | Uso na Demo |
| :--- | :--- | :--- | :--- |
| **Editor** | `editor.dev@fatec.sp.gov.br` | `Editor@DSM2026` | Criar/editar conteúdo e submeter para aprovação (`RN07`) |
| **Coordenador** | `coordenacao@fatec.sp.gov.br` | `Admin@DSM2026` | Dashboard tempo real, aprovar/publicar conteúdo (`RN07`), gerenciar dúvidas e usuários |

---

## Etapa 1 — Aplicativo nas 3 Plataformas (Android, Web e Desktop) e Modo Offline (`RF01–RF08`, `RNF01`, `RNF19`)

**Tempo estimado:** 3 minutos

1. **Exibir o mesmo código Flutter rodando simultaneamente em Android, Web e Desktop:**
   - Mostrar a adaptação responsiva automática do layout (barra inferior no Android, rail/drawer lateral no Desktop e Web) e a alternância entre **tema claro e tema escuro** preservando contraste WCAG 2.1 AA (`RNF19`).
2. **Navegar pelo catálogo institucional populado via `seed-content.sql`:**
   - **Início (`/`)**: informações do curso DSM FATEC Zona Sul, perfil do egresso, turnos, gratuidade e formas de ingresso (`RF01`).
   - **Matriz Curricular (`/matriz`)**: filtrar os **6 semestres** completos com as 40 disciplinas oficiais (`RF02`).
   - **Projetos (`/projetos`)**: abrir um projeto de vitrine e acionar o botão de compartilhamento (`RF03`, `RF07`).
   - **Depoimentos (`/depoimentos`)**, **Eventos (`/eventos`)** e **Dúvidas/FAQ (`/duvidas`)** (`RF04–RF06`).
3. **Demonstrar operação offline (`RF08` e `RNF11`):**
   - Desativar a conexão de rede no dispositivo/emulador (modo avião ou DevTools *Offline* no navegador).
   - Navegar novamente entre Início, Matriz Curricular, Projetos e FAQs: o aplicativo exibe o indicador de **modo offline** e serve todo o conteúdo em cache local (Hive) sem erro.
   - Destacar que eventos de telemetria autorizados ficam armazenados no **buffer local persistente** e são sincronizados automaticamente ao restabelecer a rede (`RNF11`).
   - Restabelecer a conexão.

---

## Etapa 2 — Consentimento LGPD, Quiz Vocacional, Check-in e Exclusão de Sessão (`RF09–RF12`, `RN01–RN06`, `RNF14–RNF15`)

**Tempo estimado:** 3 minutos

1. **Fluxo de Consentimento Granular (`RN01`, `RNF14`):**
   - Abrir uma sessão limpa (ou aba anônima na Web) exibindo o diálogo **Privacidade e Consentimento** (`ConsentDialog`).
   - Clicar em **Personalizar**, demonstrando os controles independentes de **Telemetria de Navegação** e **Sensores do Dispositivo** (sensores desligados por padrão) e a opção **Recusar** sem bloqueio de conteúdo.
   - Aceitar o consentimento e abrir **Configurações de Privacidade (`/privacidade`)** para mostrar o `session_id` **UUID v4 aleatório e descartável** (`RN02`, `RNF15`).
2. **Questionário de Afinidade Vocacional (`RF09`, `RN06`):**
   - Acessar **Quiz (`/quiz`)**, responder às 8 questões institucionais e enviar.
   - Exibir o resultado com distribuição percentual entre os 4 perfis (`frontend_mobile`, `backend_dados`, `infra_iot`, `fullstack`) e o **aviso orientativo obrigatório (`RN06`)** informando que o resultado não influencia o processo seletivo.
3. **Check-in em Evento por QR Code / Geolocalização (`RF10`, `RF11`, `RN03–RN05`):**
   - Acessar **Eventos (`/eventos`)**, abrir a **Mostra Tecnológica DSM Conecta — FATEC Zona Sul** (janela ativa `RN03`).
   - Realizar check-in via **QR Code** (token `dsm-fatec-zs-mostra-conecta-2026`) ou **Geolocalização** (coordenadas `-23.6494, -46.7327` dentro do raio de 150 m — `RN04`).
   - Tentar repetir o check-in na mesma sessão para comprovar a proteção contra duplicidade (`RN05`, HTTP `409`).
4. **Consulta de Histórico e Exclusão Imediata LGPD (`RF12`):**
   - Retornar a **Configurações de Privacidade (`/privacidade`)** e mostrar na seção **Histórico da Sessão** os eventos de telemetria, a submissão do quiz e o check-in recém-registrados (`GET /api/v1/sessions/{session_id}/history`).
   - Acionar **Excluir Dados e Sessão (RF12)** (`DELETE /api/v1/sessions/{session_id}`), confirmar no diálogo e mostrar que tanto os registros remotos quanto o `session_id`, preferências e buffer local são apagados imediatamente.

---

## Etapa 3 — Telemetria em Tempo Real (< 3s) e Alerta de Anomalia (`RF19–RF22`, `RNF05`)

**Tempo estimado:** 3 minutos

1. **Abrir o Painel Administrativo em Tempo Real:**
   - No Desktop ou Web, acessar `/admin/login` e autenticar como **Coordenador** (`coordenacao@fatec.sp.gov.br` / `Admin@DSM2026`).
   - Abrir `/admin/dashboard` exibindo a conexão WebSocket ativa (`/api/v1/ws/metrics?window=5m`), visitantes ativos, ranking de conteúdos acessados, distribuição do quiz e contagem do estande.
2. **Disparar eventos ao vivo (App + Nó Sensor Simulado):**
   - Navegar no aplicativo Android/Web (com consentimento ativo) e observar a atualização instantânea dos contadores no dashboard em **menos de 3 segundos** (`RNF05` — latência medida em benchmark `p95 = 156,49 ms`).
   - Iniciar o nó sensor simulado em um terminal visível:
     ```bash
     make run-simulator
     ```
   - Mostrar as leituras de `contagem_estande` chegando via MQTT QoS 1 → Ingestor (TimescaleDB) + Gateway (motor em memória) → WebSocket no dashboard.
3. **Demonstrar Alerta de Anomalia (`RF22`):**
   - Gerar um pico súbito de eventos (ou rajada rápida via simulador/verificador `make verify-mqtt`) superando o limiar z-score (`ANOMALY_ZSCORE_THRESHOLD=2.0`) e destacar o aparecimento do card/alerta de anomalia em tempo real no dashboard administrativo.
   - Demonstrar a **exportação de métricas administrativas** (`RF24`) em CSV e JSON diretamente pelo painel.

---

## Etapa 4 — Workflow Editorial de Aprovação `editor` → `coordenador` (`RF23`, `RN07`)

**Tempo estimado:** 3 minutos

1. **Acesso como `editor`:**
   - Abrir uma segunda janela/aba anônima em `/admin/login` e entrar como `editor.dev@fatec.sp.gov.br` / `Editor@DSM2026`.
   - Em `/admin/conteudo`, criar (ou editar) uma Pergunta Frequente ou Projeto e enviar para revisão (**status `pendente_aprovacao`**).
   - Demonstrar que o perfil `editor` **não** pode publicar diretamente (`RN07` — botão de aprovação/publicação indisponível e endpoint protegido por RBAC retornando HTTP `403`).
2. **Aprovação como `coordenador`:**
   - Na sessão do **Coordenador** (`/admin/conteudo`), localizar o item com status **`pendente_aprovacao`** e clicar em **Aprovar / Publicar**.
   - Atualizar o aplicativo público (visitante) e confirmar que o conteúdo recém-aprovado passa a aparecer imediatamente no catálogo público.
3. **Visão rápida de Dúvidas e Usuários:**
   - Mostrar brevemente `/admin/duvidas` (resolução de mensagens de visitantes) e `/admin/usuarios` (gestão restrita ao coordenador).

---

## Etapa 5 — Painel Público Anonimizado, Dados Abertos e Resultados de Escalabilidade (`RF25`, `RNF03`, `RNF04–RNF08`, `RNF16`, `RN08`)

**Tempo estimado:** 3 minutos

1. **Painel Público de Métricas (`/metricas`):**
   - Acessar `/metricas` sem autenticação.
   - Destacar a proteção de privacidade **`RN08` (*k*-anonimato >= 10)**: quando o grupo tem menos de 10 registros/visitantes, o painel exibe explicitamente o aviso de supressão por privacidade (`suppressed_below_threshold = true`) e omite grupos pequenos; grupos com `>= 10` são exibidos de forma agregada sem `session_id`.
2. **Exportação de Dados Abertos e Dicionário de Dados (`RNF03`, `RNF16`):**
   - Acionar o download em **CSV** e **JSON** (`GET /api/v1/metrics/public/export?format=csv&granularity=day` e `format=json`).
   - Abrir o arquivo exportado lado a lado com [`docs/open-data/data-dictionary.md`](../open-data/data-dictionary.md), destacando:
     - licença aberta **CC BY 4.0**;
     - envelope `privacy_policy: {"min_group_size": 10, "anonymized": true}`;
     - ausência total de `session_id`, `event_id` ou qualquer dado pessoal;
     - proteção contra *CSV Formula Injection*.
3. **Evidências de Desempenho e Escalabilidade (`RNF04–RNF08`):**
   - Apresentar o gráfico e tabela do **Benchmark de 1 Milhão de Registros** (`docs/benchmarks/relatorio_benchmark_iteracao3.md`): redução de **39,1% em disco** e todas as consultas analíticas `< 2 s`.
   - Apresentar os resultados e gráficos do **Ensaio de Carga Distribuído** (`docs/reports/load_test_report.md`):
     - **1.000 clientes MQTT simultâneos** sustentando **50,00 msg/s** (QoS 1) por **180 segundos** (`9.000/9.000` mensagens persistidas);
     - **0% de perda** e **0% de duplicatas** (`RNF07`);
     - HTTP concorrente (`15.566` reqs, 0 erros): **`p95 = 23,31 ms`** (meta `<= 500 ms` — `RNF04`);
     - Latência ponta a ponta MQTT → WebSocket (`180/180` sondas): **`p95 = 156,49 ms`** (meta `<= 3.000 ms` — `RNF05`).

---

## Plano de Contingência (Caso a Rede Local do Auditório Oscile)

1. A stack completa roda integralmente em Docker local (`make up-dev` + `make seed-content`) sem depender de internet externa.
2. O aplicativo cliente já demonstra **modo offline** nativamente via cache Hive (`RF08`) e buffer persistente (`RNF11`).
3. Todos os relatórios e gráficos de benchmark (`docs/benchmarks/*.png` e `docs/reports/*.png`) estão versionados localmente no repositório.
