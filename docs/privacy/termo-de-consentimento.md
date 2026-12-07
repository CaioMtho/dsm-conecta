# Termo de Consentimento Livre e Esclarecido e Política de Privacidade — DSM Conecta

**Versão:** 1.0  
**Vigência:** Dezembro de 2026  
**Controlador:** Coordenação do Curso Superior de Tecnologia em Desenvolvimento de Software Multiplataforma (DSM) — **FATEC Zona Sul (Dom Paulo Evaristo Arns)** / Centro Paula Souza  
**Conformidade Legal:** Lei Geral de Proteção de Dados Pessoais — **LGPD (Lei nº 13.709/2018)**  
**Requisitos atendidos:** `RN01`, `RN02`, `RN08`, `RF12`, `RNF03`, `RNF14`, `RNF15`, `RNF16`, `RNF20`

---

## 1. Apresentação e Finalidade da Coleta

O **DSM Conecta** é um aplicativo multiplataforma (Android, Web e Desktop) desenvolvido com finalidade exclusivamente educacional e institucional para divulgar o curso superior público e gratuito de **Desenvolvimento de Software Multiplataforma (DSM)** da FATEC Zona Sul.

A coleta de telemetria e de leituras opcionais de sensores tem como únicas finalidades:
1. **Mensurar o alcance e a efetividade das ações de divulgação institucional** (feiras tecnológicas, palestras e visitas a escolas parceiras);
2. **Identificar os conteúdos institucionais de maior interesse** (matriz curricular, projetos de estudantes, depoimentos, eventos e perguntas frequentes) para aprimoramento contínuo do material de divulgação;
3. **Produzir estatísticas agregadas e dados abertos anonimizados** para transparência acadêmica, devolutiva às escolas parceiras e pesquisa científica.

Em nenhuma hipótese os dados coletados são comercializados, compartilhados com anunciantes ou utilizados para tomada de decisão automatizada que afete o processo seletivo da FATEC.

---

## 2. Coerência com o Aviso Exibido no Aplicativo (`ConsentDialog`)

No primeiro acesso ao aplicativo (ou sempre que o consentimento estiver pendente), é exibido o diálogo bloqueante **Privacidade e Consentimento** (`ConsentDialog`), cujo texto resumido estabelece:

> *"Em conformidade com a LGPD (Lei nº 13.709/2018), o DSM Conecta solicita sua autorização para coletar métricas de uso anonimizadas durante sua visita. Toda telemetria é associada unicamente a um identificador aleatório e descartável de sessão, sem qualquer vínculo com seus dados pessoais."*

O visitante dispõe de três opções livres e inequívocas:
- **Aceitar Todos:** autoriza a coleta de **Telemetria de Navegação** e **Sensores do Dispositivo**.
- **Personalizar:** permite habilitar ou desabilitar individualmente cada escopo de coleta (**Telemetria de Navegação** ativada por padrão na tela de personalização e **Sensores do Dispositivo** desativada por padrão) antes de salvar.
- **Recusar:** bloqueia integralmente qualquer envio de telemetria e leitura de sensores, mantendo acesso completo a todo o conteúdo institucional público do aplicativo.

---

## 3. Natureza Anonimizada dos Dados e Escopos Coletados (`RNF15`, `RN02`)

O DSM Conecta adota **privacidade desde a concepção (*Privacy by Design*)**:

- **Identificador Anônimo de Sessão (`session_id`):** gerado localmente no dispositivo apenas quando o consentimento é concedido, utilizando **UUID v4 aleatório e descartável**, sem qualquer vínculo com nome, CPF, e-mail, número de telefone, endereço IP, IMEI, MAC address ou identificador de hardware.
- **Armazenamento Local Temporário (Offline):** enquanto o dispositivo estiver sem rede, eventos autorizados podem ser armazenados em buffer local (Hive) e sincronizados posteriormente; o buffer é integralmente apagado em caso de exclusão da sessão.

### 3.1 Escopos Granulares de Coleta

