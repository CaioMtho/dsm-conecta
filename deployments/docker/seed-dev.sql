-- Seed idempotente mínimo para desenvolvimento local e revisão visual de UI.
-- Não substitui o catálogo institucional definitivo (seed-content.sql / #59).
-- Credenciais dev (Argon2id):
--   coordenacao@fatec.sp.gov.br -> Admin@DSM2026
--   editor.dev@fatec.sp.gov.br  -> Editor@DSM2026

INSERT INTO admin_users (id, email, name, password_hash, role, is_active)
VALUES
    (
        '61000000-0000-4000-8000-000000000001',
        'coordenacao@fatec.sp.gov.br',
        'Coordenação DSM',
        '$argon2id$v=19$m=19456,t=2,p=1$KIkYJov/gy1f5UgZujY4oQ$5U9XwwtnJ9B9N0RVk7fuU3qJOzcU+E3z5xTKu7D9frM',
        'coordenador',
        TRUE
    ),
    (
        '61000000-0000-4000-8000-000000000002',
        'editor.dev@fatec.sp.gov.br',
        'Editor Dev DSM',
        '$argon2id$v=19$m=19456,t=2,p=1$AffyOg6rX2rgNrykptDPRQ$N8nR2FAU49eMcIovbnKMHctyPxMf87h3S6Fa2IlgZvA',
        'editor',
        TRUE
    )
ON CONFLICT DO NOTHING;

INSERT INTO course_info (
    id, slug, title, summary, graduate_profile, duration_semesters,
    shifts, admission_forms, status, created_by, approved_by, approved_at
)
VALUES
    (
        '61000000-0000-4000-8000-000000000101',
        'dsm-dev',
        'Tecnologia em Desenvolvimento de Software Multiplataforma',
        'Curso superior tecnológico focado em arquitetura web, mobile, nuvem e ciência de dados.',
        'Profissional capacitado para projetar, desenvolver e implantar sistemas multiplataforma escaláveis.',
        6,
        '["Matutino", "Noturno"]'::jsonb,
        '["Vestibular Fatec", "Provão Paulista"]'::jsonb,
        'publicado',
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '7 days'
    ),
    (
        '61000000-0000-4000-8000-000000000102',
        'dsm-dev-rascunho',
        'DSM - Revisão Curricular (Rascunho Dev)',
        'Rascunho de atualização da apresentação do curso para validação do fluxo RN07.',
        'Perfil em revisão editorial antes da aprovação da coordenação.',
        6,
        '["Noturno"]'::jsonb,
        '["Vestibular Fatec"]'::jsonb,
        'rascunho',
        (SELECT id FROM admin_users WHERE email = 'editor.dev@fatec.sp.gov.br' LIMIT 1),
        NULL,
        NULL
    )
ON CONFLICT DO NOTHING;

INSERT INTO curriculum_subjects (
    id, code, name, semester, workload_hours, description,
    status, created_by, approved_by, approved_at
)
VALUES
    (
        '61000000-0000-4000-8000-000000000201',
        'DEV-ALG1',
        'Algoritmos e Lógica de Programação',
        1,
        80,
        'Fundamentos de lógica computacional, estruturas de decisão, repetição e decomposição de problemas.',
        'publicado',
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '7 days'
    ),
    (
        '61000000-0000-4000-8000-000000000202',
        'DEV-WEB1',
        'Desenvolvimento Web II',
        2,
        80,
        'Construção de APIs RESTful e aplicações web reativas com persistência relacional.',
        'publicado',
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '7 days'
    ),
    (
        '61000000-0000-4000-8000-000000000203',
        'DEV-MOB1',
        'Programação para Dispositivos Móveis (Rascunho)',
        4,
        80,
        'Disciplina em rascunho para testes do workflow editorial RN07.',
        'rascunho',
        (SELECT id FROM admin_users WHERE email = 'editor.dev@fatec.sp.gov.br' LIMIT 1),
        NULL,
        NULL
    ),
    (
        '61000000-0000-4000-8000-000000000204',
        'DEV-IOT1',
        'Internet das Coisas e Aplicações (Pendente)',
        5,
        80,
        'Disciplina aguardando aprovação da coordenação para validação do fluxo RN07.',
        'pendente_aprovacao',
        (SELECT id FROM admin_users WHERE email = 'editor.dev@fatec.sp.gov.br' LIMIT 1),
        NULL,
        NULL
    )
ON CONFLICT DO NOTHING;

INSERT INTO projects (
    id, title, summary, description, image_url, technologies,
    semester_label, authors, repository_url, status,
    created_by, approved_by, approved_at
)
VALUES
    (
        '61000000-0000-4000-8000-000000000301',
        'DSM Conecta Showcase',
        'Plataforma interativa para feiras tecnológicas e acompanhamento de métricas em tempo real.',
        'Projeto integrador com aplicativo Flutter multiplataforma, API Gateway FastAPI e ingestão MQTT em TimescaleDB.',
        NULL,
        '["Flutter", "FastAPI", "TimescaleDB", "MQTT"]'::jsonb,
        '6º Semestre',
        '["Equipe DSM Dev"]'::jsonb,
        'https://github.com/CaioMtho/dsm-conecta',
        'publicado',
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '5 days'
    ),
    (
        '61000000-0000-4000-8000-000000000302',
        'Monitor Ambiental Campus',
        'Painel de telemetria IoT para qualidade do ar e ocupação de laboratórios.',
        'Coleta contínua via ESP32 e visualização responsiva de séries temporais.',
        NULL,
        '["Python", "Docker", "PostgreSQL"]'::jsonb,
        '4º Semestre',
        '["Turma DSM 2026"]'::jsonb,
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '4 days'
    ),
    (
        '61000000-0000-4000-8000-000000000303',
        'Portal de Egressos (Rascunho Dev)',
        'Rascunho de projeto para validar edição e aprovação RN07.',
        'Item mantido como rascunho exclusivamente para testes de revisão administrativa.',
        NULL,
        '["Dart", "FastAPI"]'::jsonb,
        '5º Semestre',
        '["Editor Dev"]'::jsonb,
        NULL,
        'rascunho',
        (SELECT id FROM admin_users WHERE email = 'editor.dev@fatec.sp.gov.br' LIMIT 1),
        NULL,
        NULL
    )
ON CONFLICT (id) DO NOTHING;

INSERT INTO testimonials (
    id, author_name, author_role, graduation_year, quote, photo_url,
    status, created_by, approved_by, approved_at
)
VALUES
    (
        '61000000-0000-4000-8000-000000000401',
        'Mariana Souza',
        'egresso',
        2025,
        'Os projetos integradores semestrais me prepararam para atuar com arquitetura cloud e mobile logo após a formatura.',
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '5 days'
    ),
    (
        '61000000-0000-4000-8000-000000000402',
        'Lucas Pereira',
        'estudante',
        NULL,
        'Aprender desenvolvimento multiplataforma na prática torna cada semestre desafiador e próximo do mercado.',
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '3 days'
    ),
    (
        '61000000-0000-4000-8000-000000000403',
        'Ana Clara (Rascunho Dev)',
        'estudante',
        NULL,
        'Depoimento em rascunho para validar fluxo de moderação RN07.',
        NULL,
        'rascunho',
        (SELECT id FROM admin_users WHERE email = 'editor.dev@fatec.sp.gov.br' LIMIT 1),
        NULL,
        NULL
    )
ON CONFLICT (id) DO NOTHING;

INSERT INTO events (
    id, title, description, event_type, location_name,
    latitude, longitude, starts_at, ends_at, qr_token,
    status, created_by, approved_by, approved_at
)
VALUES
    (
        '61000000-0000-4000-8000-000000000501',
        'Feira Tecnológica DSM (Check-in Ativo Dev)',
        'Evento ativo em janela contínua para testar check-in por QR Code e geofence de 150m no ambiente local.',
        'feira',
        'Estande DSM - Pátio Central Fatec',
        -23.5290,
        -46.6330,
        now() - INTERVAL '1 hour',
        now() + INTERVAL '7 days',
        'dev-event-ativo-qr-2026',
        'publicado',
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '2 days'
    ),
    (
        '61000000-0000-4000-8000-000000000502',
        'Palestra Arquitetura Multiplataforma',
        'Evento futuro com coordenadas de campus para validação da listagem cronológica.',
        'palestra',
        'Auditório Principal Fatec',
        -23.5295,
        -46.6335,
        now() + INTERVAL '3 days',
        now() + INTERVAL '3 days' + INTERVAL '2 hours',
        'dev-event-futuro-qr-2026',
        'publicado',
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '1 day'
    ),
    (
        '61000000-0000-4000-8000-000000000503',
        'Oficina Flutter (Rascunho Dev)',
        'Evento em rascunho para validar aprovação editorial RN07.',
        'divulgacao',
        'Laboratório 04',
        -23.5292,
        -46.6332,
        now() + INTERVAL '10 days',
        now() + INTERVAL '10 days' + INTERVAL '3 hours',
        'dev-event-rascunho-qr-2026',
        'rascunho',
        (SELECT id FROM admin_users WHERE email = 'editor.dev@fatec.sp.gov.br' LIMIT 1),
        NULL,
        NULL
    )
ON CONFLICT DO NOTHING;

INSERT INTO faqs (
    id, question, answer, display_order,
    status, created_by, approved_by, approved_at
)
VALUES
    (
        '61000000-0000-4000-8000-000000000601',
        'Qual a duração e os turnos do curso de DSM?',
        'O curso tem duração de 6 semestres (3 anos), com oferta sujeita aos editais do vestibular da unidade.',
        1,
        'publicado',
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '5 days'
    ),
    (
        '61000000-0000-4000-8000-000000000602',
        'O curso é gratuito?',
        'Sim. Como curso de graduação tecnológica da Fatec (Centro Paula Souza), não há cobrança de mensalidade.',
        2,
        'publicado',
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '5 days'
    ),
    (
        '61000000-0000-4000-8000-000000000603',
        'Pergunta em rascunho para workflow RN07?',
        'Resposta provisória aguardando revisão.',
        99,
        'rascunho',
        (SELECT id FROM admin_users WHERE email = 'editor.dev@fatec.sp.gov.br' LIMIT 1),
        NULL,
        NULL
    )
ON CONFLICT (id) DO NOTHING;

INSERT INTO quiz_questions (
    id, prompt, display_order, status, created_by, approved_by, approved_at
)
VALUES
    (
        '61000000-0000-4000-8000-000000000701',
        'Em um projeto novo, qual parte mais chama sua atenção?',
        1,
        'publicado',
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '5 days'
    ),
    (
        '61000000-0000-4000-8000-000000000702',
        'Qual desafio técnico você prefere resolver primeiro?',
        2,
        'publicado',
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '5 days'
    ),
    (
        '61000000-0000-4000-8000-000000000703',
        'Questão em rascunho para revisão RN07',
        99,
        'rascunho',
        (SELECT id FROM admin_users WHERE email = 'editor.dev@fatec.sp.gov.br' LIMIT 1),
        NULL,
        NULL
    )
ON CONFLICT (id) DO NOTHING;

INSERT INTO quiz_options (
    id, question_id, label, display_order,
    weight_frontend_mobile, weight_backend_dados, weight_infra_iot, weight_fullstack
)
VALUES
    (
        '61000000-0000-4000-8000-000000000801',
        '61000000-0000-4000-8000-000000000701',
        'Criar telas responsivas, animações e experiência do usuário',
        1, 4, 0, 0, 2
    ),
    (
        '61000000-0000-4000-8000-000000000802',
        '61000000-0000-4000-8000-000000000701',
        'Modelar bancos de dados, APIs e regras de negócio',
        2, 0, 4, 0, 2
    ),
    (
        '61000000-0000-4000-8000-000000000803',
        '61000000-0000-4000-8000-000000000701',
        'Integrar sensores, containers e pipelines de deploy',
        3, 0, 1, 4, 1
    ),
    (
        '61000000-0000-4000-8000-000000000804',
        '61000000-0000-4000-8000-000000000701',
        'Conectar a interface ao servidor de ponta a ponta',
        4, 2, 2, 1, 4
    ),
    (
        '61000000-0000-4000-8000-000000000805',
        '61000000-0000-4000-8000-000000000702',
        'Garantir usabilidade fluida em celulares e navegadores',
        1, 4, 0, 0, 2
    ),
    (
        '61000000-0000-4000-8000-000000000806',
        '61000000-0000-4000-8000-000000000702',
        'Otimizar consultas analíticas e throughput de serviços',
        2, 0, 4, 1, 2
    ),
    (
        '61000000-0000-4000-8000-000000000807',
        '61000000-0000-4000-8000-000000000702',
        'Monitorar telemetria em tempo real e redes MQTT',
        3, 0, 1, 4, 1
    ),
    (
        '61000000-0000-4000-8000-000000000808',
        '61000000-0000-4000-8000-000000000702',
        'Entregar uma funcionalidade completa do front ao banco',
        4, 2, 2, 1, 4
    ),
    (
        '61000000-0000-4000-8000-000000000809',
        '61000000-0000-4000-8000-000000000703',
        'Alternativa A (rascunho)',
        1, 2, 1, 0, 1
    ),
    (
        '61000000-0000-4000-8000-000000000810',
        '61000000-0000-4000-8000-000000000703',
        'Alternativa B (rascunho)',
        2, 0, 2, 2, 1
    )
ON CONFLICT (id) DO NOTHING;

INSERT INTO contact_messages (
    id, session_id, sender_name, sender_email, subject, message,
    is_resolved, resolved_by, resolved_at
)
VALUES
    (
        '61000000-0000-4000-8000-000000000901',
        '61000000-0000-4000-8000-000000000991',
        'Visitante Interessado',
        'visitante.dev@example.com',
        'Dúvida sobre horário das aulas',
        'Gostaria de confirmar se as aulas do turno noturno iniciam às 19h.',
        FALSE,
        NULL,
        NULL
    ),
    (
        '61000000-0000-4000-8000-000000000902',
        '61000000-0000-4000-8000-000000000992',
        'Candidato Vestibular',
        'candidato.dev@example.com',
        'Documentação de matrícula',
        'Quais documentos são necessários após a convocação na primeira chamada?',
        TRUE,
        (SELECT id FROM admin_users WHERE email = 'coordenacao@fatec.sp.gov.br' LIMIT 1),
        now() - INTERVAL '1 day'
    )
ON CONFLICT (id) DO NOTHING;

INSERT INTO telemetry_events (event_id, timestamp, session_id, source, category, payload)
SELECT
    v.event_id::uuid,
    v.ts,
    v.session_id::uuid,
    v.source,
    v.category,
    v.payload::jsonb
FROM (
    VALUES
        (
            '61000000-0000-4000-8000-000000001001',
            now() - INTERVAL '2 days',
            '61000000-0000-4000-8000-000000000991',
            'app_mobile',
            'interacao_tela',
            '{"screen_name":"HomeScreen","duration_seconds":24.5}'
        ),
        (
            '61000000-0000-4000-8000-000000001002',
            now() - INTERVAL '2 hours',
            '61000000-0000-4000-8000-000000000991',
            'app_web',
            'interacao_tela',
            '{"screen_name":"CurriculumScreen","duration_seconds":42.0}'
        ),
        (
            '61000000-0000-4000-8000-000000001003',
            now() - INTERVAL '90 minutes',
            '61000000-0000-4000-8000-000000000992',
            'app_mobile',
            'questionario_vocacional',
            '{"dominant_profile":"fullstack"}'
        ),
        (
            '61000000-0000-4000-8000-000000001004',
            now() - INTERVAL '45 minutes',
            '61000000-0000-4000-8000-000000000992',
            'app_mobile',
            'presenca_evento',
            '{"event_id":"61000000-0000-4000-8000-000000000501","method":"geolocation"}'
        ),
        (
            '61000000-0000-4000-8000-000000001005',
            now() - INTERVAL '15 minutes',
            '61000000-0000-4000-8000-000000000993',
            'sensor_simulator',
            'contagem_estande',
            '{"visitor_count":14}'
        ),
        (
            '61000000-0000-4000-8000-000000001006',
            now() - INTERVAL '5 minutes',
            '61000000-0000-4000-8000-000000000991',
            'app_desktop',
            'leitura_sensor',
            '{"sensor":"accelerometer","magnitude":9.81}'
        )
) AS v(event_id, ts, session_id, source, category, payload)
WHERE NOT EXISTS (
    SELECT 1 FROM telemetry_events te WHERE te.event_id = v.event_id::uuid
)
ON CONFLICT (event_id, timestamp) DO NOTHING;