| Escopo no Aplicativo | Controle Granular | Dados Registrados | Dados Explicitamente Não Coletados |
| :--- | :--- | :--- | :--- |
| **Telemetria de Navegação** | Opcional (`switch_telemetry`) | Telas visualizadas (`screen_name`), duração de interação, plataforma (`app_mobile`, `app_web`, `app_desktop`), resultado agregado do questionário vocacional (`dominant_profile`) e registros de check-in em eventos (`event_id`, método `qr_code` ou `geolocation`). | Nome, CPF, IP, contatos, histórico externo ao app, identificador de aparelho. |
| **Sensores do Dispositivo** | Opcional, desativado por padrão ao personalizar (`switch_sensors`) | Leituras contextuais agregadas de acelerômetro/movimento coletadas apenas com o app em primeiro plano. | Áudio, vídeo, câmera contínua, rastreamento GPS em segundo plano. |
| **Check-in por Geolocalização** | Sob demanda do visitante (`RF11`) | Coordenadas enviadas exclusivamente no momento em que o visitante aciona o check-in para validação do raio de 150 metros do evento (`RN04`) dentro da janela de horário (`RN03`). | Localização contínua ou fora do ato explícito de check-in. |
| **Formulário "Dúvidas" (`RF06`)** | Fornecimento voluntário pelo visitante | Assunto e mensagem (obrigatórios); nome e e-mail (**opcionais**), utilizados exclusivamente para que a coordenação do curso responda à dúvida encaminhada. | Qualquer dado sensível ou uso promocional. Ao excluir a sessão (`RF12`), o vínculo com `session_id` é removido (`unlinked_contact_messages`). |

---

## 4. Base Legal e Consentimento Explícito, Granular e Revogável (`RN01`)

- **Base legal:** Consentimento livre, informado e inequívoco do titular (Art. 7º, inciso I, da Lei nº 13.709/2018).
- **Nenhuma coleta prévia (`RN01`):** Enquanto o status do consentimento estiver pendente ou recusado/revogado, o gatekeeper de telemetria (`TelemetryGatekeeper`) impede a emissão de eventos MQTT e o coordenador de sensores mantém todas as leituras interrompidas.
- **Alteração e revogação a qualquer momento:** Na tela **Configurações de Privacidade** (`/privacidade`), o visitante pode:
  - alternar individualmente **Telemetria de Uso** e **Sensores do Dispositivo**;
  - **Gerar Nova Sessão** (descartando o `session_id` atual e criando um novo UUID v4);
  - **Revogar Consentimento**, interrompendo imediatamente toda coleta e descartando a sessão ativa.

---

## 5. Direitos do Titular: Consulta ao Histórico e Exclusão Imediata (`RF12`)

Em conformidade com o Art. 18 da LGPD, o aplicativo oferece mecanismos de autoatendimento diretamente na tela **Configurações de Privacidade** (`/privacidade`):

1. **Acesso e Transparência (Consulta ao Histórico da Sessão):**
   - Por meio do endpoint `GET /api/v1/sessions/{session_id}/history`, o visitante visualiza em tempo real os eventos de telemetria, submissões do questionário vocacional e check-ins vinculados ao seu `session_id` atual.
2. **Eliminação Imediata dos Dados (`Excluir Dados e Sessão — RF12`):**
   - Aciona o endpoint `DELETE /api/v1/sessions/{session_id}`, removendo permanentemente no servidor os registros de `telemetry_events`, `quiz_submissions` e `event_checkins` daquela sessão, além de desvincular o `session_id` de eventuais `contact_messages`.
   - Limpa integralmente o buffer offline local (Hive), o `session_id` e as preferências de privacidade armazenadas no dispositivo.
   - **Transparência em modo offline:** Caso o dispositivo esteja sem conectividade no momento da solicitação, o aplicativo informa explicitamente a indisponibilidade de rede e oferece ao usuário as opções de *Tentar novamente*, *Limpar apenas dados locais* ou *Cancelar*, sem mascarar falhas de exclusão remota.

---

## 6. Política de Retenção e Ciclo de Vida dos Dados (`RNF20`)

Os dados seguem política automatizada de minimização e expiração implementada diretamente no banco TimescaleDB e no gateway:

| Camada / Estrutura | Natureza do Dado | Retenção Máxima | Mecanismo Técnico |
| :--- | :--- | :--- | :--- |
| `telemetry_events` (Hypertable TimescaleDB) | Eventos brutos associados ao `session_id` anônimo | **90 dias** | Chunks de 7 dias, compressão colunar após 14 dias e expurgo automático após 90 dias (`add_retention_policy`, `init-timescaledb.sql`). |
| `telemetry_hourly` e `telemetry_daily` (Continuous Aggregates) | Séries agregadas sem `session_id` nem `event_id` | **5 anos** | Agregações contínuas atualizadas periodicamente com retenção automática de 5 anos (`init-aggregates.sql`). |
| Motor de Análise em Tempo Real (`RealtimeAnalyticsEngine`) | Buffer deslizante em memória volátil | **60 minutos** | Descarte automático em memória (`MAX_RETENTION_SECONDS = 3600`), sem persistência individual. |

---

## 7. Anonimização, Painel Público e Dados Abertos (`RN08`, `RNF16`, `RNF03`)

O DSM Conecta disponibiliza um painel público de métricas agregadas (`/metricas`) e exportação em formatos abertos não proprietários (`CSV` e `JSON` via `GET /api/v1/metrics/public/export`) sob licença **Creative Commons Atribuição 4.0 Internacional (CC BY 4.0)**.

Para impedir singularização ou reidentificação de visitantes, aplicam-se cumulativamente as seguintes salvaguardas técnicas:
- **Limiar mínimo de agregação (`RN08` — *k*-anonimato >= 10):** Todos os agrupamentos históricos, exportações e métricas em tempo real públicas exigem no mínimo **10 registros** (`HAVING SUM(event_count) >= 10` nas consultas SQL e supressão com `suppressed_below_threshold = true` no WebSocket público quando `active_visitors < 10`). Grupos abaixo desse patamar são integralmente omitidos.
- **Exclusão estrita de identificadores (`RNF16`):** Nenhum conjunto de dados aberto ou frame do painel público contém `session_id`, `event_id` de telemetria, IP, User-Agent, nome ou e-mail.
- **Documentação aberta:** A especificação completa de cada campo, formato e garantia de anonimização está publicada no [Dicionário de Dados Abertos](../open-data/data-dictionary.md).

---

## 8. Segurança da Informação

- **Comunicação cifrada:** Em ambiente de produção (OCI), o acesso web, administrativo e WebSocket opera sob **HTTPS/TLS (Let's Encrypt)** com cabeçalho `X-Forwarded-Proto: https` obrigatório para rotas administrativas (`RNF12`).
- **Controle de acesso:** Credenciais administrativas utilizam hash **Argon2id**, tokens JWT com expiração configurável e separação estrita de papéis (`editor` e `coordenador` — `RN07`). O broker MQTT exige autenticação individual por serviço e Listas de Controle de Acesso (ACLs) por tópico.
- **Caráter orientativo do Questionário Vocacional (`RN06`):** O resultado do questionário de afinidade vocacional tem caráter exclusivamente orientativo e não produz qualquer efeito sobre o processo seletivo do curso.

---

## 9. Contato e Encarregado pelo Tratamento de Dados

Dúvidas, solicitações adicionais ou comunicações relacionadas à privacidade e proteção de dados no projeto **DSM Conecta** podem ser encaminhadas diretamente à **Coordenação do Curso de Desenvolvimento de Software Multiplataforma — FATEC Zona Sul (Dom Paulo Evaristo Arns)**:

- **Endereço:** Rua Frederico Grotte, 322 — Jardim São Luís, São Paulo - SP, CEP 05818-270
- **Canal no aplicativo:** Tela **Dúvidas** (`/duvidas`)
- **Repositório público:** [https://github.com/CaioMtho/dsm-conecta](https://github.com/CaioMtho/dsm-conecta)
